import Foundation
import Network
import RealmSwift
import RxRelay
import RxSwift

/// Current state of two-way flashcard sync shown in Settings and observed by tabs.
enum SyncStatus: Equatable {
    case idle
    case syncing
    case synced(Date)
    case pendingOffline(Int)
    /// Server does not yet advertise P1 sync capabilities (e.g. 404/405); local data is kept safely without erroring.
    case deferred
    case failed(String)
}

/// Summary of one completed sync pass, useful for diagnostics and verification tests.
struct SyncCycleReport: Equatable {
    var decksPushed = 0
    var attemptsPushed = 0
    var decksPulled = 0
    var attemptsPulled = 0
    var schedulesRebuilt = false
    var deferredUnsupported = false
    var skippedGuest = false
    var pendingRemaining = 0
}

/// Decision for handling Guest (`ownerKey == ""`) records when a learner signs into an account.
enum GuestMergeDecision: Equatable {
    case noGuestData
    case autoMerge
    case askUser(guestDeckCount: Int)
}

/// Exponential backoff schedule for transient sync errors (max 5 minutes + 0...1s jitter).
enum SyncBackoff {
    static let maxDelay: TimeInterval = 300

    static func delay(attempts: Int, jitter: TimeInterval = Double.random(in: 0...1)) -> TimeInterval {
        let exponent = Double(max(1, min(attempts, 10)))
        let base = min(maxDelay, pow(2.0, exponent) * 2.0)
        return base + max(0, jitter)
    }
}

protocol SyncCoordinating: AnyObject {
    var statusRelay: BehaviorRelay<SyncStatus> { get }
    var didSyncData: Observable<Void> { get }
    func syncNow()
    func pendingSyncCount(for userId: String) -> Int
    func flushBeforeLogout(timeout: TimeInterval) -> Single<Int>
    func cleanupAfterLogout(userId: String, preserveUnsynced: Bool) throws
    func purgeAllData(for userId: String) throws
    func guestMergeDecision(for userId: String) -> GuestMergeDecision
    func mergeGuestData(into userId: String) throws
    func recordSignedInUser(_ userId: String)
}

/// Orchestrates offline-first two-way sync of `RDesk`/`RCard` and `RReviewAttempt` for the signed-in account.
/// All Realm reads and writes run on the main thread; network calls run on Alamofire's background callbacks and
/// verify session ownership before any write so logout or account switching never leaks data across accounts.
final class SyncCoordinator: SyncCoordinating {
    static let shared = SyncCoordinator()
    static let didSyncNotification = Notification.Name("SyncCoordinator.didSync")

    private static let deckPullLimit = 50
    private static let attemptPullLimit = 500
    private static let maxPullPages = 200
    private static let maxPermanentFailureAttempts = 3

    let statusRelay = BehaviorRelay<SyncStatus>(value: .idle)
    private let didSyncRelay = PublishRelay<Void>()
    var didSyncData: Observable<Void> { didSyncRelay.asObservable() }

    private let api: BJTSyncAPIInterface
    private let realmProvider: () -> Realm?
    private let reviewHistory: ReviewScheduleStoreInterface
    private let currentUserId: () -> String?
    private let bearerToken: () -> String?
    private let authChanges: Observable<Void>
    private let onUnauthorized: () -> Void
    private let todayPreferences: TodayPreferencesInterface
    private let legacyLinks: DeckAccountLinks
    private let mediaMaintenance: () -> Void
    private let now: () -> Date
    private let backoffDelay: (Int) -> TimeInterval
    private let debounceInterval: DispatchTimeInterval
    private let foregroundThrottleInterval: TimeInterval
    private let scheduler: SchedulerType

    private let disposeBag = DisposeBag()
    private let debounceDisposable = SerialDisposable()
    private let activeSyncDisposable = SerialDisposable()
    private var pathMonitor: NWPathMonitor?
    private var wasNetworkUnavailable = false
    private var started = false

    private var isSyncing = false
    private var needsAnotherPass = false
    private var cachedCapabilities: BJTReviewSyncCapabilitiesDTO?
    private var capabilitiesUnsupported = false
    private var capabilitiesAccountId: String?
    private var lastAutomaticPullAt: Date?
    private var observedUserId: String?

    init(api: BJTSyncAPIInterface = BJTLearnerAPI.shared,
         realmProvider: @escaping () -> Realm? = { RealmService.shared.realm },
         reviewHistory: ReviewScheduleStoreInterface = RealmReviewHistoryStore(),
         currentUserId: @escaping () -> String? = { AuthSession.shared.currentUser?.id },
         bearerToken: @escaping () -> String? = { AuthSession.shared.bearerToken },
         authChanges: Observable<Void> = AuthSession.shared.authStateChanges,
         onUnauthorized: @escaping () -> Void = { _ = AuthSession.shared.refresh().subscribe() },
         todayPreferences: TodayPreferencesInterface = UserDefaultsTodayPreferences.shared,
         legacyLinks: DeckAccountLinks = .shared,
         mediaMaintenance: @escaping () -> Void = { _ = CardMediaMaintenance().collectGarbage() },
         now: @escaping () -> Date = Date.init,
         backoffDelay: @escaping (Int) -> TimeInterval = { SyncBackoff.delay(attempts: $0) },
         debounceInterval: DispatchTimeInterval = .seconds(2),
         foregroundThrottleInterval: TimeInterval = 60,
         scheduler: SchedulerType = MainScheduler.instance) {
        self.api = api
        self.realmProvider = realmProvider
        self.reviewHistory = reviewHistory
        self.currentUserId = currentUserId
        self.bearerToken = bearerToken
        self.authChanges = authChanges
        self.onUnauthorized = onUnauthorized
        self.todayPreferences = todayPreferences
        self.legacyLinks = legacyLinks
        self.mediaMaintenance = mediaMaintenance
        self.now = now
        self.backoffDelay = backoffDelay
        self.debounceInterval = debounceInterval
        self.foregroundThrottleInterval = foregroundThrottleInterval
        self.scheduler = scheduler
    }

    deinit {
        debounceDisposable.dispose()
        activeSyncDisposable.dispose()
        pathMonitor?.cancel()
    }

    // MARK: - Lifecycle & Triggers

    /// Connects repository mutation hooks, auth state changes, and network recovery. Safe to call multiple times.
    func start() {
        guard !started else { return }
        started = true
        observedUserId = currentUserId()

        DeskManagement.onLocalMutation = { [weak self] owner in
            self?.notifyLocalMutation(ownerKey: owner)
        }
        RealmReviewHistoryStore.onAttemptSaved = { [weak self] owner in
            self?.notifyLocalMutation(ownerKey: owner)
        }

        authChanges
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] in
                self?.handleAuthStateChanged()
            })
            .disposed(by: disposeBag)

        startNetworkMonitor()

        if let userId = currentUserId(), !userId.isEmpty {
            switch guestMergeDecision(for: userId) {
            case .autoMerge:
                try? mergeGuestData(into: userId)
                updateIdleStatus(for: userId)
                triggerSync(force: false)
            case .noGuestData:
                recordSignedInUser(userId)
                updateIdleStatus(for: userId)
                triggerSync(force: false)
            case .askUser:
                // Leave `lastKnownSignedInUserId` intact until the learner answers the merge prompt.
                updateIdleStatus(for: userId)
            }
        }
    }

    /// Schedules a debounced sync after a local mutation (deck/card edit or review attempt). Guest mutations are ignored.
    func notifyLocalMutation(ownerKey: String) {
        guard !ownerKey.isEmpty, currentUserId() == ownerKey, bearerToken() != nil else { return }
        debounceDisposable.disposable = Observable<Int>.timer(debounceInterval, scheduler: scheduler)
            .subscribe(onNext: { [weak self] _ in
                self?.triggerSync(force: false)
            })
    }

    /// Called when the app enters the foreground. Throttled to at most once every 60 seconds unless retryable pending items exist.
    func handleForeground() {
        guard let userId = currentUserId(), !userId.isEmpty, bearerToken() != nil else { return }
        let hasPending = retryablePendingCount(for: userId) > 0
        if !hasPending, let last = lastAutomaticPullAt, now().timeIntervalSince(last) < foregroundThrottleInterval {
            return
        }
        triggerSync(force: false)
    }

    /// Manual user-triggered sync (pull-to-refresh or Settings "Sync" row). Bypasses throttle and retry backoff.
    func syncNow() {
        triggerSync(force: true)
    }

    /// Cancels in-flight sync work and clears cached session capability state.
    func resetSessionState() {
        debounceDisposable.disposable = Disposables.create()
        activeSyncDisposable.disposable = Disposables.create()
        isSyncing = false
        needsAnotherPass = false
        cachedCapabilities = nil
        capabilitiesUnsupported = false
        capabilitiesAccountId = nil
        lastAutomaticPullAt = nil
        statusRelay.accept(.idle)
    }

    private func handleAuthStateChanged() {
        let newUserId = currentUserId()
        if newUserId != observedUserId {
            observedUserId = newUserId
            resetSessionState()
            if let newUserId, !newUserId.isEmpty {
                switch guestMergeDecision(for: newUserId) {
                case .autoMerge:
                    try? mergeGuestData(into: newUserId)
                    triggerSync(force: true)
                case .noGuestData:
                    recordSignedInUser(newUserId)
                    triggerSync(force: true)
                case .askUser:
                    // Leave `lastKnownSignedInUserId` intact so MailLoginPresenter can ask the user
                    // whether to merge Guest data or keep it separate before syncing.
                    break
                }
            }
        }
    }

    private func startNetworkMonitor() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                guard let self else { return }
                if path.status == .satisfied {
                    let recovered = self.wasNetworkUnavailable
                    self.wasNetworkUnavailable = false
                    if recovered, let userId = self.currentUserId(), !userId.isEmpty {
                        self.triggerSync(force: false)
                    }
                } else {
                    self.wasNetworkUnavailable = true
                }
            }
        }
        monitor.start(queue: DispatchQueue(label: "com.flashcardapp.sync.network", qos: .utility))
        pathMonitor = monitor
    }

    private func triggerSync(force: Bool) {
        if isSyncing {
            needsAnotherPass = true
            return
        }
        activeSyncDisposable.disposable = runSync(force: force)
            .observe(on: MainScheduler.instance)
            .subscribe(onSuccess: { _ in }, onFailure: { _ in })
    }

    // MARK: - Core Sync Cycle

    /// Runs a single end-to-end sync cycle (capabilities -> reconcile legacy links -> push decks -> push attempts ->
    /// pull deck delta -> pull attempt delta -> rebuild FSRS). Exposed for deterministic testing and logout flush.
    func runSync(force: Bool) -> Single<SyncCycleReport> {
        Single.deferred { [weak self] in
            guard let self else { return .just(SyncCycleReport(skippedGuest: true)) }
            guard let activeUserId = self.currentUserId(), !activeUserId.isEmpty,
                  let startedToken = self.bearerToken() else {
                self.statusRelay.accept(.idle)
                return .just(SyncCycleReport(skippedGuest: true))
            }
            guard self.realmProvider() != nil else {
                return .just(SyncCycleReport())
            }
            if self.isSyncing {
                self.needsAnotherPass = true
                return .just(SyncCycleReport())
            }

            if force {
                self.capabilitiesUnsupported = false
                self.cachedCapabilities = nil
                self.resetTransientBackoff(for: activeUserId)
            }

            self.isSyncing = true
            self.needsAnotherPass = false
            self.statusRelay.accept(.syncing)
            self.reconcileLegacyDeckLinks(for: activeUserId)

            return self.resolveCapabilities(userId: activeUserId, token: startedToken)
                .observe(on: MainScheduler.instance)
                .flatMap { [weak self] capabilities -> Single<SyncCycleReport> in
                    guard let self else { return .just(SyncCycleReport()) }
                    guard self.isSessionValid(userId: activeUserId, token: startedToken) else {
                        return .error(LearnerAPIError.staleSession)
                    }
                    guard let capabilities, capabilities.supportsFullSync else {
                        self.statusRelay.accept(.deferred)
                        var report = SyncCycleReport(deferredUnsupported: true)
                        report.pendingRemaining = self.pendingSyncCount(for: activeUserId)
                        return .just(report)
                    }
                    return self.executeSyncSteps(userId: activeUserId, token: startedToken,
                                                 capabilities: capabilities, force: force)
                }
                .observe(on: MainScheduler.instance)
                .do(onSuccess: { [weak self] report in
                    self?.finishCycle(userId: activeUserId, token: startedToken, report: report, error: nil)
                }, onError: { [weak self] error in
                    self?.finishCycle(userId: activeUserId, token: startedToken, report: nil, error: error)
                })
        }
    }

    private func isSessionValid(userId: String, token: String) -> Bool {
        currentUserId() == userId && bearerToken() == token
    }

    private func finishCycle(userId: String, token: String, report: SyncCycleReport?, error: Error?) {
        isSyncing = false
        let runAgain = needsAnotherPass
        needsAnotherPass = false

        guard isSessionValid(userId: userId, token: token) else {
            statusRelay.accept(.idle)
            return
        }

        if let error {
            if case LearnerAPIError.staleSession = error {
                statusRelay.accept(.idle)
                return
            }
            if case LearnerAPIError.signInRequired = error {
                onUnauthorized()
                statusRelay.accept(.failed(error.localizedDescription))
                return
            }
            let pending = pendingSyncCount(for: userId)
            if isOfflineError(error), pending > 0 {
                statusRelay.accept(.pendingOffline(pending))
            } else if isOfflineError(error) {
                updateIdleStatus(for: userId)
            } else {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                statusRelay.accept(.failed(message))
            }
            return
        }

        if let report {
            if report.deferredUnsupported {
                statusRelay.accept(.deferred)
                return
            }
            let timestamp = now()
            lastAutomaticPullAt = timestamp
            if let realm = realmProvider() {
                try? realm.write {
                    let cursor = ensureCursor(for: userId, in: realm)
                    cursor.lastSuccessfulSyncAt = timestamp
                }
            }
            let pending = pendingSyncCount(for: userId)
            let permanentFailures = permanentFailureCount(for: userId)
            if permanentFailures > 0 {
                let message = firstPermanentFailureMessage(for: userId) ?? NSLocalizedString("Some changes could not be synced.", comment: "")
                statusRelay.accept(.failed(message))
            } else if pending > 0 {
                statusRelay.accept(.pendingOffline(pending))
            } else {
                statusRelay.accept(.synced(timestamp))
            }
            if report.decksPulled > 0 || report.attemptsPulled > 0 || report.schedulesRebuilt {
                didSyncRelay.accept(())
                NotificationCenter.default.post(name: Self.didSyncNotification, object: self)
            }
        }

        if runAgain {
            triggerSync(force: false)
        }
    }

    // MARK: - Step 0: Capabilities

    private func resolveCapabilities(userId: String, token: String) -> Single<BJTReviewSyncCapabilitiesDTO?> {
        if capabilitiesAccountId == userId {
            if capabilitiesUnsupported { return .just(nil) }
            if let cached = cachedCapabilities { return .just(cached) }
        }
        return api.syncCapabilities()
            .observe(on: MainScheduler.instance)
            .map { [weak self] caps -> BJTReviewSyncCapabilitiesDTO? in
                guard let self, self.isSessionValid(userId: userId, token: token) else {
                    throw LearnerAPIError.staleSession
                }
                self.capabilitiesAccountId = userId
                if caps.supportsFullSync {
                    self.cachedCapabilities = caps
                    self.capabilitiesUnsupported = false
                    return caps
                } else {
                    self.cachedCapabilities = nil
                    self.capabilitiesUnsupported = true
                    return nil
                }
            }
            .catch { [weak self] error in
                switch error {
                case LearnerAPIError.notFound, LearnerAPIError.server(405):
                    self?.capabilitiesAccountId = userId
                    self?.cachedCapabilities = nil
                    self?.capabilitiesUnsupported = true
                    return .just(nil)
                default:
                    return .error(error)
                }
            }
    }

    // MARK: - Steps 1–4 Execution

    private func executeSyncSteps(userId: String, token: String,
                                  capabilities: BJTReviewSyncCapabilitiesDTO, force: Bool) -> Single<SyncCycleReport> {
        var report = SyncCycleReport()
        return pushPendingDecks(userId: userId, token: token, force: force)
            .flatMap { [weak self] pushedDecks -> Single<Int> in
                guard let self else { return .just(0) }
                report.decksPushed = pushedDecks
                guard self.isSessionValid(userId: userId, token: token) else { return .error(LearnerAPIError.staleSession) }
                return self.pushPendingAttempts(userId: userId, token: token, capabilities: capabilities)
            }
            .flatMap { [weak self] pushedAttempts -> Single<(decks: Int, cardTextChanged: Bool)> in
                guard let self else { return .just((0, false)) }
                report.attemptsPushed = pushedAttempts
                guard self.isSessionValid(userId: userId, token: token) else { return .error(LearnerAPIError.staleSession) }
                return self.pullAllDeckChanges(userId: userId, token: token)
            }
            .flatMap { [weak self] deckPull -> Single<(decks: Int, cardTextChanged: Bool)> in
                guard let self else { return .just((0, false)) }
                guard self.isSessionValid(userId: userId, token: token) else { return .error(LearnerAPIError.staleSession) }
                guard deckPull.decks > 0 else { return .just(deckPull) }
                // Pulling decks may have restored `serverDeckCardId` mappings for offline system-card attempts; push them now.
                return self.pushPendingAttempts(userId: userId, token: token, capabilities: capabilities)
                    .map { extraAttempts in
                        report.attemptsPushed += extraAttempts
                        return deckPull
                    }
            }
            .flatMap { [weak self] deckPull -> Single<SyncCycleReport> in
                guard let self else { return .just(report) }
                report.decksPulled = deckPull.decks
                guard self.isSessionValid(userId: userId, token: token) else { return .error(LearnerAPIError.staleSession) }
                return self.pullAllReviewAttempts(userId: userId, token: token).map { [weak self] attemptsPull in
                    guard let self else { return report }
                    guard self.isSessionValid(userId: userId, token: token) else { throw LearnerAPIError.staleSession }
                    report.attemptsPulled = attemptsPull.pulled
                    if attemptsPull.insertedNew || deckPull.cardTextChanged {
                        try self.reviewHistory.rebuildSchedules(ownerKey: userId)
                        report.schedulesRebuilt = true
                    }
                    report.pendingRemaining = self.pendingSyncCount(for: userId)
                    return report
                }
            }
    }

    // MARK: - Step 1: Push Decks

    private struct DeckPushJob {
        let mutationId: String
        let localDeckId: String
        let serverDeckId: String
        let pushedUpdatedAt: Date
        let payload: BJTSyncDeckUpsertRequest
    }

    private func pushPendingDecks(userId: String, token: String, force: Bool) -> Single<Int> {
        guard let realm = realmProvider() else { return .just(0) }
        let currentNow = now()
        var outboxQuery = realm.objects(RSyncOutbox.self)
            .filter("ownerKey == %@ AND kind == %@ AND isPermanentFailure == false", userId, SyncOutboxKind.deckUpsert.rawValue)
        if !force {
            outboxQuery = outboxQuery.filter("nextRetryAt <= %@", currentNow)
        }
        let mutationIds = Array(outboxQuery.sorted(byKeyPath: "createdAt").map(\.mutationId))
        guard !mutationIds.isEmpty else { return .just(0) }

        return Observable.from(mutationIds)
            .concatMap { [weak self] mutationId -> Observable<Int> in
                guard let self else { return .empty() }
                return self.pushSingleDeck(mutationId: mutationId, userId: userId, token: token).asObservable()
            }
            .reduce(0, accumulator: +)
            .asSingle()
    }

    private func pushSingleDeck(mutationId: String, userId: String, token: String) -> Single<Int> {
        Single.deferred { [weak self] in
            guard let self, let realm = self.realmProvider() else { return .just(0) }
            guard self.isSessionValid(userId: userId, token: token) else { return .error(LearnerAPIError.staleSession) }
            guard let outbox = realm.object(ofType: RSyncOutbox.self, forPrimaryKey: mutationId),
                  outbox.ownerKey == userId else { return .just(0) }
            guard let deck = realm.object(ofType: RDesk.self, forPrimaryKey: outbox.entityId),
                  deck.ownerKey == userId else {
                try? realm.write { realm.delete(outbox) }
                return .just(0)
            }

            let job = try self.prepareDeckPushJob(deck: deck, outbox: outbox, in: realm)
            return self.api.upsertDeck(deckId: job.serverDeckId, payload: job.payload)
                .observe(on: MainScheduler.instance)
                .map { [weak self] snapshot -> Int in
                    guard let self, let realm = self.realmProvider() else { return 0 }
                    guard self.isSessionValid(userId: userId, token: token) else { throw LearnerAPIError.staleSession }
                    try self.applyDeckPushSuccess(job: job, snapshot: snapshot, userId: userId, in: realm)
                    return 1
                }
                .catch { [weak self] error in
                    guard let self, let realm = self.realmProvider() else { return .error(error) }
                    if case LearnerAPIError.staleSession = error { return .error(error) }
                    if case LearnerAPIError.signInRequired = error { return .error(error) }
                    let stopCycle = self.recordDeckPushFailure(mutationId: mutationId, localDeckId: job.localDeckId, error: error, in: realm)
                    return stopCycle ? .error(error) : .just(0)
                }
        }
    }

    /// Ensures stable canonical lowercase client-assigned UUIDs are saved on `RDesk` and every `RCard` BEFORE issuing `PUT`,
    /// guaranteeing idempotency and exact UUID casing parity with PostgreSQL/Go across retries and pulls.
    private func prepareDeckPushJob(deck: RDesk, outbox: RSyncOutbox, in realm: Realm) throws -> DeckPushJob {
        let needsDeckId = deck.serverDeckId == nil || deck.serverDeckId != deck.serverDeckId?.lowercased()
        let needsCardIds = deck.cards.contains { $0.serverDeckCardId == nil || $0.serverDeckCardId != $0.serverDeckCardId?.lowercased() }
        if needsDeckId || needsCardIds {
            try realm.write {
                if let existing = deck.serverDeckId, UUID(uuidString: existing) != nil {
                    deck.serverDeckId = existing.lowercased()
                } else {
                    deck.serverDeckId = UUID(uuidString: deck.id) != nil ? deck.id.lowercased() : UUID().uuidString.lowercased()
                }
                for card in deck.cards {
                    if let existing = card.serverDeckCardId, UUID(uuidString: existing) != nil {
                        card.serverDeckCardId = existing.lowercased()
                    } else {
                        card.serverDeckCardId = UUID(uuidString: card.id) != nil ? card.id.lowercased() : UUID().uuidString.lowercased()
                    }
                }
            }
        }
        let serverDeckId = deck.serverDeckId!
        let activeCards = Array(deck.cards.filter { $0.deletedAt == nil })
        let tombstonedCards = Array(deck.cards.filter { $0.deletedAt != nil })
        var cardInputs: [BJTSyncCardUpsertInput] = []
        cardInputs.reserveCapacity(activeCards.count + tombstonedCards.count)

        for (index, card) in activeCards.enumerated() {
            cardInputs.append(makeCardUpsertInput(card, position: index))
        }
        for (offset, card) in tombstonedCards.enumerated() {
            cardInputs.append(makeCardUpsertInput(card, position: activeCards.count + offset))
        }

        let trimmedTitle = deck.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = BJTSyncDeckUpsertRequest(
            clientMutationId: outbox.mutationId,
            clientDeckKey: deck.clientDeckKey.isEmpty ? nil : deck.clientDeckKey,
            titleVi: trimmedTitle.isEmpty ? "Untitled" : trimmedTitle,
            descriptionVi: deck.desc.isEmpty ? nil : deck.desc,
            direction: deck.sortingLanguage == LanguageSortingType.opposite.rawValue ? "vn_to_jp" : "jp_to_vn",
            visibility: deck.visibility.isEmpty ? "private" : deck.visibility,
            updatedAt: BJTSyncDate.format(deck.updatedAt),
            deletedAt: deck.deletedAt.map(BJTSyncDate.format),
            baseServerUpdatedAt: deck.lastSyncedServerUpdatedAt.map(BJTSyncDate.format),
            cards: cardInputs
        )
        return DeckPushJob(mutationId: outbox.mutationId, localDeckId: deck.id,
                           serverDeckId: serverDeckId, pushedUpdatedAt: deck.updatedAt, payload: payload)
    }

    private func makeCardUpsertInput(_ card: RCard, position: Int) -> BJTSyncCardUpsertInput {
        BJTSyncCardUpsertInput(
            deckCardId: card.serverDeckCardId ?? card.id,
            clientCardKey: card.clientCardKey.isEmpty ? nil : card.clientCardKey,
            frontText: card.frontText,
            backText: card.backText,
            reading: card.frontExtraText.isEmpty ? nil : card.frontExtraText,
            note: card.backExtraText.isEmpty ? nil : card.backExtraText,
            position: position,
            primaryImageAssetId: card.uploadedImageAssetId,
            updatedAt: BJTSyncDate.format(card.updatedAt),
            deletedAt: card.deletedAt.map(BJTSyncDate.format)
        )
    }

    private func applyDeckPushSuccess(job: DeckPushJob, snapshot: BJTSyncDeckSnapshotDTO, userId: String, in realm: Realm) throws {
        try realm.write {
            guard let deck = realm.object(ofType: RDesk.self, forPrimaryKey: job.localDeckId),
                  deck.ownerKey == userId else {
                if let outbox = realm.object(ofType: RSyncOutbox.self, forPrimaryKey: job.mutationId) { realm.delete(outbox) }
                return
            }

            let outbox = realm.object(ofType: RSyncOutbox.self, forPrimaryKey: job.mutationId)
            let noNewerLocalEdit = deck.updatedAt <= job.pushedUpdatedAt

            if deck.deletedAt != nil && noNewerLocalEdit {
                // Server confirmed archival of this deck: remove local tombstone and its cards.
                let cards = Array(deck.cards)
                let cardIds = cards.map(\.id)
                realm.delete(deck)
                let orphaned = cards.filter { !$0.isInvalidated && $0.assignee.isEmpty }
                deleteOwnerDerivedData(forCards: cardIds, ownerKey: userId, in: realm)
                realm.delete(orphaned)
                if let outbox { realm.delete(outbox) }
                return
            }

            deck.serverDeckId = snapshot.id
            if let serverUpdated = BJTSyncDate.parse(snapshot.updatedAt) {
                deck.lastSyncedServerUpdatedAt = serverUpdated
            }

            // Reconcile server-assigned card IDs (handles system-deck merges where server already owned clientCardKey).
            for remoteCard in snapshot.cards {
                if let local = matchLocalCard(remoteCard, in: deck) {
                    local.serverDeckCardId = remoteCard.deckCardId
                    if let cardId = remoteCard.cardId { local.serverCardId = cardId }
                }
            }

            // Purge tombstoned cards that were included in this confirmed push.
            let confirmedTombstones = Array(deck.cards.filter { $0.deletedAt != nil && $0.updatedAt <= job.pushedUpdatedAt })
            for card in confirmedTombstones {
                if let index = deck.cards.firstIndex(of: card) {
                    deck.cards.remove(at: index)
                }
                if card.assignee.isEmpty {
                    deleteOwnerDerivedData(forCards: [card.id], ownerKey: userId, in: realm)
                    realm.delete(card)
                }
            }

            if noNewerLocalEdit {
                deck.syncStateRaw = DeckSyncState.synced.rawValue
                if let outbox { realm.delete(outbox) }
            } else {
                // Learner edited the deck while the PUT was in flight: enqueue with a fresh mutationId for the next push.
                realm.enqueueDeckUpsert(ownerKey: userId, entityId: deck.id, now: now())
            }
        }
    }

    /// Returns `true` when the failure is transient and should stop further pushes in this cycle.
    private func recordDeckPushFailure(mutationId: String, localDeckId: String, error: Error, in realm: Realm) -> Bool {
        let isPermanent: Bool
        switch error {
        case LearnerAPIError.invalidRequest:
            isPermanent = true
        case LearnerAPIError.forbidden, LearnerAPIError.originRejected:
            isPermanent = true
        default:
            isPermanent = false
        }

        let currentNow = now()
        try? realm.write {
            guard let outbox = realm.object(ofType: RSyncOutbox.self, forPrimaryKey: mutationId) else { return }
            outbox.attempts += 1
            outbox.lastError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            if isPermanent {
                if case LearnerAPIError.invalidRequest = error {
                    outbox.isPermanentFailure = true
                } else if outbox.attempts >= Self.maxPermanentFailureAttempts {
                    outbox.isPermanentFailure = true
                } else {
                    outbox.nextRetryAt = currentNow.addingTimeInterval(backoffDelay(outbox.attempts))
                }
                if outbox.isPermanentFailure, let deck = realm.object(ofType: RDesk.self, forPrimaryKey: localDeckId) {
                    deck.syncStateRaw = DeckSyncState.failed.rawValue
                }
            } else {
                outbox.nextRetryAt = currentNow.addingTimeInterval(backoffDelay(outbox.attempts))
            }
        }
        return !isPermanent
    }

    // MARK: - Step 2: Push Review Attempts

    private func pushPendingAttempts(userId: String, token: String,
                                     capabilities: BJTReviewSyncCapabilitiesDTO) -> Single<Int> {
        guard let realm = realmProvider() else { return .just(0) }
        let oldestAllowed = now().addingTimeInterval(-Double(max(1, capabilities.maxAgeDays)) * 86_400)
        let unsynced = realm.objects(RReviewAttempt.self)
            .filter("ownerKey == %@ AND isSyncedToServer == false AND answeredAt >= %@", userId, oldestAllowed)
            .sorted(by: [SortDescriptor(keyPath: "answeredAt"), SortDescriptor(keyPath: "attemptId")])

        guard !unsynced.isEmpty else { return .just(0) }

        // Resolve local cardId -> canonical lowercase server deckCardId UUID, skipping cards whose local deck has never synced yet.
        var cardIdToServerUUID: [String: String] = [:]
        var unpushedLocalCardIds: Set<String> = []
        for deck in realm.objects(RDesk.self).filter("ownerKey == %@", userId) {
            if deck.lastSyncedServerUpdatedAt == nil && deck.syncStateRaw != DeckSyncState.synced.rawValue {
                for card in deck.cards {
                    unpushedLocalCardIds.insert(card.id)
                }
            }
        }
        for card in realm.objects(RCard.self).filter("ownerKey == %@", userId) {
            if let serverId = card.serverDeckCardId, UUID(uuidString: serverId) != nil {
                cardIdToServerUUID[card.id] = serverId.lowercased()
            }
        }

        var items: [BJTSyncReviewAttemptInput] = []
        for attempt in unsynced {
            if unpushedLocalCardIds.contains(attempt.cardId) {
                // Deck is still pending initial upload (e.g. backed off); wait until its deck exists on server.
                continue
            }
            let resolvedDeckCardId: String
            if let mapped = cardIdToServerUUID[attempt.cardId] {
                resolvedDeckCardId = mapped
            } else if UUID(uuidString: attempt.cardId) != nil {
                resolvedDeckCardId = attempt.cardId.lowercased()
            } else {
                // System card whose deck has not been pushed/pulled yet; skip until its deck assigns a server UUID.
                continue
            }
            items.append(BJTSyncReviewAttemptInput(
                clientMutationId: attempt.attemptId,
                deckCardId: resolvedDeckCardId,
                result: attempt.result,
                hints: Array(attempt.hints).sorted(),
                contentVersion: attempt.contentVersion,
                elapsedMs: nil,
                answeredAt: BJTSyncDate.format(attempt.answeredAt)
            ))
        }

        guard !items.isEmpty else { return .just(0) }
        let batchSize = max(1, min(capabilities.maxItems, 100))
        let batches = stride(from: 0, to: items.count, by: batchSize).map { Array(items[$0..<min($0 + batchSize, items.count)]) }

        return Observable.from(batches)
            .concatMap { [weak self] batch -> Observable<Int> in
                guard let self else { return .empty() }
                guard self.isSessionValid(userId: userId, token: token) else { return .error(LearnerAPIError.staleSession) }
                return self.api.pushReviewAttempts(batch)
                    .observe(on: MainScheduler.instance)
                    .map { [weak self] results -> Int in
                        guard let self, let realm = self.realmProvider() else { return 0 }
                        guard self.isSessionValid(userId: userId, token: token) else { throw LearnerAPIError.staleSession }
                        var syncedCount = 0
                        try realm.write {
                            for result in results {
                                let isPermanentRefusal = !result.ok && (result.status == "invalid" || result.status == "not_found")
                                guard result.ok || isPermanentRefusal else { continue }
                                let recordId = "\(userId)|\(result.clientMutationId)"
                                if let record = realm.object(ofType: RReviewAttempt.self, forPrimaryKey: recordId) {
                                    record.isSyncedToServer = true
                                    if result.ok { syncedCount += 1 }
                                }
                            }
                        }
                        return syncedCount
                    }
                    .asObservable()
            }
            .reduce(0, accumulator: +)
            .asSingle()
    }

    // MARK: - Step 3: Pull Deck Changes (Delta & Cold Restore)

    private func pullAllDeckChanges(userId: String, token: String) -> Single<(decks: Int, cardTextChanged: Bool)> {
        guard let realm = realmProvider() else { return .just((0, false)) }
        let startCursor = realm.object(ofType: RSyncCursor.self, forPrimaryKey: userId)?.deckCursor ?? ""
        return pullDeckPage(userId: userId, token: token, cursor: startCursor, page: 0, totalDecks: 0, anyCardChanged: false)
    }

    private func pullDeckPage(userId: String, token: String, cursor: String, page: Int,
                              totalDecks: Int, anyCardChanged: Bool) -> Single<(decks: Int, cardTextChanged: Bool)> {
        guard page < Self.maxPullPages else { return .just((totalDecks, anyCardChanged)) }
        guard isSessionValid(userId: userId, token: token) else { return .error(LearnerAPIError.staleSession) }

        return api.pullDeckChanges(cursor: cursor, limit: Self.deckPullLimit)
            .observe(on: MainScheduler.instance)
            .flatMap { [weak self] response -> Single<(decks: Int, cardTextChanged: Bool)> in
                guard let self, let realm = self.realmProvider() else { return .just((totalDecks, anyCardChanged)) }
                guard self.isSessionValid(userId: userId, token: token) else { return .error(LearnerAPIError.staleSession) }

                let pageChanged = try self.applyPulledDecks(response.decks, nextCursor: response.nextCursor, userId: userId, in: realm)
                let newTotal = totalDecks + response.decks.count
                let combinedChanged = anyCardChanged || pageChanged

                if response.hasMore && response.nextCursor != cursor {
                    return self.pullDeckPage(userId: userId, token: token, cursor: response.nextCursor,
                                             page: page + 1, totalDecks: newTotal, anyCardChanged: combinedChanged)
                }
                return .just((newTotal, combinedChanged))
            }
    }

    private func applyPulledDecks(_ snapshots: [BJTSyncDeckSnapshotDTO], nextCursor: String,
                                  userId: String, in realm: Realm) throws -> Bool {
        var anyCardTextChanged = false
        let fallbackNow = now()

        try realm.write {
            for dto in snapshots {
                let serverUpdatedAt = BJTSyncDate.parse(dto.updatedAt) ?? fallbackNow
                let deckLWWUpdatedAt = BJTSyncDate.parse(dto.lwwUpdatedAt) ?? serverUpdatedAt
                let canonicalServerDeckId = dto.id.lowercased()
                let existing = findLocalDeck(for: dto, ownerKey: userId, in: realm)
                let isArchived = (dto.status == "archived") || (dto.deletedAt != nil)

                if isArchived {
                    if let existing {
                        // Edit-wins: if local deck has newer unsynced edits, keep it active to re-push.
                        let hasNewerLocalEdit = existing.syncStateRaw == DeckSyncState.pending.rawValue
                            && existing.deletedAt == nil
                            && existing.updatedAt > deckLWWUpdatedAt
                        if !hasNewerLocalEdit {
                            realm.removeDeckUpsert(ownerKey: userId, entityId: existing.id)
                            let cards = Array(existing.cards)
                            let cardIds = cards.map(\.id)
                            realm.delete(existing)
                            let orphaned = cards.filter { !$0.isInvalidated && $0.assignee.isEmpty }
                            deleteOwnerDerivedData(forCards: cardIds, ownerKey: userId, in: realm)
                            realm.delete(orphaned)
                        }
                    }
                    continue
                }

                let deck: RDesk
                if let existing {
                    deck = existing
                    let shouldOverwriteDeckFields = (deck.syncStateRaw != DeckSyncState.pending.rawValue)
                        || (deckLWWUpdatedAt >= deck.updatedAt)
                    if shouldOverwriteDeckFields {
                        deck.name = dto.titleVi
                        deck.desc = dto.descriptionVi ?? ""
                        deck.sortingLanguage = (dto.direction == "vn_to_jp") ? LanguageSortingType.opposite.rawValue : LanguageSortingType.normal.rawValue
                        deck.visibility = dto.visibility ?? "private"
                        deck.deletedAt = nil
                        deck.updatedAt = deckLWWUpdatedAt
                    }
                    deck.serverDeckId = canonicalServerDeckId
                    if let key = dto.clientDeckKey, !key.isEmpty { deck.clientDeckKey = key }
                    deck.lastSyncedServerUpdatedAt = serverUpdatedAt
                    if deck.syncStateRaw != DeckSyncState.pending.rawValue {
                        deck.syncStateRaw = DeckSyncState.synced.rawValue
                    }
                } else {
                    deck = RDesk()
                    deck.id = chooseLocalDeckId(for: dto, ownerKey: userId, in: realm)
                    deck.ownerKey = userId
                    deck.serverDeckId = canonicalServerDeckId
                    deck.clientDeckKey = dto.clientDeckKey ?? ""
                    deck.name = dto.titleVi
                    deck.desc = dto.descriptionVi ?? ""
                    deck.sortingLanguage = (dto.direction == "vn_to_jp") ? LanguageSortingType.opposite.rawValue : LanguageSortingType.normal.rawValue
                    deck.visibility = dto.visibility ?? "private"
                    deck.date = deckLWWUpdatedAt
                    deck.updatedAt = deckLWWUpdatedAt
                    deck.deletedAt = nil
                    deck.lastSyncedServerUpdatedAt = serverUpdatedAt
                    deck.syncStateRaw = DeckSyncState.synced.rawValue
                    realm.add(deck)
                }

                // Merge cards (Card-level Upsert + LWW + Tombstone).
                let deckHasPendingEdits = deck.syncStateRaw == DeckSyncState.pending.rawValue
                var remotePositions: [String: Int] = [:]

                for remoteCard in dto.cards {
                    let cardUpdatedAt = BJTSyncDate.parse(remoteCard.updatedAt) ?? deckLWWUpdatedAt
                    let canonicalDeckCardId = remoteCard.deckCardId.lowercased()
                    let localCard = matchLocalCard(remoteCard, in: deck)

                    if remoteCard.deletedAt != nil {
                        if let localCard {
                            let localWins = deckHasPendingEdits && localCard.deletedAt == nil && localCard.updatedAt > cardUpdatedAt
                            if !localWins {
                                if let idx = deck.cards.firstIndex(of: localCard) { deck.cards.remove(at: idx) }
                                if localCard.assignee.isEmpty {
                                    deleteOwnerDerivedData(forCards: [localCard.id], ownerKey: userId, in: realm)
                                    realm.delete(localCard)
                                }
                            }
                        }
                        continue
                    }

                    if let localCard {
                        let shouldApply = !deckHasPendingEdits || cardUpdatedAt >= localCard.updatedAt
                        if shouldApply {
                            let newReading = remoteCard.reading ?? ""
                            let newNote = remoteCard.note ?? ""
                            if localCard.frontText != remoteCard.frontText
                                || localCard.frontExtraText != newReading
                                || localCard.backText != remoteCard.backText {
                                anyCardTextChanged = true
                            }
                            localCard.frontText = remoteCard.frontText
                            localCard.backText = remoteCard.backText
                            localCard.frontExtraText = newReading
                            localCard.backExtraText = newNote
                            localCard.updatedAt = cardUpdatedAt
                            localCard.deletedAt = nil
                            if let assetId = remoteCard.primaryImage?.assetId {
                                localCard.uploadedImageAssetId = assetId.lowercased()
                            } else if localCard.imageUrl.isEmpty {
                                localCard.uploadedImageAssetId = nil
                            }
                        }
                        localCard.serverDeckCardId = canonicalDeckCardId
                        if let cardId = remoteCard.cardId { localCard.serverCardId = cardId.lowercased() }
                        if let key = remoteCard.clientCardKey, !key.isEmpty { localCard.clientCardKey = key }
                        remotePositions[localCard.id] = remoteCard.position
                    } else {
                        let created = RCard()
                        created.id = chooseLocalCardId(for: remoteCard, ownerKey: userId, in: realm)
                        created.ownerKey = userId
                        created.serverDeckCardId = canonicalDeckCardId
                        created.serverCardId = remoteCard.cardId?.lowercased()
                        created.clientCardKey = remoteCard.clientCardKey ?? ""
                        created.frontText = remoteCard.frontText
                        created.backText = remoteCard.backText
                        created.frontExtraText = remoteCard.reading ?? ""
                        created.backExtraText = remoteCard.note ?? ""
                        created.uploadedImageAssetId = remoteCard.primaryImage?.assetId.lowercased()
                        created.updatedAt = cardUpdatedAt
                        created.deletedAt = nil
                        realm.add(created)
                        deck.cards.append(created)
                        remotePositions[created.id] = remoteCard.position
                    }
                }

                // Order active cards according to server positions, keeping any unsynced local-only cards at the end.
                if !remotePositions.isEmpty {
                    let active = Array(deck.cards.filter { $0.deletedAt == nil })
                    let tombstones = Array(deck.cards.filter { $0.deletedAt != nil })
                    let ordered = active.enumerated().sorted { lhs, rhs in
                        let lp = remotePositions[lhs.element.id] ?? (Int.max - active.count + lhs.offset)
                        let rp = remotePositions[rhs.element.id] ?? (Int.max - active.count + rhs.offset)
                        if lp != rp { return lp < rp }
                        return lhs.offset < rhs.offset
                    }.map(\.element)
                    deck.cards.removeAll()
                    deck.cards.append(objectsIn: ordered)
                    deck.cards.append(objectsIn: tombstones)
                }
            }

            let cursor = ensureCursor(for: userId, in: realm)
            if !nextCursor.isEmpty {
                cursor.deckCursor = nextCursor
            }
        }
        return anyCardTextChanged
    }

    private func findLocalDeck(for dto: BJTSyncDeckSnapshotDTO, ownerKey: String, in realm: Realm) -> RDesk? {
        if let byServer = realm.objects(RDesk.self).filter("ownerKey == %@ AND serverDeckId ==[c] %@", ownerKey, dto.id).first {
            return byServer
        }
        if let byId = realm.objects(RDesk.self).filter("ownerKey == %@ AND id ==[c] %@", ownerKey, dto.id).first {
            return byId
        }
        if let key = dto.clientDeckKey, !key.isEmpty {
            if let byKey = realm.objects(RDesk.self).filter("ownerKey == %@ AND clientDeckKey == %@", ownerKey, key).first {
                return byKey
            }
            if let byKeyId = realm.object(ofType: RDesk.self, forPrimaryKey: key), byKeyId.ownerKey == ownerKey {
                return byKeyId
            }
        }
        return nil
    }

    private func chooseLocalDeckId(for dto: BJTSyncDeckSnapshotDTO, ownerKey: String, in realm: Realm) -> String {
        let canonicalId = dto.id.lowercased()
        if let key = dto.clientDeckKey, !key.isEmpty {
            if let occupied = realm.object(ofType: RDesk.self, forPrimaryKey: key), occupied.ownerKey != ownerKey {
                if let occupiedUUID = realm.objects(RDesk.self).filter("id ==[c] %@", canonicalId).first, occupiedUUID.ownerKey != ownerKey {
                    return UUID().uuidString.lowercased()
                }
                return canonicalId
            }
            return key
        }
        if let occupied = realm.objects(RDesk.self).filter("id ==[c] %@", canonicalId).first, occupied.ownerKey != ownerKey {
            return UUID().uuidString.lowercased()
        }
        return canonicalId
    }

    private func chooseLocalCardId(for dto: BJTSyncCardSnapshotDTO, ownerKey: String, in realm: Realm) -> String {
        let canonicalCardId = dto.deckCardId.lowercased()
        if let key = dto.clientCardKey, !key.isEmpty {
            if let occupied = realm.object(ofType: RCard.self, forPrimaryKey: key), occupied.ownerKey != ownerKey {
                if let occupiedUUID = realm.objects(RCard.self).filter("id ==[c] %@", canonicalCardId).first, occupiedUUID.ownerKey != ownerKey {
                    return UUID().uuidString.lowercased()
                }
                return canonicalCardId
            }
            return key
        }
        if let occupied = realm.objects(RCard.self).filter("id ==[c] %@", canonicalCardId).first, occupied.ownerKey != ownerKey {
            return UUID().uuidString.lowercased()
        }
        return canonicalCardId
    }

    private func matchLocalCard(_ remote: BJTSyncCardSnapshotDTO, in deck: RDesk) -> RCard? {
        if let byServer = deck.cards.first(where: { $0.serverDeckCardId?.caseInsensitiveCompare(remote.deckCardId) == .orderedSame }) {
            return byServer
        }
        if let key = remote.clientCardKey, !key.isEmpty,
           let byKey = deck.cards.first(where: { $0.clientCardKey == key || $0.id == key }) {
            return byKey
        }
        return deck.cards.first(where: { $0.id.caseInsensitiveCompare(remote.deckCardId) == .orderedSame })
    }

    // MARK: - Step 4: Pull Review Attempts

    private func pullAllReviewAttempts(userId: String, token: String) -> Single<(pulled: Int, insertedNew: Bool)> {
        guard let realm = realmProvider() else { return .just((0, false)) }
        let startSeq = realm.object(ofType: RSyncCursor.self, forPrimaryKey: userId)?.lastAttemptServerSeq ?? 0
        return pullAttemptsPage(userId: userId, token: token, afterSeq: startSeq, page: 0, totalPulled: 0, insertedAny: false)
    }

    private func pullAttemptsPage(userId: String, token: String, afterSeq: Int64, page: Int,
                                  totalPulled: Int, insertedAny: Bool) -> Single<(pulled: Int, insertedNew: Bool)> {
        guard page < Self.maxPullPages else { return .just((totalPulled, insertedAny)) }
        guard isSessionValid(userId: userId, token: token) else { return .error(LearnerAPIError.staleSession) }

        return api.pullReviewAttempts(afterSeq: afterSeq, limit: Self.attemptPullLimit)
            .observe(on: MainScheduler.instance)
            .flatMap { [weak self] response -> Single<(pulled: Int, insertedNew: Bool)> in
                guard let self, let realm = self.realmProvider() else { return .just((totalPulled, insertedAny)) }
                guard self.isSessionValid(userId: userId, token: token) else { return .error(LearnerAPIError.staleSession) }

                let inserted = try self.applyPulledAttempts(response.items, lastSeq: response.lastSeq, userId: userId, in: realm)
                let newTotal = totalPulled + response.items.count
                let combinedInserted = insertedAny || inserted

                if response.hasMore && response.lastSeq > afterSeq {
                    return self.pullAttemptsPage(userId: userId, token: token, afterSeq: response.lastSeq,
                                                 page: page + 1, totalPulled: newTotal, insertedAny: combinedInserted)
                }
                return .just((newTotal, combinedInserted))
            }
    }

    private func applyPulledAttempts(_ items: [BJTSyncReviewAttemptPullDTO], lastSeq: Int64,
                                     userId: String, in realm: Realm) throws -> Bool {
        var insertedNew = false

        try realm.write {
            // Build local card map once per page (case-insensitive on UUIDs) for O(1) lookup and contentVersion fallback.
            var byServerCardId: [String: RCard] = [:]
            var byLocalUUID: [String: RCard] = [:]
            var byClientCardKey: [String: RCard] = [:]
            for card in realm.objects(RCard.self).filter("ownerKey == %@", userId) {
                if let serverId = card.serverDeckCardId, !serverId.isEmpty {
                    byServerCardId[serverId.lowercased()] = card
                }
                if UUID(uuidString: card.id) != nil {
                    byLocalUUID[card.id.lowercased()] = card
                }
                if !card.clientCardKey.isEmpty {
                    byClientCardKey[card.clientCardKey] = card
                }
            }

            for item in items {
                guard !item.clientMutationId.isEmpty,
                      ReviewResult(rawValue: item.result) != nil,
                      let answeredAt = BJTSyncDate.parse(item.answeredAt) else {
                    continue
                }

                let recordId = "\(userId)|\(item.clientMutationId)"
                if let existing = realm.object(ofType: RReviewAttempt.self, forPrimaryKey: recordId) {
                    existing.isSyncedToServer = true
                    continue
                }

                let loweredDeckCardId = item.deckCardId.lowercased()
                let matchedCard: RCard?
                if let card = byServerCardId[loweredDeckCardId] {
                    matchedCard = card
                } else if let key = item.clientCardKey, !key.isEmpty, let card = byClientCardKey[key] {
                    matchedCard = card
                } else if let card = byLocalUUID[loweredDeckCardId] {
                    matchedCard = card
                } else {
                    matchedCard = nil
                }

                let resolvedContentVersion: String
                if !item.contentVersion.isEmpty {
                    resolvedContentVersion = item.contentVersion
                } else if let matchedCard {
                    resolvedContentVersion = StudyCard(entity: matchedCard.toEntity()).contentVersion
                } else {
                    continue
                }

                let localCardId: String
                if let matchedCard {
                    localCardId = matchedCard.id
                } else if let key = item.clientCardKey, !key.isEmpty {
                    localCardId = key
                } else {
                    localCardId = loweredDeckCardId
                }

                let record = RReviewAttempt()
                record.recordId = recordId
                record.attemptId = item.clientMutationId
                record.ownerKey = userId
                record.cardId = localCardId
                record.contentVersion = resolvedContentVersion
                record.result = item.result
                record.hints.append(objectsIn: item.hints.compactMap(ReviewHint.init(rawValue:)).map(\.rawValue).sorted())
                record.answeredAt = answeredAt
                record.isSyncedToServer = true
                realm.add(record)
                insertedNew = true
            }

            let cursor = ensureCursor(for: userId, in: realm)
            cursor.lastAttemptServerSeq = max(cursor.lastAttemptServerSeq, lastSeq)
        }
        return insertedNew
    }

    // MARK: - Account Lifecycle: Guest Merge, Logout, Delete, Legacy Links

    func guestDataSummary() -> (deckCount: Int, hasAnyData: Bool) {
        guard let realm = realmProvider() else { return (0, false) }
        let deckCount = realm.objects(RDesk.self).filter("ownerKey == '' AND deletedAt == nil").count
        let attempts = realm.objects(RReviewAttempt.self).filter("ownerKey == ''").count
        let examples = realm.objects(RCardExample.self).filter("ownerKey == ''").count
        let lessons = realm.objects(RLessonProgress.self).filter("ownerKey == ''").count
        return (deckCount, deckCount > 0 || attempts > 0 || examples > 0 || lessons > 0)
    }

    func guestMergeDecision(for userId: String) -> GuestMergeDecision {
        guard !userId.isEmpty, let realm = realmProvider() else { return .noGuestData }
        let summary = guestDataSummary()
        guard summary.hasAnyData else { return .noGuestData }
        let lastKnown = realm.object(ofType: RSyncCursor.self, forPrimaryKey: RSyncCursor.deviceMetadataKey)?.lastKnownSignedInUserId
        if lastKnown == nil || lastKnown == userId {
            return .autoMerge
        }
        return .askUser(guestDeckCount: summary.deckCount)
    }

    func recordSignedInUser(_ userId: String) {
        guard !userId.isEmpty, let realm = realmProvider() else { return }
        try? realm.write {
            let meta = ensureCursor(for: RSyncCursor.deviceMetadataKey, in: realm)
            meta.lastKnownSignedInUserId = userId
        }
    }

    /// Claims all Guest (`ownerKey == ""`) decks, cards, review attempts, examples, lesson progress, and Today preferences
    /// into `userId`, enqueueing decks into `RSyncOutbox` and rebuilding FSRS schedules for `userId`.
    func mergeGuestData(into userId: String) throws {
        guard !userId.isEmpty, let realm = realmProvider() else { return }
        let timestamp = now()
        var mergedAnyAttempts = false
        var claimedAnyDecks = false
        var remappedCardIds: [String: String] = [:]

        try realm.write {
            // 1. Decks & Cards
            let guestDecks = Array(realm.objects(RDesk.self).filter("ownerKey == '' AND deletedAt == nil"))
            claimedAnyDecks = !guestDecks.isEmpty
            for deck in guestDecks {
                // If userId already owns a system deck with the same clientDeckKey, merge cards into it instead of duplicating.
                if !deck.clientDeckKey.isEmpty,
                   let existingUserDeck = realm.objects(RDesk.self)
                    .filter("ownerKey == %@ AND clientDeckKey == %@ AND deletedAt == nil", userId, deck.clientDeckKey).first {
                    var existingByCardId: [String: RCard] = [:]
                    var existingByClientKey: [String: RCard] = [:]
                    for existingCard in existingUserDeck.cards where existingCard.deletedAt == nil {
                        existingByCardId[existingCard.id] = existingCard
                        if !existingCard.clientCardKey.isEmpty {
                            existingByClientKey[existingCard.clientCardKey] = existingCard
                        }
                    }
                    for card in Array(deck.cards) {
                        if card.deletedAt != nil {
                            realm.delete(card)
                            continue
                        }
                        let matched = existingByCardId[card.id]
                            ?? (!card.clientCardKey.isEmpty ? existingByClientKey[card.clientCardKey] : nil)
                        if let surviving = matched {
                            if card.id != surviving.id {
                                remappedCardIds[card.id] = surviving.id
                            }
                            realm.delete(card)
                        } else {
                            card.ownerKey = userId
                            card.updatedAt = timestamp
                            existingUserDeck.cards.append(card)
                            existingByCardId[card.id] = card
                            if !card.clientCardKey.isEmpty {
                                existingByClientKey[card.clientCardKey] = card
                            }
                        }
                    }
                    existingUserDeck.updatedAt = timestamp
                    existingUserDeck.syncStateRaw = DeckSyncState.pending.rawValue
                    realm.enqueueDeckUpsert(ownerKey: userId, entityId: existingUserDeck.id, now: timestamp)
                    realm.delete(deck)
                } else {
                    deck.ownerKey = userId
                    deck.updatedAt = timestamp
                    deck.syncStateRaw = DeckSyncState.pending.rawValue
                    if deck.visibility.isEmpty { deck.visibility = "private" }
                    for card in deck.cards {
                        card.ownerKey = userId
                        card.updatedAt = timestamp
                    }
                    realm.enqueueDeckUpsert(ownerKey: userId, entityId: deck.id, now: timestamp)
                }
            }

            // 2. Review Attempts (recordId PK includes ownerKey, so recreate under userId and delete guest copy).
            let guestAttempts = Array(realm.objects(RReviewAttempt.self).filter("ownerKey == ''"))
            for attempt in guestAttempts {
                let targetRecordId = "\(userId)|\(attempt.attemptId)"
                let resolvedCardId = remappedCardIds[attempt.cardId] ?? attempt.cardId
                if realm.object(ofType: RReviewAttempt.self, forPrimaryKey: targetRecordId) == nil {
                    let copy = RReviewAttempt()
                    copy.recordId = targetRecordId
                    copy.attemptId = attempt.attemptId
                    copy.ownerKey = userId
                    copy.cardId = resolvedCardId
                    copy.contentVersion = attempt.contentVersion
                    copy.result = attempt.result
                    copy.hints.append(objectsIn: Array(attempt.hints))
                    copy.answeredAt = attempt.answeredAt
                    copy.isSyncedToServer = false
                    realm.add(copy)
                    mergedAnyAttempts = true
                }
                realm.delete(attempt)
            }

            // Clear old guest derived FSRS schedules; userId schedules are rebuilt right after.
            let guestStates = realm.objects(RReviewState.self).filter("ownerKey == ''")
            if !guestStates.isEmpty { realm.delete(guestStates) }

            // 3. Card Examples
            let guestExamples = Array(realm.objects(RCardExample.self).filter("ownerKey == ''"))
            for example in guestExamples {
                let resolvedCardId = remappedCardIds[example.cardId] ?? example.cardId
                if example.kind == RCardExample.Kind.custom.rawValue {
                    example.cardId = resolvedCardId
                    example.ownerKey = userId
                } else {
                    let targetId = "\(userId)|\(resolvedCardId)|\(example.serverExampleId)"
                    if let existing = realm.object(ofType: RCardExample.self, forPrimaryKey: targetId) {
                        if example.updatedAt > existing.updatedAt {
                            existing.kind = example.kind
                            existing.japanese = example.japanese
                            existing.reading = example.reading
                            existing.translation = example.translation
                            existing.updatedAt = example.updatedAt
                        }
                    } else {
                        let copy = RCardExample()
                        copy.id = targetId
                        copy.cardId = resolvedCardId
                        copy.ownerKey = userId
                        copy.kind = example.kind
                        copy.serverExampleId = example.serverExampleId
                        copy.japanese = example.japanese
                        copy.reading = example.reading
                        copy.translation = example.translation
                        copy.createdAt = example.createdAt
                        copy.updatedAt = example.updatedAt
                        realm.add(copy)
                    }
                    realm.delete(example)
                }
            }

            // 4. Lesson Progress (monotonic completion: earliest completedAt wins).
            let guestLessons = Array(realm.objects(RLessonProgress.self).filter("ownerKey == ''"))
            for lesson in guestLessons {
                let targetId = "\(userId)|\(lesson.slug)"
                if let existing = realm.object(ofType: RLessonProgress.self, forPrimaryKey: targetId) {
                    if let guestDone = lesson.completedAt {
                        if let existingDone = existing.completedAt {
                            existing.completedAt = min(existingDone, guestDone)
                        } else {
                            existing.completedAt = guestDone
                        }
                    }
                } else {
                    let copy = RLessonProgress()
                    copy.recordId = targetId
                    copy.ownerKey = userId
                    copy.slug = lesson.slug
                    copy.lessonId = lesson.lessonId
                    copy.levelCode = lesson.levelCode
                    copy.sortOrder = lesson.sortOrder
                    copy.contentVersion = lesson.contentVersion
                    copy.activityTotal = lesson.activityTotal
                    copy.answers.append(objectsIn: Array(lesson.answers))
                    copy.startedAt = lesson.startedAt
                    copy.completedAt = lesson.completedAt
                    copy.serverConfirmedAt = lesson.serverConfirmedAt
                    realm.add(copy)
                }
                realm.delete(lesson)
            }
        }

        if mergedAnyAttempts || (claimedAnyDecks && !realm.objects(RReviewAttempt.self).filter("ownerKey == %@", userId).isEmpty) {
            try reviewHistory.rebuildSchedules(ownerKey: userId)
        }

        // Copy Guest Today preferences when the account has not set its own yet.
        if todayPreferences.selectedDeckID(ownerKey: userId) == nil,
           let guestDeckId = todayPreferences.selectedDeckID(ownerKey: "") {
            todayPreferences.setSelectedDeckID(guestDeckId, ownerKey: userId)
        }
        recordSignedInUser(userId)
        didSyncRelay.accept(())
        NotificationCenter.default.post(name: Self.didSyncNotification, object: self)
    }

    func pendingSyncCount(for userId: String) -> Int {
        guard !userId.isEmpty, let realm = realmProvider() else { return 0 }
        let unsyncedOutbox = realm.objects(RSyncOutbox.self)
            .filter("ownerKey == %@", userId).count
        let unsyncedAttempts = realm.objects(RReviewAttempt.self)
            .filter("ownerKey == %@ AND isSyncedToServer == false", userId).count
        return unsyncedOutbox + unsyncedAttempts
    }

    private func retryablePendingCount(for userId: String) -> Int {
        guard !userId.isEmpty, let realm = realmProvider() else { return 0 }
        let retryableOutbox = realm.objects(RSyncOutbox.self)
            .filter("ownerKey == %@ AND isPermanentFailure == false", userId).count
        let unsyncedAttempts = realm.objects(RReviewAttempt.self)
            .filter("ownerKey == %@ AND isSyncedToServer == false", userId).count
        return retryableOutbox + unsyncedAttempts
    }

    /// Best-effort quick push before logout, bounded by `timeout`. Emits the number of pending items still remaining.
    func flushBeforeLogout(timeout: TimeInterval = 3) -> Single<Int> {
        Single.deferred { [weak self] in
            guard let self, let userId = self.currentUserId(), !userId.isEmpty else { return .just(0) }
            let before = self.pendingSyncCount(for: userId)
            guard before > 0 else { return .just(0) }
            let ms = max(100, Int((timeout * 1000).rounded()))
            return self.runSync(force: true)
                .timeout(.milliseconds(ms), scheduler: MainScheduler.instance)
                .map { [weak self] _ in self?.pendingSyncCount(for: userId) ?? 0 }
                .catch { [weak self] _ in .just(self?.pendingSyncCount(for: userId) ?? before) }
        }
    }

    /// Cleans up an account's local copies on logout (Decision 2).
    /// - When `preserveUnsynced == false`: removes ALL records for `userId` (fresh Guest screen; re-downloads on next login).
    /// - When `preserveUnsynced == true` (offline with pending changes): removes synced copies only and keeps dirty decks,
    ///   unsynced attempts, and outbox rows hidden under `ownerKey == userId` so they sync on next sign-in.
    func cleanupAfterLogout(userId: String, preserveUnsynced: Bool) throws {
        resetSessionState()
        guard !userId.isEmpty, let realm = realmProvider() else { return }

        try realm.write {
            // Preserve device metadata so next login detects account switch vs same account.
            let meta = ensureCursor(for: RSyncCursor.deviceMetadataKey, in: realm)
            meta.lastKnownSignedInUserId = userId

            if !preserveUnsynced {
                deleteAllRecords(for: userId, in: realm)
            } else {
                // Keep pending outbox items, dirty decks (and their cards), and unsynced attempts.
                let pendingDeckIds = Set(realm.objects(RSyncOutbox.self)
                    .filter("ownerKey == %@", userId)
                    .map(\.entityId))
                let syncedDecks = Array(realm.objects(RDesk.self)
                    .filter("ownerKey == %@ AND syncStateRaw == %@", userId, DeckSyncState.synced.rawValue)
                    .filter { !pendingDeckIds.contains($0.id) })
                for deck in syncedDecks {
                    let cards = Array(deck.cards)
                    realm.delete(deck)
                    let orphaned = cards.filter { !$0.isInvalidated && $0.assignee.isEmpty }
                    realm.delete(orphaned)
                }
                let syncedAttempts = realm.objects(RReviewAttempt.self)
                    .filter("ownerKey == %@ AND isSyncedToServer == true", userId)
                if !syncedAttempts.isEmpty { realm.delete(syncedAttempts) }

                // Reset derived FSRS states and pull watermarks for `userId` so re-login pulls all previously synced
                // decks and attempts from the beginning and merges them cleanly with the preserved offline mutations.
                let derivedStates = realm.objects(RReviewState.self).filter("ownerKey == %@", userId)
                if !derivedStates.isEmpty { realm.delete(derivedStates) }
                if let cursor = realm.object(ofType: RSyncCursor.self, forPrimaryKey: userId) {
                    realm.delete(cursor)
                }
            }
        }
        mediaMaintenance()
        didSyncRelay.accept(())
        NotificationCenter.default.post(name: Self.didSyncNotification, object: self)
    }

    /// Permanently removes every local record belonging to `userId` after server-confirmed account deletion.
    func purgeAllData(for userId: String) throws {
        resetSessionState()
        guard !userId.isEmpty, let realm = realmProvider() else { return }

        try realm.write {
            deleteAllRecords(for: userId, in: realm)
            if let meta = realm.object(ofType: RSyncCursor.self, forPrimaryKey: RSyncCursor.deviceMetadataKey),
               meta.lastKnownSignedInUserId == userId {
                meta.lastKnownSignedInUserId = nil
            }
        }
        legacyLinks.clear(forAccount: userId)
        mediaMaintenance()
        didSyncRelay.accept(())
        NotificationCenter.default.post(name: Self.didSyncNotification, object: self)
    }

    /// Attaches legacy `DeckAccountLinks` server IDs onto existing local decks once so upgrading users
    /// update their existing server deck instead of publishing a duplicate.
    func reconcileLegacyDeckLinks(for userId: String) {
        guard !userId.isEmpty, let realm = realmProvider() else { return }
        let entries = legacyLinks.allLinks(forAccount: userId)
        guard !entries.isEmpty else { return }

        var reconciledDeviceIds: [String] = []
        try? realm.write {
            for (deviceDeckId, accountDeckId) in entries {
                guard UUID(uuidString: accountDeckId) != nil,
                      let deck = realm.object(ofType: RDesk.self, forPrimaryKey: deviceDeckId),
                      deck.ownerKey == userId else { continue }
                if deck.serverDeckId == nil {
                    deck.serverDeckId = accountDeckId.lowercased()
                    deck.syncStateRaw = DeckSyncState.pending.rawValue
                    realm.enqueueDeckUpsert(ownerKey: userId, entityId: deck.id, now: now())
                }
                reconciledDeviceIds.append(deviceDeckId)
            }
        }
        for id in reconciledDeviceIds {
            legacyLinks.removeLink(forDevice: id, account: userId)
        }
    }

    // MARK: - Private Realm Helpers

    private func ensureCursor(for key: String, in realm: Realm) -> RSyncCursor {
        if let existing = realm.object(ofType: RSyncCursor.self, forPrimaryKey: key) {
            return existing
        }
        let cursor = RSyncCursor()
        cursor.ownerKey = key
        realm.add(cursor)
        return cursor
    }

    private func deleteAllRecords(for userId: String, in realm: Realm) {
        let decks = Array(realm.objects(RDesk.self).filter("ownerKey == %@", userId))
        var cardsToRemove: [RCard] = []
        for deck in decks {
            cardsToRemove.append(contentsOf: deck.cards)
        }
        realm.delete(decks)
        let remainingCards = realm.objects(RCard.self).filter("ownerKey == %@", userId)
        let orphaned = cardsToRemove.filter { !$0.isInvalidated && $0.assignee.isEmpty }
        realm.delete(orphaned)
        if !remainingCards.isEmpty { realm.delete(remainingCards) }

        realm.delete(realm.objects(RReviewAttempt.self).filter("ownerKey == %@", userId))
        realm.delete(realm.objects(RReviewState.self).filter("ownerKey == %@", userId))
        realm.delete(realm.objects(RCardExample.self).filter("ownerKey == %@", userId))
        realm.delete(realm.objects(RLessonProgress.self).filter("ownerKey == %@", userId))
        realm.delete(realm.objects(RSyncOutbox.self).filter("ownerKey == %@", userId))
        if let cursor = realm.object(ofType: RSyncCursor.self, forPrimaryKey: userId) {
            realm.delete(cursor)
        }
    }

    private func deleteOwnerDerivedData(forCards cardIds: [String], ownerKey: String, in realm: Realm) {
        guard !cardIds.isEmpty else { return }
        realm.delete(realm.objects(RCardExample.self).filter("ownerKey == %@ AND cardId IN %@", ownerKey, cardIds))
        realm.delete(realm.objects(RReviewState.self).filter("ownerKey == %@ AND cardId IN %@", ownerKey, cardIds))
    }

    private func resetTransientBackoff(for userId: String) {
        guard let realm = realmProvider() else { return }
        let currentNow = now()
        try? realm.write {
            for item in realm.objects(RSyncOutbox.self).filter("ownerKey == %@ AND isPermanentFailure == false", userId) {
                item.nextRetryAt = currentNow
            }
        }
    }

    private func permanentFailureCount(for userId: String) -> Int {
        guard let realm = realmProvider() else { return 0 }
        return realm.objects(RSyncOutbox.self).filter("ownerKey == %@ AND isPermanentFailure == true", userId).count
    }

    private func firstPermanentFailureMessage(for userId: String) -> String? {
        guard let realm = realmProvider() else { return nil }
        return realm.objects(RSyncOutbox.self)
            .filter("ownerKey == %@ AND isPermanentFailure == true", userId)
            .first?.lastError
    }

    private func updateIdleStatus(for userId: String) {
        guard let realm = realmProvider() else { return }
        if let lastSync = realm.object(ofType: RSyncCursor.self, forPrimaryKey: userId)?.lastSuccessfulSyncAt {
            let pending = pendingSyncCount(for: userId)
            statusRelay.accept(pending > 0 ? .pendingOffline(pending) : .synced(lastSync))
        } else {
            statusRelay.accept(.idle)
        }
    }

    private func isOfflineError(_ error: Error) -> Bool {
        if case LearnerAPIError.offline = error { return true }
        if case LearnerAPIError.interrupted = error { return true }
        return false
    }
}
