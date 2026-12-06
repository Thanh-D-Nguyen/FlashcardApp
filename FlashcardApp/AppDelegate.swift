//
//  AppDelegate.swift
//  FlashcardApp
//
//  Created by タイン・グエン on 2023/02/19.
//

import UIKit
import UserNotifications

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        return .portrait
    }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        LocalMetricsCollector.shared.start()
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            ProEntitlementService.shared.startObservingTransactions()
        }
        return true
    }
    
    // MARK: UISceneSession Lifecycle
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        DispatchQueue.main.async {
            let notification = response.notification
            DailyStudyReminder.shared.recordDelivery(notification)
            if DailyStudyReminder.owns(notification.request.identifier),
               response.actionIdentifier == UNNotificationDefaultActionIdentifier {
                DeepLinkRouter.shared.handle(url: StudyDeepLink.reviewDue.url)
            }
            completionHandler()
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        let options: UNNotificationPresentationOptions = notification.request.content.sound == nil
            ? [.banner, .list] : [.banner, .list, .sound]
        DispatchQueue.main.async {
            DailyStudyReminder.shared.recordDelivery(notification)
            completionHandler(options)
        }
    }
}

