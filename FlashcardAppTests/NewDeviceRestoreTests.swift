import RealmSwift
import RxRelay
import RxSwift
import XCTest
@testable import FlashcardApp

/// End-to-end Cold Restore tests (SYNC_DESIGN.md C.4 & C.5 P1):
/// Proves that a learner who creates decks, saves dictionary words, and builds FSRS-6 history across
/// flip/quiz/type modes on Device 1 gets the exact same decks, cards, FSRS due dates, TodayPlan,
/// and OftenMissedQueue when signing into a brand-new empty Realm on Device 2.
final class NewDeviceRestoreTests: XCTestCase {
    private let accountA = "aaaaaaaa-1111-4111-8111-111111111111"
    private let startTime = Date(timeIntervalSince1970: 1_796_100_000)

    private var server: FakeSyncServer!
    private var device1Realm: Realm!
    private var device2Realm: Realm!
    private var suite1: String!
    private var suite2: String!

    override func setUpWithError() throws {
        server = FakeSyncServer(startDate: startTime)
        device1Realm = try Realm(configuration: Realm.Configuration(
            inMemoryIdentifier: "device1-\(UUID().uuidString)", objectTypes: RealmService.storedTypes))
        device2Realm = try Realm(configuration: Realm.Configuration(
            inMemoryIdentifier: "device2-\(UUID().uuidString)", objectTypes: RealmService.storedTypes))
        suite1 = "restore-d1-\(UUID().uuidString)"
        suite2 = "restore-d2-\(UUID().uuidString)"
    }

    override func tearDownWithError() throws {
        UserDefaults(suiteName: suite1)?.removePersistentDomain(forName: suite1)
        UserDefaults(suiteName: suite2)?.removePersistentDomain(forName: suite2)
        device1Realm = nil
        device2Realm = nil
        RealmService.shared.realm = nil
    }

    private func runSync(_ coordinator: SyncCoordinator, force: Bool = true) throws -> SyncCycleReport {
        var result: Result<SyncCycleReport, Error>?
        let exp = expectation(description: "sync")
        _ = coordinator.runSync(force: force)
            .subscribe(onSuccess: { result = .success($0); exp.fulfill() },
                       onFailure: { result = .failure($0); exp.fulfill() })
        wait(for: [exp], timeout: 5)
        return try XCTUnwrap(result).get()
    }

    private func makeCoordinator(realm: Realm, suite: String, userId: String, now: Date) -> SyncCoordinator {
        let defaults = UserDefaults(suiteName: suite)!
        return SyncCoordinator(
            api: server,
            realmProvider: { realm },
            reviewHistory: RealmReviewHistoryStore(),
            currentUserId: { userId },
            bearerToken: { "token-\(userId)" },
            authChanges: .empty(),
            onUnauthorized: {},
            todayPreferences: UserDefaultsTodayPreferences(defaults: defaults),
            legacyLinks: DeckAccountLinks(defaults: defaults, accountId: { userId }),
            mediaMaintenance: {},
            now: { now }
        )
    }

    func test_coldRestoreReconstructsDecksSystemDeckCardsFSRSSchedulesTodayPlanAndOftenMissed() throws {
        // --- DEVICE 1: Create custom deck + save 2 dictionary words as Guest, study 8 attempts (flip/quiz/type) ---
        RealmService.shared.realm = device1Realm
        let guestDecks1 = DeskManagement(ownerKey: { "" }, now: { self.startTime })
        let guestCards1 = CardManagement(desks: guestDecks1, now: { self.startTime })

        let customDeckId = "11111111-aaaa-4aaa-8aaa-111111111111"
        let customCard1Id = "22222222-bbbb-4bbb-8bbb-222222222221"
        let customCard2Id = "22222222-bbbb-4bbb-8bbb-222222222222"

        let customDeck = DeskEntity()
        customDeck.id = customDeckId
        customDeck.name = "BJT Meetings"
        customDeck.description = "Core office expressions"
        customDeck.sortingLanguage = .opposite
        customDeck.date = startTime

        let c1 = CardEntity()
        c1.id = customCard1Id
        c1.frontText = "確認"
        c1.frontExtraText = "かくにん"
        c1.backText = "xác nhận"
        c1.backExtraText = "ghi chú mặt sau"

        let c2 = CardEntity()
        c2.id = customCard2Id
        c2.frontText = "調整"
        c2.frontExtraText = "ちょうせい"
        c2.backText = "điều chỉnh"
        c2.backExtraText = "điều phối lịch"

        customDeck.cards = [c1, c2]
        try guestDecks1.add(customDeck)

        let dictWriter1 = DictionaryDeckWriter(decks: guestDecks1, cards: guestCards1, now: { self.startTime })
        let vocab1 = EntryDetail.vocabulary(VocabularyDetail(
            id: "voc-1", headword: "連絡", reading: "れんらく", hanViet: "LIÊN LẠC", level: "J4",
            meanings: [.init(text: "liên lạc", partOfSpeech: nil, note: nil)], pitch: []))
        let vocab2 = EntryDetail.vocabulary(VocabularyDetail(
            id: "voc-2", headword: "報告", reading: "ほうこく", hanViet: "BÁO CÁO", level: "J4",
            meanings: [.init(text: "báo cáo", partOfSpeech: nil, note: nil)], pitch: []))

        _ = try dictWriter1.save(try XCTUnwrap(DictionaryCard(vocab1)), to: .newDictionaryDeck)
        _ = try dictWriter1.save(try XCTUnwrap(DictionaryCard(vocab2)), to: .newDictionaryDeck)

        let dictDeck1 = try XCTUnwrap(guestDecks1.desk(withId: DictionaryDeckWriter.dictionaryDeckID))
        let dictCard1 = dictDeck1.cards[0]

        // Record 8 attempts across all 3 skills (flip, quiz, type), giving customCard1 >= 2 lapses so it enters OftenMissed.
        let history1 = RealmReviewHistoryStore()
        let v1 = StudyCard(entity: c1).contentVersion
        let v2 = StudyCard(entity: c2).contentVersion
        let vd = StudyCard(entity: dictCard1).contentVersion

        let attemptSpecs: [(String, String, ReviewResult, Set<ReviewHint>, String, TimeInterval)] = [
            ("run1/0", customCard1Id, .remembered, [], v1, 0),
            ("run1/1", customCard1Id, .needsReview, [], v1, 86_400),        // lapse 1
            ("run1/2", customCard1Id, .needsReview, [.reading], v1, 172_800), // lapse 2 -> OftenMissed!
            ("run1/3", customCard1Id, .correct, [], v1, 172_900),
            ("run1/4", customCard1Id, .typedCorrect, [], v1, 173_000),
            ("run1/5", customCard2Id, .remembered, [.reading], v2, 173_100),
            ("run1/6", customCard2Id, .incorrect, [], v2, 173_200),
            ("run1/7", dictCard1.id, .typedIncorrect, [], vd, 173_300)
        ]
        for (id, cardId, res, hints, ver, offset) in attemptSpecs {
            try history1.save(ReviewAttempt(id: id, cardID: cardId, result: res, hints: hints,
                                            contentVersion: ver, answeredAt: startTime.addingTimeInterval(offset)),
                              ownerKey: "")
        }

        // Sign into Account A on Device 1 -> Guest auto-merge -> Push to server.
        let syncTime = startTime.addingTimeInterval(200_000)
        let coord1 = makeCoordinator(realm: device1Realm, suite: suite1, userId: accountA, now: syncTime)
        XCTAssertEqual(coord1.guestMergeDecision(for: accountA), .autoMerge)
        try coord1.mergeGuestData(into: accountA)
        let pushReport = try runSync(coord1)
        XCTAssertEqual(pushReport.decksPushed, 2)
        XCTAssertEqual(pushReport.attemptsPushed, 8)

        // Capture Device 1 ground truth after sync.
        let accountDecks1 = DeskManagement(ownerKey: { self.accountA }, now: { syncTime })
        let d1Schedules = history1.schedules(ownerKey: accountA)
        let d1OftenMissed = OftenMissedQueue.build(
            decks: accountDecks1.getAll().map { OftenMissedDeck(id: $0.id, name: $0.name, cards: $0.cards.map(StudyCard.init(entity:))) },
            schedules: d1Schedules
        )
        let planNow = syncTime.addingTimeInterval(100_000)
        let d1TodayPrefs = UserDefaultsTodayPreferences(defaults: UserDefaults(suiteName: suite1)!)
        d1TodayPrefs.setSelectedDeckID(customDeckId, ownerKey: accountA)
        let d1Today = try TodayInteractor(
            decks: accountDecks1,
            schedules: history1,
            lessonProgress: RealmLessonProgressStore.shared,
            studyPreferences: UserDefaultsStudyPreferences(defaults: UserDefaults(suiteName: suite1)!),
            preferences: d1TodayPrefs
        ).plan(ownerKey: accountA, now: planNow)

        XCTAssertEqual(d1OftenMissed.map(\.cardID), [customCard1Id], "Card 1 must appear in OftenMissed with 2 lapses")

        // --- DEVICE 2: Brand new empty Realm, sign in as Account A -> Cold Restore ---
        RealmService.shared.realm = device2Realm
        XCTAssertEqual(device2Realm.objects(RDesk.self).count, 0)
        XCTAssertEqual(device2Realm.objects(RReviewAttempt.self).count, 0)
        XCTAssertEqual(device2Realm.objects(RReviewState.self).count, 0)

        let coord2 = makeCoordinator(realm: device2Realm, suite: suite2, userId: accountA, now: syncTime)
        let restoreReport = try runSync(coord2)
        XCTAssertEqual(restoreReport.decksPulled, 2)
        XCTAssertEqual(restoreReport.attemptsPulled, 8)
        XCTAssertTrue(restoreReport.schedulesRebuilt)

        // Verify decks, cards, system deck identity, FSRS schedules, TodayPlan, and OftenMissed match Device 1!
        let accountDecks2 = DeskManagement(ownerKey: { self.accountA }, now: { syncTime })
        let restoredDecks = accountDecks2.getAll()
        XCTAssertEqual(Set(restoredDecks.map(\.id)), [customDeckId, DictionaryDeckWriter.dictionaryDeckID])

        let restoredCustom = try XCTUnwrap(accountDecks2.desk(withId: customDeckId))
        XCTAssertEqual(restoredCustom.name, "BJT Meetings")
        XCTAssertEqual(restoredCustom.description, "Core office expressions")
        XCTAssertEqual(restoredCustom.sortingLanguage, .opposite)
        XCTAssertEqual(restoredCustom.cards.map(\.id), [customCard1Id, customCard2Id])
        XCTAssertEqual(restoredCustom.cards[0].frontExtraText, "かくにん")
        XCTAssertEqual(restoredCustom.cards[0].backExtraText, "ghi chú mặt sau")

        let restoredDict = try XCTUnwrap(accountDecks2.desk(withId: DictionaryDeckWriter.dictionaryDeckID))
        XCTAssertEqual(restoredDict.cards.map(\.id), dictDeck1.cards.map(\.id), "System dictionary card IDs survive restore")
        XCTAssertEqual(restoredDict.cards.map(\.frontText), ["連絡", "報告"])

        let history2 = RealmReviewHistoryStore()
        let d2Schedules = history2.schedules(ownerKey: accountA)
        XCTAssertEqual(d2Schedules.count, d1Schedules.count, "Every FSRS skill schedule must be rebuilt")

        let d1ByKey = Dictionary(uniqueKeysWithValues: d1Schedules.map { ("\($0.cardID)|\($0.skill.rawValue)", $0.state) })
        let d2ByKey = Dictionary(uniqueKeysWithValues: d2Schedules.map { ("\($0.cardID)|\($0.skill.rawValue)", $0.state) })
        XCTAssertEqual(Set(d1ByKey.keys), Set(d2ByKey.keys))
        for (key, s1) in d1ByKey {
            let s2 = try XCTUnwrap(d2ByKey[key])
            XCTAssertEqual(s2.stability, s1.stability, accuracy: 1e-6, "stability mismatch for \(key)")
            XCTAssertEqual(s2.difficulty, s1.difficulty, accuracy: 1e-6, "difficulty mismatch for \(key)")
            XCTAssertEqual(s2.due.timeIntervalSince1970, s1.due.timeIntervalSince1970, accuracy: 0.01, "due date mismatch for \(key)")
            XCTAssertEqual(s2.reviews, s1.reviews, "reviews mismatch for \(key)")
            XCTAssertEqual(s2.lapses, s1.lapses, "lapses mismatch for \(key)")
        }

        let d2OftenMissed = OftenMissedQueue.build(
            decks: restoredDecks.map { OftenMissedDeck(id: $0.id, name: $0.name, cards: $0.cards.map(StudyCard.init(entity:))) },
            schedules: d2Schedules
        )
        XCTAssertEqual(d2OftenMissed.map(\.cardID), d1OftenMissed.map(\.cardID))
        XCTAssertEqual(d2OftenMissed.first?.lapses, 2)

        let d2TodayPrefs = UserDefaultsTodayPreferences(defaults: UserDefaults(suiteName: suite2)!)
        d2TodayPrefs.setSelectedDeckID(customDeckId, ownerKey: accountA)
        let d2Today = try TodayInteractor(
            decks: accountDecks2,
            schedules: history2,
            lessonProgress: RealmLessonProgressStore.shared,
            studyPreferences: UserDefaultsStudyPreferences(defaults: UserDefaults(suiteName: suite2)!),
            preferences: d2TodayPrefs
        ).plan(ownerKey: accountA, now: planNow)
        XCTAssertEqual(d2Today, d1Today, "TodayPlan on restored device must match Device 1 identically")

        // Saving the same dictionary word on Device 2 recognizes the restored dictionary deck and deduplicates it.
        let dictWriter2 = DictionaryDeckWriter(decks: accountDecks2, cards: CardManagement(desks: accountDecks2), now: { syncTime })
        let duplicateSave = try dictWriter2.save(try XCTUnwrap(DictionaryCard(vocab1)), to: .newDictionaryDeck)
        XCTAssertTrue(duplicateSave.wasAlreadyThere, "Restored dictionary-saved deck prevents duplicate word saves")
        XCTAssertEqual(accountDecks2.getAll().count, 2)
    }

    func test_coldRestoreHandlesMultiPagePaginationForDecksAndAttempts() throws {
        // Seed 5 decks and 7 attempts directly on the server, and force tiny page sizes (2 decks/page, 3 attempts/page).
        server.maxDecksPerPage = 2
        server.maxAttemptsPerPage = 3

        var cardIds: [String] = []
        for idx in 0..<5 {
            let deckId = UUID().uuidString.lowercased()
            let cardId = UUID().uuidString.lowercased()
            cardIds.append(cardId)
            let t = startTime.addingTimeInterval(Double(idx) * 10)
            server.decks[deckId] = .init(
                id: deckId, clientDeckKey: nil, titleVi: "Deck \(idx)", descriptionVi: nil,
                direction: "jp_to_vn", visibility: "private", status: "active", updatedAt: t, deletedAt: nil,
                cards: [.init(deckCardId: cardId, cardId: UUID().uuidString.lowercased(), clientCardKey: nil,
                              position: 0, frontText: "語\(idx)", backText: "meaning \(idx)", reading: "ご\(idx)", note: nil,
                              updatedAt: t, deletedAt: nil)]
            )
        }
        let inputs = (0..<7).map { i -> BJTSyncReviewAttemptInput in
            let cardId = cardIds[i % cardIds.count]
            let idx = i % cardIds.count
            let ver = StudyCard(id: cardId, front: "語\(idx)", back: "meaning \(idx)", reading: "ご\(idx)").contentVersion
            return BJTSyncReviewAttemptInput(
                clientMutationId: "srv-run/\(i)", deckCardId: cardId, result: "remembered", hints: [],
                contentVersion: ver, elapsedMs: 1200, answeredAt: BJTSyncDate.format(startTime.addingTimeInterval(Double(i) * 60))
            )
        }
        _ = server.pushReviewAttempts(inputs).subscribe()

        RealmService.shared.realm = device2Realm
        let coord2 = makeCoordinator(realm: device2Realm, suite: suite2, userId: accountA, now: startTime.addingTimeInterval(1000))
        let report = try runSync(coord2)

        XCTAssertEqual(report.decksPulled, 5)
        XCTAssertEqual(report.attemptsPulled, 7)
        XCTAssertTrue(report.schedulesRebuilt)
        XCTAssertEqual(server.pullChangeCursors.count, 3, "5 decks with page size 2 takes 3 cursor pages")
        XCTAssertEqual(server.pullAttemptAfterSeqs.count, 3, "7 attempts with page size 3 takes 3 seq pages")

        let restoredDecks = DeskManagement(ownerKey: { self.accountA }).getAll()
        XCTAssertEqual(restoredDecks.count, 5)
        XCTAssertEqual(RealmReviewHistoryStore().schedules(ownerKey: accountA).count, 5)
        XCTAssertEqual(device2Realm.object(ofType: RSyncCursor.self, forPrimaryKey: accountA)?.lastAttemptServerSeq, 7)
    }
}
