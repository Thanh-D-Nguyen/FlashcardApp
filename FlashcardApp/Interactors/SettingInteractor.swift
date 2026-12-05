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
        DailyStudyReminder.shared.restoreIfNeeded(preferences: preferences)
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
        let reminder = DailyStudyReminder.shared
        reminder.schedule(hour: hour, soundEnabled: preferences.isSoundEnabled) { [preferences] error in
            completion(error)
            // A partial add can leave requests at the rejected hour. Reconcile the accepted preferences.
            if error != nil { reminder.restoreIfNeeded(preferences: preferences) }
        }
    }

    func cancelDailyReminder() { DailyStudyReminder.shared.cancel() }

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

struct StudyReminderDelivery {
    let identifier: String
    let date: Date
}

protocol StudyReminderNotifications {
    func authorizationStatus() async -> UNAuthorizationStatus
    func pendingNotificationRequests() async -> [UNNotificationRequest]
    func deliveredStudyReminders() async -> [StudyReminderDelivery]
    func removePendingNotificationRequests(withIdentifiers ids: [String])
    func removeDeliveredNotifications(withIdentifiers ids: [String])
    func add(_ request: UNNotificationRequest) async throws
}

extension UNUserNotificationCenter: StudyReminderNotifications {
    func authorizationStatus() async -> UNAuthorizationStatus {
        await notificationSettings().authorizationStatus
    }

    func deliveredStudyReminders() async -> [StudyReminderDelivery] {
        await deliveredNotifications().compactMap {
            guard DailyStudyReminder.owns($0.request.identifier) else { return nil }
            return StudyReminderDelivery(identifier: $0.request.identifier, date: $0.date)
        }
    }
}

// One reminder per calendar day. Replenish a rolling window whenever study data changes.
final class DailyStudyReminder {
    static let shared = DailyStudyReminder()
    static let identifier = "com.flashcardapp.study.dailyReminder"
    private static let daysToSchedule = 14

    private let center: StudyReminderNotifications
    private let defaults: UserDefaults
    private let now: () -> Date
    private let calendar: () -> Calendar
    private let historyKey = "com.flashcardapp.settings.reminderHistory"
    @MainActor private var tail: Task<Void, Never>?

    private enum SchedulingError: Error {
        case pendingRequestNotRemoved
    }

    private struct History: Codable, Equatable {
        var scheduled: [String: DateComponents] = [:]
        var reminded: [String: Date] = [:]

        mutating func advance(to date: Date, calendar: Calendar) {
            // iOS can deliver while the app is suspended and the user can clear the only
            // system evidence. Resolve the stored local trigger in the current time zone.
            for (id, components) in scheduled {
                guard let fire = calendar.date(from: components), fire <= date else { continue }
                let dayID = id == DailyStudyReminder.identifier
                    ? DailyStudyReminder.dayIdentifier(for: fire, calendar: calendar) : id
                if reminded[dayID] == nil { reminded[dayID] = fire }
                scheduled.removeValue(forKey: id)
            }
            reminded = reminded.filter { $0.value >= date.addingTimeInterval(-30 * 86_400) }
        }
    }

    init(center: StudyReminderNotifications = UNUserNotificationCenter.current(),
         defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init,
         calendar: @escaping () -> Calendar = { .current }) {
        self.center = center
        self.defaults = defaults
        self.now = now
        self.calendar = calendar
    }

    static func owns(_ identifier: String) -> Bool {
        identifier == Self.identifier || identifier.hasPrefix(Self.identifier + ".")
    }

    private static func dayIdentifier(for date: Date, calendar: Calendar) -> String {
        "\(identifier).\(AccountStreak.dayKey(date, calendar: calendar))"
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
            return UNNotificationRequest(identifier: dayIdentifier(for: fire, calendar: calendar), content: content,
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

    func schedule(hour: Int, soundEnabled: Bool, store: StudySnapshotStoring = StudySnapshotStore(),
                  completion: @escaping (Error?) -> Void) {
        enqueue(completion: completion) {
            await self.update(Self.requests(hour: hour, soundEnabled: soundEnabled, snapshot: store.load(),
                                            now: self.now(), calendar: self.calendar()))
        }
    }

    func cancel() {
        enqueue(completion: { _ in }) { await self.update([]) }
    }

    // Finish the Settings callback (which commits the preference) before the next
    // reconciliation reads preferences, even when an add suspends on the system service.
    private func enqueue(completion: @escaping (Error?) -> Void, _ work: @escaping @MainActor () async -> Error?) {
        DispatchQueue.main.async {
            let previous = self.tail
            self.tail = Task { @MainActor in
                await previous?.value
                let error = await work()
                completion(error)
            }
        }
    }

    @MainActor
    private func editHistory(_ edit: (inout History) -> Void) -> History {
        let previous = defaults.data(forKey: historyKey)
            .flatMap { try? PropertyListDecoder().decode(History.self, from: $0) } ?? History()
        var updated = previous
        edit(&updated)
        if updated != previous, let data = try? PropertyListEncoder().encode(updated) {
            defaults.set(data, forKey: historyKey)
        }
        return updated
    }

    @MainActor
    func recordDelivery(identifier: String, date: Date) {
        guard Self.owns(identifier) else { return }
        record([StudyReminderDelivery(identifier: identifier, date: date)], calendar: calendar())
    }

    @MainActor
    private func record(_ deliveries: [StudyReminderDelivery], calendar: Calendar) {
        _ = editHistory { history in
            for delivery in deliveries {
                let dayID = Self.dayIdentifier(for: delivery.date, calendar: calendar)
                history.reminded[dayID] = delivery.date
                if delivery.identifier != Self.identifier {
                    history.reminded[delivery.identifier] = delivery.date
                    history.scheduled.removeValue(forKey: delivery.identifier)
                }
            }
        }
    }

    private static func fireComponents(_ request: UNNotificationRequest) -> DateComponents? {
        guard let trigger = request.trigger as? UNCalendarNotificationTrigger, !trigger.repeats else { return nil }
        return trigger.dateComponents
    }

    private static func legacyOccurrence(_ trigger: UNCalendarNotificationTrigger?, on date: Date,
                                         calendar: Calendar) -> DateComponents? {
        guard let trigger, trigger.repeats,
              let hour = trigger.dateComponents.hour, let minute = trigger.dateComponents.minute,
              let fire = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date),
              calendar.isDate(fire, inSameDayAs: date) else { return nil }
        return calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
    }

    @MainActor
    private func update(_ desired: [UNNotificationRequest], restoredHour: Int? = nil) async -> Error? {
        let calendar = calendar()
        let existing = await center.pendingNotificationRequests().filter { Self.owns($0.identifier) }
        let delivered = await center.deliveredStudyReminders()
        record(delivered, calendar: calendar)

        let date = now()
        let todayID = Self.dayIdentifier(for: date, calendar: calendar)
        let existingIDs = Set(existing.map(\.identifier))
        let legacyTrigger = existing.first { $0.identifier == Self.identifier }?.trigger as? UNCalendarNotificationTrigger
        let history = editHistory { history in
            // A repeating request survives delivery even if its banner was cleared.
            // Track today's occurrence until removal is confirmed, like a dated request.
            if let occurrence = Self.legacyOccurrence(legacyTrigger, on: date, calendar: calendar) {
                history.scheduled[Self.identifier] = occurrence
                // shortcut: assume a later legacy hour may replace the old 19:00 default after dismissal, until durable delivery evidence exists.
                if restoredHour == nil || occurrence.hour == restoredHour,
                   let legacyDefaultFire = calendar.date(bySettingHour: 19, minute: 0, second: 0, of: date),
                   let fire = calendar.date(from: occurrence), legacyDefaultFire <= date, date < fire {
                    history.reminded[todayID] = history.reminded[todayID] ?? legacyDefaultFire
                }
            }
            // Import pending requests created by an older build before changing or clearing them.
            for request in existing where request.identifier != Self.identifier
                && history.scheduled[request.identifier] == nil && history.reminded[request.identifier] == nil {
                history.scheduled[request.identifier] = Self.fireComponents(request)
            }
            history.advance(to: date, calendar: calendar)
            // A tracked request for today can disappear after delivery even if the
            // local clock has moved back to before its original wall-clock time.
            if !existingIDs.contains(todayID), history.scheduled.removeValue(forKey: todayID) != nil {
                history.reminded[todayID] = date
            }
        }
        let eligible = desired.filter { history.reminded[$0.identifier] == nil }
        let desiredByID = Dictionary(uniqueKeysWithValues: eligible.map { ($0.identifier, $0) })
        let removals = Set(existing.filter { old in
            let oldComponents = Self.fireComponents(old)
            if let new = desiredByID[old.identifier] { return oldComponents != Self.fireComponents(new) }
            // A due request can still be pending while iOS delivers it. Leave that
            // occurrence alone when reconciling an enabled schedule at the cutoff.
            if !desired.isEmpty, old.identifier == todayID,
               let oldComponents, let fire = calendar.date(from: oldComponents), fire <= date {
                return delivered.contains { $0.identifier == todayID }
            }
            return true
        }.map(\.identifier))

        var pending = existing
        if !removals.isEmpty {
            // Confirm the old trigger is gone before installing a different hour for its date.
            center.removePendingNotificationRequests(withIdentifiers: Array(removals))
            pending = await center.pendingNotificationRequests().filter { Self.owns($0.identifier) }
        }
        let pendingByID = Dictionary(uniqueKeysWithValues: pending.map { ($0.identifier, $0) })
        _ = editHistory { history in
            let confirmedAt = now()
            // Removal may finish after the legacy reminder's fire time.
            history.advance(to: confirmedAt, calendar: calendar)
            if !calendar.isDate(confirmedAt, inSameDayAs: date),
               let occurrence = Self.legacyOccurrence(legacyTrigger, on: confirmedAt, calendar: calendar) {
                history.scheduled[Self.identifier] = occurrence
                history.advance(to: confirmedAt, calendar: calendar)
            }
            for id in removals.union([Self.identifier]) where pendingByID[id] == nil {
                history.scheduled.removeValue(forKey: id)
            }
        }
        if desired.isEmpty { center.removeDeliveredNotifications(withIdentifiers: delivered.map(\.identifier)) }
        guard pendingByID[Self.identifier] == nil else { return SchedulingError.pendingRequestNotRemoved }

        var firstError: Error?
        for request in eligible {
            let id = request.identifier
            let old = pendingByID[id]
            guard Self.needsRescheduling(existing: old, desired: request) else { continue }
            if removals.contains(id), old != nil {
                if firstError == nil { firstError = SchedulingError.pendingRequestNotRemoved }
                continue
            }

            let date = now()
            guard let components = Self.fireComponents(request),
                  let fire = calendar.date(from: components), fire > date else { continue }
            let history = editHistory { history in
                history.advance(to: date, calendar: calendar)
                // Persist before submitting so an interruption cannot leave an untracked delivery.
                if history.reminded[id] == nil { history.scheduled[id] = components }
            }
            guard history.reminded[id] == nil else { continue }
            do {
                try await center.add(request)
            } catch {
                if old == nil {
                    // An add the system rejected does not use up the day.
                    _ = editHistory { $0.scheduled.removeValue(forKey: id) }
                }
                if firstError == nil { firstError = error }
            }
        }
        return firstError
    }

    static func canSchedule(enabled: Bool, authorization: UNAuthorizationStatus) -> Bool {
        enabled && [.authorized, .provisional, .ephemeral].contains(authorization)
    }

    func restoreIfNeeded(preferences: UserPreferencesInterface = UserDefaultsPreferences.shared,
                         store: StudySnapshotStoring = StudySnapshotStore(),
                         completion: @escaping (Error?) -> Void = { error in
                             if let error { NSLog("Could not restore daily study reminder: %@", error.localizedDescription) }
                         }) {
        enqueue(completion: completion) {
            let authorization = await self.center.authorizationStatus()
            preferences.notificationAuthorizationStatus = authorization
            guard Self.canSchedule(enabled: preferences.isNotificationEnabled, authorization: authorization) else {
                return await self.update([])
            }
            let hour = preferences.reminderHour
            return await self.update(Self.requests(hour: hour, soundEnabled: preferences.isSoundEnabled,
                                                   snapshot: store.load(), now: self.now(), calendar: self.calendar()),
                                     restoredHour: hour)
        }
    }
}
