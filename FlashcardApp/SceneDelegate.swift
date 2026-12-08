//
//  SceneDelegate.swift
//  FlashcardApp
//
//  Created by タイン・グエン on 2023/02/19.
//

import GoogleSignIn
import UIKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let response = connectionOptions.notificationResponse,
           DailyStudyReminder.owns(response.notification.request.identifier) {
            DailyStudyReminder.shared.recordDelivery(response.notification)
            if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
                DeepLinkRouter.shared.handle(url: StudyDeepLink.reviewDue.url)
            }
        }
        // A widget, Siri/Shortcuts or Spotlight opened the app through a `kiokoto://` link.
        for context in connectionOptions.urlContexts { DeepLinkRouter.shared.handle(url: context.url) }
        for activity in connectionOptions.userActivities { self.scene(scene, continue: activity) }
        guard let windowScene = (scene as? UIWindowScene) else { return }
        window = UIWindow(windowScene: windowScene)
        // The Settings choice is persisted; apply it from the first frame, not only while Settings is used.
        window?.overrideUserInterfaceStyle = AppearanceOption.resolve(UserDefaultsPreferences.shared.appearance).userInterfaceStyle
        let initialViewController = BaseNavigationController()
        let startUpWireFrame = StartUpWireframe()
        initialViewController.setRootWireframe(startUpWireFrame)
        window?.rootViewController = initialViewController
        window?.makeKeyAndVisible()
    }

    /// `kiokoto://` links (widget, App Intents) go to the router; Google's sign-in redirect returns through the app's reversed-client-ID URL scheme.
    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        for context in URLContexts {
            if DeepLinkRouter.shared.handle(url: context.url) { continue }
            _ = GIDSignIn.sharedInstance.handle(context.url)
        }
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        guard userActivity.activityType == NSUserActivityTypeBrowsingWeb,
              let url = userActivity.webpageURL, DeckShareLink.universalLink(url) != nil else { return }
        DeepLinkRouter.shared.handle(url: url)
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        AnalyticsService.shared.track(.sessionStarted)
    }

    func sceneWillResignActive(_ scene: UIScene) {
        AnalyticsService.shared.flush()
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        // New day numbers for the widget, and the reminder reconciled (authorization may have been revoked in Settings meanwhile).
        StudySnapshotRefresher.shared.foreground()
        SyncCoordinator.shared.handleForeground()
    }
}

