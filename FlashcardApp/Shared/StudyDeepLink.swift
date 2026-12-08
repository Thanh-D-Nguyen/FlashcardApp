//
//  StudyDeepLink.swift
//  FlashcardApp
//
//  `kiokoto://` links shared by the widget, App Intents and the daily reminder. One place parses and builds them.
//

import AppIntents
import Foundation

enum StudyDeepLink: Equatable {
    /// Start today's due review session.
    case reviewDue
    /// Open the Dictionary tab, searching `query` when given.
    case dictionarySearch(query: String?)

    #if !STUDY_WIDGET
    case sharedDeck(DeckShareLink)
    #endif

    static let scheme = "kiokoto"

    var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        #if !STUDY_WIDGET
        case .sharedDeck(let link):
            if let origin = URL(string: "https://kiokoto.com"),
               let url = link.url(webOrigin: origin, localeCode: AppLanguage.current.rawValue) { return url }
        #endif
        case .reviewDue:
            components.host = "review"
            components.path = "/due"
        case .dictionarySearch(let query):
            components.host = "dictionary"
            components.path = "/search"
            let trimmed = query?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty { components.queryItems = [URLQueryItem(name: "q", value: trimmed)] }
        }
        return components.url ?? URL(string: "\(Self.scheme)://")!
    }

    init?(url: URL) {
        #if !STUDY_WIDGET
        if let link = DeckShareLink.universalLink(url) {
            self = .sharedDeck(link)
            return
        }
        #endif
        guard url.scheme?.lowercased() == Self.scheme, let host = url.host?.lowercased() else { return nil }
        let path = url.path.lowercased()
        switch (host, path) {
        case ("review", "/due"):
            self = .reviewDue
        case ("dictionary", _) where ["", "/", "/search"].contains(path):
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value
            let trimmed = query?.trimmingCharacters(in: .whitespacesAndNewlines)
            self = .dictionarySearch(query: (trimmed?.isEmpty ?? true) ? nil : trimmed)
        default:
            return nil
        }
    }
}

/// "Start review": opens the app on today's due session. The same intent backs the widget button, Siri, Spotlight and Shortcuts.
struct StartReviewIntent: AppIntent {
    static var title: LocalizedStringResource = "Start review"
    static var description = IntentDescription("Open the app and start today's due review.")

    // WidgetKit runs foreground button intents in the app process.
    static let openAppWhenRun = true
    static let supportedModes: IntentModes = .foreground(.immediate)

    @MainActor func perform() async throws -> some IntentResult {
        #if !STUDY_WIDGET
        DeepLinkRouter.shared.handle(url: StudyDeepLink.reviewDue.url)
        #endif
        return .result()
    }
}
