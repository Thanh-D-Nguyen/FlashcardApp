import Foundation
import RxSwift
import RxRelay

/// What logging out achieved on the server. The local session is always gone by the time this is delivered.
enum LogoutResult: Equatable {
    /// The server ended the session, or already refused the token (expired or revoked earlier).
    case revoked
    /// The server could not be reached or failed, so the session may stay valid there until it expires.
    case remoteUnconfirmed
}

final class AuthSession {
    static let shared = AuthSession()

    private let tokens: AuthTokenManagerInterface
    private let api: NativeAuthAPIInterface
    private let lock = NSRecursiveLock()
    private var generation = UUID()
    private var profile: SocialUserEntity?
    private var storedProvider: AuthProvider?
    private var isSignedOut = false
    private let changes = PublishRelay<Void>()

    var authStateChanges: Observable<Void> { changes.asObservable() }

    var currentUser: SocialUserEntity? {
        lock.lock()
        defer { lock.unlock() }
        guard !isSignedOut, let token = tokens.accessToken, NativeAuthAPI.isValidToken(token),
              let id = tokens.userId, UUID(uuidString: id) != nil else { return nil }
        return profile ?? SocialUserEntity(id: id)
    }

    /// The opaque session token for an authenticated request; nil once signed out or if the stored value is malformed.
    /// Read it when the request starts and again when it finishes to detect a logout or account change in between.
    var bearerToken: String? {
        lock.lock()
        defer { lock.unlock() }
        guard !isSignedOut, let token = tokens.accessToken, NativeAuthAPI.isValidToken(token) else { return nil }
        return token
    }

    var currentAuthProvider: AuthProvider? {
        lock.lock()
        defer { lock.unlock() }
        guard !isSignedOut, let token = tokens.accessToken, NativeAuthAPI.isValidToken(token) else { return nil }
        return storedProvider ?? tokens.authProvider
    }

    var isAppleSignedIn: Bool {
        if let provider = currentAuthProvider {
            return provider == .apple
        }
        if let email = currentUser?.email?.lowercased(), email.hasSuffix("@privaterelay.appleid.com") {
            return true
        }
        return false
    }

    init(tokens: AuthTokenManagerInterface = KeychainAuthTokenManager.shared,
         api: NativeAuthAPIInterface = NativeAuthAPI()) {
        self.tokens = tokens
        self.api = api
    }

    func login(email: String, password: String) -> Single<SocialUserEntity> {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard email.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, options: .regularExpression) != nil,
              !password.isEmpty, password.utf8.count <= 1024 else { return .error(NativeAuthError.invalidInput) }
        return signIn(provider: .email) { [api] in api.login(email: email, password: password) }
    }

    /// Exchanges a Google ID token for the website's own session. The Google token is used for this one request and is
    /// never stored: the session that is kept (Keychain, bearer header, profile) is the application token only.
    func loginWithGoogle(idToken: String) -> Single<SocialUserEntity> {
        // The server accepts 1...4000 bytes of a compact JWS; anything else cannot be a Google ID token.
        guard !idToken.isEmpty, idToken.utf8.count <= 4000, NativeAuthAPI.isValidToken(idToken) else {
            return .error(NativeAuthError.googleCredentialsRejected)
        }
        return signIn(provider: .google) { [api] in api.loginWithGoogle(idToken: idToken) }
    }

    func loginWithApple(idToken: String, nonce: String, authorizationCode: String? = nil) -> Single<SocialUserEntity> {
        guard !idToken.isEmpty, idToken.utf8.count <= 4000, NativeAuthAPI.isValidToken(idToken),
              (8...256).contains(nonce.utf8.count), NativeAuthAPI.isValidToken(nonce) else {
            return .error(NativeAuthError.appleCredentialsRejected)
        }
        let validatedCode: String?
        if let authorizationCode {
            guard !authorizationCode.isEmpty, authorizationCode.utf8.count <= 2048,
                  NativeAuthAPI.isValidToken(authorizationCode) else {
                return .error(NativeAuthError.appleCredentialsRejected)
            }
            validatedCode = authorizationCode
        } else {
            validatedCode = nil
        }
        return signIn(provider: .apple) { [api] in
            api.loginWithApple(idToken: idToken, nonce: nonce, authorizationCode: validatedCode)
        }
    }

    /// Shared tail of every sign-in method: exchange credentials for an application token, confirm it with the profile,
    /// and only then persist it. A newer attempt, `clear()` or disposal invalidates the attempt (`generation`).
    private func signIn(provider: AuthProvider, _ exchange: @escaping () -> Single<NativeLoginResponse>) -> Single<SocialUserEntity> {
        Single.create { [self] observer in
            lock.lock()
            let attempt = UUID()
            generation = attempt
            lock.unlock()

            let request = exchange()
                .flatMap { [self] response -> Single<(NativeProfile, String)> in
                    guard isCurrent(attempt) else { return .error(NativeAuthError.staleSession) }
                    guard response.ok, NativeAuthAPI.isValidToken(response.token) else {
                        return .error(NativeAuthError.invalidResponse)
                    }
                    return api.me(token: { response.token }).map { ($0, response.token) }
                }
                .subscribe(onSuccess: { [self] accountProfile, token in
                    lock.lock()
                    defer { lock.unlock() }
                    do {
                        guard generation == attempt else { throw NativeAuthError.staleSession }
                        let user = try self.user(from: accountProfile)
                        do { try tokens.save(accessToken: token, userId: accountProfile.id, authProvider: provider) }
                        catch {
                            try? clear()
                            throw NativeAuthError.storageFailed
                        }
                        profile = user
                        storedProvider = provider
                        isSignedOut = false
                        changes.accept(())
                        observer(.success(user))
                    } catch { observer(.failure(error)) }
                }, onFailure: { observer(.failure($0)) })
            return Disposables.create { [self] in
                lock.lock()
                if generation == attempt { generation = UUID() }
                lock.unlock()
                request.dispose()
            }
        }
    }

    func refresh() -> Single<Void> {
        Single.deferred { [self] in
            lock.lock()
            let attempt = generation
            let token = isSignedOut ? nil : tokens.accessToken
            lock.unlock()
            guard token != nil else { return .just(()) }
            return api.me(token: { [self] in
                lock.lock()
                defer { lock.unlock() }
                return generation == attempt ? tokens.accessToken : nil
            }).map { [self] accountProfile in
                lock.lock()
                defer { lock.unlock() }
                guard generation == attempt else { throw NativeAuthError.staleSession }
                let user = try self.user(from: accountProfile)
                guard user.id == tokens.userId else { throw NativeAuthError.invalidResponse }
                profile = user
                changes.accept(())
                return ()
            }.catch { [self] error in
                lock.lock()
                defer { lock.unlock() }
                if generation == attempt, case NativeAuthError.unauthorized = error { try clear() }
                return .error(error)
            }
        }
    }

    /// Clears the local session first, then asks the server to end it. Only a local storage failure is an error:
    /// the server outcome is reported as a `LogoutResult` because the user is signed out on this device either way.
    func logout() -> Single<LogoutResult> {
        Single.deferred { [self] in
            lock.lock()
            defer { lock.unlock() }
            let token = tokens.accessToken
            let storageError: Error?
            do { try clear(); storageError = nil }
            catch { storageError = error }
            let request = token.map { token in api.logout(token: { token }) } ?? .just(())
            return request.map { LogoutResult.revoked }
                .catch { error in
                    if case NativeAuthError.unauthorized = error { return .just(.revoked) }
                    return .just(.remoteUnconfirmed)
                }
                .map { result in
                    if let storageError { throw storageError }
                    return result
                }
        }
    }

    /// Preserve the local account on request failure; only clear it after server confirmation.
    func deleteAccount() -> Single<Void> {
        deleteAccount(appleReauthProof: nil)
    }

    /// Deletes the signed-in account. When `appleReauthProof` is provided, sends the fresh Apple `authorizationCode`
    /// to `/auth/apple` first so the backend captures and encrypts a refresh token, confirms the re-authenticated
    /// account matches the signed-in user, and then invokes `/auth/delete` to revoke Apple access and erase the account.
    func deleteAccount(appleReauthProof: AppleIDTokenProof?) -> Single<Void> {
        Single.deferred { [self] in
            lock.lock()
            let attempt = generation
            let token = isSignedOut ? nil : tokens.accessToken
            let expectedUserId = isSignedOut ? nil : tokens.userId
            lock.unlock()
            guard let token, NativeAuthAPI.isValidToken(token) else {
                return .error(NativeAuthError.unauthorized)
            }
            guard let proof = appleReauthProof else {
                return api.deleteAccount(token: { token }).map { [self] in
                    try finishAccountDeletion(attempt: attempt, expectedToken: token)
                }
            }
            guard let expectedUserId, UUID(uuidString: expectedUserId) != nil else {
                return .error(NativeAuthError.unauthorized)
            }
            guard !proof.idToken.isEmpty, proof.idToken.utf8.count <= 4000, NativeAuthAPI.isValidToken(proof.idToken),
                  (8...256).contains(proof.nonce.utf8.count), NativeAuthAPI.isValidToken(proof.nonce),
                  let code = proof.authorizationCode, !code.isEmpty, code.utf8.count <= 2048,
                  NativeAuthAPI.isValidToken(code) else {
                return .error(NativeAuthError.appleCredentialsRejected)
            }
            return api.loginWithApple(idToken: proof.idToken, nonce: proof.nonce, authorizationCode: code)
                .flatMap { [self] response -> Single<String> in
                    guard isCurrent(attempt) else { return .error(NativeAuthError.staleSession) }
                    guard response.ok, NativeAuthAPI.isValidToken(response.token) else {
                        return .error(NativeAuthError.invalidResponse)
                    }
                    let freshToken = response.token
                    return api.me(token: { freshToken }).flatMap { [self] accountProfile in
                        guard isCurrent(attempt) else { return .error(NativeAuthError.staleSession) }
                        guard accountProfile.id == expectedUserId else {
                            // Never delete a different Apple account if re-authentication returned another user.
                            _ = api.logout(token: { freshToken }).subscribe()
                            return .error(NativeAuthError.appleReauthAccountMismatch)
                        }
                        return .just(freshToken)
                    }
                }
                .flatMap { [self] freshToken in
                    guard isCurrent(attempt) else { return .error(NativeAuthError.staleSession) }
                    return api.deleteAccount(token: { freshToken })
                }
                .map { [self] in
                    try finishAccountDeletion(attempt: attempt, expectedToken: token)
                }
        }
    }

    private func finishAccountDeletion(attempt: UUID, expectedToken: String) throws {
        lock.lock()
        defer { lock.unlock() }
        guard generation == attempt, tokens.accessToken == expectedToken, !isSignedOut else {
            throw NativeAuthError.staleSession
        }
        try clear()
    }

    func clear() throws {
        lock.lock()
        defer { lock.unlock() }
        generation = UUID()
        profile = nil
        storedProvider = nil
        isSignedOut = true
        defer { changes.accept(()) }
        do { try tokens.clear() }
        catch { throw NativeAuthError.storageFailed }
    }

    private func isCurrent(_ attempt: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return generation == attempt
    }

    private func user(from profile: NativeProfile) throws -> SocialUserEntity {
        guard UUID(uuidString: profile.id) != nil, !profile.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw NativeAuthError.invalidResponse
        }
        return SocialUserEntity(id: profile.id, displayName: profile.displayName, email: profile.email)
    }
}
