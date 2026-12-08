import Alamofire
import Foundation
import RxSwift

/// A share link of a deck, as the website builds it: `https://kiokoto.com/{locale}/decks/shared/{token}`, or the website's own
/// `…/flashcards?cloneToken={token}`. The token is 32 random bytes in base64url (43 characters, production 2026-11-11); it is a
/// capability: anyone holding it can preview and copy the deck until the owner stops sharing. It is never logged or stored by the app.
struct DeckShareLink: Equatable {
    let token: String

    static func isValid(token: String) -> Bool {
        (32...64).contains(token.count) && token.unicodeScalars.allSatisfy {
            ("A"..."Z").contains($0) || ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" || $0 == "_"
        }
    }

    /// Reads what the learner pasted: a link of `webHost` (or its `www.`), or the bare token. Any other host is refused so a
    /// look-alike link cannot pass for a Kiokoto deck.
    static func parse(_ text: String, webHost: String) -> DeckShareLink? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if isValid(token: trimmed) { return DeckShareLink(token: trimmed) }
        guard let components = URLComponents(string: trimmed), let scheme = components.scheme?.lowercased(),
              ["https", "http"].contains(scheme), let host = components.host?.lowercased(),
              host == webHost.lowercased() || host == "www." + webHost.lowercased() else { return nil }
        // Segments as sent (an encoded "/" stays inside its segment), and the token must be the last one.
        let parts = components.percentEncodedPath.split(separator: "/").map(String.init)
        if let index = parts.firstIndex(of: "shared"), index > 0, parts[index - 1] == "decks", index + 2 == parts.count,
           let token = parts[index + 1].removingPercentEncoding, isValid(token: token) {
            return DeckShareLink(token: token)
        }
        if let token = components.queryItems?.first(where: { $0.name == "cloneToken" })?.value, isValid(token: token) {
            return DeckShareLink(token: token)
        }
        return nil
    }

    static func universalLink(_ url: URL) -> DeckShareLink? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "https", components.host?.lowercased() == "kiokoto.com",
              components.user == nil, components.password == nil, components.port == nil,
              components.query == nil, components.fragment == nil else { return nil }
        let parts = components.percentEncodedPath.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 5, parts[0].isEmpty, ["vi", "en", "ja"].contains(String(parts[1])),
              parts[2] == "decks", parts[3] == "shared", isValid(token: String(parts[4])) else { return nil }
        return DeckShareLink(token: String(parts[4]))
    }

    /// The website's page for this link, which also works for someone without the app.
    func url(webOrigin: URL, localeCode: String) -> URL? {
        var components = URLComponents(url: webOrigin, resolvingAgainstBaseURL: false)
        components?.path = "/\(localeCode)/decks/shared/\(token)"
        components?.query = nil
        return components?.url
    }

    /// The website's origin for the API in use: the API base without its path (`https://kiokoto.com/api` → `https://kiokoto.com`).
    static func webOrigin(apiBase: String) -> URL? {
        guard var components = URLComponents(string: apiBase), components.host != nil else { return nil }
        components.path = ""
        components.query = nil
        components.fragment = nil
        return components.url
    }
}

/// `GET /api/public/decks/{token}`: public preview fields, optional `authorId` when authenticated, and up to 5 sample cards.
struct BJTSharedDeckPreviewDTO: Decodable, Equatable {
    struct Sample: Decodable, Equatable {
        let id: String?
        let frontText: String
        let reading: String?

        init(id: String? = nil, frontText: String, reading: String?) {
            self.id = id
            self.frontText = frontText
            self.reading = reading
        }
    }

    let authorId: String?
    let titleVi: String
    let titleJa: String?
    let descriptionVi: String?
    let cardCount: Int
    let cloneCount: Int?
    let sampleCards: [Sample]

    init(authorId: String? = nil, titleVi: String, titleJa: String?, descriptionVi: String?,
         cardCount: Int, cloneCount: Int?, sampleCards: [Sample]) {
        self.authorId = authorId
        self.titleVi = titleVi
        self.titleJa = titleJa
        self.descriptionVi = descriptionVi
        self.cardCount = cardCount
        self.cloneCount = cloneCount
        self.sampleCards = sampleCards
    }
}

/// `POST /api/flashcards/decks/clone/{token}` → 201 with the new deck (production also sends `visibility:""` and `_count.cards:0`
/// for it, so only the id and title are read).
struct BJTClonedDeckDTO: Decodable, Equatable {
    let id: String
    let titleVi: String
}

protocol BJTDeckShareAPIInterface: AnyObject {
    /// Returns the deck's share token, creating one the first time. Repeating it returns the same token (verified on production).
    func shareDeck(id: String) -> Single<String>
    /// Revokes the token: the link stops working for everyone.
    func unshareDeck(id: String) -> Single<Void>
    /// Preview of a shared link; sends the learner bearer when signed in so saved author blocks are enforced.
    func sharedDeckPreview(token: String) -> Single<BJTSharedDeckPreviewDTO>
    /// Copies the deck into the account. NOT idempotent: each call creates another copy, so it is sent once per learner action.
    func cloneSharedDeck(token: String) -> Single<BJTClonedDeckDTO>
    /// Reports a deck reached via share link (`POST /api/public/decks/{token}/report`).
    func reportSharedDeck(token: String, reason: String) -> Single<Void>
    /// Reports a card variant reached via share link (`POST /api/flashcards/cards/{cardId}/report` with `shareToken`).
    func reportSharedCard(cardId: String, shareToken: String, reason: String) -> Single<Void>
    /// Blocks the author of a shared deck (`POST /api/public/decks/{token}/block-author`).
    func blockSharedDeckAuthor(token: String) -> Single<Void>
}

extension BJTDeckShareAPIInterface {
    func reportSharedDeck(token: String, reason: String) -> Single<Void> { .error(LearnerAPIError.serviceUnavailable(nil)) }
    func reportSharedCard(cardId: String, shareToken: String, reason: String) -> Single<Void> { .error(LearnerAPIError.serviceUnavailable(nil)) }
    func blockSharedDeckAuthor(token: String) -> Single<Void> { .error(LearnerAPIError.serviceUnavailable(nil)) }
}

extension BJTLearnerAPI: BJTDeckShareAPIInterface {
    private struct NoBody: Encodable {}
    private struct ShareResponse: Decodable { let shareToken: String }
    private struct UnshareResponse: Decodable { let unshared: Bool }
    private struct SharedReportBody: Encodable { let reason: String }
    private struct SharedCardReportBody: Encodable { let reason: String; let shareToken: String }
    private struct SharedModerationAck: Decodable { let success: Bool }

    func shareDeck(id: String) -> Single<String> {
        guard UUID(uuidString: id) != nil else { return .error(LearnerAPIError.invalidRequest(nil)) }
        let response: Single<ShareResponse> = perform(["flashcards", "decks", id, "share"], method: .post, body: NoBody())
        return response.map { answer in
            guard DeckShareLink.isValid(token: answer.shareToken) else { throw LearnerAPIError.invalidResponse }
            return answer.shareToken
        }
    }

    func unshareDeck(id: String) -> Single<Void> {
        guard UUID(uuidString: id) != nil else { return .error(LearnerAPIError.invalidRequest(nil)) }
        let response: Single<UnshareResponse> = perform(["flashcards", "decks", id, "share"], method: .delete, body: Optional<NoBody>.none)
        return response.map { guard $0.unshared else { throw LearnerAPIError.invalidResponse } }
    }

    func sharedDeckPreview(token: String) -> Single<BJTSharedDeckPreviewDTO> {
        guard DeckShareLink.isValid(token: token) else { return .error(LearnerAPIError.invalidRequest(nil)) }
        return performOptionalAuth(["public", "decks", token], method: .get)
    }

    func cloneSharedDeck(token: String) -> Single<BJTClonedDeckDTO> {
        guard DeckShareLink.isValid(token: token) else { return .error(LearnerAPIError.invalidRequest(nil)) }
        let response: Single<BJTClonedDeckDTO> = perform(["flashcards", "decks", "clone", token], method: .post, body: NoBody())
        return response.map { deck in
            guard UUID(uuidString: deck.id) != nil else { throw LearnerAPIError.invalidResponse }
            return deck
        }
    }

    func reportSharedDeck(token: String, reason: String) -> Single<Void> {
        guard DeckShareLink.isValid(token: token), ["spam", "abuse", "sexual", "other"].contains(reason) else {
            return .error(LearnerAPIError.invalidRequest(nil))
        }
        let response: Single<SharedModerationAck> = perform(["public", "decks", token, "report"], method: .post, body: SharedReportBody(reason: reason))
        return response.map { ack in guard ack.success else { throw LearnerAPIError.invalidResponse } }
    }

    func reportSharedCard(cardId: String, shareToken: String, reason: String) -> Single<Void> {
        guard UUID(uuidString: cardId) != nil, DeckShareLink.isValid(token: shareToken),
              ["spam", "abuse", "sexual", "other"].contains(reason) else {
            return .error(LearnerAPIError.invalidRequest(nil))
        }
        let response: Single<SharedModerationAck> = perform(["flashcards", "cards", cardId, "report"], method: .post,
                                                            body: SharedCardReportBody(reason: reason, shareToken: shareToken))
        return response.map { ack in guard ack.success else { throw LearnerAPIError.invalidResponse } }
    }

    func blockSharedDeckAuthor(token: String) -> Single<Void> {
        guard DeckShareLink.isValid(token: token) else { return .error(LearnerAPIError.invalidRequest(nil)) }
        let response: Single<SharedModerationAck> = perform(["public", "decks", token, "block-author"], method: .post, body: Optional<NoBody>.none)
        return response.map { ack in guard ack.success else { throw LearnerAPIError.invalidResponse } }
    }
}

/// Preview request client for shared deck links (optionally sending the learner bearer to enforce saved author blocks).
final class BJTPublicDeckAPI {
    static let shared = BJTPublicDeckAPI()
    private let session: Session
    private let baseURL: () -> String

    init(session: Session? = nil, baseURL: @escaping () -> String = { EnvironmentConfig.baseUrl() }) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        self.session = session ?? Session(configuration: configuration)
        self.baseURL = baseURL
    }

    func preview(token: String, bearerToken: String? = nil) -> Single<BJTSharedDeckPreviewDTO> {
        guard DeckShareLink.isValid(token: token) else { return .error(LearnerAPIError.invalidRequest(nil)) }
        return Single.create { [self] observer in
            guard let base = URL(string: baseURL()), let scheme = base.scheme, ["https", "http"].contains(scheme), base.host != nil else {
                observer(.failure(LearnerAPIError.server(0)))
                return Disposables.create()
            }
            var headers: HTTPHeaders = ["Accept": "application/json"]
            if let bearerToken, NativeAuthAPI.isValidToken(bearerToken) {
                headers.add(.authorization(bearerToken: bearerToken))
            }
            let url = ["public", "decks", token].reduce(base) { $0.appendingPathComponent($1) }
            let request = session.request(url, method: .get, headers: headers, requestModifier: { $0.timeoutInterval = 30 })
            request.responseData { response in observer(BJTLearnerAPI.result(of: response)) }
            return Disposables.create { request.cancel() }
        }
    }
}
