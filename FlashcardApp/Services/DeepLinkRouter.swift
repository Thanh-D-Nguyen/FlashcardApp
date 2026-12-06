//
//  DeepLinkRouter.swift
//  FlashcardApp
//
//  Where a widget, App Intent, URL or the daily reminder asked the app to go. The request waits here until the main screen is
//  on screen (the app may still be starting, signing in or showing a modal); `MainViewController` consumes it.
//  Main thread only.
//

import Foundation

final class DeepLinkRouter {
    static let shared = DeepLinkRouter()
    /// Posted on the default center (or the one given) whenever a request is made.
    static let didRequest = Notification.Name("DeepLinkRouter.didRequest")

    private(set) var pending: StudyDeepLink?

    func request(_ link: StudyDeepLink, center: NotificationCenter = .default) {
        pending = link
        center.post(name: Self.didRequest, object: nil)
    }

    /// Takes the waiting request, so a link is acted on once.
    func consume() -> StudyDeepLink? {
        defer { pending = nil }
        return pending
    }

    /// Returns whether `url` was one of ours. Anything else (Google sign-in redirects, …) is left to its owner.
    @discardableResult
    func handle(url: URL, center: NotificationCenter = .default) -> Bool {
        guard let link = StudyDeepLink(url: url) else { return false }
        request(link, center: center)
        return true
    }
}
