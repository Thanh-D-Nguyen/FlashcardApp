import Foundation
import RxSwift

/// Sharing the learner's own account deck by link, and copying a deck someone shared. The token is passed around only in memory.
protocol DeckSharingInteractorInterface: AnyObject {
    var isSignedIn: Bool { get }
    /// The website link of the learner's deck (the same link every time until sharing is stopped).
    func shareLink(deckId: String) -> Single<URL>
    /// Shares the learner's deck only when the learner explicitly accepted the Terms of Use in this flow.
    func shareLink(deckId: String, termsAccepted: Bool) -> Single<URL>
    func stopSharing(deckId: String) -> Single<Void>
    /// A pasted link or token, or `nil` when it is not a share link of this app's website.
    func link(from text: String) -> DeckShareLink?
    func preview(_ link: DeckShareLink) -> Single<BJTSharedDeckPreviewDTO>
    /// Copies the shared deck into the account; never call it twice for one tap. Emits the new deck's id.
    func copyToAccount(_ link: DeckShareLink) -> Single<String>
    /// Reports a deck reached via its share link.
    func reportSharedDeck(_ link: DeckShareLink, reason: String) -> Single<Void>
    /// Reports one card variant inside a deck reached via its share link.
    func reportSharedCard(cardId: String, in link: DeckShareLink, reason: String) -> Single<Void>
    /// Blocks the author of a deck reached via its share link.
    func blockSharedDeckAuthor(_ link: DeckShareLink) -> Single<Void>
}

extension DeckSharingInteractorInterface {
    func shareLink(deckId: String, termsAccepted: Bool) -> Single<URL> {
        guard termsAccepted else { return .error(LearnerAPIError.termsNotAccepted) }
        return shareLink(deckId: deckId)
    }
    func reportSharedDeck(_ link: DeckShareLink, reason: String) -> Single<Void> { .error(LearnerAPIError.serviceUnavailable(nil)) }
    func reportSharedCard(cardId: String, in link: DeckShareLink, reason: String) -> Single<Void> { .error(LearnerAPIError.serviceUnavailable(nil)) }
    func blockSharedDeckAuthor(_ link: DeckShareLink) -> Single<Void> { .error(LearnerAPIError.serviceUnavailable(nil)) }
}

final class DeckSharingInteractor: DeckSharingInteractorInterface {
    private let api: BJTDeckShareAPIInterface
    private let auth: AuthSession
    private let apiBase: () -> String
    private let language: () -> AppLanguage
    private let notifications: NotificationCenter

    init(api: BJTDeckShareAPIInterface = BJTLearnerAPI.shared, auth: AuthSession = .shared,
         apiBase: @escaping () -> String = { EnvironmentConfig.baseUrl() },
         language: @escaping () -> AppLanguage = { .current },
         notifications: NotificationCenter = .default) {
        self.api = api
        self.auth = auth
        self.apiBase = apiBase
        self.language = language
        self.notifications = notifications
    }

    var isSignedIn: Bool { auth.bearerToken != nil }

    func shareLink(deckId: String) -> Single<URL> {
        shareLink(deckId: deckId, termsAccepted: true)
    }

    func shareLink(deckId: String, termsAccepted: Bool) -> Single<URL> {
        guard termsAccepted else { return .error(LearnerAPIError.termsNotAccepted) }
        guard let origin = DeckShareLink.webOrigin(apiBase: apiBase()) else { return .error(LearnerAPIError.server(0)) }
        let localeCode = language().rawValue
        return api.shareDeck(id: deckId).map { token in
            guard let url = DeckShareLink(token: token).url(webOrigin: origin, localeCode: localeCode) else { throw LearnerAPIError.invalidResponse }
            return url
        }
    }

    func stopSharing(deckId: String) -> Single<Void> { api.unshareDeck(id: deckId) }

    func link(from text: String) -> DeckShareLink? {
        guard let host = DeckShareLink.webOrigin(apiBase: apiBase())?.host else { return nil }
        return DeckShareLink.parse(text, webHost: host)
    }

    func preview(_ link: DeckShareLink) -> Single<BJTSharedDeckPreviewDTO> { api.sharedDeckPreview(token: link.token) }

    func copyToAccount(_ link: DeckShareLink) -> Single<String> { api.cloneSharedDeck(token: link.token).map(\.id) }

    func reportSharedDeck(_ link: DeckShareLink, reason: String) -> Single<Void> {
        api.reportSharedDeck(token: link.token, reason: reason).do(onError: signOutIfRejected)
    }

    func reportSharedCard(cardId: String, in link: DeckShareLink, reason: String) -> Single<Void> {
        api.reportSharedCard(cardId: cardId, shareToken: link.token, reason: reason).do(onError: signOutIfRejected)
    }

    func blockSharedDeckAuthor(_ link: DeckShareLink) -> Single<Void> {
        api.blockSharedDeckAuthor(token: link.token)
            .do(onSuccess: { [notifications] in
                notifications.post(name: .authorBlocksDidChange, object: nil)
            }, onError: signOutIfRejected)
    }

    private func signOutIfRejected(_ error: Error) {
        if case LearnerAPIError.signInRequired = error, auth.bearerToken != nil { _ = auth.refresh().subscribe() }
    }
}
