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
        if connectionOptions.notificationResponse?.notification.request.identifier == DailyStudyReminder.identifier {
            DailyStudyReminder.requestOpenReview()
        }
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

    /// Google's sign-in redirect returns through the app's reversed-client-ID URL scheme.
    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        for context in URLContexts {
            _ = GIDSignIn.sharedInstance.handle(context.url)
        }
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        AnalyticsService.shared.track(.sessionStarted)
    }

    func sceneWillResignActive(_ scene: UIScene) {
        AnalyticsService.shared.flush()
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        // Reconcile authorization revoked in Settings while the app was in the background.
        DailyStudyReminder.restoreIfNeeded()
        SyncCoordinator.shared.handleForeground()
    }
}

