//
//  SettingInteractor.swift
//  FlashcardApp
//
//  Created by タイン・グエン on 2023/02/19.
//

import Foundation
import RxSwift
import UserNotifications

protocol SettingInteractorInterface: AnyObject {
    func getCurrentUser() -> SocialUserEntity?
    func logout() throws
    var authStateChanges: Observable<Void> { get }
    func refreshCurrentUser() -> Single<Void>
    func logoutSession() -> Single<LogoutResult>
    func deleteAccountSession() -> Single<Void>
    func getAppearance() -> String
    func setAppearance(_ value: String)
    /// Stores a `LanguageOption` raw value and switches the app's strings to it immediately.
    func getLanguage() -> String
    func setLanguage(_ value: String)
    func getNotificationEnabled() -> Bool
    func setNotificationEnabled(_ enabled: Bool)
    func getReminderHour() -> Int
    func setReminderHour(_ hour: Int)
    func scheduleDailyReminder(hour: Int, completion: @escaping (Error?) -> Void)
    func cancelDailyReminder()
    func getNotificationAuthorizationStatus() -> UNAuthorizationStatus
    /// Keeps the cached system answer in step with what the permission prompt just returned.
    func setNotificationAuthorizationStatus(_ status: UNAuthorizationStatus)
    /// Shows the system prompt (once per install); `completion` runs on the main thread.
    func requestNotificationPermission(completion: @escaping (Bool) -> Void)
    func getSoundEnabled() -> Bool
    func setSoundEnabled(_ enabled: Bool)
}

extension SettingInteractorInterface {
    var authStateChanges: Observable<Void> { .empty() }
    func refreshCurrentUser() -> Single<Void> { .just(()) }
    func logoutSession() -> Single<LogoutResult> {
        .deferred { try self.logout(); return .just(.revoked) }
    }
}

final class SettingInteractor: SettingInteractorInterface {

    private let session: AuthSession
    private let preferences: UserPreferencesInterface

    init(preferences: UserPreferencesInterface = UserDefaultsPreferences.shared,
         session: AuthSession = .shared) {
        self.session = session
        self.preferences = preferences
    }

    // MARK: - Auth

    func getCurrentUser() -> SocialUserEntity? {
        session.currentUser
    }

    func logout() throws {
        try session.clear()
    }

    var authStateChanges: Observable<Void> { session.authStateChanges }
    func refreshCurrentUser() -> Single<Void> { session.refresh() }
    func logoutSession() -> Single<LogoutResult> { session.logout() }
    func deleteAccountSession() -> Single<Void> { session.deleteAccount() }

    // MARK: - Appearance

    func getAppearance() -> String {
        preferences.appearance
    }

    func setAppearance(_ value: String) {
        preferences.appearance = value
    }

    // MARK: - Language

    func getLanguage() -> String {
        preferences.language
    }

    func setLanguage(_ value: String) {
        preferences.language = value
        AppLocalization.activate(LanguageOption.resolve(value))
        DailyStudyReminder.restoreIfNeeded(preferences: preferences)
        // Station names in the snapshot follow the app language.
        StudySnapshotRefresher.shared.scheduleRefresh()
    }

    // MARK: - Notifications

    func getNotificationEnabled() -> Bool {
        preferences.isNotificationEnabled
    }

    func setNotificationEnabled(_ enabled: Bool) {
        preferences.isNotificationEnabled = enabled
    }

    func getReminderHour() -> Int { preferences.reminderHour }

    func setReminderHour(_ hour: Int) { preferences.reminderHour = hour }

    func scheduleDailyReminder(hour: Int, completion: @escaping (Error?) -> Void) {
        DailyStudyReminder.schedule(hour: hour, soundEnabled: preferences.isSoundEnabled, completion: completion)
    }

    func cancelDailyReminder() { DailyStudyReminder.cancel() }

    func getNotificationAuthorizationStatus() -> UNAuthorizationStatus {
        // Synchronous read is not available; presenter should check async if needed.
        // For section building we cache last known status in preferences.
        return preferences.notificationAuthorizationStatus
    }

    func setNotificationAuthorizationStatus(_ status: UNAuthorizationStatus) {
        preferences.notificationAuthorizationStatus = status
    }

    func requestNotificationPermission(completion: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async { completion(granted) }
        }
    }

    // MARK: - Sound

    func getSoundEnabled() -> Bool {
        preferences.isSoundEnabled
    }

    func setSoundEnabled(_ enabled: Bool) {
        preferences.isSoundEnabled = enabled
    }
}

// One reminder per calendar day. Replenish a rolling window whenever study data changes.
enum DailyStudyReminder {
    static let identifier = "com.flashcardapp.study.dailyReminder"
    private static let requestQueue = DispatchQueue(label: "com.flashcardapp.study.reminderRequests", qos: .utility)
    private static let daysToSchedule = 14

    static func owns(_ identifier: String) -> Bool {
        identifier == Self.identifier || identifier.hasPrefix(Self.identifier + ".")
    }

    static func requests(hour: Int, soundEnabled: Bool, snapshot: StudySnapshot?, now: Date = Date(),
                         calendar: Calendar = .current) -> [UNNotificationRequest] {
        let start = calendar.startOfDay(for: now)
        let next = calendar.nextDate(after: now, matching: DateComponents(hour: hour, minute: 0, second: 0),
                                     matchingPolicy: .nextTime, repeatedTimePolicy: .first)
        guard let next else { return [] }
        let startOffset = calendar.isDate(next, inSameDayAs: start) ? 0 : 1
        return (startOffset..<(startOffset + daysToSchedule)).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start),
                  let fire = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) else { return nil }
            let count = snapshot?.display(at: fire, calendar: calendar)?.dueToday
            let content = UNMutableNotificationContent()
            content.title = NSLocalizedString("Time to study Japanese", comment: "Daily study reminder title")
            if let count {
                content.body = String(format: NSLocalizedString("You have %lld cards due today", comment: "Daily reminder with due count"),
                                      locale: AppLanguage.current.locale, count)
            } else {
                content.body = NSLocalizedString("A few minutes of review today will help you remember more.", comment: "Daily study reminder message")
            }
            if soundEnabled { content.sound = .default }
            content.userInfo = ["url": StudyDeepLink.reviewDue.url.absoluteString]
            let fields = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            let dateKey = AccountStreak.dayKey(fire, calendar: calendar)
            return UNNotificationRequest(identifier: "\(identifier).\(dateKey)", content: content,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: fields, repeats: false))
        }
    }

    static func needsRescheduling(existing: UNNotificationRequest?, desired: UNNotificationRequest) -> Bool {
        guard let existing,
              let old = existing.trigger as? UNCalendarNotificationTrigger,
              let new = desired.trigger as? UNCalendarNotificationTrigger else { return true }
        return old.repeats != new.repeats || old.dateComponents != new.dateComponents
            || existing.content.title != desired.content.title
            || existing.content.body != desired.content.body
            || (existing.content.sound == nil) != (desired.content.sound == nil)
    }

    static func schedule(hour: Int, soundEnabled: Bool, snapshot: StudySnapshot? = StudySnapshotStore().load(),
                         completion: @escaping (Error?) -> Void) {
        update(requests(hour: hour, soundEnabled: soundEnabled, snapshot: snapshot), completion: completion)
    }

    static func cancel() {
        update([], completion: { _ in })
    }

    // Serialize reconciliation including XPC completions so a Settings change supersedes any in-flight restore.
    private static func update(_ desired: [UNNotificationRequest], completion: @escaping (Error?) -> Void) {
        requestQueue.async {
            let center = UNUserNotificationCenter.current()
            let finished = DispatchSemaphore(value: 0)
            Task {
                let ids = Set(desired.map(\.identifier))
                let existing = await center.pendingNotificationRequests().filter { owns($0.identifier) }
                center.removePendingNotificationRequests(withIdentifiers: existing.map(\.identifier).filter { !ids.contains($0) })
                let delivered = await center.deliveredNotifications().map(\.request.identifier).filter(owns)
                if desired.isEmpty { center.removeDeliveredNotifications(withIdentifiers: delivered) }
                let byID = Dictionary(uniqueKeysWithValues: existing.map { ($0.identifier, $0) })
                var firstError: Error?
                for request in desired where !delivered.contains(request.identifier)
                    && needsRescheduling(existing: byID[request.identifier], desired: request) {
                    do { try await center.add(request) }
                    catch { if firstError == nil { firstError = error } }
                }
                let error = firstError
                finished.signal()
                DispatchQueue.main.async { completion(error) }
            }
            finished.wait()
        }
    }

    static func canSchedule(enabled: Bool, authorization: UNAuthorizationStatus) -> Bool {
        enabled && [.authorized, .provisional, .ephemeral].contains(authorization)
    }

    static func restoreIfNeeded(preferences: UserPreferencesInterface = UserDefaultsPreferences.shared,
                                store: StudySnapshotStoring = StudySnapshotStore()) {
        guard preferences.isNotificationEnabled else {
            cancel()
            return
        }
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            DispatchQueue.main.async {
                preferences.notificationAuthorizationStatus = settings.authorizationStatus
                guard preferences.isNotificationEnabled else { return }
                guard canSchedule(enabled: true, authorization: settings.authorizationStatus) else {
                    cancel()
                    return
                }
                schedule(hour: preferences.reminderHour, soundEnabled: preferences.isSoundEnabled, snapshot: store.load()) { error in
                    if let error { NSLog("Could not restore daily study reminder: %@", error.localizedDescription) }
                }
            }
        }
    }
}
