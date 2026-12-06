import Alamofire
import RealmSwift
import RxSwift
import UIKit
import XCTest
@testable import FlashcardApp

// MARK: - Shared URLProtocol Stub

private final class UGCURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (Int, Data))?
    static var lastRequest: URLRequest?
    static var lastBody: Data?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lastRequest = request
        Self.lastBody = Self.readBody(of: request)
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (status, data) = try handler(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
                                           headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    private static func readBody(of request: URLRequest) -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 4096)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let count = stream.read(buffer, maxLength: 4096)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

private func makeStubSession() -> Session {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [UGCURLProtocol.self]
    return Session(configuration: config)
}

// MARK: - 1. Apple authorizationCode & Account Deletion Re-Auth Tests

private final class InMemoryAuthTokens: AuthTokenManagerInterface {
    var accessToken: String?
    var userId: String?
    var authProvider: AuthProvider?

    func save(accessToken: String, userId: String) throws {
        try save(accessToken: accessToken, userId: userId, authProvider: nil)
    }

    func save(accessToken: String, userId: String, authProvider: AuthProvider?) throws {
        self.accessToken = accessToken
        self.userId = userId
        self.authProvider = authProvider
    }

    func clear() throws {
        accessToken = nil
        userId = nil
        authProvider = nil
    }
}

private final class SpyAppleAuthAPI: NativeAuthAPIInterface {
    var appleCalls: [(idToken: String, nonce: String, authorizationCode: String?)] = []
    var deleteTokens: [String?] = []
    var logoutTokens: [String?] = []
    var appleResponse: Single<NativeLoginResponse> = .just(NativeLoginResponse(ok: true, token: "fresh-apple-session"))
    var profileResponse: Single<NativeProfile> = .just(NativeProfile(id: "7c2218b4-590b-49b2-8be0-076fd9992135", displayName: "Apple Learner", email: "apple@privaterelay.appleid.com"))
    var deleteResponse: Single<Void> = .just(())

    func login(email: String, password: String) -> Single<NativeLoginResponse> { .error(NativeAuthError.unavailable) }
    func loginWithGoogle(idToken: String) -> Single<NativeLoginResponse> { .error(NativeAuthError.unavailable) }
    func loginWithApple(idToken: String, nonce: String) -> Single<NativeLoginResponse> {
        loginWithApple(idToken: idToken, nonce: nonce, authorizationCode: nil)
    }
    func loginWithApple(idToken: String, nonce: String, authorizationCode: String?) -> Single<NativeLoginResponse> {
        appleCalls.append((idToken, nonce, authorizationCode))
        return appleResponse
    }
    func me(token: @escaping () -> String?) -> Single<NativeProfile> {
        profileResponse
    }
    func logout(token: @escaping () -> String?) -> Single<Void> {
        logoutTokens.append(token())
        return .just(())
    }
    func deleteAccount(token: @escaping () -> String?) -> Single<Void> {
        deleteTokens.append(token())
        return deleteResponse
    }
}

final class AppleDeletionReauthTests: XCTestCase {
    private let userId = "7c2218b4-590b-49b2-8be0-076fd9992135"
    private let otherUserId = "aaaaaaaa-590b-49b2-8be0-076fd9992135"
    private var tokens: InMemoryAuthTokens!
    private var api: SpyAppleAuthAPI!
    private var session: AuthSession!
    private var bag: DisposeBag!

    override func setUp() {
        super.setUp()
        tokens = InMemoryAuthTokens()
        api = SpyAppleAuthAPI()
        session = AuthSession(tokens: tokens, api: api)
        bag = DisposeBag()
        UGCURLProtocol.handler = nil
        UGCURLProtocol.lastRequest = nil
        UGCURLProtocol.lastBody = nil
    }

    func test_loginWithAppleSendsAuthorizationCodeAndPersistsAppleProvider() {
        var user: SocialUserEntity?
        session.loginWithApple(idToken: "id.jwt.token", nonce: "nonce-12345678", authorizationCode: "fresh-auth-code")
            .subscribe(onSuccess: { user = $0 }, onFailure: { XCTFail("\($0)") })
            .disposed(by: bag)

        XCTAssertEqual(user?.id, userId)
        XCTAssertEqual(api.appleCalls.count, 1)
        XCTAssertEqual(api.appleCalls.first?.authorizationCode, "fresh-auth-code")
        XCTAssertEqual(tokens.authProvider, .apple)
        XCTAssertTrue(session.isAppleSignedIn)
    }

    func test_nativeAuthAPISendsAuthorizationCodeAndMaps503DeleteToRevocationUnavailable() throws {
        let nativeAPI = NativeAuthAPI(session: makeStubSession(), baseURL: { "https://kiokoto.com/api" })

        let loginExp = expectation(description: "apple login")
        UGCURLProtocol.handler = { _ in (200, Data(#"{"ok":true,"token":"session-token-1"}"#.utf8)) }
        var loginResp: NativeLoginResponse?
        nativeAPI.loginWithApple(idToken: "id.jwt.1", nonce: "nonce-12345678", authorizationCode: "apple-code-xyz")
            .subscribe(onSuccess: { loginResp = $0; loginExp.fulfill() }, onFailure: { XCTFail("\($0)"); loginExp.fulfill() })
            .disposed(by: bag)
        wait(for: [loginExp], timeout: 2)

        XCTAssertEqual(loginResp?.token, "session-token-1")
        let bodyData = try XCTUnwrap(UGCURLProtocol.lastBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: bodyData) as? [String: String])
        XCTAssertEqual(json["idToken"], "id.jwt.1")
        XCTAssertEqual(json["nonce"], "nonce-12345678")
        XCTAssertEqual(json["authorizationCode"], "apple-code-xyz")

        let deleteExp = expectation(description: "delete 503")
        UGCURLProtocol.handler = { _ in (503, Data(#"{"error":"Apple token revocation temporarily unavailable"}"#.utf8)) }
        var deleteErr: Error?
        nativeAPI.deleteAccount(token: { "session-token-1" })
            .subscribe(onFailure: { deleteErr = $0; deleteExp.fulfill() })
            .disposed(by: bag)
        wait(for: [deleteExp], timeout: 2)

        if case NativeAuthError.appleRevocationUnavailable? = deleteErr {
            XCTAssertFalse((deleteErr as? LocalizedError)?.errorDescription?.isEmpty ?? true)
        } else {
            XCTFail("Expected appleRevocationUnavailable, got \(String(describing: deleteErr))")
        }
    }

    func test_appleAccountDeletionReauthenticatesWithFreshCodeVerifiesSameUserAndDeletes() {
        tokens.accessToken = "existing-session"
        tokens.userId = userId
        tokens.authProvider = .apple

        var deleted = false
        let proof = AppleIDTokenProof(idToken: "fresh.id.jwt", nonce: "fresh-nonce-1234", authorizationCode: "fresh-auth-code-999")
        session.deleteAccount(appleReauthProof: proof)
            .subscribe(onSuccess: { deleted = true }, onFailure: { XCTFail("\($0)") })
            .disposed(by: bag)

        XCTAssertTrue(deleted)
        XCTAssertEqual(api.appleCalls.count, 1)
        XCTAssertEqual(api.appleCalls.first?.authorizationCode, "fresh-auth-code-999")
        XCTAssertEqual(api.deleteTokens, ["fresh-apple-session"])
        XCTAssertNil(session.currentUser)
        XCTAssertNil(tokens.accessToken)
    }

    func test_appleAccountDeletionRejectsMissingAuthorizationCodeWithoutDeleting() {
        tokens.accessToken = "existing-session"
        tokens.userId = userId
        tokens.authProvider = .apple

        var error: Error?
        let proof = AppleIDTokenProof(idToken: "fresh.id.jwt", nonce: "fresh-nonce-1234", authorizationCode: nil)
        session.deleteAccount(appleReauthProof: proof)
            .subscribe(onFailure: { error = $0 })
            .disposed(by: bag)

        if case NativeAuthError.appleCredentialsRejected? = error {} else {
            XCTFail("Expected appleCredentialsRejected, got \(String(describing: error))")
        }
        XCTAssertTrue(api.appleCalls.isEmpty)
        XCTAssertTrue(api.deleteTokens.isEmpty)
        XCTAssertEqual(tokens.accessToken, "existing-session")
    }

    func test_appleAccountDeletionRejectsAccountMismatchAndPreservesSession() {
        tokens.accessToken = "existing-session"
        tokens.userId = userId
        tokens.authProvider = .apple
        api.profileResponse = .just(NativeProfile(id: otherUserId, displayName: "Other User", email: "other@example.com"))

        var error: Error?
        let proof = AppleIDTokenProof(idToken: "fresh.id.jwt", nonce: "fresh-nonce-1234", authorizationCode: "fresh-auth-code")
        session.deleteAccount(appleReauthProof: proof)
            .subscribe(onFailure: { error = $0 })
            .disposed(by: bag)

        if case NativeAuthError.appleReauthAccountMismatch? = error {} else {
            XCTFail("Expected appleReauthAccountMismatch, got \(String(describing: error))")
        }
        XCTAssertTrue(api.deleteTokens.isEmpty, "Must never delete when re-auth returns a different account")
        XCTAssertEqual(api.logoutTokens, ["fresh-apple-session"])
        XCTAssertEqual(tokens.accessToken, "existing-session")
    }
}

// MARK: - 2. SettingPresenter Apple Re-auth & Blocked Authors Row Tests

private final class SpySettingInteractorForUGC: SettingInteractorInterface {
    var currentUser: SocialUserEntity?
    var requiresAppleReauthenticationForDeletion = false
    var receivedProofs: [AppleIDTokenProof?] = []
    var deleteResult: Single<Void> = .just(())

    func getCurrentUser() -> SocialUserEntity? { currentUser }
    func logout() throws {}
    func deleteAccountSession() -> Single<Void> {
        receivedProofs.append(nil)
        return deleteResult
    }
    func deleteAccountSession(appleReauthProof: AppleIDTokenProof?) -> Single<Void> {
        receivedProofs.append(appleReauthProof)
        return deleteResult
    }
    func getAppearance() -> String { "system" }
    func setAppearance(_ value: String) {}
    func getLanguage() -> String { "en" }
    func setLanguage(_ value: String) {}
    func getNotificationEnabled() -> Bool { false }
    func setNotificationEnabled(_ enabled: Bool) {}
    func getReminderHour() -> Int { 20 }
    func setReminderHour(_ hour: Int) {}
    func scheduleDailyReminder(hour: Int, completion: @escaping (Error?) -> Void) { completion(nil) }
    func cancelDailyReminder() {}
    func getNotificationAuthorizationStatus() -> UNAuthorizationStatus { .authorized }
    func setNotificationAuthorizationStatus(_ status: UNAuthorizationStatus) {}
    func requestNotificationPermission(completion: @escaping (Bool) -> Void) { completion(true) }
    func getSoundEnabled() -> Bool { true }
    func setSoundEnabled(_ enabled: Bool) {}
}

private final class SpySettingWireframeForUGC: SettingWireframeInterface {
    var deleteConfirm: (() -> Void)?
    var reauthResult: Single<AppleIDTokenProof> = .error(AppleSignInError.cancelled)
    var reauthCalls = 0
    var cancelledNoticeMessage: String?
    var deletedNoticeMessage: String?
    var errorMessage: String?
    var blockedAuthorsOpened = 0
    var navigatedToWelcome = false

    func showLogoutConfirmation(onConfirm: @escaping () -> Void) {}
    func showDeleteAccountConfirmation(onConfirm: @escaping () -> Void) { deleteConfirm = onConfirm }
    func requestAppleReauthentication() -> Single<AppleIDTokenProof> {
        reauthCalls += 1
        return reauthResult
    }
    func showDeletionCancelledNotice(message: String) { cancelledNoticeMessage = message }
    func navigateToWelcome() { navigatedToWelcome = true }
    func showLogoutNotice(message: String, onDismiss: @escaping () -> Void) {}
    func showAccountDeletedNotice(message: String, onDismiss: @escaping () -> Void) {
        deletedNoticeMessage = message
        onDismiss()
    }
    func showError(message: String) { errorMessage = message }
    func showNotificationDeniedAlert() {}
    func reloadInterfaceForLanguage() {}
    func openSystemSettings() {}
    func showPrivacyPolicy() {}
    func showTermsOfService() {}
    func showContactSupport() {}
    func showAbout() {}
    func showDataExport() {}
    func showBlockedAuthors() { blockedAuthorsOpened += 1 }
}

final class SettingPresenterUGCFollowupTests: XCTestCase {
    func test_appleDeletionCancellationExplainsAndDoesNotDelete() {
        let interactor = SpySettingInteractorForUGC()
        interactor.currentUser = SocialUserEntity(id: "7c2218b4-590b-49b2-8be0-076fd9992135")
        interactor.requiresAppleReauthenticationForDeletion = true
        let wireframe = SpySettingWireframeForUGC()
        wireframe.reauthResult = .error(AppleSignInError.cancelled)
        let presenter = SettingPresenter(interactor: interactor, wireframe: wireframe)
        presenter.viewDidLoad()

        presenter.requestDeleteAccount()
        wireframe.deleteConfirm?()

        XCTAssertEqual(wireframe.reauthCalls, 1)
        XCTAssertTrue(interactor.receivedProofs.isEmpty, "Must not delete when user cancels Apple re-auth")
        XCTAssertNotNil(wireframe.cancelledNoticeMessage)
        XCTAssertNil(wireframe.deletedNoticeMessage)
        XCTAssertFalse(wireframe.navigatedToWelcome)
    }

    func test_appleDeletionSendsFreshProofAndConfirmsRevocation() {
        let interactor = SpySettingInteractorForUGC()
        interactor.currentUser = SocialUserEntity(id: "7c2218b4-590b-49b2-8be0-076fd9992135")
        interactor.requiresAppleReauthenticationForDeletion = true
        let wireframe = SpySettingWireframeForUGC()
        let proof = AppleIDTokenProof(idToken: "id.jwt", nonce: "nonce-12345678", authorizationCode: "fresh-code")
        wireframe.reauthResult = .just(proof)
        let presenter = SettingPresenter(interactor: interactor, wireframe: wireframe)
        presenter.viewDidLoad()

        presenter.requestDeleteAccount()
        wireframe.deleteConfirm?()

        XCTAssertEqual(wireframe.reauthCalls, 1)
        XCTAssertEqual(interactor.receivedProofs, [proof])
        XCTAssertNil(wireframe.cancelledNoticeMessage)
        XCTAssertNotNil(wireframe.deletedNoticeMessage)
        XCTAssertTrue(wireframe.navigatedToWelcome)
    }

    func test_blockedAuthorsRowShownOnlyWhenSignedInAndNavigates() {
        let interactor = SpySettingInteractorForUGC()
        let wireframe = SpySettingWireframeForUGC()
        let presenter = SettingPresenter(interactor: interactor, wireframe: wireframe)
        presenter.viewDidLoad()

        func navIDs() -> [String] {
            presenter.sectionsRelay.value.flatMap(\.items).compactMap {
                if case .navigation(let config) = $0 { return config.id }
                return nil
            }
        }
        XCTAssertFalse(navIDs().contains("blocked_authors"))

        interactor.currentUser = SocialUserEntity(id: "7c2218b4-590b-49b2-8be0-076fd9992135")
        presenter.viewWillAppear()
        XCTAssertTrue(navIDs().contains("blocked_authors"))

        presenter.handleNavigationTap(config: NavigationConfig(id: "blocked_authors", title: "", iconName: ""))
        XCTAssertEqual(wireframe.blockedAuthorsOpened, 1)
    }
}

// MARK: - 3. Publication Filter Rejection 422 & Sync Permanent Failure Tests

final class PublicationFilterRejectionTests: XCTestCase {
    func test_statusErrorMaps422PublicationCodesAndLocalizesInAllLanguages() {
        let rejectedData = Data(#"{"code":"deck_publication_rejected","error":"raw english"}"#.utf8)
        let tooLongData = Data(#"{"code":"deck_publication_too_long","error":"raw english"}"#.utf8)
        let otherData = Data(#"{"error":"no content matches these options"}"#.utf8)

        XCTAssertEqual(BJTLearnerAPI.statusError(422, data: rejectedData), .publicationRejected)
        XCTAssertEqual(BJTLearnerAPI.statusError(422, data: tooLongData), .publicationTooLong)
        XCTAssertEqual(BJTLearnerAPI.statusError(422, data: otherData), .invalidRequest("no content matches these options"))

        defer { AppLocalization.reset() }
        for language in [LanguageOption.english, .vietnamese, .japanese] {
            AppLocalization.activate(language)
            let rejectedMessage = LearnerAPIError.publicationRejected.errorDescription ?? ""
            let tooLongMessage = LearnerAPIError.publicationTooLong.errorDescription ?? ""
            XCTAssertFalse(rejectedMessage.isEmpty)
            XCTAssertFalse(tooLongMessage.isEmpty)
            XCTAssertNotEqual(rejectedMessage, tooLongMessage)
        }
    }

    func test_syncCoordinatorMarks422PublicationRejectionAsImmediatePermanentFailure() throws {
        let realmConfig = Realm.Configuration(inMemoryIdentifier: "ugc-sync-422-\(UUID().uuidString)", objectTypes: RealmService.storedTypes)
        let realm = try Realm(configuration: realmConfig)
        let userId = "7c2218b4-590b-49b2-8be0-076fd9992135"
        let deckId = "11111111-2222-4333-8444-555555555555"

        try realm.write {
            let deck = RDesk()
            deck.id = deckId
            deck.ownerKey = userId
            deck.name = "Public draft"
            deck.visibility = "public"
            deck.syncStateRaw = DeckSyncState.pending.rawValue
            realm.add(deck)
            realm.enqueueDeckUpsert(ownerKey: userId, entityId: deckId, now: Date())
        }

        final class FailingSyncAPI: BJTSyncAPIInterface {
            var upsertError: Error = LearnerAPIError.publicationRejected
            var upsertCalls = 0
            func syncCapabilities() -> Single<BJTReviewSyncCapabilitiesDTO> {
                .just(BJTReviewSyncCapabilitiesDTO(
                    idempotentBatch: true,
                    deckCardIdentity: true,
                    maxItems: 100,
                    maxAgeDays: 90,
                    syncVersion: 2,
                    attemptLogPull: true,
                    deckDeltaSync: true
                ))
            }
            func upsertDeck(deckId: String, payload: BJTSyncDeckUpsertRequest) -> Single<BJTSyncDeckSnapshotDTO> {
                upsertCalls += 1
                return .error(upsertError)
            }
            func pullDeckChanges(cursor: String, limit: Int) -> Single<BJTSyncDeckChangesResponseDTO> {
                .just(BJTSyncDeckChangesResponseDTO(decks: [], nextCursor: "", hasMore: false))
            }
            func pushReviewAttempts(_ items: [BJTSyncReviewAttemptInput]) -> Single<[BJTSyncReviewAttemptResultDTO]> {
                .just([])
            }
            func pullReviewAttempts(afterSeq: Int64, limit: Int) -> Single<BJTSyncReviewAttemptsPullResponseDTO> {
                .just(BJTSyncReviewAttemptsPullResponseDTO(items: [], lastSeq: 0, hasMore: false))
            }
        }

        let suiteName = "ugc-sync-422-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let syncAPI = FailingSyncAPI()
        let coordinator = SyncCoordinator(
            api: syncAPI,
            realmProvider: { try? Realm(configuration: realmConfig) },
            currentUserId: { userId },
            bearerToken: { "valid-token" },
            authChanges: .empty(),
            onUnauthorized: {},
            todayPreferences: UserDefaultsTodayPreferences(defaults: defaults),
            legacyLinks: DeckAccountLinks(defaults: defaults, accountId: { userId }),
            mediaMaintenance: {}
        )

        let exp = expectation(description: "sync completes without retrying 422")
        let bag = DisposeBag()
        coordinator.runSync(force: true)
            .subscribe(onSuccess: { _ in exp.fulfill() }, onFailure: { XCTFail("\($0)"); exp.fulfill() })
            .disposed(by: bag)
        wait(for: [exp], timeout: 3)

        XCTAssertEqual(syncAPI.upsertCalls, 1)
        let outbox = realm.objects(RSyncOutbox.self).first
        XCTAssertEqual(outbox?.isPermanentFailure, true)
        XCTAssertEqual(outbox?.lastError, LearnerAPIError.publicationRejected.errorDescription)
        let deck = realm.object(ofType: RDesk.self, forPrimaryKey: deckId)
        XCTAssertEqual(deck?.syncStateRaw, DeckSyncState.failed.rawValue)
    }

    func test_remoteDeckPresenterSurfaces422FilterRejectionOnShareLinkAndSupportsCardReporting() {
        let deckId = "11111111-2222-4333-8444-555555555555"
        let variantId = "22222222-2222-4333-8444-555555555555"

        final class StubLibraryInteractor: CardLibraryServerInteractorInterface {
            var isSignedIn = true
            var accountId: String? = "7c2218b4-590b-49b2-8be0-076fd9992135"
            var detailResult: Single<ServerDeckDetail>
            var reportedCards: [(cardId: String, deckId: String, reason: String)] = []
            init(detail: ServerDeckDetail) { self.detailResult = .just(detail) }
            func decks() -> Single<[ServerDeck]> { .just([]) }
            func detail(deckId: String) -> Single<ServerDeckDetail> { detailResult }
            func dueCards(limit: Int) -> Single<[DueCard]> { .just([]) }
            func submit(_ rating: ReviewRating, for card: DueCard, elapsed: TimeInterval) -> Single<Void> { .just(()) }
            func distractors(for card: DueCard, count: Int) -> Single<[String]> { .just([]) }
            func archive(deckId: String) -> Single<Void> { .just(()) }
            func report(deckId: String, reason: String) -> Single<Void> { .just(()) }
            func reportCard(cardId: String, deckId: String, reason: String) -> Single<Void> {
                reportedCards.append((cardId, deckId, reason))
                return .just(())
            }
            func blockAuthor(deckId: String) -> Single<Void> { .just(()) }
            func hasDeviceCopy(deckId: String) -> Bool { false }
            func saveToDevice(_ detail: ServerDeckDetail) throws -> DeckImportOutcome { .imported(deckId: detail.deck.id) }
            func copyPictures(of detail: ServerDeckDetail) -> Single<Int> { .just(0) }
        }

        final class StubWireframe: RemoteDeckWireframeInterface {
            var onTermsAccept: (() -> Void)?
            var onCardReport: ((String) -> Void)?
            func showStudy(deckId: String) {}
            func showSignIn(onFinish: @escaping () -> Void) {}
            func confirmArchive(deckName: String, onConfirm: @escaping () -> Void) {}
            func chooseReportReason(onSelect: @escaping (String) -> Void) {}
            func chooseCardReportReason(onSelect: @escaping (String) -> Void) { onCardReport = onSelect }
            func confirmBlockAuthor(onConfirm: @escaping () -> Void) {}
            func leave() {}
            func requestSharingTerms(onAccept: @escaping () -> Void) { onTermsAccept = onAccept }
            func shareLink(_ url: URL) {}
            func confirmStopSharing(onConfirm: @escaping () -> Void) {}
        }

        final class StubView: RemoteDeckViewInterface {
            var last = RemoteDeckState()
            func render(_ state: RemoteDeckState) { last = state }
        }

        final class RejectingShareInteractor: DeckSharingInteractorInterface {
            var isSignedIn = true
            var shareError: Error = LearnerAPIError.publicationRejected
            var receivedTermsAccepted: [Bool] = []
            func shareLink(deckId: String) -> Single<URL> { .error(shareError) }
            func shareLink(deckId: String, termsAccepted: Bool) -> Single<URL> {
                receivedTermsAccepted.append(termsAccepted)
                return .error(shareError)
            }
            func stopSharing(deckId: String) -> Single<Void> { .just(()) }
            func link(from text: String) -> DeckShareLink? { nil }
            func preview(_ link: DeckShareLink) -> Single<BJTSharedDeckPreviewDTO> { .error(LearnerAPIError.notFound) }
            func copyToAccount(_ link: DeckShareLink) -> Single<String> { .error(LearnerAPIError.notFound) }
        }

        // Owned deck -> shareLink rejected with 422 publicationRejected
        let ownedDetail = ServerDeckDetail(
            deck: ServerDeck(id: deckId, title: "Draft", visibility: .private, isOwned: true, cardCount: 1),
            cards: [ServerDeckCard(id: "c1", variantId: variantId, front: "A", back: "B", reading: "")],
            isShared: false
        )
        let ownedServer = StubLibraryInteractor(detail: ownedDetail)
        let ownedWireframe = StubWireframe()
        let ownedView = StubView()
        let sharing = RejectingShareInteractor()
        let ownedPresenter = RemoteDeckPresenter(deckId: deckId, interactor: ownedServer, wireframe: ownedWireframe,
                                                 sharing: sharing, reviewSync: FakeReviewSync(),
                                                 scheduler: CurrentThreadScheduler.instance)
        ownedPresenter.view = ownedView
        ownedPresenter.viewDidLoad()

        ownedPresenter.shareLink()
        ownedWireframe.onTermsAccept?()
        XCTAssertEqual(sharing.receivedTermsAccepted, [true])
        XCTAssertEqual(ownedView.last.notice, LearnerAPIError.publicationRejected.errorDescription)
        XCTAssertFalse(ownedView.last.isShared)

        // Foreign public deck -> reportCard(at: 0) sends variantId + deckId
        let foreignDetail = ServerDeckDetail(
            deck: ServerDeck(id: deckId, title: "Public", visibility: .public, isOwned: false, cardCount: 1),
            cards: [ServerDeckCard(id: "c1", variantId: variantId, front: "A", back: "B", reading: "")],
            isShared: false
        )
        let foreignServer = StubLibraryInteractor(detail: foreignDetail)
        let foreignWireframe = StubWireframe()
        let foreignView = StubView()
        let foreignPresenter = RemoteDeckPresenter(deckId: deckId, interactor: foreignServer, wireframe: foreignWireframe,
                                                   sharing: sharing, reviewSync: FakeReviewSync(),
                                                   scheduler: CurrentThreadScheduler.instance)
        foreignPresenter.view = foreignView
        foreignPresenter.viewDidLoad()

        foreignPresenter.reportCard(at: 0)
        foreignWireframe.onCardReport?("abuse")
        XCTAssertEqual(foreignServer.reportedCards.count, 1)
        XCTAssertEqual(foreignServer.reportedCards.first?.cardId, variantId)
        XCTAssertEqual(foreignServer.reportedCards.first?.deckId, deckId)
        XCTAssertEqual(foreignServer.reportedCards.first?.reason, "abuse")
        XCTAssertNotNil(foreignView.last.notice)
    }
}

// MARK: - 4. Share Preview Auth, Moderation APIs & Presenters Tests

final class SharedDeckModerationTests: XCTestCase {
    private let token = "AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcd"
    private let cardId = "22222222-2222-4222-8222-222222222222"
    private let deckId = "11111111-2222-4333-8444-555555555555"
    private let authorId = "33333333-2222-4333-8444-555555555555"
    private var bag: DisposeBag!

    override func setUp() {
        super.setUp()
        bag = DisposeBag()
        UGCURLProtocol.handler = nil
        UGCURLProtocol.lastRequest = nil
        UGCURLProtocol.lastBody = nil
    }

    func test_sharedDeckPreviewSendsBearerWhenSignedInAndDecodesAuthorAndSampleCardIDs() throws {
        var currentToken: String? = "learner-bearer-123"
        let api = BJTLearnerAPI(session: makeStubSession(), baseURL: { "https://kiokoto.com/api" }, token: { currentToken })
        UGCURLProtocol.handler = { _ in
            (200, Data("""
            {"authorId":"\(self.authorId)","titleVi":"Shared Deck","titleJa":null,"descriptionVi":null,"cardCount":1,"cloneCount":0,"sampleCards":[{"id":"\(self.cardId)","frontText":"犬","reading":"いぬ"}]}
            """.utf8))
        }

        let signedInExp = expectation(description: "signed-in preview")
        var dto: BJTSharedDeckPreviewDTO?
        api.sharedDeckPreview(token: token)
            .subscribe(onSuccess: { dto = $0; signedInExp.fulfill() }, onFailure: { XCTFail("\($0)"); signedInExp.fulfill() })
            .disposed(by: bag)
        wait(for: [signedInExp], timeout: 2)

        XCTAssertEqual(UGCURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization"), "Bearer learner-bearer-123")
        XCTAssertEqual(dto?.authorId, authorId)
        XCTAssertEqual(dto?.sampleCards.first?.id, cardId)

        currentToken = nil
        let guestExp = expectation(description: "guest preview")
        api.sharedDeckPreview(token: token)
            .subscribe(onSuccess: { _ in guestExp.fulfill() }, onFailure: { XCTFail("\($0)"); guestExp.fulfill() })
            .disposed(by: bag)
        wait(for: [guestExp], timeout: 2)
        XCTAssertNil(UGCURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization"))
    }

    func test_newModerationEndpointsSendExactBackendPathsAndPayloads() throws {
        let api = BJTLearnerAPI(session: makeStubSession(), baseURL: { "https://kiokoto.com/api" }, token: { "learner-bearer" })

        // 1. Report shared deck by token
        UGCURLProtocol.handler = { _ in (200, Data(#"{"success":true}"#.utf8)) }
        let e1 = expectation(description: "reportSharedDeck")
        api.reportSharedDeck(token: token, reason: "abuse")
            .subscribe(onSuccess: { e1.fulfill() }, onFailure: { XCTFail("\($0)"); e1.fulfill() })
            .disposed(by: bag)
        wait(for: [e1], timeout: 2)
        XCTAssertEqual(UGCURLProtocol.lastRequest?.url?.path, "/api/public/decks/\(token)/report")
        XCTAssertEqual(try JSONSerialization.jsonObject(with: try XCTUnwrap(UGCURLProtocol.lastBody)) as? [String: String],
                       ["reason": "abuse"])

        // 2. Report card by cardId + shareToken
        let e2 = expectation(description: "reportSharedCard")
        api.reportSharedCard(cardId: cardId, shareToken: token, reason: "spam")
            .subscribe(onSuccess: { e2.fulfill() }, onFailure: { XCTFail("\($0)"); e2.fulfill() })
            .disposed(by: bag)
        wait(for: [e2], timeout: 2)
        XCTAssertEqual(UGCURLProtocol.lastRequest?.url?.path, "/api/flashcards/cards/\(cardId)/report")
        XCTAssertEqual(try JSONSerialization.jsonObject(with: try XCTUnwrap(UGCURLProtocol.lastBody)) as? [String: String],
                       ["reason": "spam", "shareToken": token])

        // 3. Report card by cardId + deckId
        let e3 = expectation(description: "reportCardInDeck")
        api.reportCard(id: cardId, deckId: deckId, reason: "sexual")
            .subscribe(onSuccess: { e3.fulfill() }, onFailure: { XCTFail("\($0)"); e3.fulfill() })
            .disposed(by: bag)
        wait(for: [e3], timeout: 2)
        XCTAssertEqual(UGCURLProtocol.lastRequest?.url?.path, "/api/flashcards/cards/\(cardId)/report")
        XCTAssertEqual(try JSONSerialization.jsonObject(with: try XCTUnwrap(UGCURLProtocol.lastBody)) as? [String: String],
                       ["reason": "sexual", "deckId": deckId])

        // 4. Block shared deck author
        let e4 = expectation(description: "blockSharedDeckAuthor")
        api.blockSharedDeckAuthor(token: token)
            .subscribe(onSuccess: { e4.fulfill() }, onFailure: { XCTFail("\($0)"); e4.fulfill() })
            .disposed(by: bag)
        wait(for: [e4], timeout: 2)
        XCTAssertEqual(UGCURLProtocol.lastRequest?.url?.path, "/api/public/decks/\(token)/block-author")

        // 5. List blocked authors
        UGCURLProtocol.handler = { _ in
            (200, Data("""
            {"blocks":[{"authorId":"\(self.authorId)","displayName":"Spammer","createdAt":"2026-12-06T12:00:00Z"}]}
            """.utf8))
        }
        let e5 = expectation(description: "authorBlocks")
        var blocks: [BJTAuthorBlockDTO] = []
        api.authorBlocks()
            .subscribe(onSuccess: { blocks = $0; e5.fulfill() }, onFailure: { XCTFail("\($0)"); e5.fulfill() })
            .disposed(by: bag)
        wait(for: [e5], timeout: 2)
        XCTAssertEqual(UGCURLProtocol.lastRequest?.url?.path, "/api/flashcards/author-blocks")
        XCTAssertEqual(blocks.count, 1)
        XCTAssertEqual(blocks.first?.authorId, authorId)
        XCTAssertEqual(blocks.first?.displayName, "Spammer")

        // 6. Unblock author (HTTP 204 empty body)
        UGCURLProtocol.handler = { _ in (204, Data()) }
        let e6 = expectation(description: "unblockAuthor")
        api.unblockAuthor(authorId: authorId)
            .subscribe(onSuccess: { e6.fulfill() }, onFailure: { XCTFail("\($0)"); e6.fulfill() })
            .disposed(by: bag)
        wait(for: [e6], timeout: 2)
        XCTAssertEqual(UGCURLProtocol.lastRequest?.httpMethod, "DELETE")
        XCTAssertEqual(UGCURLProtocol.lastRequest?.url?.path, "/api/flashcards/author-blocks/\(authorId)")
    }

    func test_sharedDeckPresenterHandles403BlockedReportDeckReportCardAndBlockAuthor() {
        final class SpySharingInteractor: DeckSharingInteractorInterface {
            var isSignedIn = true
            var previewResult: Single<BJTSharedDeckPreviewDTO> = .error(LearnerAPIError.notFound)
            var copyResult: Single<String> = .just("11111111-2222-4333-8444-555555555555")
            var reportedDeckReasons: [String] = []
            var reportedCards: [(cardId: String, reason: String)] = []
            var blockCalls = 0

            func shareLink(deckId: String) -> Single<URL> { .just(URL(string: "https://kiokoto.com")!) }
            func stopSharing(deckId: String) -> Single<Void> { .just(()) }
            func link(from text: String) -> DeckShareLink? { nil }
            func preview(_ link: DeckShareLink) -> Single<BJTSharedDeckPreviewDTO> { previewResult }
            func copyToAccount(_ link: DeckShareLink) -> Single<String> { copyResult }
            func reportSharedDeck(_ link: DeckShareLink, reason: String) -> Single<Void> {
                reportedDeckReasons.append(reason)
                return .just(())
            }
            func reportSharedCard(cardId: String, in link: DeckShareLink, reason: String) -> Single<Void> {
                reportedCards.append((cardId, reason))
                return .just(())
            }
            func blockSharedDeckAuthor(_ link: DeckShareLink) -> Single<Void> {
                blockCalls += 1
                return .just(())
            }
        }

        final class SpySharedWireframe: SharedDeckWireframeInterface {
            var signInCalls = 0
            var deckReportSelect: ((String) -> Void)?
            var cardReportSelect: ((String) -> Void)?
            var blockConfirm: (() -> Void)?
            func showSignIn(onFinish: @escaping () -> Void) { signInCalls += 1 }
            func showAccountDeck(id: String) {}
            func chooseReportReason(onSelect: @escaping (String) -> Void) { deckReportSelect = onSelect }
            func chooseCardReportReason(onSelect: @escaping (String) -> Void) { cardReportSelect = onSelect }
            func confirmBlockAuthor(onConfirm: @escaping () -> Void) { blockConfirm = onConfirm }
        }

        final class SpyView: SharedDeckViewInterface {
            var last = SharedDeckState()
            func render(_ state: SharedDeckState) { last = state }
        }

        let interactor = SpySharingInteractor()
        let wireframe = SpySharedWireframe()
        let view = SpyView()
        let link = DeckShareLink(token: token)

        // 403 preview -> authorBlocked
        interactor.previewResult = .error(LearnerAPIError.forbidden("deck author blocked"))
        let blockedPresenter = SharedDeckPresenter(link: link, interactor: interactor, wireframe: wireframe,
                                                   scheduler: CurrentThreadScheduler.instance)
        blockedPresenter.view = view
        blockedPresenter.viewDidLoad()
        XCTAssertEqual(view.last.phase, .authorBlocked)

        // Loaded preview with sample card ID -> report deck, report card, block author
        interactor.previewResult = .just(BJTSharedDeckPreviewDTO(
            authorId: authorId, titleVi: "Sample", titleJa: nil, descriptionVi: nil, cardCount: 1, cloneCount: 0,
            sampleCards: [.init(id: cardId, frontText: "犬", reading: "いぬ")]
        ))
        let presenter = SharedDeckPresenter(link: link, interactor: interactor, wireframe: wireframe,
                                            scheduler: CurrentThreadScheduler.instance)
        presenter.view = view
        presenter.viewDidLoad()
        XCTAssertEqual(view.last.phase, .loaded)
        XCTAssertEqual(view.last.sampleItems.first?.id, cardId)

        presenter.reportDeck()
        wireframe.deckReportSelect?("spam")
        XCTAssertEqual(interactor.reportedDeckReasons, ["spam"])
        XCTAssertNotNil(view.last.notice)

        presenter.reportCard(id: cardId)
        wireframe.cardReportSelect?("abuse")
        XCTAssertEqual(interactor.reportedCards.count, 1)
        XCTAssertEqual(interactor.reportedCards.first?.cardId, cardId)
        XCTAssertEqual(interactor.reportedCards.first?.reason, "abuse")

        presenter.blockAuthor()
        wireframe.blockConfirm?()
        XCTAssertEqual(interactor.blockCalls, 1)
        XCTAssertEqual(view.last.phase, .authorBlocked)
    }

    func test_deckSharingInteractorRefusesShareWithoutTermsAcceptance() {
        final class UnusedShareAPI: BJTDeckShareAPIInterface {
            var shareCalls = 0
            func shareDeck(id: String) -> Single<String> { shareCalls += 1; return .just("AbCdEfGhIjKlMnOpQrStUvWxYz0123456789_-abcd") }
            func unshareDeck(id: String) -> Single<Void> { .just(()) }
            func sharedDeckPreview(token: String) -> Single<BJTSharedDeckPreviewDTO> { .error(LearnerAPIError.notFound) }
            func cloneSharedDeck(token: String) -> Single<BJTClonedDeckDTO> { .error(LearnerAPIError.notFound) }
        }

        let api = UnusedShareAPI()
        let interactor = DeckSharingInteractor(
            api: api,
            auth: AuthSession(tokens: InMemoryAuthTokens(), api: SpyAppleAuthAPI()),
            apiBase: { "https://kiokoto.com/api" }
        )

        var error: Error?
        interactor.shareLink(deckId: deckId, termsAccepted: false)
            .subscribe(onFailure: { error = $0 })
            .disposed(by: bag)

        XCTAssertEqual(error as? LearnerAPIError, .termsNotAccepted)
        XCTAssertEqual(api.shareCalls, 0)
    }

    func test_contentTermsViewControllerShowsScreeningDisclosureAndGatesShareConsent() {
        var accepted = false
        let controller = ContentTermsViewController(onAccept: { accepted = true })
        controller.loadViewIfNeeded()

        func allSubviews(of view: UIView) -> [UIView] {
            view.subviews + view.subviews.flatMap { allSubviews(of: $0) }
        }
        let views = allSubviews(of: controller.view)
        let screening = views.first(where: { $0.accessibilityIdentifier == "content_terms_screening_summary" }) as? UILabel
        let accept = views.first(where: { $0.accessibilityIdentifier == "content_terms_accept" }) as? UIButton
        let share = views.first(where: { $0.accessibilityIdentifier == "content_terms_share" }) as? UIButton

        XCTAssertNotNil(screening)
        XCTAssertFalse(screening?.text?.isEmpty ?? true)
        XCTAssertEqual(share?.isEnabled, false, "Share must stay disabled until consent checkbox is selected")

        accept?.sendActions(for: .touchUpInside)
        XCTAssertEqual(share?.isEnabled, true)

        accept?.sendActions(for: .touchUpInside)
        XCTAssertEqual(share?.isEnabled, false)
        XCTAssertFalse(accepted)
    }
}

// MARK: - 5. Settings Blocked Authors Presenter Tests

final class BlockedAuthorsPresenterTests: XCTestCase {
    private let authorA = "33333333-2222-4333-8444-555555555555"
    private let authorB = "44444444-2222-4333-8444-555555555555"

    func test_loadsBlockedAuthorsAndUnblocksAfterConfirmation() {
        final class SpyInteractor: AuthorBlocksInteractorInterface {
            var listResult: Single<[BlockedAuthor]> = .just([])
            var unblockResult: Single<Void> = .just(())
            var unblockedIds: [String] = []
            func listBlockedAuthors() -> Single<[BlockedAuthor]> { listResult }
            func unblock(authorId: String) -> Single<Void> {
                unblockedIds.append(authorId)
                return unblockResult
            }
        }

        final class SpyWireframe: BlockedAuthorsWireframeInterface {
            var confirmedName: String?
            var onConfirm: (() -> Void)?
            func confirmUnblock(authorName: String, onConfirm: @escaping () -> Void) {
                confirmedName = authorName
                self.onConfirm = onConfirm
            }
        }

        final class SpyView: BlockedAuthorsViewInterface {
            var last = BlockedAuthorsState()
            func render(_ state: BlockedAuthorsState) { last = state }
        }

        let interactor = SpyInteractor()
        interactor.listResult = .just([
            BlockedAuthor(id: authorA, displayName: "Alice", blockedAt: Date()),
            BlockedAuthor(id: authorB, displayName: "", blockedAt: nil)
        ])
        let wireframe = SpyWireframe()
        let view = SpyView()
        let presenter = BlockedAuthorsPresenter(interactor: interactor, wireframe: wireframe,
                                                scheduler: CurrentThreadScheduler.instance)
        presenter.view = view
        presenter.viewDidLoad()

        guard case .loaded(let initial) = view.last.phase else {
            return XCTFail("Expected loaded state")
        }
        XCTAssertEqual(initial.map(\.id), [authorA, authorB])

        presenter.requestUnblock(authorId: authorA)
        XCTAssertEqual(wireframe.confirmedName, "Alice")
        XCTAssertTrue(interactor.unblockedIds.isEmpty)
        wireframe.onConfirm?()

        XCTAssertEqual(interactor.unblockedIds, [authorA])
        if case .loaded(let remaining) = view.last.phase {
            XCTAssertEqual(remaining.map(\.id), [authorB])
        } else {
            XCTFail("Expected loaded state with remaining author")
        }
        XCTAssertNotNil(view.last.notice)
    }

    func test_unblockFailurePreservesRowAndSurfacesError() {
        final class FailingInteractor: AuthorBlocksInteractorInterface {
            let author: BlockedAuthor
            init(author: BlockedAuthor) { self.author = author }
            func listBlockedAuthors() -> Single<[BlockedAuthor]> { .just([author]) }
            func unblock(authorId: String) -> Single<Void> { .error(LearnerAPIError.offline) }
        }

        final class AutoConfirmWireframe: BlockedAuthorsWireframeInterface {
            func confirmUnblock(authorName: String, onConfirm: @escaping () -> Void) { onConfirm() }
        }

        final class SpyView: BlockedAuthorsViewInterface {
            var last = BlockedAuthorsState()
            func render(_ state: BlockedAuthorsState) { last = state }
        }

        let author = BlockedAuthor(id: authorA, displayName: "Alice", blockedAt: nil)
        let view = SpyView()
        let presenter = BlockedAuthorsPresenter(interactor: FailingInteractor(author: author), wireframe: AutoConfirmWireframe(),
                                                scheduler: CurrentThreadScheduler.instance)
        presenter.view = view
        presenter.viewDidLoad()
        presenter.requestUnblock(authorId: authorA)

        if case .loaded(let remaining) = view.last.phase {
            XCTAssertEqual(remaining, [author])
        } else {
            XCTFail("Expected author to remain in list on failure")
        }
        XCTAssertEqual(view.last.notice, LearnerAPIError.offline.errorDescription)
        XCTAssertNil(view.last.unblockingAuthorId)
    }
}
