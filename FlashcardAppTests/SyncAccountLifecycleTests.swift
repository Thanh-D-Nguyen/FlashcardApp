import RealmSwift
import RxRelay
import RxSwift
import UIKit
import XCTest
@testable import FlashcardApp

/// Tests for P1 sync edge cases (SYNC_DESIGN.md C.4 + Owner Decisions):
/// - Guest auto-merge on first sign-in vs confirmation prompt when switching accounts
/// - Clean logout deleting synced copies vs offline logout warning preserving unsynced changes
/// - Account switching isolation (including system deck primary-key collision safety)
/// - Account deletion purge after server confirmation
final class SyncAccountLifecycleTests: XCTestCase {
    private let userA = "aaaaaaaa-0000-4000-8000-00000000000a"
    private let userB = "bbbbbbbb-0000-4000-8000-00000000000b"
    private let now = Date(timeIntervalSince1970: 1_796_200_000)

    private var realm: Realm!
    private var server: FakeSyncServer!
    private var activeUser: String?
    private var activeToken: String?
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        realm = try Realm(configuration: Realm.Configuration(
            inMemoryIdentifier: "lifecycle-\(UUID().uuidString)", objectTypes: RealmService.storedTypes))
        RealmService.shared.realm = realm
        server = FakeSyncServer(startDate: now)
        activeUser = nil
        activeToken = nil
        suite = "lifecycle-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
    }

    override func tearDownWithError() throws {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        realm = nil
        RealmService.shared.realm = nil
    }

    private func makeCoordinator() -> SyncCoordinator {
        SyncCoordinator(
            api: server,
            realmProvider: { [weak self] in self?.realm },
            reviewHistory: RealmReviewHistoryStore(),
            currentUserId: { [weak self] in self?.activeUser },
            bearerToken: { [weak self] in self?.activeToken },
            authChanges: .empty(),
            onUnauthorized: {},
            todayPreferences: UserDefaultsTodayPreferences(defaults: defaults),
            legacyLinks: DeckAccountLinks(defaults: defaults, accountId: { [weak self] in self?.activeUser }),
            mediaMaintenance: {},
            now: { self.now }
        )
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

    private func makeDesk(id: String = UUID().uuidString.lowercased(), name: String, cardId: String = UUID().uuidString.lowercased(), front: String = "犬", back: String = "chó") -> DeskEntity {
        let desk = DeskEntity()
        desk.id = id
        desk.name = name
        desk.date = now
        let card = CardEntity()
        card.id = cardId
        card.frontText = front
        card.backText = back
        desk.cards = [card]
        return desk
    }

    func test_guestDataAutoMergesOnFirstLoginAndAsksWhenSwitchingToDifferentAccount() throws {
        let guestRepo = DeskManagement(ownerKey: { "" }, now: { self.now })
        try guestRepo.add(makeDesk(name: "Guest Deck 1"))

        let coordinator = makeCoordinator()
        XCTAssertEqual(coordinator.guestMergeDecision(for: userA), .autoMerge, "Fresh device auto-merges Guest into User A")

        try coordinator.mergeGuestData(into: userA)
        XCTAssertEqual(guestRepo.getAll().count, 0, "Guest deck moved to User A")
        let repoA = DeskManagement(ownerKey: { self.userA }, now: { self.now })
        XCTAssertEqual(repoA.getAll().map(\.name), ["Guest Deck 1"])
        XCTAssertEqual(realm.objects(RSyncOutbox.self).filter("ownerKey == %@", userA).count, 1)

        // User A logs out cleanly, then someone creates a new Guest deck, then User B signs in.
        try coordinator.cleanupAfterLogout(userId: userA, preserveUnsynced: false)
        try guestRepo.add(makeDesk(name: "Guest Deck For Shared Device"))

        XCTAssertEqual(coordinator.guestMergeDecision(for: userA), .autoMerge, "Same returning account auto-merges")
        XCTAssertEqual(coordinator.guestMergeDecision(for: userB), .askUser(guestDeckCount: 1),
                       "Different account after User A must ask before merging Guest data")
    }

    func test_cleanLogoutDeletesSyncedCopiesLeavingGuestScreenEmpty() throws {
        activeUser = userA
        activeToken = "tok-a"
        let repoA = DeskManagement(ownerKey: { self.userA }, now: { self.now })
        let cardId = UUID().uuidString.lowercased()
        let deck = makeDesk(name: "Private A", cardId: cardId)
        try repoA.add(deck)
        try RealmReviewHistoryStore().save(
            ReviewAttempt(id: "r/0", cardID: cardId, result: .remembered, hints: [],
                          contentVersion: StudyCard(entity: deck.cards[0]).contentVersion, answeredAt: now),
            ownerKey: userA
        )

        let coordinator = makeCoordinator()
        _ = try runSync(coordinator)
        XCTAssertEqual(coordinator.pendingSyncCount(for: userA), 0)

        try coordinator.cleanupAfterLogout(userId: userA, preserveUnsynced: false)
        XCTAssertEqual(realm.objects(RDesk.self).filter("ownerKey == %@", userA).count, 0)
        XCTAssertEqual(realm.objects(RCard.self).filter("ownerKey == %@", userA).count, 0)
        XCTAssertEqual(realm.objects(RReviewAttempt.self).filter("ownerKey == %@", userA).count, 0)
        XCTAssertEqual(realm.objects(RReviewState.self).filter("ownerKey == %@", userA).count, 0)
        XCTAssertEqual(DeskManagement(ownerKey: { "" }).getAll().count, 0, "Guest sees a clean empty library")
    }

    func test_offlineLogoutPreservesUnsyncedChangesHiddenFromGuestAndOtherAccounts() throws {
        activeUser = userA
        activeToken = "tok-a"
        let repoA = DeskManagement(ownerKey: { self.userA }, now: { self.now })
        let syncedDeck = makeDesk(name: "Synced Deck")
        try repoA.add(syncedDeck)

        let coordinator = makeCoordinator()
        _ = try runSync(coordinator)

        // Go offline and create a brand-new deck for User A.
        server.upsertError = LearnerAPIError.offline
        let dirtyDeck = makeDesk(name: "Offline Draft Deck")
        try repoA.add(dirtyDeck)
        XCTAssertEqual(coordinator.pendingSyncCount(for: userA), 1)

        // Logout with preserveUnsynced = true: synced copy deleted, dirty deck kept under userA only.
        try coordinator.cleanupAfterLogout(userId: userA, preserveUnsynced: true)

        XCTAssertNil(realm.object(ofType: RDesk.self, forPrimaryKey: syncedDeck.id), "Already-synced deck is removed on logout")
        XCTAssertNotNil(realm.object(ofType: RDesk.self, forPrimaryKey: dirtyDeck.id), "Unsynced offline deck is safely retained")
        XCTAssertEqual(DeskManagement(ownerKey: { "" }).getAll().count, 0, "Guest cannot see User A's unsynced deck")
        XCTAssertEqual(DeskManagement(ownerKey: { self.userB }).getAll().count, 0, "User B cannot see User A's unsynced deck")

        // When User A logs back in online, the preserved offline deck syncs automatically!
        server.upsertError = nil
        let report = try runSync(coordinator)
        XCTAssertEqual(report.decksPushed, 1)
        XCTAssertEqual(coordinator.pendingSyncCount(for: userA), 0)
    }

    func test_guestKeptSeparateWithSystemDeckDoesNotCrashWhenUserBPullsSameSystemDeck() throws {
        // Guest owns "dictionary-saved" locally.
        let guestRepo = DeskManagement(ownerKey: { "" }, now: { self.now })
        try guestRepo.add(makeDesk(id: "dictionary-saved", name: "Guest Dict",
                                   cardId: "dict:dictionary-saved:vocabulary:1", front: "犬", back: "chó"))

        // Server holds User B's own "dictionary-saved" with the exact same clientDeckKey and clientCardKey.
        let serverDeckUUID = UUID().uuidString.lowercased()
        let serverCardUUID = UUID().uuidString.lowercased()
        server.decks[serverDeckUUID] = .init(
            id: serverDeckUUID, clientDeckKey: "dictionary-saved", titleVi: "User B Dict", descriptionVi: nil,
            direction: "jp_to_vn", visibility: "private", status: "active", updatedAt: now, deletedAt: nil,
            cards: [.init(deckCardId: serverCardUUID, cardId: UUID().uuidString.lowercased(),
                          clientCardKey: "dict:dictionary-saved:vocabulary:1", position: 0,
                          frontText: "猫", backText: "mèo", reading: "ねこ", note: nil,
                          updatedAt: now, deletedAt: nil)]
        )

        activeUser = userB
        activeToken = "tok-b"
        let coordinator = makeCoordinator()
        // User B chose "Keep separate" (does NOT merge guest). Pull User B's decks!
        let report = try runSync(coordinator)
        XCTAssertEqual(report.decksPulled, 1)

        // Both Guest and User B safely have their own "dictionary-saved" with zero PK collision or data mix!
        XCTAssertEqual(guestRepo.desk(withId: "dictionary-saved")?.name, "Guest Dict")
        XCTAssertEqual(guestRepo.desk(withId: "dictionary-saved")?.cards.first?.frontText, "犬")

        let repoB = DeskManagement(ownerKey: { self.userB }, now: { self.now })
        XCTAssertEqual(repoB.desk(withId: "dictionary-saved")?.name, "User B Dict")
        XCTAssertEqual(repoB.desk(withId: "dictionary-saved")?.cards.first?.frontText, "猫")
    }

    func test_mailLoginPresenterAsksUserToMergeGuestDataWhenSwitchingAccounts() {
        let syncSpy = SyncCoordinatorSpy()
        syncSpy.mergeDecision = .askUser(guestDeckCount: 2)
        let loginInteractor = LoginStub(user: SocialUserEntity(id: userB, displayName: "User B", email: "b@example.com"))
        let loginWireframe = LoginWireframeSpy()

        let presenter = MailLoginPresenter(interactor: loginInteractor, wireframe: loginWireframe, sync: syncSpy)
        presenter.loginWithEmail(email: "b@example.com", password: "secret")

        XCTAssertEqual(loginWireframe.guestMergePrompts.count, 1)
        XCTAssertEqual(loginWireframe.guestMergePrompts.first?.deckCount, 2)
        XCTAssertEqual(loginWireframe.guestMergePrompts.first?.accountLabel, "b@example.com")
        XCTAssertEqual(loginWireframe.showMainCount, 0, "Must wait for learner's choice before navigating")

        // Learner chooses "Merge"
        loginWireframe.lastOnMerge?()
        XCTAssertEqual(syncSpy.mergedIntoUsers, [userB])
        XCTAssertEqual(syncSpy.syncNowCalls, 1)
        XCTAssertEqual(loginWireframe.showMainCount, 1)
    }

    func test_settingPresenterWarnsWhenOfflineWithPendingChangesAndPreservesUnsyncedOnLogout() {
        let syncSpy = SyncCoordinatorSpy()
        syncSpy.pendingCount = 3
        syncSpy.flushRemaining = 3 // Still offline after 3s flush attempt
        let settingInteractor = MockSettingInteractor()
        settingInteractor.currentUser = SocialUserEntity(id: userA, displayName: "User A", email: "a@example.com")
        let settingWireframe = UnsyncedSettingWireframeSpy()

        let presenter = SettingPresenter(interactor: settingInteractor, wireframe: settingWireframe, sync: syncSpy)
        presenter.requestLogout()

        XCTAssertEqual(syncSpy.flushCalls, 1)
        XCTAssertEqual(settingWireframe.unsyncedLogoutWarnings, [3])
        XCTAssertTrue(syncSpy.logoutCleanups.isEmpty)

        settingWireframe.lastUnsyncedConfirm?()
        XCTAssertEqual(syncSpy.logoutCleanups.count, 1)
        XCTAssertEqual(syncSpy.logoutCleanups.first?.userId, userA)
        XCTAssertEqual(syncSpy.logoutCleanups.first?.preserveUnsynced, true)
    }

    func test_settingPresenterPurgesAllLocalDataOnlyAfterServerConfirmedAccountDeletion() {
        let syncSpy = SyncCoordinatorSpy()
        let settingInteractor = MockSettingInteractor()
        settingInteractor.currentUser = SocialUserEntity(id: userA, displayName: "User A", email: "a@example.com")
        settingInteractor.deleteAccountResult = .error(URLError(.notConnectedToInternet))
        let settingWireframe = UnsyncedSettingWireframeSpy()

        let presenter = SettingPresenter(interactor: settingInteractor, wireframe: settingWireframe, sync: syncSpy)
        presenter.requestDeleteAccount()
        settingWireframe.deleteConfirmationHandler?()
        XCTAssertTrue(syncSpy.purgedUsers.isEmpty, "Failed deletion must not delete local data")

        settingInteractor.deleteAccountResult = .just(())
        presenter.requestDeleteAccount()
        settingWireframe.deleteConfirmationHandler?()
        XCTAssertEqual(syncSpy.purgedUsers, [userA], "Confirmed deletion purges all local account records")
    }
}

// MARK: - Test Doubles

final class SyncCoordinatorSpy: SyncCoordinating {
    let statusRelay = BehaviorRelay<SyncStatus>(value: .idle)
    private let syncedRelay = PublishRelay<Void>()
    var didSyncData: Observable<Void> { syncedRelay.asObservable() }

    var pendingCount = 0
    var flushRemaining = 0
    var mergeDecision: GuestMergeDecision = .noGuestData

    private(set) var syncNowCalls = 0
    private(set) var flushCalls = 0
    private(set) var logoutCleanups: [(userId: String, preserveUnsynced: Bool)] = []
    private(set) var purgedUsers: [String] = []
    private(set) var mergedIntoUsers: [String] = []
    private(set) var recordedUsers: [String] = []

    func syncNow() { syncNowCalls += 1 }
    func pendingSyncCount(for userId: String) -> Int { pendingCount }
    func flushBeforeLogout(timeout: TimeInterval) -> Single<Int> { flushCalls += 1; return .just(flushRemaining) }
    func cleanupAfterLogout(userId: String, preserveUnsynced: Bool) throws { logoutCleanups.append((userId, preserveUnsynced)) }
    func purgeAllData(for userId: String) throws { purgedUsers.append(userId) }
    func guestMergeDecision(for userId: String) -> GuestMergeDecision { mergeDecision }
    func mergeGuestData(into userId: String) throws { mergedIntoUsers.append(userId) }
    func recordSignedInUser(_ userId: String) { recordedUsers.append(userId) }
}

private final class LoginStub: MailLoginInteractorInterface {
    let user: SocialUserEntity
    init(user: SocialUserEntity) { self.user = user }
    var isGoogleSignInAvailable: Bool { false }
    func login(email: String, password: String) -> Single<SocialUserEntity> { .just(user) }
    func loginWithGoogle(presenting viewController: UIViewController) -> Single<SocialUserEntity> { .just(user) }
    func loginWithApple(presenting viewController: UIViewController) -> Single<SocialUserEntity> { .just(user) }
}

private final class LoginWireframeSpy: MailLoginWireframeInterface {
    let presentingViewController = UIViewController()
    private(set) var showMainCount = 0
    private(set) var guestMergePrompts: [(deckCount: Int, accountLabel: String)] = []
    var lastOnMerge: (() -> Void)?
    var lastOnKeepSeparate: (() -> Void)?

    func showMain() { showMainCount += 1 }
    func showGuestMergeConfirmation(deckCount: Int, accountLabel: String,
                                    onMerge: @escaping () -> Void, onKeepSeparate: @escaping () -> Void) {
        guestMergePrompts.append((deckCount, accountLabel))
        lastOnMerge = onMerge
        lastOnKeepSeparate = onKeepSeparate
    }
}

private final class UnsyncedSettingWireframeSpy: SettingWireframeInterface {
    var logoutConfirmationHandler: (() -> Void)?
    var deleteConfirmationHandler: (() -> Void)?
    var unsyncedLogoutWarnings: [Int] = []
    var lastUnsyncedConfirm: (() -> Void)?

    func showLogoutConfirmation(onConfirm: @escaping () -> Void) { logoutConfirmationHandler = onConfirm }
    func showUnsyncedLogoutConfirmation(pendingCount: Int, onConfirm: @escaping () -> Void) {
        unsyncedLogoutWarnings.append(pendingCount)
        lastUnsyncedConfirm = onConfirm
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
