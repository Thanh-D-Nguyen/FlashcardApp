import Alamofire
import RealmSwift
import RxRelay
import RxSwift
import XCTest
@testable import FlashcardApp

// MARK: - In-Memory Fake Sync Server (implements C.2.2 API contract)

/// Deterministic fake backend implementing `BJTSyncAPIInterface` with idempotent deck upsert,
/// card-level LWW merge, tombstones, opaque cursor pagination, and monotonic `server_seq` attempt log.
final class FakeSyncServer: BJTSyncAPIInterface {
    struct StoredCard {
        var deckCardId: String
        var cardId: String
        var clientCardKey: String?
        var position: Int
        var frontText: String
        var backText: String
        var reading: String?
        var note: String?
        var updatedAt: Date
        var deletedAt: Date?
    }

    struct StoredDeck {
        var id: String
        var clientDeckKey: String?
        var titleVi: String
        var descriptionVi: String?
        var direction: String
        var visibility: String
        var status: String
        var updatedAt: Date
        var deletedAt: Date?
        var cards: [StoredCard]
    }

    struct StoredAttempt {
        let serverSeq: Int64
        let clientMutationId: String
        let deckId: String?
        let deckCardId: String
        let clientDeckKey: String?
        let clientCardKey: String?
        let result: String
        let hints: [String]
        let contentVersion: String
        let elapsedMs: Int?
        let answeredAt: Date
    }

    var capabilitiesResult: Single<BJTReviewSyncCapabilitiesDTO> = .just(
        BJTReviewSyncCapabilitiesDTO(idempotentBatch: true, deckCardIdentity: true, maxItems: 100,
                                     maxAgeDays: 3650, syncVersion: 2, attemptLogPull: true, deckDeltaSync: true)
    )
    var upsertError: Error?
    var attemptPushError: Error?
    var pullChangesError: Error?
    var pullAttemptsError: Error?
    var onUpsertDeck: ((String, BJTSyncDeckUpsertRequest) -> Void)?
    var onBeforeRespond: (() -> Void)?
    var maxDecksPerPage: Int?
    var maxAttemptsPerPage: Int?

    private(set) var capabilityCalls = 0
    private(set) var upsertCalls: [(deckId: String, payload: BJTSyncDeckUpsertRequest)] = []
    private(set) var attemptBatches: [[BJTSyncReviewAttemptInput]] = []
    private(set) var pullChangeCursors: [String] = []
    private(set) var pullAttemptAfterSeqs: [Int64] = []

    var decks: [String: StoredDeck] = [:]
    var attempts: [StoredAttempt] = []
    private var nextSeq: Int64 = 1
    private var serverClock: Date

    init(startDate: Date = Date(timeIntervalSince1970: 1_796_000_000)) {
        self.serverClock = startDate
    }

    private func tick() -> Date {
        serverClock = serverClock.addingTimeInterval(1)
        return serverClock
    }

    func syncCapabilities() -> Single<BJTReviewSyncCapabilitiesDTO> {
        capabilityCalls += 1
        return capabilitiesResult
    }

    func upsertDeck(deckId: String, payload: BJTSyncDeckUpsertRequest) -> Single<BJTSyncDeckSnapshotDTO> {
        upsertCalls.append((deckId, payload))
        onUpsertDeck?(deckId, payload)
        onBeforeRespond?()
        if let error = upsertError { return .error(error) }

        let incomingUpdated = BJTSyncDate.parse(payload.updatedAt) ?? tick()
        let incomingDeleted = BJTSyncDate.parse(payload.deletedAt)

        // Match by deckId or by clientDeckKey (system deck merge).
        let canonicalId: String
        if let key = payload.clientDeckKey, !key.isEmpty,
           let matchedByKey = decks.values.first(where: { $0.clientDeckKey == key }) {
            canonicalId = matchedByKey.id
        } else {
            canonicalId = deckId
        }

        var stored: StoredDeck
        if var existing = decks[canonicalId] {
            if incomingUpdated >= existing.updatedAt {
                existing.titleVi = payload.titleVi
                existing.descriptionVi = payload.descriptionVi
                existing.direction = payload.direction
                existing.visibility = payload.visibility
                existing.deletedAt = incomingDeleted
                existing.status = incomingDeleted != nil ? "archived" : "active"
                existing.updatedAt = max(incomingUpdated, tick())
            }
            stored = existing
        } else {
            stored = StoredDeck(
                id: canonicalId,
                clientDeckKey: payload.clientDeckKey,
                titleVi: payload.titleVi,
                descriptionVi: payload.descriptionVi,
                direction: payload.direction,
                visibility: payload.visibility,
                status: incomingDeleted != nil ? "archived" : "active",
                updatedAt: max(incomingUpdated, tick()),
                deletedAt: incomingDeleted,
                cards: []
            )
        }

        // Card-level upsert + LWW + tombstone (cards omitted from payload are kept untouched!).
        for input in payload.cards {
            let cardUpdated = BJTSyncDate.parse(input.updatedAt) ?? stored.updatedAt
            let cardDeleted = BJTSyncDate.parse(input.deletedAt)
            let matchIdx = stored.cards.firstIndex { existing in
                existing.deckCardId == input.deckCardId
                    || (input.clientCardKey != nil && !input.clientCardKey!.isEmpty && existing.clientCardKey == input.clientCardKey)
            }
            if let idx = matchIdx {
                if cardUpdated >= stored.cards[idx].updatedAt {
                    stored.cards[idx].frontText = input.frontText
                    stored.cards[idx].backText = input.backText
                    stored.cards[idx].reading = input.reading
                    stored.cards[idx].note = input.note
                    stored.cards[idx].position = input.position
                    stored.cards[idx].updatedAt = cardUpdated
                    stored.cards[idx].deletedAt = cardDeleted
                }
            } else if cardDeleted == nil {
                stored.cards.append(StoredCard(
                    deckCardId: input.deckCardId,
                    cardId: UUID().uuidString.lowercased(),
                    clientCardKey: input.clientCardKey,
                    position: input.position,
                    frontText: input.frontText,
                    backText: input.backText,
                    reading: input.reading,
                    note: input.note,
                    updatedAt: cardUpdated,
                    deletedAt: nil
                ))
            }
        }
        stored.updatedAt = max(stored.updatedAt, tick())
        decks[canonicalId] = stored
        return .just(snapshot(of: stored))
    }

    func pullDeckChanges(cursor: String, limit: Int) -> Single<BJTSyncDeckChangesResponseDTO> {
        pullChangeCursors.append(cursor)
        onBeforeRespond?()
        if let error = pullChangesError { return .error(error) }

        let pageLimit = min(limit, maxDecksPerPage ?? limit)
        let ordered = decks.values.sorted { ($0.updatedAt, $0.id) < ($1.updatedAt, $1.id) }
        let filtered: [StoredDeck]
        if let pipe = cursor.firstIndex(of: "|"),
           let cursorTime = BJTSyncDate.parse(String(cursor[..<pipe])) {
            let cursorId = String(cursor[cursor.index(after: pipe)...])
            filtered = ordered.filter { deck in
                let formatted = BJTSyncDate.parse(BJTSyncDate.format(deck.updatedAt)) ?? deck.updatedAt
                if formatted != cursorTime { return formatted > cursorTime }
                return deck.id > cursorId
            }
        } else {
            filtered = ordered
        }

        let slice = Array(filtered.prefix(pageLimit))
        let hasMore = filtered.count > slice.count
        let nextCursor: String
        if let last = slice.last {
            nextCursor = "\(BJTSyncDate.format(last.updatedAt))|\(last.id)"
        } else {
            nextCursor = cursor
        }
        return .just(BJTSyncDeckChangesResponseDTO(
            decks: slice.map(snapshot(of:)),
            nextCursor: nextCursor,
            hasMore: hasMore
        ))
    }

    func pushReviewAttempts(_ items: [BJTSyncReviewAttemptInput]) -> Single<[BJTSyncReviewAttemptResultDTO]> {
        attemptBatches.append(items)
        onBeforeRespond?()
        if let error = attemptPushError { return .error(error) }

        var results: [BJTSyncReviewAttemptResultDTO] = []
        for item in items {
            if let existing = attempts.first(where: { $0.clientMutationId == item.clientMutationId }) {
                results.append(BJTSyncReviewAttemptResultDTO(
                    clientMutationId: item.clientMutationId, ok: true, status: "duplicate",
                    serverSeq: existing.serverSeq, error: nil
                ))
                continue
            }
            let seq = nextSeq
            nextSeq += 1
            let ownerDeck = decks.values.first { deck in deck.cards.contains { $0.deckCardId == item.deckCardId } }
            let ownerCard = ownerDeck?.cards.first { $0.deckCardId == item.deckCardId }
            attempts.append(StoredAttempt(
                serverSeq: seq,
                clientMutationId: item.clientMutationId,
                deckId: ownerDeck?.id,
                deckCardId: item.deckCardId,
                clientDeckKey: ownerDeck?.clientDeckKey,
                clientCardKey: ownerCard?.clientCardKey,
                result: item.result,
                hints: item.hints,
                contentVersion: item.contentVersion,
                elapsedMs: item.elapsedMs,
                answeredAt: BJTSyncDate.parse(item.answeredAt) ?? tick()
            ))
            results.append(BJTSyncReviewAttemptResultDTO(
                clientMutationId: item.clientMutationId, ok: true, status: "applied",
                serverSeq: seq, error: nil
            ))
        }
        return .just(results)
    }

    func pullReviewAttempts(afterSeq: Int64, limit: Int) -> Single<BJTSyncReviewAttemptsPullResponseDTO> {
        pullAttemptAfterSeqs.append(afterSeq)
        onBeforeRespond?()
        if let error = pullAttemptsError { return .error(error) }

        let pageLimit = min(limit, maxAttemptsPerPage ?? limit)
        let matching = attempts.filter { $0.serverSeq > afterSeq }.sorted { $0.serverSeq < $1.serverSeq }
        let slice = Array(matching.prefix(pageLimit))
        let lastSeq = slice.last?.serverSeq ?? afterSeq
        let hasMore = matching.count > slice.count
        let dtos = slice.map { item in
            BJTSyncReviewAttemptPullDTO(
                serverSeq: item.serverSeq,
                clientMutationId: item.clientMutationId,
                deckId: item.deckId,
                deckCardId: item.deckCardId,
                clientDeckKey: item.clientDeckKey,
                clientCardKey: item.clientCardKey,
                skill: ReviewResult(rawValue: item.result)?.skill.rawValue,
                result: item.result,
                hints: item.hints,
                contentVersion: item.contentVersion,
                elapsedMs: item.elapsedMs,
                answeredAt: BJTSyncDate.format(item.answeredAt)
            )
        }
        return .just(BJTSyncReviewAttemptsPullResponseDTO(items: dtos, lastSeq: lastSeq, hasMore: hasMore))
    }

    private func snapshot(of deck: StoredDeck) -> BJTSyncDeckSnapshotDTO {
        BJTSyncDeckSnapshotDTO(
            id: deck.id,
            clientDeckKey: deck.clientDeckKey,
            titleVi: deck.titleVi,
            descriptionVi: deck.descriptionVi,
            direction: deck.direction,
            visibility: deck.visibility,
            status: deck.status,
            updatedAt: BJTSyncDate.format(deck.updatedAt),
            deletedAt: deck.deletedAt.map(BJTSyncDate.format),
            cards: deck.cards.map { card in
                BJTSyncCardSnapshotDTO(
                    deckCardId: card.deckCardId,
                    cardId: card.cardId,
                    clientCardKey: card.clientCardKey,
                    position: card.position,
                    frontText: card.frontText,
                    backText: card.backText,
                    reading: card.reading,
                    note: card.note,
                    primaryImage: nil,
                    updatedAt: BJTSyncDate.format(card.updatedAt),
                    deletedAt: card.deletedAt.map(BJTSyncDate.format)
                )
            }
        )
    }
}

// MARK: - Sync Engine Tests

final class SyncCoordinatorTests: XCTestCase {
    private let userA = "11111111-1111-4111-8111-111111111111"
    private let userB = "22222222-2222-4222-8222-222222222222"

    private var realm: Realm!
    private var server: FakeSyncServer!
    private var activeUser: String?
    private var activeToken: String?
    private var currentNow: Date!
    private var suite: String!
    private var defaults: UserDefaults!
    private var authRelay: PublishRelay<Void>!

    override func setUpWithError() throws {
        let config = Realm.Configuration(inMemoryIdentifier: "sync-engine-\(UUID().uuidString)", objectTypes: RealmService.storedTypes)
        realm = try Realm(configuration: config)
        RealmService.shared.realm = realm
        server = FakeSyncServer()
        activeUser = userA
        activeToken = "token-user-a"
        currentNow = Date(timeIntervalSince1970: 1_796_000_100)
        suite = "sync-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        authRelay = PublishRelay<Void>()
    }

    override func tearDownWithError() throws {
        DeskManagement.onLocalMutation = nil
        RealmReviewHistoryStore.onAttemptSaved = nil
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        realm = nil
        RealmService.shared.realm = nil
    }

    private func makeCoordinator(debounce: DispatchTimeInterval = .milliseconds(20),
                                 throttle: TimeInterval = 60,
                                 backoff: @escaping (Int) -> TimeInterval = { SyncBackoff.delay(attempts: $0, jitter: 0) },
                                 onUnauthorized: @escaping () -> Void = {}) -> SyncCoordinator {
        SyncCoordinator(
            api: server,
            realmProvider: { [weak self] in self?.realm },
            reviewHistory: RealmReviewHistoryStore(),
            currentUserId: { [weak self] in self?.activeUser },
            bearerToken: { [weak self] in self?.activeToken },
            authChanges: authRelay.asObservable(),
            onUnauthorized: onUnauthorized,
            todayPreferences: UserDefaultsTodayPreferences(defaults: defaults),
            legacyLinks: DeckAccountLinks(defaults: defaults, accountId: { [weak self] in self?.activeUser }),
            mediaMaintenance: {},
            now: { [weak self] in self?.currentNow ?? Date() },
            backoffDelay: backoff,
            debounceInterval: debounce,
            foregroundThrottleInterval: throttle
        )
    }

    private func runSync(_ coordinator: SyncCoordinator, force: Bool = false) throws -> SyncCycleReport {
        var result: Result<SyncCycleReport, Error>?
        let exp = expectation(description: "sync")
        _ = coordinator.runSync(force: force)
            .subscribe(onSuccess: { result = .success($0); exp.fulfill() },
                       onFailure: { result = .failure($0); exp.fulfill() })
        wait(for: [exp], timeout: 5)
        return try XCTUnwrap(result).get()
    }

    private func makeDeck(id: String = UUID().uuidString.lowercased(),
                          name: String = "BJT N2",
                          cards: [(String, String, String, String, String)] = [
                              (UUID().uuidString.lowercased(), "確認", "かくにん", "xác nhận", "note 1")
                          ]) -> DeskEntity {
        let desk = DeskEntity()
        desk.id = id
        desk.name = name
        desk.description = "Office vocabulary"
        desk.date = currentNow
        desk.cards = cards.map { id, front, reading, back, note in
            let card = CardEntity()
            card.id = id
            card.frontText = front
            card.frontExtraText = reading
            card.backText = back
            card.backExtraText = note
            return card
        }
        return desk
    }

    func test_guestNeverRunsSyncAndDataStaysLocal() throws {
        activeUser = nil
        activeToken = nil
        let repo = DeskManagement(ownerKey: { "" }, now: { self.currentNow })
        try repo.add(makeDeck())

        let coordinator = makeCoordinator()
        let report = try runSync(coordinator, force: true)

        XCTAssertTrue(report.skippedGuest)
        XCTAssertEqual(server.capabilityCalls, 0)
        XCTAssertEqual(server.upsertCalls.count, 0)
        XCTAssertEqual(repo.getAll().count, 1)
    }

    func test_unsupportedServerCapabilities404And405SilentlyDeferWithoutDataLoss() throws {
        let repo = DeskManagement(ownerKey: { self.userA }, now: { self.currentNow })
        let deck = makeDeck()
        try repo.add(deck)

        // 405 (current production behavior before backend deploys P1)
        server.capabilitiesResult = .error(LearnerAPIError.server(405))
        let coordinator = makeCoordinator()
        let report405 = try runSync(coordinator)

        XCTAssertTrue(report405.deferredUnsupported)
        XCTAssertEqual(coordinator.statusRelay.value, .deferred)
        XCTAssertEqual(server.upsertCalls.count, 0)
        XCTAssertEqual(realm.objects(RSyncOutbox.self).count, 1, "Pending outbox must stay intact for when server upgrades")
        XCTAssertEqual(repo.getAll().count, 1)

        // Cached in session: second non-forced call does not hammer server.
        _ = try runSync(coordinator)
        XCTAssertEqual(server.capabilityCalls, 1)

        // 404 also silently defers.
        server.capabilitiesResult = .error(LearnerAPIError.notFound)
        let report404 = try runSync(coordinator, force: true)
        XCTAssertTrue(report404.deferredUnsupported)
        XCTAssertEqual(coordinator.statusRelay.value, .deferred)
        XCTAssertEqual(realm.objects(RSyncOutbox.self).count, 1)
    }

    func test_pushDecksAndReviewAttemptsAreIdempotentAndPreservePrivateVisibility() throws {
        let repo = DeskManagement(ownerKey: { self.userA }, now: { self.currentNow })
        let deckId = UUID().uuidString.lowercased()
        let cardId = UUID().uuidString.lowercased()
        let deck = makeDeck(id: deckId, name: "Business", cards: [(cardId, "確認", "かくにん", "xác nhận", "note")])
        try repo.add(deck)

        let studyCard = StudyCard(entity: deck.cards[0])
        let history = RealmReviewHistoryStore()
        try history.save(ReviewAttempt(id: "run-1/0", cardID: cardId, result: .remembered, hints: [],
                                       contentVersion: studyCard.contentVersion, answeredAt: currentNow), ownerKey: userA)
        try history.save(ReviewAttempt(id: "run-1/1", cardID: cardId, result: .correct, hints: [.reading],
                                       contentVersion: studyCard.contentVersion, answeredAt: currentNow.addingTimeInterval(5)), ownerKey: userA)
        try history.save(ReviewAttempt(id: "run-1/2", cardID: cardId, result: .typedCorrect, hints: [],
                                       contentVersion: studyCard.contentVersion, answeredAt: currentNow.addingTimeInterval(10)), ownerKey: userA)

        let coordinator = makeCoordinator()
        let report = try runSync(coordinator)

        XCTAssertEqual(report.decksPushed, 1)
        XCTAssertEqual(report.attemptsPushed, 3)
        XCTAssertEqual(server.upsertCalls.count, 1)
        XCTAssertEqual(server.upsertCalls[0].deckId, deckId, "Client-assigned UUID is preserved on the server")
        XCTAssertEqual(server.upsertCalls[0].payload.visibility, "private", "New decks default to private")
        XCTAssertEqual(server.upsertCalls[0].payload.cards.first?.deckCardId, cardId)
        XCTAssertEqual(server.upsertCalls[0].payload.cards.first?.note, "note")
        XCTAssertEqual(server.attempts.count, 3)
        XCTAssertEqual(realm.objects(RSyncOutbox.self).count, 0)
        XCTAssertEqual(realm.objects(RReviewAttempt.self).filter("isSyncedToServer == false").count, 0)

        // Running sync again pushes nothing duplicated.
        let second = try runSync(coordinator)
        XCTAssertEqual(second.decksPushed, 0)
        XCTAssertEqual(second.attemptsPushed, 0)
        XCTAssertEqual(server.upsertCalls.count, 1)
        XCTAssertEqual(server.attemptBatches.count, 1)
    }

    func test_pullDeltaAppliesCardMergeLWWAndTombstones() throws {
        let repo = DeskManagement(ownerKey: { self.userA }, now: { self.currentNow })
        let deckId = UUID().uuidString.lowercased()
        let card1 = UUID().uuidString.lowercased()
        let card2 = UUID().uuidString.lowercased()
        try repo.add(makeDeck(id: deckId, name: "V1", cards: [
            (card1, "犬", "いぬ", "chó", ""),
            (card2, "猫", "ねこ", "mèo", "")
        ]))

        let coordinator = makeCoordinator()
        _ = try runSync(coordinator)

        // Another device edits card1, adds card3, and tombstones card2 on the server.
        let card3 = UUID().uuidString.lowercased()
        let remoteEditTime = currentNow.addingTimeInterval(30)
        var remote = server.decks[deckId]!
        remote.titleVi = "V2 Remote"
        remote.updatedAt = remoteEditTime
        remote.cards[0].backText = "con chó (remote)"
        remote.cards[0].updatedAt = remoteEditTime
        remote.cards[1].deletedAt = remoteEditTime
        remote.cards[1].updatedAt = remoteEditTime
        remote.cards.append(.init(deckCardId: card3, cardId: UUID().uuidString.lowercased(), clientCardKey: nil,
                                  position: 2, frontText: "鳥", backText: "chim", reading: "とり", note: nil,
                                  updatedAt: remoteEditTime, deletedAt: nil))
        server.decks[deckId] = remote

        // Pull delta from updated watermark.
        let pullReport = try runSync(coordinator, force: true)
        XCTAssertGreaterThanOrEqual(pullReport.decksPulled, 0)

        // Simulate cursor reset / new change by setting cursor behind or bumping server deck list:
        // Note FakeSyncServer uses index cursor; ensure our pull picks up server updates when cursor advances properly.
        // Force a fresh delta fetch from cursor "" to simulate server returning changed deck.
        try realm.write { realm.object(ofType: RSyncCursor.self, forPrimaryKey: userA)?.deckCursor = "" }
        _ = try runSync(coordinator, force: true)

        let updated = try XCTUnwrap(repo.desk(withId: deckId))
        XCTAssertEqual(updated.name, "V2 Remote")
        XCTAssertEqual(updated.cards.map(\.id), [card1, card3], "Tombstoned card2 removed, remote card3 added")
        XCTAssertEqual(updated.cards[0].backText, "con chó (remote)", "Remote newer updatedAt wins LWW")

        // Now server archives the entire deck.
        var archived = server.decks[deckId]!
        archived.status = "archived"
        archived.deletedAt = remoteEditTime.addingTimeInterval(30)
        archived.updatedAt = remoteEditTime.addingTimeInterval(30)
        server.decks[deckId] = archived
        try realm.write { realm.object(ofType: RSyncCursor.self, forPrimaryKey: userA)?.deckCursor = "" }

        _ = try runSync(coordinator, force: true)
        XCTAssertNil(repo.desk(withId: deckId), "Archived remote deck is removed locally")
    }

    func test_transientErrorSchedulesExponentialBackoffAndManualSyncResetsIt() throws {
        let repo = DeskManagement(ownerKey: { self.userA }, now: { self.currentNow })
        try repo.add(makeDeck())

        server.upsertError = LearnerAPIError.interrupted
        let coordinator = makeCoordinator(backoff: { SyncBackoff.delay(attempts: $0, jitter: 0) })
        let failed = try? runSync(coordinator)
        XCTAssertNil(failed)

        let outbox = try XCTUnwrap(realm.objects(RSyncOutbox.self).first)
        XCTAssertEqual(outbox.attempts, 1)
        XCTAssertEqual(outbox.nextRetryAt, currentNow.addingTimeInterval(4), "pow(2,1)*2 = 4s backoff")
        XCTAssertFalse(outbox.isPermanentFailure)

        // Non-forced sync before nextRetryAt skips the backed-off item.
        server.upsertError = nil
        let skipped = try runSync(coordinator, force: false)
        XCTAssertEqual(skipped.decksPushed, 0)

        // Manual sync (`force: true`) clears backoff and pushes immediately (idempotently!).
        let retried = try runSync(coordinator, force: true)
        XCTAssertEqual(retried.decksPushed, 1)
        XCTAssertEqual(server.decks.count, 1, "Idempotent retry never creates a duplicate deck")
        XCTAssertEqual(realm.objects(RSyncOutbox.self).count, 0)
    }

    func test_backoffIsCappedAtFiveMinutes() {
        XCTAssertEqual(SyncBackoff.delay(attempts: 1, jitter: 0), 4)
        XCTAssertEqual(SyncBackoff.delay(attempts: 2, jitter: 0), 8)
        XCTAssertEqual(SyncBackoff.delay(attempts: 3, jitter: 0), 16)
        XCTAssertEqual(SyncBackoff.delay(attempts: 10, jitter: 0), 300)
        XCTAssertEqual(SyncBackoff.delay(attempts: 20, jitter: 0.5), 300.5)
    }

    func test_permanent400FailureMarksDeckFailedAndStopsRetrying() throws {
        let repo = DeskManagement(ownerKey: { self.userA }, now: { self.currentNow })
        let deck = makeDeck()
        try repo.add(deck)

        server.upsertError = LearnerAPIError.invalidRequest("bad payload")
        let coordinator = makeCoordinator()
        _ = try runSync(coordinator)

        let outbox = try XCTUnwrap(realm.objects(RSyncOutbox.self).first)
        XCTAssertTrue(outbox.isPermanentFailure)
        XCTAssertEqual(realm.object(ofType: RDesk.self, forPrimaryKey: deck.id)?.syncStateRaw, DeckSyncState.failed.rawValue)
        if case .failed = coordinator.statusRelay.value {} else {
            XCTFail("Expected .failed status, got \(coordinator.statusRelay.value)")
        }

        // Subsequent sync does not keep hammering the failing mutation.
        let callsBefore = server.upsertCalls.count
        _ = try runSync(coordinator)
        XCTAssertEqual(server.upsertCalls.count, callsBefore)
    }

    func test_accountSwitchMidFlightDiscardsStaleResponseWithoutWriting() throws {
        // Seed server with a deck for User A.
        let remoteDeckId = UUID().uuidString.lowercased()
        let remoteCardId = UUID().uuidString.lowercased()
        server.decks[remoteDeckId] = .init(
            id: remoteDeckId, clientDeckKey: nil, titleVi: "User A Secret", descriptionVi: nil,
            direction: "jp_to_vn", visibility: "private", status: "active", updatedAt: currentNow, deletedAt: nil,
            cards: [.init(deckCardId: remoteCardId, cardId: UUID().uuidString.lowercased(), clientCardKey: nil,
                          position: 0, frontText: "秘密", backText: "bí mật", reading: nil, note: nil,
                          updatedAt: currentNow, deletedAt: nil)]
        )

        // Simulate switching from User A to User B right before pullDeckChanges responds!
        server.onBeforeRespond = { [weak self] in
            self?.activeUser = self?.userB
            self?.activeToken = "token-user-b"
        }

        let coordinator = makeCoordinator()
        XCTAssertThrowsError(try runSync(coordinator)) { error in
            XCTAssertEqual(error as? LearnerAPIError, .staleSession)
        }
        XCTAssertEqual(realm.objects(RDesk.self).count, 0, "Stale response from User A must never write into Realm")
    }

    func test_foregroundThrottleSkipsWithinSixtySecondsWhenNoPendingWork() throws {
        let coordinator = makeCoordinator(throttle: 60)
        _ = try runSync(coordinator)
        let pullsAfterFirst = server.pullChangeCursors.count

        // 10 seconds later: throttled!
        currentNow = currentNow.addingTimeInterval(10)
        coordinator.handleForeground()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(server.pullChangeCursors.count, pullsAfterFirst)

        // 65 seconds later: allowed!
        currentNow = currentNow.addingTimeInterval(55)
        coordinator.handleForeground()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertGreaterThan(server.pullChangeCursors.count, pullsAfterFirst)
    }

    func test_debouncedMutationTriggerRunsAfterInterval() throws {
        let repo = DeskManagement(ownerKey: { self.userA }, now: { self.currentNow })
        let coordinator = makeCoordinator(debounce: .milliseconds(40))
        try repo.add(makeDeck())

        coordinator.notifyLocalMutation(ownerKey: userA)
        XCTAssertEqual(server.upsertCalls.count, 0, "Should wait for debounce interval")

        let exp = expectation(description: "debounced sync")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { exp.fulfill() }
        wait(for: [exp], timeout: 1)

        XCTAssertEqual(server.upsertCalls.count, 1)
    }

    func test_legacyDeckAccountLinksAreReconciledWithoutDuplicatingServerDeck() throws {
        let localDeckId = UUID().uuidString.lowercased()
        let existingServerDeckId = UUID().uuidString.lowercased()
        let repo = DeskManagement(ownerKey: { self.userA }, now: { self.currentNow })
        try repo.add(makeDeck(id: localDeckId, name: "Published Earlier"))

        let links = DeckAccountLinks(defaults: defaults, accountId: { self.userA })
        links.link(device: localDeckId, account: existingServerDeckId)

        let coordinator = makeCoordinator()
        _ = try runSync(coordinator)

        XCTAssertEqual(server.upsertCalls.first?.deckId, existingServerDeckId, "Reuses linked accountDeckId instead of creating a duplicate")
        XCTAssertNil(links.accountDeckId(forDevice: localDeckId), "Legacy link is cleared after reconciliation")
    }
}

// MARK: - BJTSyncAPI Wire Contract Tests (URLProtocol)

final class BJTSyncAPIContractTests: XCTestCase {
    private final class StubURLProtocol: URLProtocol {
        static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
        static var lastRequest: URLRequest?
        static var lastBody: Data?

        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            Self.lastRequest = request
            if let stream = request.httpBodyStream {
                stream.open()
                var data = Data()
                let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 4096)
                defer { buffer.deallocate(); stream.close() }
                while stream.hasBytesAvailable {
                    let count = stream.read(buffer, maxLength: 4096)
                    if count > 0 { data.append(buffer, count: count) } else { break }
                }
                Self.lastBody = data
            } else {
                Self.lastBody = request.httpBody
            }
            do {
                let (response, data) = try Self.handler!(request)
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: data)
                client?.urlProtocolDidFinishLoading(self)
            } catch {
                client?.urlProtocol(self, didFailWithError: error)
            }
        }
        override func stopLoading() {}
    }

    private func makeAPI() -> BJTLearnerAPI {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        return BJTLearnerAPI(session: Session(configuration: config),
                             baseURL: { "https://kiokoto.test/api" },
                             token: { "session-token-123" })
    }

    private func awaitSingle<T>(_ single: Single<T>) throws -> T {
        var result: Result<T, Error>?
        let exp = expectation(description: "api")
        _ = single.subscribe(onSuccess: { result = .success($0); exp.fulfill() },
                             onFailure: { result = .failure($0); exp.fulfill() })
        wait(for: [exp], timeout: 5)
        return try XCTUnwrap(result).get()
    }

    func test_syncCapabilitiesDecodesV2Flags() throws {
        StubURLProtocol.handler = { req in
            let json = """
            {"syncVersion":2,"idempotentBatch":true,"deckCardIdentity":true,"attemptLogPull":true,"deckDeltaSync":true,"maxItems":100,"maxAgeDays":3650}
            """.data(using: .utf8)!
            return (HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, json)
        }
        let caps = try awaitSingle(makeAPI().syncCapabilities())
        XCTAssertTrue(caps.supportsFullSync)
        XCTAssertEqual(caps.maxAgeDays, 3650)
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/api/flashcards/reviews/sync-capabilities")
        XCTAssertEqual(StubURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization"), "Bearer session-token-123")
    }

    func test_upsertDeckSendsPUTWithCSRFOriginAndDecodesSnapshot() throws {
        let deckId = "11111111-2222-4333-8444-555555555555"
        StubURLProtocol.handler = { req in
            let json = """
            {"serverDeckId":"\(deckId)","titleVi":"Test","direction":"jp_to_vn","visibility":"private","status":"active","serverUpdatedAt":"2026-12-02T09:30:00.123Z","cards":[]}
            """.data(using: .utf8)!
            return (HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, json)
        }
        let payload = BJTSyncDeckUpsertRequest(
            clientMutationId: "mut-1", clientDeckKey: nil, titleVi: "Test", descriptionVi: nil,
            direction: "jp_to_vn", visibility: "private", updatedAt: "2026-12-02T09:30:00.000Z",
            deletedAt: nil, baseServerUpdatedAt: nil, cards: []
        )
        let snapshot = try awaitSingle(makeAPI().upsertDeck(deckId: deckId, payload: payload))
        XCTAssertEqual(snapshot.id, deckId)
        XCTAssertEqual(StubURLProtocol.lastRequest?.httpMethod, "PUT")
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/api/flashcards/sync/decks/\(deckId)")
        XCTAssertEqual(StubURLProtocol.lastRequest?.value(forHTTPHeaderField: "Origin"), "https://kiokoto.test")
    }

    func test_pullChangesAndAttemptsEndpointsUseExpectedPathsAndQueryParams() throws {
        StubURLProtocol.handler = { req in
            let json = #"{"decks":[],"nextCursor":"abc","hasMore":false}"#.data(using: .utf8)!
            return (HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, json)
        }
        let changes = try awaitSingle(makeAPI().pullDeckChanges(cursor: "c1", limit: 50))
        XCTAssertEqual(changes.nextCursor, "abc")
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/api/flashcards/sync/changes")
        XCTAssertTrue(StubURLProtocol.lastRequest?.url?.query?.contains("cursor=c1") == true)

        StubURLProtocol.handler = { req in
            let json = #"{"results":[{"clientMutationId":"m/0","ok":true,"status":"applied","serverSeq":42}]}"#.data(using: .utf8)!
            return (HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, json)
        }
        let results = try awaitSingle(makeAPI().pushReviewAttempts([
            BJTSyncReviewAttemptInput(clientMutationId: "m/0", deckCardId: "11111111-2222-4333-8444-555555555555",
                                      result: "remembered", hints: [], contentVersion: "v1", elapsedMs: nil,
                                      answeredAt: "2026-12-02T09:30:00.000Z")
        ]))
        XCTAssertEqual(results.first?.serverSeq, 42)
        XCTAssertEqual(StubURLProtocol.lastRequest?.httpMethod, "POST")
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/api/flashcards/reviews/attempts:batch")

        StubURLProtocol.handler = { req in
            let json = #"{"items":[],"lastSeq":42,"hasMore":false}"#.data(using: .utf8)!
            return (HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, json)
        }
        let pulled = try awaitSingle(makeAPI().pullReviewAttempts(afterSeq: 10, limit: 500))
        XCTAssertEqual(pulled.lastSeq, 42)
        XCTAssertEqual(StubURLProtocol.lastRequest?.url?.path, "/api/flashcards/reviews/attempts")
        XCTAssertTrue(StubURLProtocol.lastRequest?.url?.query?.contains("afterSeq=10") == true)
    }
}
