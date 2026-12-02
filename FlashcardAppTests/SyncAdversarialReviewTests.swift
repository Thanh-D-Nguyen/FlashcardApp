import RealmSwift
import RxRelay
import RxSwift
import UIKit
import XCTest
@testable import FlashcardApp

// MARK: - Adversarial Sync Server Stub (Strict Idempotency & Mutation Accounting)

/// Strict server stub that tracks exact application vs duplicate counts per `clientMutationId`,
/// deduplicates repeated deck `PUT` mutations strictly by `clientMutationId`, and can inject
/// post-commit network drops (`.interrupted`) to prove true end-to-end idempotency.
final class StrictAdversarialSyncServer: BJTSyncAPIInterface {
    var inner: FakeSyncServer
    var seenDeckMutationIds: [String: BJTSyncDeckSnapshotDTO] = [:]
    var seenAttemptMutationIds: Set<String> = []

    private(set) var deckAppliedCount = 0
    private(set) var deckDuplicateCount = 0
    private(set) var attemptAppliedCount = 0
    private(set) var attemptDuplicateCount = 0

    /// Applies the mutation on the server first, then returns this error once to simulate a dropped response.
    var dropNextDeckResponseError: Error?
    var dropNextAttemptResponseError: Error?

    init(startDate: Date = Date(timeIntervalSince1970: 1_796_500_000)) {
        self.inner = FakeSyncServer(startDate: startDate)
    }

    func syncCapabilities() -> Single<BJTReviewSyncCapabilitiesDTO> {
        inner.syncCapabilities()
    }

    func upsertDeck(deckId: String, payload: BJTSyncDeckUpsertRequest) -> Single<BJTSyncDeckSnapshotDTO> {
        if let error = inner.upsertError {
            return .error(error)
        }
        if let cachedSnapshot = seenDeckMutationIds[payload.clientMutationId] {
            deckDuplicateCount += 1
            return .just(cachedSnapshot)
        }
        return inner.upsertDeck(deckId: deckId, payload: payload).flatMap { [weak self] snapshot in
            guard let self else { return .just(snapshot) }
            self.seenDeckMutationIds[payload.clientMutationId] = snapshot
            self.deckAppliedCount += 1
            if let dropped = self.dropNextDeckResponseError {
                self.dropNextDeckResponseError = nil
                return .error(dropped)
            }
            return .just(snapshot)
        }
    }

    func pullDeckChanges(cursor: String, limit: Int) -> Single<BJTSyncDeckChangesResponseDTO> {
        inner.pullDeckChanges(cursor: cursor, limit: limit)
    }

    func pushReviewAttempts(_ items: [BJTSyncReviewAttemptInput]) -> Single<[BJTSyncReviewAttemptResultDTO]> {
        if let error = inner.attemptPushError {
            return .error(error)
        }
        for item in items {
            if seenAttemptMutationIds.contains(item.clientMutationId) {
                attemptDuplicateCount += 1
            } else {
                seenAttemptMutationIds.insert(item.clientMutationId)
                attemptAppliedCount += 1
            }
        }
        return inner.pushReviewAttempts(items).flatMap { [weak self] results in
            if let dropped = self?.dropNextAttemptResponseError {
                self?.dropNextAttemptResponseError = nil
                return .error(dropped)
            }
            return .just(results)
        }
    }

    func pullReviewAttempts(afterSeq: Int64, limit: Int) -> Single<BJTSyncReviewAttemptsPullResponseDTO> {
        inner.pullReviewAttempts(afterSeq: afterSeq, limit: limit)
    }
}

// MARK: - Adversarial Review Test Suite (Carbon)

final class SyncAdversarialReviewTests: XCTestCase {
    private let userA = "aaaaaaaa-1111-4111-8111-aaaaaaaaaaaa"
    private let userB = "bbbbbbbb-2222-4222-8222-bbbbbbbbbbbb"
    private let baseTime = Date(timeIntervalSince1970: 1_796_500_000)

    private var tempFolder: URL!
    private var realm: Realm!
    private var strictServer: StrictAdversarialSyncServer!
    private var activeUser: String?
    private var activeToken: String?
    private var currentNow: Date!
    private var suite: String!
    private var defaults: UserDefaults!
    private var authRelay: PublishRelay<Void>!

    override func setUpWithError() throws {
        tempFolder = FileManager.default.temporaryDirectory.appendingPathComponent("adv-sync-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempFolder, withIntermediateDirectories: true)
        realm = try Realm(configuration: Realm.Configuration(
            inMemoryIdentifier: "adv-realm-\(UUID().uuidString)", objectTypes: RealmService.storedTypes))
        RealmService.shared.realm = realm
        strictServer = StrictAdversarialSyncServer(startDate: baseTime)
        activeUser = userA
        activeToken = "tok-a"
        currentNow = baseTime.addingTimeInterval(100)
        suite = "adv-defaults-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        authRelay = PublishRelay<Void>()
    }

    override func tearDownWithError() throws {
        DeskManagement.onLocalMutation = nil
        RealmReviewHistoryStore.onAttemptSaved = nil
        AppLocalization.reset()
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: tempFolder)
        realm = nil
        RealmService.shared.realm = nil
    }

    private func makeCoordinator(realm targetRealm: Realm? = nil,
                                 api: BJTSyncAPIInterface? = nil,
                                 suite targetSuite: String? = nil) -> SyncCoordinator {
        let resolvedRealm = targetRealm ?? realm!
        let resolvedDefaults = UserDefaults(suiteName: targetSuite ?? suite)!
        return SyncCoordinator(
            api: api ?? strictServer,
            realmProvider: { resolvedRealm },
            reviewHistory: RealmReviewHistoryStore(),
            currentUserId: { [weak self] in self?.activeUser },
            bearerToken: { [weak self] in self?.activeToken },
            authChanges: authRelay.asObservable(),
            onUnauthorized: {},
            todayPreferences: UserDefaultsTodayPreferences(defaults: resolvedDefaults),
            legacyLinks: DeckAccountLinks(defaults: resolvedDefaults, accountId: { [weak self] in self?.activeUser }),
            mediaMaintenance: {},
            now: { [weak self] in self?.currentNow ?? Date() },
            backoffDelay: { SyncBackoff.delay(attempts: $0, jitter: 0) }
        )
    }

    private func runSync(_ coordinator: SyncCoordinator, force: Bool = true) throws -> SyncCycleReport {
        var outcome: Result<SyncCycleReport, Error>?
        let exp = expectation(description: "sync")
        _ = coordinator.runSync(force: force)
            .subscribe(onSuccess: { outcome = .success($0); exp.fulfill() },
                       onFailure: { outcome = .failure($0); exp.fulfill() })
        wait(for: [exp], timeout: 5)
        return try XCTUnwrap(outcome).get()
    }

    // MARK: 1. Schema 7 -> 8 Representative Fixture + Signed-In Upgrade Bootstrap (F-01)

    func test_01_migrationSchema7RepresentativeFixturePreservesRowCountsAndClaimsForSignedInUpgradeUser() throws {
        let fileURL = tempFolder.appendingPathComponent("upgrade_v7.realm")
        let customDeckId = "11111111-aaaa-4aaa-8aaa-000000000001"
        let linkedServerDeckId = "99999999-ssss-4sss-8sss-000000000009".replacingOccurrences(of: "s", with: "b")

        var preCounts: [String: Int] = [:]

        try autoreleasepool {
            var v7Config = Realm.Configuration(fileURL: fileURL, schemaVersion: 7)
            v7Config.objectTypes = [
                Schema7Desk.self, Schema7Card.self, RCardExample.self,
                Schema7ReviewAttempt.self, RReviewState.self, RLessonProgress.self
            ]
            let v7Realm = try Realm(configuration: v7Config)
            try v7Realm.write {
                func makeV7Card(_ id: String, _ front: String, _ reading: String, _ back: String, note: String = "") -> Schema7Card {
                    let c = Schema7Card()
                    c.id = id
                    c.frontText = front
                    c.frontExtraText = reading
                    c.backText = back
                    c.backExtraText = note
                    return c
                }

                // 5 representative decks (1 custom + all 4 system decks) with 10 cards total.
                let dCustom = Schema7Desk()
                dCustom.id = customDeckId
                dCustom.name = "BJT Custom"
                dCustom.desc = "Published before upgrade"
                dCustom.sortingLanguage = 1
                dCustom.date = baseTime
                dCustom.cards.append(objectsIn: [
                    makeV7Card("11111111-cccc-4ccc-8ccc-000000000001", "確認", "かくにん", "xác nhận", note: "n1"),
                    makeV7Card("11111111-cccc-4ccc-8ccc-000000000002", "連絡", "れんらく", "liên lạc", note: "n2")
                ])

                let dDict = Schema7Desk()
                dDict.id = "dictionary-saved"
                dDict.name = "Đã lưu từ từ điển"
                dDict.date = baseTime
                dDict.cards.append(objectsIn: [
                    makeV7Card("dict:dictionary-saved:vocabulary:v1", "会議", "かいぎ", "cuộc họp"),
                    makeV7Card("dict:dictionary-saved:kanji:k1", "議", "ギ", "nghị")
                ])

                let dLesson = Schema7Desk()
                dLesson.id = "lesson-words"
                dLesson.name = "Từ bài học"
                dLesson.date = baseTime
                dLesson.cards.append(objectsIn: [
                    makeV7Card("lesson:lesson-words:j5-01:挨拶", "挨拶", "あいさつ", "chào hỏi"),
                    makeV7Card("lesson:lesson-words:j5-01:名刺", "名刺", "めいし", "danh thiếp")
                ])

                let dMag = Schema7Desk()
                dMag.id = "magazine"
                dMag.name = "Magazine"
                dMag.date = baseTime
                dMag.cards.append(objectsIn: [
                    makeV7Card("magazine:magazine:m1", "景気", "けいき", "kinh tế"),
                    makeV7Card("magazine:magazine:m2", "円安", "えんやす", "yên yếu")
                ])

                let dLife = Schema7Desk()
                dLife.id = "life-learning"
                dLife.name = "Learn from Life"
                dLife.date = baseTime
                dLife.cards.append(objectsIn: [
                    makeV7Card("life:life-learning:w1", "傘", "かさ", "cái ô"),
                    makeV7Card("life:life-learning:w2", "梅雨", "つゆ", "mùa mưa")
                ])

                v7Realm.add([dCustom, dDict, dLesson, dMag, dLife])

                // 3 examples (custom, edited, hidden)
                for (id, kind, srv) in [("ex-custom", "custom", ""), ("\(userA)|c1|s1", "edited", "s1"), ("\(userA)|c1|s2", "hidden", "s2")] {
                    let ex = RCardExample()
                    ex.id = id
                    ex.cardId = "11111111-cccc-4ccc-8ccc-000000000001"
                    ex.ownerKey = srv.isEmpty ? "" : userA
                    ex.kind = kind
                    ex.serverExampleId = srv
                    ex.japanese = "例"
                    ex.createdAt = baseTime
                    ex.updatedAt = baseTime
                    v7Realm.add(ex)
                }

                // 6 review attempts (mix of signed-in userA and earlier guest "")
                let attemptData: [(String, String, String, String)] = [
                    (userA, "run-a/0", "11111111-cccc-4ccc-8ccc-000000000001", "remembered"),
                    (userA, "run-a/1", "11111111-cccc-4ccc-8ccc-000000000001", "correct"),
                    (userA, "run-a/2", "11111111-cccc-4ccc-8ccc-000000000002", "typedCorrect"),
                    (userA, "run-a/3", "dict:dictionary-saved:vocabulary:v1", "needsReview"),
                    ("", "run-g/0", "magazine:magazine:m1", "remembered"),
                    ("", "run-g/1", "life:life-learning:w1", "incorrect")
                ]
                for (i, item) in attemptData.enumerated() {
                    let att = Schema7ReviewAttempt()
                    att.recordId = "\(item.0)|\(item.1)"
                    att.attemptId = item.1
                    att.ownerKey = item.0
                    att.cardId = item.2
                    att.contentVersion = "ver-\(i)"
                    att.result = item.3
                    att.answeredAt = baseTime.addingTimeInterval(Double(i) * 60)
                    v7Realm.add(att)
                }

                // 3 FSRS states
                for (idx, skill) in ["selfRecall", "recognition", "typedRecall"].enumerated() {
                    let st = RReviewState()
                    st.recordId = "\(userA)|11111111-cccc-4ccc-8ccc-000000000001|\(skill)"
                    st.ownerKey = userA
                    st.cardId = "11111111-cccc-4ccc-8ccc-000000000001"
                    st.skill = skill
                    st.contentVersion = "ver-\(idx)"
                    st.algorithm = FSRSParameters.algorithm
                    st.stability = 3.5 + Double(idx)
                    st.difficulty = 5.0
                    st.due = baseTime.addingTimeInterval(86_400)
                    st.lastReview = baseTime
                    st.reviews = 1
                    v7Realm.add(st)
                }

                // 2 lesson progress rows
                for slug in ["j5-01", "j5-02"] {
                    let lp = RLessonProgress()
                    lp.recordId = "\(userA)|\(slug)"
                    lp.ownerKey = userA
                    lp.slug = slug
                    lp.lessonId = "lid-\(slug)"
                    lp.levelCode = "J5"
                    lp.sortOrder = 1
                    lp.activityTotal = 3
                    lp.startedAt = baseTime
                    lp.completedAt = baseTime
                    v7Realm.add(lp)
                }
            }

            preCounts = [
                "RDesk": v7Realm.objects(Schema7Desk.self).count,
                "RCard": v7Realm.objects(Schema7Card.self).count,
                "RCardExample": v7Realm.objects(RCardExample.self).count,
                "RReviewAttempt": v7Realm.objects(Schema7ReviewAttempt.self).count,
                "RReviewState": v7Realm.objects(RReviewState.self).count,
                "RLessonProgress": v7Realm.objects(RLessonProgress.self).count
            ]
        }

        XCTAssertEqual(preCounts, ["RDesk": 5, "RCard": 10, "RCardExample": 3, "RReviewAttempt": 6, "RReviewState": 3, "RLessonProgress": 2])

        // Open with Schema 8 configuration and verify exact row counts before bootstrap.
        let upgradedRealm = try Realm(configuration: RealmService.makeConfiguration(fileURL: fileURL))
        RealmService.shared.realm = upgradedRealm
        XCTAssertEqual(upgradedRealm.configuration.schemaVersion, 8)
        XCTAssertEqual(upgradedRealm.objects(RDesk.self).count, preCounts["RDesk"])
        XCTAssertEqual(upgradedRealm.objects(RCard.self).count, preCounts["RCard"])
        XCTAssertEqual(upgradedRealm.objects(RCardExample.self).count, preCounts["RCardExample"])
        XCTAssertEqual(upgradedRealm.objects(RReviewAttempt.self).count, preCounts["RReviewAttempt"])
        XCTAssertEqual(upgradedRealm.objects(RReviewState.self).count, preCounts["RReviewState"])
        XCTAssertEqual(upgradedRealm.objects(RLessonProgress.self).count, preCounts["RLessonProgress"])
        XCTAssertTrue(upgradedRealm.objects(RDesk.self).allSatisfy { $0.visibility == "private" })
        XCTAssertEqual(upgradedRealm.objects(RReviewAttempt.self).filter("isSyncedToServer == false").count, 6)

        // Adversarial F-01: User A was ALREADY signed in before updating the app and had published `customDeckId` via legacy links.
        let links = DeckAccountLinks(defaults: defaults, accountId: { self.userA })
        links.link(device: customDeckId, account: linkedServerDeckId)
        activeUser = userA
        activeToken = "tok-a"

        let coordinator = makeCoordinator(realm: upgradedRealm)
        coordinator.start()

        // Wait briefly for initial sync triggered by `start()` to settle on main run loop.
        let settled = expectation(description: "bootstrap sync")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { settled.fulfill() }
        wait(for: [settled], timeout: 2)

        let userADecks = DeskManagement(ownerKey: { self.userA }).getAll()
        XCTAssertEqual(userADecks.count, 5, "F-01: Signed-in upgrading user must NOT lose their 5 upgraded local decks!")
        XCTAssertEqual(upgradedRealm.object(ofType: RDesk.self, forPrimaryKey: customDeckId)?.serverDeckId, linkedServerDeckId,
                       "Legacy DeckAccountLinks must reconcile onto upgraded deck without creating duplicate")
        XCTAssertEqual(strictServer.inner.decks.count, 5, "All 5 upgraded decks pushed to server")
        XCTAssertEqual(coordinator.pendingSyncCount(for: userA), 0, "All upgraded decks and attempts must finish syncing")
    }

    // MARK: 2. Cold Restore Per-Card & Per-Skill Exact FSRS Due Date Verification

    func test_02_coldRestoreIntoEmptyRealmMatchesEverySingleCardAndSkillDueDate() throws {
        let d1Realm = try Realm(configuration: Realm.Configuration(
            inMemoryIdentifier: "cold-d1-\(UUID().uuidString)", objectTypes: RealmService.storedTypes))
        let d2Realm = try Realm(configuration: Realm.Configuration(
            inMemoryIdentifier: "cold-d2-\(UUID().uuidString)", objectTypes: RealmService.storedTypes))

        RealmService.shared.realm = d1Realm
        let repo1 = DeskManagement(ownerKey: { self.userA }, now: { self.baseTime })
        let cards1 = CardManagement(desks: repo1, now: { self.baseTime })

        let deck1Id = "22222222-aaaa-4aaa-8aaa-000000000001"
        let deck2Id = "22222222-aaaa-4aaa-8aaa-000000000002"
        let c1 = "33333333-cccc-4ccc-8ccc-000000000001"
        let c2 = "33333333-cccc-4ccc-8ccc-000000000002"
        let c3 = "33333333-cccc-4ccc-8ccc-000000000003"
        let c4 = "33333333-cccc-4ccc-8ccc-000000000004"

        func makeCardEntity(_ id: String, _ front: String, _ reading: String, _ back: String) -> CardEntity {
            let e = CardEntity()
            e.id = id
            e.frontText = front
            e.frontExtraText = reading
            e.backText = back
            return e
        }

        let deck1 = DeskEntity()
        deck1.id = deck1Id
        deck1.name = "N2 Business"
        deck1.cards = [makeCardEntity(c1, "稟議", "りんぎ", "trình duyệt"), makeCardEntity(c2, "決裁", "けっさい", "phê duyệt")]
        try repo1.add(deck1)

        let deck2 = DeskEntity()
        deck2.id = deck2Id
        deck2.name = "N1 Contracts"
        deck2.sortingLanguage = .opposite
        deck2.cards = [makeCardEntity(c3, "違約金", "いやくきん", "tiền phạt vi phạm"), makeCardEntity(c4, "履行", "りこう", "thực thi")]
        try repo1.add(deck2)

        let dictWriter = DictionaryDeckWriter(decks: repo1, cards: cards1, now: { self.baseTime })
        let vocab = EntryDetail.vocabulary(VocabularyDetail(
            id: "voc-99", headword: "納期", reading: "のうき", hanViet: "NẠP KỲ", level: "J2",
            meanings: [.init(text: "thời hạn giao hàng", partOfSpeech: nil, note: nil)], pitch: []))
        _ = try dictWriter.save(try XCTUnwrap(DictionaryCard(vocab)), to: .newDictionaryDeck)
        let dictCard = try XCTUnwrap(repo1.desk(withId: "dictionary-saved")?.cards.first)

        let history1 = RealmReviewHistoryStore()
        let vC1 = StudyCard(entity: deck1.cards[0]).contentVersion
        let vC2 = StudyCard(entity: deck1.cards[1]).contentVersion
        let vC3 = StudyCard(entity: deck2.cards[0]).contentVersion
        let vC4 = StudyCard(entity: deck2.cards[1]).contentVersion
        let vDict = StudyCard(entity: dictCard).contentVersion

        let attempts: [(String, String, ReviewResult, Set<ReviewHint>, String, TimeInterval)] = [
            ("s1/0", c1, .remembered, [], vC1, 0),
            ("s1/1", c1, .remembered, [.reading], vC1, 86_400 * 2),
            ("s1/2", c1, .correct, [], vC1, 86_400 * 2 + 30),
            ("s1/3", c1, .typedCorrect, [], vC1, 86_400 * 3),
            ("s1/4", c2, .needsReview, [], vC2, 60),
            ("s1/5", c2, .needsReview, [], vC2, 3600),
            ("s1/6", c2, .remembered, [], vC2, 86_400),
            ("s1/7", c3, .incorrect, [], vC3, 120),
            ("s1/8", c3, .correct, [], vC3, 86_400),
            ("s1/9", c4, .typedIncorrect, [], vC4, 180),
            ("s1/10", c4, .typedCorrect, [], vC4, 7200),
            ("s1/11", dictCard.id, .remembered, [], vDict, 300),
            ("s1/12", dictCard.id, .typedCorrect, [], vDict, 86_400 * 4)
        ]
        for (id, cid, res, hints, ver, dt) in attempts {
            try history1.save(ReviewAttempt(id: id, cardID: cid, result: res, hints: hints,
                                            contentVersion: ver, answeredAt: baseTime.addingTimeInterval(dt)),
                              ownerKey: userA)
        }

        currentNow = baseTime.addingTimeInterval(86_400 * 5)
        let coord1 = makeCoordinator(realm: d1Realm)
        _ = try runSync(coord1)
        let expectedSchedules = history1.schedules(ownerKey: userA)
        XCTAssertEqual(expectedSchedules.count, 8, "8 distinct (card, skill) schedules across 5 cards")

        // Restore into completely empty Realm on Device 2
        let suite2 = "adv-cold-s2-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suite2)?.removePersistentDomain(forName: suite2) }
        RealmService.shared.realm = d2Realm
        XCTAssertEqual(d2Realm.objects(RDesk.self).count, 0)
        XCTAssertEqual(d2Realm.objects(RReviewState.self).count, 0)

        let coord2 = makeCoordinator(realm: d2Realm, suite: suite2)
        let report2 = try runSync(coord2)
        XCTAssertEqual(report2.decksPulled, 3)
        XCTAssertEqual(report2.attemptsPulled, 13)
        XCTAssertTrue(report2.schedulesRebuilt)

        let restoredSchedules = RealmReviewHistoryStore().schedules(ownerKey: userA)
        XCTAssertEqual(restoredSchedules.count, expectedSchedules.count)

        for (expected, actual) in zip(expectedSchedules, restoredSchedules) {
            XCTAssertEqual(actual.cardID, expected.cardID)
            XCTAssertEqual(actual.skill, expected.skill)
            XCTAssertEqual(actual.state.due.timeIntervalSince1970, expected.state.due.timeIntervalSince1970, accuracy: 0.001,
                           "Exact due timestamp mismatch for \(expected.cardID) \(expected.skill)")
            XCTAssertEqual(actual.state.stability, expected.state.stability, accuracy: 1e-9)
            XCTAssertEqual(actual.state.difficulty, expected.state.difficulty, accuracy: 1e-9)
            XCTAssertEqual(actual.state.reviews, expected.state.reviews)
            XCTAssertEqual(actual.state.lapses, expected.state.lapses)
            XCTAssertEqual(actual.state.contentVersion, expected.state.contentVersion)
        }
    }

    // MARK: 3. Duplicate Mutation Push Idempotency + Fresh Mutation ID On New Edit (F-05a)

    func test_03_duplicateMutationPushAppliedOnceAndSubsequentUserEditGeneratesFreshMutationId() throws {
        let repo = DeskManagement(ownerKey: { self.userA }, now: { self.currentNow })
        let deckId = "44444444-dddd-4ddd-8ddd-000000000001"
        let cardId = "44444444-cccc-4ccc-8ccc-000000000001"

        let deck = DeskEntity()
        deck.id = deckId
        deck.name = "Version 1"
        let card = CardEntity()
        card.id = cardId
        card.frontText = "契約"
        card.backText = "hợp đồng"
        deck.cards = [card]
        try repo.add(deck)

        let ver = StudyCard(entity: card).contentVersion
        try RealmReviewHistoryStore().save(
            ReviewAttempt(id: "dup-run/0", cardID: cardId, result: .remembered, hints: [], contentVersion: ver, answeredAt: currentNow),
            ownerKey: userA
        )

        // Simulate response drop AFTER server already committed the deck mutation.
        strictServer.dropNextDeckResponseError = LearnerAPIError.interrupted
        let coordinator = makeCoordinator()
        XCTAssertThrowsError(try runSync(coordinator, force: false))

        XCTAssertEqual(strictServer.deckAppliedCount, 1, "Server committed first PUT before response dropped")
        XCTAssertEqual(strictServer.deckDuplicateCount, 0)

        // Pure retry without local edit must send the EXACT same clientMutationId -> server counts 1 duplicate, 0 new applies!
        strictServer.dropNextAttemptResponseError = LearnerAPIError.interrupted
        XCTAssertThrowsError(try runSync(coordinator, force: true))
        XCTAssertEqual(strictServer.deckAppliedCount, 1, "Deck mutation must only be applied ONCE across duplicate pushes")
        XCTAssertEqual(strictServer.deckDuplicateCount, 1, "Second push of identical deck mutation recognized as duplicate")
        XCTAssertEqual(strictServer.attemptAppliedCount, 1)

        // Retry attempts after dropped attempt response -> server applies attempt only ONCE!
        let recovered = try runSync(coordinator, force: true)
        XCTAssertEqual(recovered.attemptsPushed, 1)
        XCTAssertEqual(strictServer.attemptAppliedCount, 1, "Review attempt must only be applied ONCE on server")
        XCTAssertEqual(strictServer.attemptDuplicateCount, 1, "Second push of identical attempt recognized as duplicate")
        XCTAssertEqual(strictServer.inner.attempts.count, 1)

        // Adversarial F-05a: Suppose an edit's PUT ("Version 2") was committed on server, response dropped (.interrupted),
        // and BEFORE retry the learner edits the deck AGAIN ("Version 3"). A new mutationId MUST be generated so a strict
        // clientMutationId-deduping server does not ignore "Version 3"!
        currentNow = currentNow.addingTimeInterval(10)
        let v2 = try XCTUnwrap(repo.desk(withId: deckId))
        v2.name = "Version 2"
        try repo.update(v2)

        strictServer.dropNextDeckResponseError = LearnerAPIError.interrupted
        XCTAssertThrowsError(try runSync(coordinator, force: true))
        XCTAssertEqual(strictServer.inner.decks[deckId]?.titleVi, "Version 2")

        // Learner makes a brand-new edit while V2's outbox is still pending retry!
        currentNow = currentNow.addingTimeInterval(10)
        let v3 = try XCTUnwrap(repo.desk(withId: deckId))
        v3.name = "Version 3"
        try repo.update(v3)

        _ = try runSync(coordinator, force: true)
        XCTAssertEqual(strictServer.inner.decks[deckId]?.titleVi, "Version 3",
                       "F-05a: New local edit must receive a fresh clientMutationId so strict server deduplication applies Version 3!")
    }

    // MARK: 4. Pull Delta Tombstone + Local Tombstone Resurrection Safety (F-03a/b)

    func test_04_pullDeltaWithCardAndDeckTombstonesRemovesCardsLocallyAndResurrectsCleanly() throws {
        let repo = DeskManagement(ownerKey: { self.userA }, now: { self.currentNow })
        let cardsRepo = CardManagement(desks: repo, now: { self.currentNow })
        let deckId = "55555555-dddd-4ddd-8ddd-000000000001"
        let c1 = "55555555-cccc-4ccc-8ccc-000000000001"
        let c2 = "55555555-cccc-4ccc-8ccc-000000000002"
        let c3 = "55555555-cccc-4ccc-8ccc-000000000003"

        let deck = DeskEntity()
        deck.id = deckId
        deck.name = "Tombstone Test"
        deck.cards = [
            { let c = CardEntity(); c.id = c1; c.frontText = "一"; c.backText = "1"; return c }(),
            { let c = CardEntity(); c.id = c2; c.frontText = "二"; c.backText = "2"; return c }(),
            { let c = CardEntity(); c.id = c3; c.frontText = "三"; c.backText = "3"; return c }()
        ]
        try repo.add(deck)

        let magSaver = MagazineInteractor(decks: repo, cards: cardsRepo, now: { self.currentNow })
        let magWord = MagazineArticle.Vocabulary(id: "mw-1", japanese: "円高", reading: "えんだか", meaning: "yên mạnh",
                                                 level: "N2", example: nil, exampleMeaning: nil)
        _ = try magSaver.saveVocabulary([magWord], target: .newMagazineDeck)

        let lessonSaver = LessonWordSaver(decks: repo, cards: cardsRepo, now: { self.currentNow })
        _ = try lessonSaver.save([
            LessonWord(japanese: "受付", reading: "うけつけ", meaning: "quầy lễ tân"),
            LessonWord(japanese: "会議室", reading: "かいぎしつ", meaning: "phòng họp")
        ], fromLesson: "j5-01", to: .newDictionaryDeck)

        let coordinator = makeCoordinator()
        _ = try runSync(coordinator)

        // Server delta tombstones card c2 on `deckId`
        let deltaTime = currentNow.addingTimeInterval(60)
        var serverDeck = try XCTUnwrap(strictServer.inner.decks[deckId])
        serverDeck.updatedAt = deltaTime
        serverDeck.cards[1].deletedAt = deltaTime
        serverDeck.cards[1].updatedAt = deltaTime
        strictServer.inner.decks[deckId] = serverDeck

        let pullReport = try runSync(coordinator, force: true)
        XCTAssertEqual(pullReport.decksPulled, 1)
        XCTAssertEqual(repo.desk(withId: deckId)?.cards.map(\.id), [c1, c3], "Pulled tombstone must delete card c2 locally")
        XCTAssertNil(realm.object(ofType: RCard.self, forPrimaryKey: c2))

        // Adversarial F-03a: Delete synced Magazine card locally (creates tombstone), then re-save the same word before sync!
        currentNow = deltaTime.addingTimeInterval(10)
        let magDeck = try XCTUnwrap(repo.desk(withId: "magazine"))
        magDeck.cards = []
        try repo.update(magDeck)
        XCTAssertNotNil(realm.object(ofType: RCard.self, forPrimaryKey: "magazine:magazine:mw-1")?.deletedAt)

        currentNow = currentNow.addingTimeInterval(5)
        XCTAssertNoThrow(try magSaver.saveVocabulary([magWord], target: .newMagazineDeck),
                         "F-03a: Re-saving a tombstoned Magazine card must resurrect it instead of throwing duplicate-card error")
        XCTAssertEqual(repo.desk(withId: "magazine")?.cards.count, 1)

        // Adversarial F-03b: Delete entire synced `lesson-words` deck (had 2 cards), then save ONLY 1 new lesson word before sync!
        let toDeleteLessonDeck = try XCTUnwrap(repo.desk(withId: "lesson-words"))
        try repo.delete(toDeleteLessonDeck)
        currentNow = currentNow.addingTimeInterval(5)
        _ = try lessonSaver.save([LessonWord(japanese: "部長", reading: "ぶちょう", meaning: "trưởng phòng")],
                                 fromLesson: "j5-02", to: .newDictionaryDeck)
        XCTAssertEqual(repo.desk(withId: "lesson-words")?.cards.map(\.frontText), ["部長"],
                       "F-03b: Resurrecting a deleted deck with 1 new word must NOT resurrect the 2 previously deleted cards!")
    }

    // MARK: 5. Offline Logout Warning + Preserving Unsynced + Full Restore On Re-login (F-02)

    func test_05_offlineLogoutWithPendingOutboxWarnsPreservesUnsyncedAndRestoresFullHistoryOnRelogin() throws {
        let repoA = DeskManagement(ownerKey: { self.userA }, now: { self.currentNow })
        let cardsA = CardManagement(desks: repoA, now: { self.currentNow })
        let dictWriter = DictionaryDeckWriter(decks: repoA, cards: cardsA, now: { self.currentNow })

        // Step 1: Online — User A creates a custom deck + dictionary deck and studies 3 attempts, then syncs.
        let syncedCustomId = "66666666-dddd-4ddd-8ddd-000000000001"
        let syncedCardId = "66666666-cccc-4ccc-8ccc-000000000001"
        let syncedDeck = DeskEntity()
        syncedDeck.id = syncedCustomId
        syncedDeck.name = "Synced Before Offline"
        let sc = CardEntity(); sc.id = syncedCardId; sc.frontText = "見積もり"; sc.backText = "báo giá"
        syncedDeck.cards = [sc]
        try repoA.add(syncedDeck)

        let vocab = EntryDetail.vocabulary(VocabularyDetail(
            id: "voc-offline-1", headword: "請求書", reading: "せいきゅうしょ", hanViet: "THỈNH CẦU THƯ", level: "J3",
            meanings: [.init(text: "hoá đơn thanh toán", partOfSpeech: nil, note: nil)], pitch: []))
        _ = try dictWriter.save(try XCTUnwrap(DictionaryCard(vocab)), to: .newDictionaryDeck)
        let dictCard = try XCTUnwrap(repoA.desk(withId: "dictionary-saved")?.cards.first)

        let history = RealmReviewHistoryStore()
        let vSc = StudyCard(entity: sc).contentVersion
        let vDict = StudyCard(entity: dictCard).contentVersion
        try history.save(ReviewAttempt(id: "on/0", cardID: syncedCardId, result: .remembered, hints: [], contentVersion: vSc, answeredAt: currentNow), ownerKey: userA)
        try history.save(ReviewAttempt(id: "on/1", cardID: dictCard.id, result: .correct, hints: [], contentVersion: vDict, answeredAt: currentNow.addingTimeInterval(10)), ownerKey: userA)

        let coordinator = makeCoordinator()
        _ = try runSync(coordinator)
        XCTAssertEqual(coordinator.pendingSyncCount(for: userA), 0)

        // Step 2: Go OFFLINE — create a new offline deck AND answer the synced dictionary card once more!
        strictServer.inner.upsertError = LearnerAPIError.offline
        strictServer.inner.attemptPushError = LearnerAPIError.offline
        strictServer.inner.pullChangesError = LearnerAPIError.offline
        strictServer.inner.pullAttemptsError = LearnerAPIError.offline
        currentNow = currentNow.addingTimeInterval(100)

        let offlineDeckId = "66666666-dddd-4ddd-8ddd-000000000002"
        let offlineDeck = DeskEntity()
        offlineDeck.id = offlineDeckId
        offlineDeck.name = "Created While Offline"
        let oc = CardEntity(); oc.id = "66666666-cccc-4ccc-8ccc-000000000002"; oc.frontText = "領収書"; oc.backText = "biên lai"
        offlineDeck.cards = [oc]
        try repoA.add(offlineDeck)

        try history.save(ReviewAttempt(id: "off/0", cardID: dictCard.id, result: .remembered, hints: [],
                                       contentVersion: vDict, answeredAt: currentNow), ownerKey: userA)

        // Request logout via real SettingPresenter + real SyncCoordinator!
        let settingInteractor = MockSettingInteractor()
        settingInteractor.currentUser = SocialUserEntity(id: userA, displayName: "User A", email: "a@example.com")
        let wireframeSpy = AdversarialSettingWireframeSpy()
        let settingPresenter = SettingPresenter(interactor: settingInteractor, wireframe: wireframeSpy, sync: coordinator)

        settingPresenter.requestLogout()
        let warned = expectation(description: "offline logout warning")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { warned.fulfill() }
        wait(for: [warned], timeout: 2)

        XCTAssertEqual(wireframeSpy.unsyncedWarnings, [2], "Must warn about 1 offline deck + 1 offline review attempt")
        wireframeSpy.confirmUnsyncedLogout?()

        let loggedOut = expectation(description: "logout finished")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { loggedOut.fulfill() }
        wait(for: [loggedOut], timeout: 2)

        activeUser = nil
        activeToken = nil
        XCTAssertEqual(DeskManagement(ownerKey: { "" }).getAll().count, 0, "Guest screen must be completely empty after logout")
        XCTAssertNotNil(realm.object(ofType: RDesk.self, forPrimaryKey: offlineDeckId), "Offline deck must NOT be deleted on logout")

        // Step 3 (Adversarial F-02): Network recovers and User A logs back in!
        // User A MUST get back ALL previously synced decks ("Synced Before Offline" + "dictionary-saved")
        // AND keep "Created While Offline", AND push "off/0", AND rebuild all 3 review attempts!
        strictServer.inner.upsertError = nil
        strictServer.inner.attemptPushError = nil
        strictServer.inner.pullChangesError = nil
        strictServer.inner.pullAttemptsError = nil
        activeUser = userA
        activeToken = "tok-a-2"
        currentNow = currentNow.addingTimeInterval(100)

        let reloginReport = try runSync(coordinator, force: true)
        let restoredIds = Set(repoA.getAll().map(\.id))
        XCTAssertEqual(restoredIds, [syncedCustomId, "dictionary-saved", offlineDeckId],
                       "F-02: Re-login after offline logout must restore previously synced decks as well as offline decks!")
        XCTAssertEqual(reloginReport.pendingRemaining, 0,
                       "F-02: Offline attempt on system card must push once its deck is re-pulled!")
        XCTAssertEqual(history.attempts(ownerKey: userA, cardId: nil).count, 3,
                       "F-02: All 3 review attempts (2 prior synced + 1 offline) must be present after re-login!")

        // Also verify a permanently failed outbox deck is STILL counted as unsynced on logout and never silently wiped!
        let failedDeckId = "66666666-dddd-4ddd-8ddd-000000000099"
        let failedDeck = DeskEntity()
        failedDeck.id = failedDeckId
        failedDeck.name = "Failed Payload Deck"
        let fc = CardEntity(); fc.id = "66666666-cccc-4ccc-8ccc-000000000099"; fc.frontText = "NG"; fc.backText = "bad"
        failedDeck.cards = [fc]
        try repoA.add(failedDeck)
        strictServer.inner.upsertError = LearnerAPIError.invalidRequest("validation error")
        _ = try runSync(coordinator, force: false)
        XCTAssertEqual(coordinator.pendingSyncCount(for: userA), 1,
                       "F-02: Permanently failed outbox deck is still unsynced and must be counted before logout!")
        strictServer.inner.upsertError = nil
    }

    // MARK: 6. Two Accounts Alternating Logins + Collision Remap + Publish Dedup (F-01b, F-05b/c)

    func test_06_twoAccountsAlternatingLoginsNeverLeakDecksOutboxOrGuestDataAndDefaultPrivate() throws {
        let coordinator = makeCoordinator()
        let repoDynamic = DeskManagement(ownerKey: { self.activeUser ?? "" }, now: { self.currentNow })

        // 1. User A signs in, creates a deck -> default private, syncs.
        activeUser = userA
        activeToken = "tok-a"
        let deckA = DeskEntity()
        deckA.id = "77777777-aaaa-4aaa-8aaa-000000000001"
        deckA.name = "User A Private Deck"
        let cardA = CardEntity(); cardA.id = "77777777-cccc-4ccc-8ccc-000000000001"; cardA.frontText = "A"; cardA.backText = "1"
        deckA.cards = [cardA]
        try repoDynamic.add(deckA)
        XCTAssertEqual(realm.object(ofType: RDesk.self, forPrimaryKey: deckA.id)?.visibility, "private")
        _ = try runSync(coordinator)

        // Adversarial F-05c: DeckPublishInteractor & CardLibraryServerInteractor must recognize synced serverDeckId!
        let serverInteractor = CardLibraryServerInteractor(repository: repoDynamic)
        let detailA = ServerDeckDetail(
            deck: ServerDeck(id: deckA.id, title: deckA.name, details: "", visibility: .private, isOwned: true, cardCount: 1, updatedAt: currentNow),
            cards: [ServerDeckCard(id: cardA.id, front: "A", back: "1", reading: "")]
        )
        let publishInteractor = DeckPublishInteractor(repository: repoDynamic)
        XCTAssertEqual(publishInteractor.accountDeckId(forDevice: deckA.id), deckA.id,
                       "F-05c: Synced deck must report its serverDeckId so 'Save to account' cannot duplicate it")
        if case .alreadyPresent = try serverInteractor.saveToDevice(detailA) {} else {
            XCTFail("Expected alreadyPresent")
        }

        // Also check when local deck ID differs from serverDeckId (e.g. system deck):
        try realm.write {
            let sys = RDesk()
            sys.id = "magazine"
            sys.ownerKey = userA
            sys.clientDeckKey = "magazine"
            sys.serverDeckId = "77777777-mmmm-4mmm-8mmm-000000000099".replacingOccurrences(of: "m", with: "e")
            sys.name = "Magazine"
            sys.syncStateRaw = DeckSyncState.synced.rawValue
            realm.add(sys)
        }
        let sysServerId = "77777777-eeee-4eee-8eee-000000000099"
        XCTAssertEqual(publishInteractor.accountDeckId(forDevice: "magazine"), sysServerId,
                       "F-05c: System deck synced to serverDeckId must report accountDeckId")
        let sysDetail = ServerDeckDetail(
            deck: ServerDeck(id: sysServerId, title: "Magazine", details: "", visibility: .private, isOwned: true, cardCount: 0, updatedAt: currentNow),
            cards: []
        )
        XCTAssertEqual(try serverInteractor.saveToDevice(sysDetail), .alreadyPresent(deckId: "magazine"),
                       "F-05c: saveToDevice must recognize existing local deck by serverDeckId")

        // 2. User A logs out cleanly -> Guest creates a deck -> User B signs in and restarts app BEFORE answering prompt (F-01b).
        try coordinator.cleanupAfterLogout(userId: userA, preserveUnsynced: false)
        activeUser = nil
        activeToken = nil

        let guestDeck = DeskEntity()
        guestDeck.id = "dictionary-saved"
        guestDeck.name = "Guest Saved"
        let guestCard = CardEntity()
        guestCard.id = "dict:dictionary-saved:vocabulary:shared-1"
        guestCard.frontText = "共通"
        guestCard.backText = "chung"
        guestDeck.cards = [guestCard]
        try repoDynamic.add(guestDeck)
        try RealmReviewHistoryStore().save(
            ReviewAttempt(id: "g-att/0", cardID: guestCard.id, result: .remembered, hints: [],
                          contentVersion: StudyCard(entity: guestCard).contentVersion, answeredAt: currentNow),
            ownerKey: ""
        )

        // User B logs in, and `start()` runs on a fresh coordinator instance before prompt is answered:
        activeUser = userB
        activeToken = "tok-b"
        let serverB = StrictAdversarialSyncServer(startDate: baseTime)
        let bServerDeckId = "88888888-bbbb-4bbb-8bbb-000000000001"
        let bServerCardId = "88888888-cccc-4ccc-8ccc-000000000001"
        serverB.inner.decks[bServerDeckId] = .init(
            id: bServerDeckId, clientDeckKey: "dictionary-saved", titleVi: "User B Dict", descriptionVi: nil,
            direction: "jp_to_vn", visibility: "private", status: "active", updatedAt: currentNow, deletedAt: nil,
            cards: [.init(deckCardId: bServerCardId, cardId: UUID().uuidString.lowercased(),
                          clientCardKey: "dict:dictionary-saved:vocabulary:shared-1", position: 0,
                          frontText: "共通", backText: "chung", reading: nil, note: nil,
                          updatedAt: currentNow, deletedAt: nil)]
        )
        let coordB = makeCoordinator(api: serverB)
        coordB.start()

        XCTAssertEqual(coordB.guestMergeDecision(for: userB), .askUser(guestDeckCount: 1),
                       "F-01b: SyncCoordinator.start() must NOT overwrite lastKnownSignedInUserId when Guest merge requires user confirmation!")
        XCTAssertEqual(DeskManagement(ownerKey: { "" }).getAll().count, 1, "Guest deck must stay separate until User B confirms")

        // Pull User B's decks first (User B gets collision-avoided UUID `bServerCardId` for the card because Guest holds `dict:...`).
        _ = try runSync(coordB, force: true)
        XCTAssertEqual(repoDynamic.getAll().map(\.name), ["User B Dict"])
        XCTAssertFalse(repoDynamic.getAll().map(\.name).contains("User A Private Deck"), "User B never sees User A's decks")

        // Adversarial F-05b: Now User B chooses "Merge" on the Guest confirmation alert!
        // Guest's card (`id = dict:...`) collides with User B's existing card (`id = bServerCardId`, `clientCardKey = dict:...`).
        // Guest's review attempt (`g-att/0`) MUST remap its `cardId` to `bServerCardId` so it pushes to serverB and schedules properly!
        try coordB.mergeGuestData(into: userB)
        let pushMerged = try runSync(coordB, force: true)
        XCTAssertEqual(pushMerged.attemptsPushed, 1,
                       "F-05b: Merged Guest attempt on collided system card must remap cardId to surviving card and push to server!")
        XCTAssertEqual(RealmReviewHistoryStore().schedules(ownerKey: userB).first?.cardID, bServerCardId)

        // 3. User B logs out -> User A signs back in -> sees ONLY User A's decks, never User B's!
        try coordB.cleanupAfterLogout(userId: userB, preserveUnsynced: false)
        activeUser = userA
        activeToken = "tok-a-return"
        _ = try runSync(coordinator, force: true)
        XCTAssertEqual(repoDynamic.getAll().map(\.name), ["User A Private Deck"])
    }

    // MARK: 7. Minimal Settings UI Truthfulness & Live Engine Status (F-04)

    func test_07_settingsSyncRowDisplaysTruthfulLiveEngineStatusAndTriggersManualSync() throws {
        // Part A: SyncCoordinator must NOT emit misleading `.pendingOffline(0)` when offline with zero pending changes.
        strictServer.inner.pullChangesError = LearnerAPIError.offline
        let coordinator = makeCoordinator()
        _ = try? runSync(coordinator, force: false)
        XCTAssertNotEqual(coordinator.statusRelay.value, .pendingOffline(0),
                          "F-04: Engine must never report '.pendingOffline(0)' when 0 changes are pending")

        // Part B: SettingPresenter must omit sync row for Guest, and render truthful live status + manual sync action when signed in.
        let syncSpy = SyncCoordinatorSpy()
        let settingInteractor = MockSettingInteractor()
        let settingWireframe = AdversarialSettingWireframeSpy()
        let presenter = SettingPresenter(interactor: settingInteractor, wireframe: settingWireframe, sync: syncSpy)

        func syncRow() -> NavigationConfig? {
            presenter.sectionsRelay.value.flatMap(\.items).compactMap { item -> NavigationConfig? in
                if case .navigation(let cfg) = item, cfg.id == "sync_now" { return cfg }
                return nil
            }.first
        }

        // Guest: no sync row
        settingInteractor.currentUser = nil
        presenter.viewDidLoad()
        XCTAssertNil(syncRow(), "Guest has no cloud sync status row")

        // Signed-in learner: live status comes strictly from `sync.statusRelay`
        settingInteractor.currentUser = SocialUserEntity(id: userA, displayName: "User A", email: "a@example.com")
        AppLocalization.activate(.vietnamese)
        presenter.viewDidLoad()

        let initialRow = try XCTUnwrap(syncRow(), "F-04: Signed-in Settings must display the minimal sync status / manual sync row")
        XCTAssertFalse(initialRow.subText.isEmpty)

        // Pending offline count must reflect exact integer from engine formatted with AppLanguage.current.locale (1.538 in vi)
        syncSpy.statusRelay.accept(.pendingOffline(1538))
        let pendingTextVi = try XCTUnwrap(syncRow()).subText
        XCTAssertTrue(pendingTextVi.contains("1.538"), "Expected Vietnamese locale count '1.538' in '\(pendingTextVi)'")

        AppLocalization.activate(.english)
        syncSpy.statusRelay.accept(.pendingOffline(2048))
        let pendingTextEn = try XCTUnwrap(syncRow()).subText
        XCTAssertTrue(pendingTextEn.contains("2,048"), "Expected English locale count '2,048' in '\(pendingTextEn)'")

        // Syncing state
        syncSpy.statusRelay.accept(.syncing)
        let syncingText = try XCTUnwrap(syncRow()).subText
        XCTAssertNotEqual(syncingText, pendingTextEn)

        // Failed state shows real error message
        syncSpy.statusRelay.accept(.failed("Server timeout 504"))
        let failedText = try XCTUnwrap(syncRow()).subText
        XCTAssertTrue(failedText.contains("Server timeout 504"), "Failed status must surface real engine error, got '\(failedText)'")

        // Tapping `sync_now` triggers `sync.syncNow()`
        presenter.handleNavigationTap(config: try XCTUnwrap(syncRow()))
        XCTAssertEqual(syncSpy.syncNowCalls, 1)
    }

    // MARK: 8. Crash Regression: Re-saving Tombstoned Dictionary Card (F-03 RLMException)

    func test_z03_resavingTombstonedDictionaryCardResurrectsWithoutCrashing() throws {
        let repo = DeskManagement(ownerKey: { self.userA }, now: { self.currentNow })
        let cards = CardManagement(desks: repo, now: { self.currentNow })
        let writer = DictionaryDeckWriter(decks: repo, cards: cards, now: { self.currentNow })

        let vocab = EntryDetail.vocabulary(VocabularyDetail(
            id: "voc-crash-1", headword: "承認", reading: "しょうにん", hanViet: "THỪA NHẬN", level: "J2",
            meanings: [.init(text: "chấp thuận", partOfSpeech: nil, note: nil)], pitch: []))
        let dictCard = try XCTUnwrap(DictionaryCard(vocab))
        _ = try writer.save(dictCard, to: .newDictionaryDeck)

        let coordinator = makeCoordinator()
        _ = try runSync(coordinator)
        let originalServerCardId = try XCTUnwrap(
            realm.object(ofType: RCard.self, forPrimaryKey: "dict:dictionary-saved:vocabulary:voc-crash-1")?.serverDeckCardId
        )

        // Delete the card locally while offline -> becomes a tombstone in Realm with the same primary key!
        currentNow = currentNow.addingTimeInterval(30)
        let deck = try XCTUnwrap(repo.desk(withId: "dictionary-saved"))
        deck.cards = []
        try repo.update(deck)
        XCTAssertNotNil(realm.object(ofType: RCard.self, forPrimaryKey: "dict:dictionary-saved:vocabulary:voc-crash-1")?.deletedAt)

        // Re-save the exact same word from the dictionary -> must resurrect in place without RLMException crash!
        currentNow = currentNow.addingTimeInterval(10)
        let resaved = try writer.save(dictCard, to: .newDictionaryDeck)
        XCTAssertFalse(resaved.wasAlreadyThere)
        XCTAssertEqual(repo.desk(withId: "dictionary-saved")?.cards.map(\.frontText), ["承認"])
        XCTAssertEqual(
            realm.object(ofType: RCard.self, forPrimaryKey: "dict:dictionary-saved:vocabulary:voc-crash-1")?.serverDeckCardId,
            originalServerCardId,
            "Resurrected card must keep its serverDeckCardId"
        )
    }

    // MARK: 9. Backend Integration Regressions (Carbon Cross-Repo Audit)

    func test_09_uppercaseLocalUUIDsDoNotDuplicateCardsAgainstLowercaseGoServerSnapshotsAndAttempts() throws {
        // Real DeskEntity() and CardEntity() use uppercase UUID().uuidString, while Go backend canonicalizes
        // all UUIDs to lowercase in DeckSyncSnapshot and PullAttemptsResponse.
        final class LowercasingGoWireStub: BJTSyncAPIInterface {
            let inner = FakeSyncServer()
            func syncCapabilities() -> Single<BJTReviewSyncCapabilitiesDTO> { inner.syncCapabilities() }
            func upsertDeck(deckId: String, payload: BJTSyncDeckUpsertRequest) -> Single<BJTSyncDeckSnapshotDTO> {
                let loweredCards = payload.cards.map { c in
                    BJTSyncCardUpsertInput(
                        deckCardId: c.deckCardId.lowercased(), clientCardKey: c.clientCardKey,
                        frontText: c.frontText, backText: c.backText, reading: c.reading, note: c.note,
                        position: c.position, primaryImageAssetId: c.primaryImageAssetId?.lowercased(),
                        updatedAt: c.updatedAt, deletedAt: c.deletedAt
                    )
                }
                let loweredPayload = BJTSyncDeckUpsertRequest(
                    clientMutationId: payload.clientMutationId, clientDeckKey: payload.clientDeckKey,
                    titleVi: payload.titleVi, descriptionVi: payload.descriptionVi,
                    direction: payload.direction, visibility: payload.visibility,
                    updatedAt: payload.updatedAt, deletedAt: payload.deletedAt,
                    baseServerUpdatedAt: payload.baseServerUpdatedAt, cards: loweredCards
                )
                return inner.upsertDeck(deckId: deckId.lowercased(), payload: loweredPayload)
            }
            func pullDeckChanges(cursor: String, limit: Int) -> Single<BJTSyncDeckChangesResponseDTO> {
                inner.pullDeckChanges(cursor: cursor, limit: limit)
            }
            func pushReviewAttempts(_ items: [BJTSyncReviewAttemptInput]) -> Single<[BJTSyncReviewAttemptResultDTO]> {
                let lowered = items.map { i in
                    BJTSyncReviewAttemptInput(
                        clientMutationId: i.clientMutationId, deckCardId: i.deckCardId.lowercased(),
                        result: i.result, hints: i.hints, contentVersion: i.contentVersion,
                        elapsedMs: i.elapsedMs, answeredAt: i.answeredAt
                    )
                }
                return inner.pushReviewAttempts(lowered)
            }
            func pullReviewAttempts(afterSeq: Int64, limit: Int) -> Single<BJTSyncReviewAttemptsPullResponseDTO> {
                inner.pullReviewAttempts(afterSeq: afterSeq, limit: limit)
            }
        }

        let goStub = LowercasingGoWireStub()
        let repo = DeskManagement(ownerKey: { self.userA }, now: { self.currentNow })

        // Default DeskEntity() & CardEntity() initializers generate UPPERCASE UUIDs!
        let deck = DeskEntity()
        deck.name = "Uppercase Custom Deck"
        let c1 = CardEntity(); c1.frontText = "確認"; c1.frontExtraText = "かくにん"; c1.backText = "xác nhận"
        let c2 = CardEntity(); c2.frontText = "調整"; c2.frontExtraText = "ちょうせい"; c2.backText = "điều chỉnh"
        XCTAssertEqual(deck.id, deck.id.uppercased())
        XCTAssertEqual(c1.id, c1.id.uppercased())
        deck.cards = [c1, c2]
        try repo.add(deck)

        // Seed a server-originated review attempt on c1 (lowercase deckCardId, e.g. from Device 2 / Web)
        let coordinator = makeCoordinator(api: goStub)
        _ = try runSync(coordinator)

        let syncedDeck = try XCTUnwrap(repo.desk(withId: deck.id))
        XCTAssertEqual(syncedDeck.cards.count, 2,
                       "Uppercase local CardEntity UUIDs must NOT duplicate into 4 cards when Go returns lowercase deckCardId!")

        // Now Device 2 pushes an attempt with lowercase deckCardId -> Device 1 pulls it and must map it to uppercase c1.id!
        let ver1 = StudyCard(entity: c1).contentVersion
        _ = goStub.pushReviewAttempts([
            BJTSyncReviewAttemptInput(
                clientMutationId: "dev2-run/0", deckCardId: c1.id.lowercased(),
                result: "remembered", hints: [], contentVersion: ver1, elapsedMs: 900,
                answeredAt: BJTSyncDate.format(currentNow.addingTimeInterval(30))
            )
        ]).subscribe()

        _ = try runSync(coordinator, force: true)
        let schedules = RealmReviewHistoryStore().schedules(ownerKey: userA)
        XCTAssertEqual(schedules.map(\.cardID), [c1.id],
                       "Pulled lowercase deckCardId attempt must map back to uppercase local RCard.id so Today schedule updates!")
    }

    func test_10_clearingDescriptionReadingAndNoteEncodesExplicitJSONNullOnWire() throws {
        let req = BJTSyncDeckUpsertRequest(
            clientMutationId: "mut-null-check",
            clientDeckKey: nil,
            titleVi: "Cleared Fields",
            descriptionVi: nil,
            direction: "jp_to_vn",
            visibility: "private",
            updatedAt: "2026-12-02T09:30:00.000Z",
            deletedAt: nil,
            baseServerUpdatedAt: nil,
            cards: [
                BJTSyncCardUpsertInput(
                    deckCardId: "550e8400-e29b-41d4-a716-446655440000",
                    clientCardKey: nil,
                    frontText: "確認",
                    backText: "xác nhận",
                    reading: nil,
                    note: nil,
                    position: 0,
                    primaryImageAssetId: nil,
                    updatedAt: "2026-12-02T09:30:00.000Z",
                    deletedAt: nil
                )
            ]
        )
        let data = try JSONEncoder().encode(req)
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertTrue(root.keys.contains("descriptionVi") && root["descriptionVi"] is NSNull,
                      "descriptionVi=nil must encode as explicit JSON null so Go OptionalString clears deleted deck descriptions")
        XCTAssertFalse(root.keys.contains("titleJa"), "titleJa must stay omitted so Web Japanese titles are preserved")
        XCTAssertFalse(root.keys.contains("descriptionJa"), "descriptionJa must stay omitted so Web Japanese descriptions are preserved")

        let cards = try XCTUnwrap(root["cards"] as? [[String: Any]])
        let card0 = try XCTUnwrap(cards.first)
        XCTAssertTrue(card0.keys.contains("reading") && card0["reading"] is NSNull,
                      "reading=nil must encode as explicit JSON null so Go OptionalString clears deleted card readings")
        XCTAssertTrue(card0.keys.contains("note") && card0["note"] is NSNull,
                      "note=nil must encode as explicit JSON null so Go OptionalString clears deleted card notes")
    }

    func test_11_mirroredAttemptsWithEmptyContentVersionAndPermanentRefusalsAreHandledCleanly() throws {
        let repo = DeskManagement(ownerKey: { self.userA }, now: { self.currentNow })
        let deck = DeskEntity()
        deck.id = "99999999-aaaa-4aaa-8aaa-000000000001"
        deck.name = "Web Mirror & Refusal Deck"
        let card = CardEntity()
        card.id = "99999999-cccc-4ccc-8ccc-000000000001"
        card.frontText = "納期"
        card.frontExtraText = "のうき"
        card.backText = "thời hạn giao hàng"
        deck.cards = [card]
        try repo.add(deck)

        let coordinator = makeCoordinator()
        _ = try runSync(coordinator)

        // 1. Simulate legacy/Web mirrored row on server where contentVersion == ""
        strictServer.inner.attempts.append(.init(
            serverSeq: 99,
            clientMutationId: "web/mirrored-1",
            deckId: deck.id,
            deckCardId: card.id,
            clientDeckKey: nil,
            clientCardKey: nil,
            result: "remembered",
            hints: [],
            contentVersion: "",
            elapsedMs: 1200,
            answeredAt: currentNow.addingTimeInterval(20)
        ))

        let pullReport = try runSync(coordinator, force: true)
        XCTAssertEqual(pullReport.attemptsPulled, 1)
        let schedules = RealmReviewHistoryStore().schedules(ownerKey: userA)
        XCTAssertEqual(schedules.count, 1, "Mirrored Web attempt with empty contentVersion must derive local StudyCard.contentVersion instead of being dropped!")
        XCTAssertEqual(schedules.first?.state.contentVersion, StudyCard(entity: card).contentVersion)

        // 2. Simulate an attempt permanently refused by server (ok: false, status: "invalid") -> must not trap pendingSyncCount > 0!
        final class PermanentAttemptRefusalServer: BJTSyncAPIInterface {
            let inner: StrictAdversarialSyncServer
            init(inner: StrictAdversarialSyncServer) { self.inner = inner }
            func syncCapabilities() -> Single<BJTReviewSyncCapabilitiesDTO> { inner.syncCapabilities() }
            func upsertDeck(deckId: String, payload: BJTSyncDeckUpsertRequest) -> Single<BJTSyncDeckSnapshotDTO> {
                inner.upsertDeck(deckId: deckId, payload: payload)
            }
            func pullDeckChanges(cursor: String, limit: Int) -> Single<BJTSyncDeckChangesResponseDTO> {
                inner.pullDeckChanges(cursor: cursor, limit: limit)
            }
            func pushReviewAttempts(_ items: [BJTSyncReviewAttemptInput]) -> Single<[BJTSyncReviewAttemptResultDTO]> {
                .just(items.map {
                    BJTSyncReviewAttemptResultDTO(clientMutationId: $0.clientMutationId, ok: false,
                                                  status: "invalid", serverSeq: nil, error: "invalid attempt result")
                })
            }
            func pullReviewAttempts(afterSeq: Int64, limit: Int) -> Single<BJTSyncReviewAttemptsPullResponseDTO> {
                inner.pullReviewAttempts(afterSeq: afterSeq, limit: limit)
            }
        }

        try RealmReviewHistoryStore().save(
            ReviewAttempt(id: "perm-refused/0", cardID: card.id, result: .remembered, hints: [],
                          contentVersion: StudyCard(entity: card).contentVersion, answeredAt: currentNow.addingTimeInterval(40)),
            ownerKey: userA
        )
        let refusalCoord = makeCoordinator(api: PermanentAttemptRefusalServer(inner: strictServer))
        _ = try runSync(refusalCoord, force: true)
        XCTAssertEqual(refusalCoord.pendingSyncCount(for: userA), 0,
                       "Permanently refused attempt (status='invalid') must be marked settled so foreground throttle and Settings status are not stuck forever!")
    }
}

private final class AdversarialSettingWireframeSpy: SettingWireframeInterface {
    var logoutConfirmationHandler: (() -> Void)?
    var deleteConfirmationHandler: (() -> Void)?
    var unsyncedWarnings: [Int] = []
    var confirmUnsyncedLogout: (() -> Void)?

    func showLogoutConfirmation(onConfirm: @escaping () -> Void) { logoutConfirmationHandler = onConfirm }
    func showUnsyncedLogoutConfirmation(pendingCount: Int, onConfirm: @escaping () -> Void) {
        unsyncedWarnings.append(pendingCount)
        confirmUnsyncedLogout = onConfirm
    }
    func showDeleteAccountConfirmation(onConfirm: @escaping () -> Void) { deleteConfirmationHandler = onConfirm }
    func navigateToWelcome() {}
    func showLogoutNotice(message: String, onDismiss: @escaping () -> Void) {}
    func showAccountDeletedNotice(message: String, onDismiss: @escaping () -> Void) {}
    func showError(message: String) {}
    func showNotificationDeniedAlert() {}
    func reloadInterfaceForLanguage() {}
    func openSystemSettings() {}
    func showPrivacyPolicy() {}
    func showTermsOfService() {}
    func showContactSupport() {}
    func showAbout() {}
    func showDataExport() {}
}
