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
    var requiresAppleReauthenticationForDeletion: Bool { get }
    func deleteAccountSession() -> Single<Void>
    func deleteAccountSession(appleReauthProof: AppleIDTokenProof?) -> Single<Void>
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
    func getStudyGoal() -> String?
    func setStudyGoal(_ value: String?)
    func getStudyLevel() -> String?
    func setStudyLevel(_ value: String?)
    func getDailyGoalMinutes() -> Int?
    func setDailyGoalMinutes(_ minutes: Int)
    func getHasCompletedOnboarding() -> Bool
}

extension SettingInteractorInterface {
    var authStateChanges: Observable<Void> { .empty() }
    func refreshCurrentUser() -> Single<Void> { .just(()) }
    func logoutSession() -> Single<LogoutResult> {
        .deferred { try self.logout(); return .just(.revoked) }
    }
    var requiresAppleReauthenticationForDeletion: Bool { false }
    func deleteAccountSession(appleReauthProof: AppleIDTokenProof?) -> Single<Void> {
        deleteAccountSession()
    }
    func getStudyGoal() -> String? { nil }
    func setStudyGoal(_ value: String?) {}
    func getStudyLevel() -> String? { nil }
    func setStudyLevel(_ value: String?) {}
    func getDailyGoalMinutes() -> Int? { nil }
    func setDailyGoalMinutes(_ minutes: Int) {}
    func getHasCompletedOnboarding() -> Bool { false }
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
    var requiresAppleReauthenticationForDeletion: Bool { session.isAppleSignedIn }
    func deleteAccountSession() -> Single<Void> { session.deleteAccount() }
    func deleteAccountSession(appleReauthProof: AppleIDTokenProof?) -> Single<Void> {
        session.deleteAccount(appleReauthProof: appleReauthProof)
    }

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
        DispatchQueue.main.async {
            DailyStudyReminder.shared.captureLegacyStateIfNeeded()
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
                DispatchQueue.main.async { completion(granted) }
            }
        }
    }

    // MARK: - Sound

    func getSoundEnabled() -> Bool {
        preferences.isSoundEnabled
    }

    func setSoundEnabled(_ enabled: Bool) {
        preferences.isSoundEnabled = enabled
    }

    // MARK: - Study Plan

    func getStudyGoal() -> String? {
        preferences.studyGoal
    }

    func setStudyGoal(_ value: String?) {
        preferences.studyGoal = value
    }

    func getStudyLevel() -> String? {
        preferences.studyLevel
    }

    func setStudyLevel(_ value: String?) {
        preferences.studyLevel = value
        let ownerKey = session.currentUser?.id ?? ""
        if let value, let level = OnboardingLevel(rawValue: value) {
            UserDefaultsDayJourneyStore.shared.setSelectedOnboardingLevel(level.dayJourneyLevel, ownerKey: ownerKey)
        }
    }

    func getDailyGoalMinutes() -> Int? {
        preferences.dailyGoalMinutes
    }

    func setDailyGoalMinutes(_ minutes: Int) {
        preferences.dailyGoalMinutes = minutes
        let ownerKey = session.currentUser?.id ?? ""
        if let option = OnboardingDailyMinutes(rawValue: minutes) {
            UserDefaultsTodayPreferences.shared.setBudgetMinutes(option.todayBudgetMinutes, ownerKey: ownerKey)
        }
    }

    func getHasCompletedOnboarding() -> Bool {
        preferences.hasCompletedOnboarding
    }
}

struct StudyReminderDelivery {
    let identifier: String
    let date: Date
    let triggerComponents: DateComponents?

    init(identifier: String, date: Date, triggerComponents: DateComponents? = nil) {
        self.identifier = identifier
        self.date = date
        self.triggerComponents = triggerComponents
    }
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
            let components = ($0.request.trigger as? UNCalendarNotificationTrigger)?.dateComponents
            return StudyReminderDelivery(identifier: $0.request.identifier, date: $0.date,
                                         triggerComponents: components)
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

    private struct DeliveryTombstone: Codable, Equatable {
        var latestDate: Date
        var latestTimeZones: Set<String>
        var latestIdentifiers: Set<String>
        var deliveredCount: Int
    }

    private struct History: Codable, Equatable {
        private static let retentionWindow: TimeInterval = 30 * 86_400

        var scheduled: [String: DateComponents] = [:]
        var scheduledTimeZones: [String: String] = [:]
        var reminded: [String: Date] = [:]
        var remindedTimeZones: [String: Set<String>] = [:]
        var tombstone: DeliveryTombstone?
        var legacyChecked: Bool = false

        init(scheduled: [String: DateComponents] = [:],
             scheduledTimeZones: [String: String] = [:],
             reminded: [String: Date] = [:],
             remindedTimeZones: [String: Set<String>] = [:],
             tombstone: DeliveryTombstone? = nil,
             legacyChecked: Bool = false) {
            self.scheduled = scheduled
            self.scheduledTimeZones = scheduledTimeZones
            self.reminded = reminded
            self.remindedTimeZones = remindedTimeZones
            self.tombstone = tombstone
            self.legacyChecked = legacyChecked
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            scheduled = try container.decodeIfPresent([String: DateComponents].self, forKey: .scheduled) ?? [:]
            scheduledTimeZones = try container.decodeIfPresent([String: String].self, forKey: .scheduledTimeZones) ?? [:]
            reminded = try container.decodeIfPresent([String: Date].self, forKey: .reminded) ?? [:]
            if container.contains(.remindedTimeZones) {
                if let multi = try? container.decode([String: Set<String>].self, forKey: .remindedTimeZones) {
                    remindedTimeZones = multi
                } else if let legacySingle = try? container.decode([String: String].self, forKey: .remindedTimeZones) {
                    remindedTimeZones = legacySingle.mapValues { [$0] }
                } else {
                    remindedTimeZones = [:]
                }
            } else {
                remindedTimeZones = [:]
            }
            tombstone = try container.decodeIfPresent(DeliveryTombstone.self, forKey: .tombstone)
            if tombstone == nil, !reminded.isEmpty {
                for (id, date) in reminded.sorted(by: { $0.value < $1.value }) {
                    updateTombstone(id: id, at: date, timeZoneIDs: remindedTimeZones[id] ?? [], countAsNew: true)
                }
            }
            // Older stored history blobs only existed on builds that already ran the dated scheduler.
            legacyChecked = try container.decodeIfPresent(Bool.self, forKey: .legacyChecked) ?? true
        }

        private func sharesCalendarDay(_ lhs: Date, _ rhs: Date, in timeZoneIDs: Set<String>) -> Bool {
            if lhs == rhs { return true }
            var cal = Calendar(identifier: .gregorian)
            for tzID in timeZoneIDs {
                guard let tz = TimeZone(identifier: tzID) else { continue }
                cal.timeZone = tz
                if cal.isDate(lhs, inSameDayAs: rhs) { return true }
            }
            return false
        }

        private mutating func updateTombstone(id: String, at date: Date, timeZoneIDs: Set<String>, countAsNew: Bool) {
            guard var current = tombstone else {
                tombstone = DeliveryTombstone(
                    latestDate: date,
                    latestTimeZones: timeZoneIDs,
                    latestIdentifiers: [id],
                    deliveredCount: countAsNew ? 1 : 0
                )
                return
            }
            let combinedTZs = current.latestTimeZones.union(timeZoneIDs)
            if date > current.latestDate {
                if sharesCalendarDay(current.latestDate, date, in: combinedTZs) {
                    current.latestTimeZones = combinedTZs
                    current.latestIdentifiers.insert(id)
                } else {
                    current.latestTimeZones = timeZoneIDs
                    current.latestIdentifiers = [id]
                }
                current.latestDate = date
                if countAsNew {
                    current.deliveredCount += 1
                }
            } else if sharesCalendarDay(current.latestDate, date, in: combinedTZs) {
                current.latestTimeZones = combinedTZs
                current.latestIdentifiers.insert(id)
            }
            tombstone = current
        }

        mutating func markReminded(_ id: String, at date: Date, timeZoneID: String) {
            markReminded(id, at: date, timeZoneIDs: [timeZoneID])
        }

        mutating func markReminded(_ id: String, at date: Date, timeZoneIDs: Set<String>) {
            if let existing = reminded[id] {
                if date > existing {
                    reminded[id] = date
                }
            } else {
                reminded[id] = date
            }
            var merged = remindedTimeZones[id] ?? []
            merged.formUnion(timeZoneIDs)
            if !merged.isEmpty {
                remindedTimeZones[id] = merged
            }
            updateTombstone(id: id, at: reminded[id] ?? date, timeZoneIDs: merged, countAsNew: true)
        }

        private func scheduledFireDate(for id: String, components: DateComponents, calendar: Calendar) -> (Date, String)? {
            guard let tzID = scheduledTimeZones[id], let tz = TimeZone(identifier: tzID) else { return nil }
            var scheduledCalendar = calendar
            scheduledCalendar.timeZone = tz
            guard let fire = scheduledCalendar.date(from: components) else { return nil }
            return (fire, tzID)
        }

        private mutating func resolveDeliveries(matching predicate: (String, Bool) -> Bool,
                                                to date: Date, calendar: Calendar, pendingIDs: Set<String>?) {
            let currentTZID = calendar.timeZone.identifier
            var resolvedDeliveries: [(scheduledID: String, dayID: String, fireDate: Date, timeZoneIDs: Set<String>)] = []
            for (id, components) in scheduled {
                let isPending = pendingIDs?.contains(id) ?? true
                guard predicate(id, isPending) else { continue }
                let currentFire = calendar.date(from: components)
                let originalFire = isPending ? nil : scheduledFireDate(for: id, components: components, calendar: calendar)

                var delivered: (Date, String)?
                if !isPending, id != DailyStudyReminder.identifier {
                    // Any tracked one-shot request that disappeared from the system pending list
                    // was already delivered by iOS. Use the latest plausible delivery instant
                    // across the tracked scheduled time zone and the current time zone so a
                    // timezone shift combined with a clock rollback cannot record a virtual
                    // earlier fire time.
                    if let currentFire {
                        delivered = (currentFire, currentTZID)
                    }
                    if let originalFire, delivered == nil || originalFire.0 > delivered!.0 {
                        delivered = originalFire
                    }
                    if delivered == nil {
                        delivered = (date, currentTZID)
                    }
                } else {
                    if let currentFire, currentFire <= date {
                        delivered = (currentFire, currentTZID)
                    }
                    if let originalFire, delivered != nil || originalFire.0 <= date {
                        if delivered == nil || originalFire.0 > delivered!.0 {
                            delivered = originalFire
                        }
                    }
                }
                if let delivered {
                    var tzs: Set<String> = [currentTZID, delivered.1]
                    if let scheduledTZ = scheduledTimeZones[id] {
                        tzs.insert(scheduledTZ)
                    }
                    let dayID = id == DailyStudyReminder.identifier
                        ? DailyStudyReminder.dayIdentifier(for: delivered.0, calendar: calendar) : id
                    resolvedDeliveries.append((id, dayID, delivered.0, tzs))
                }
            }
            resolvedDeliveries.sort { $0.fireDate < $1.fireDate }
            for item in resolvedDeliveries {
                markReminded(item.dayID, at: item.fireDate, timeZoneIDs: item.timeZoneIDs)
                scheduled.removeValue(forKey: item.scheduledID)
                scheduledTimeZones.removeValue(forKey: item.scheduledID)
            }
        }

        mutating func advanceDisappeared(to date: Date, calendar: Calendar, pendingIDs: Set<String>) {
            resolveDeliveries(matching: { id, isPending in !isPending && id != DailyStudyReminder.identifier },
                              to: date, calendar: calendar, pendingIDs: pendingIDs)
        }

        mutating func advance(to date: Date, calendar: Calendar, pendingIDs: Set<String>? = nil) {
            // iOS can deliver while the app is suspended and the user can clear the only
            // system evidence. Resolve tracked triggers against the current time zone and,
            // once absent from the system pending list, also against the time zone in which
            // they were last known to be scheduled.
            resolveDeliveries(matching: { _, _ in true }, to: date, calendar: calendar, pendingIDs: pendingIDs)
            prune(around: date)
        }

        mutating func prune(around date: Date) {
            // Absorb all reminded records into the permanent tombstone before pruning.
            // Prune strictly by absolute age in the past; never delete future records
            // (which protect against clock rollbacks).
            for (id, remindedDate) in reminded.sorted(by: { $0.value < $1.value }) {
                updateTombstone(id: id, at: remindedDate, timeZoneIDs: remindedTimeZones[id] ?? [], countAsNew: false)
            }
            let earliest = date.addingTimeInterval(-Self.retentionWindow)
            reminded = reminded.filter { $0.value >= earliest }
            remindedTimeZones = remindedTimeZones.filter { reminded[$0.key] != nil }
        }

        private func isSameDay(_ lhs: Date, as rhs: Date, calendar: Calendar, timeZoneIDs: Set<String>) -> Bool {
            if calendar.isDate(lhs, inSameDayAs: rhs) { return true }
            for tzID in timeZoneIDs where tzID != calendar.timeZone.identifier {
                if let tz = TimeZone(identifier: tzID) {
                    var deliveryCalendar = calendar
                    deliveryCalendar.timeZone = tz
                    if deliveryCalendar.isDate(lhs, inSameDayAs: rhs) { return true }
                }
            }
            return false
        }

        func isBlocked(identifier: String, fireDate: Date, calendar: Calendar) -> Bool {
            if reminded[identifier] != nil { return true }
            if let tombstone {
                // Permanent compact tombstone survives pruning: if the clock moves backwards
                // across or lands on the same local day / identifier as the last delivered reminder, suppress.
                if tombstone.latestIdentifiers.contains(identifier) { return true }
                if fireDate <= tombstone.latestDate { return true }
                if isSameDay(tombstone.latestDate, as: fireDate, calendar: calendar, timeZoneIDs: tombstone.latestTimeZones) {
                    return true
                }
            }
            for (remindedID, remindedDate) in reminded {
                // Clock rollback: never schedule at or before an already-recorded delivery.
                if fireDate <= remindedDate { return true }
                // Current and delivery time zones: never schedule a second reminder on the same local calendar day.
                if isSameDay(remindedDate, as: fireDate, calendar: calendar, timeZoneIDs: remindedTimeZones[remindedID] ?? []) {
                    return true
                }
            }
            return false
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
                         calendar: Calendar = .current, ownerKey: String = "") -> [UNNotificationRequest] {
        let snapshot = snapshot.flatMap { $0.ownerKey == nil || $0.ownerKey == ownerKey ? $0 : nil }
        let start = calendar.startOfDay(for: now)
        let next = calendar.nextDate(after: now, matching: DateComponents(hour: hour, minute: 0, second: 0),
                                     matchingPolicy: .nextTime, repeatedTimePolicy: .first)
        guard let next else { return [] }
        let startOffset = calendar.isDate(next, inSameDayAs: start) ? 0 : 1
        return (startOffset..<(startOffset + daysToSchedule)).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start),
                  let fire = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) else { return nil }
            if let snapshot, snapshot.generatedAt <= now, snapshot.ownerKey == ownerKey,
               snapshot.reviewCompletedTimeZone == calendar.timeZone.identifier,
               TodayBusinessDay.range(containing: fire, calendar: calendar).contains(snapshot.generatedAt) {
                return nil
            }
            let count = snapshot?.display(at: fire, calendar: calendar)?.dueToday
            let content = UNMutableNotificationContent()
            content.title = NSLocalizedString("Time to study Japanese", comment: "Daily study reminder title")
            if let count, count > 0 {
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
                                            now: self.now(), calendar: self.calendar(), ownerKey: AuthSession.shared.currentUser?.id ?? ""))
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
        let storedData = defaults.data(forKey: historyKey)
        let previous = storedData
            .flatMap { try? PropertyListDecoder().decode(History.self, from: $0) } ?? History()
        var updated = previous
        edit(&updated)
        if (storedData == nil || updated != previous), let data = try? PropertyListEncoder().encode(updated) {
            defaults.set(data, forKey: historyKey)
        }
        return updated
    }

    private static func hasLegacyNotificationState(in defaults: UserDefaults) -> Bool {
        if defaults.object(forKey: UserDefaultsPreferences.Keys.notification) != nil { return true }
        if defaults.object(forKey: UserDefaultsPreferences.Keys.reminderHour) != nil { return true }
        if let raw = defaults.object(forKey: UserDefaultsPreferences.Keys.notificationAuthStatus) as? Int,
           raw != UNAuthorizationStatus.notDetermined.rawValue {
            return true
        }
        return false
    }

    @MainActor
    func captureLegacyStateIfNeeded() {
        let calendar = calendar()
        let date = now()
        let todayID = Self.dayIdentifier(for: date, calendar: calendar)
        _ = editHistory { history in
            guard !history.legacyChecked else { return }
            if Self.hasLegacyNotificationState(in: defaults) {
                history.markReminded(todayID, at: date, timeZoneID: calendar.timeZone.identifier)
            }
            history.legacyChecked = true
        }
    }

    private static func inferredDeliveryTimeZoneIDs(for deliveryDate: Date,
                                                    components: DateComponents?) -> Set<String> {
        guard let components, let hour = components.hour else { return [] }
        let minute = components.minute ?? 0
        let second = components.second ?? 0
        let minOffset = -12 * 3600
        let maxOffset = 14 * 3600
        let quarterHour = 900.0
        let maxJitter: TimeInterval = 300

        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!

        var inferred = Set<String>()
        if let year = components.year, let month = components.month, let day = components.day {
            let wallComponents = DateComponents(year: year, month: month, day: day,
                                                hour: hour, minute: minute, second: second)
            guard let utcWall = utc.date(from: wallComponents) else { return [] }
            let rawOffset = utcWall.timeIntervalSince(deliveryDate)
            let snapped = Int((rawOffset / quarterHour).rounded()) * Int(quarterHour)
            if abs(rawOffset - Double(snapped)) <= maxJitter,
               snapped >= minOffset, snapped <= maxOffset,
               let tz = TimeZone(secondsFromGMT: snapped) {
                inferred.insert(tz.identifier)
            }
            return inferred
        }

        let utcComps = utc.dateComponents([.hour, .minute, .second], from: deliveryDate)
        guard let utcHour = utcComps.hour, let utcMinute = utcComps.minute, let utcSecond = utcComps.second else {
            return []
        }
        let fractionalSecond = deliveryDate.timeIntervalSince1970 - floor(deliveryDate.timeIntervalSince1970)
        let utcSeconds = Double(utcHour * 3600 + utcMinute * 60 + utcSecond) + fractionalSecond
        let triggerSeconds = Double(hour * 3600 + minute * 60 + second)
        let daySeconds = 86_400.0
        let baseDiff = triggerSeconds - utcSeconds

        for shift in [-daySeconds, 0.0, daySeconds] {
            let rawOffset = baseDiff + shift
            let snapped = Int((rawOffset / quarterHour).rounded()) * Int(quarterHour)
            if abs(rawOffset - Double(snapped)) <= maxJitter,
               snapped >= minOffset, snapped <= maxOffset,
               let tz = TimeZone(secondsFromGMT: snapped) {
                inferred.insert(tz.identifier)
            }
        }
        return inferred
    }

    @MainActor
    func recordDelivery(_ notification: UNNotification) {
        let components = (notification.request.trigger as? UNCalendarNotificationTrigger)?.dateComponents
        recordDelivery(identifier: notification.request.identifier, date: notification.date,
                       triggerComponents: components)
    }

    @MainActor
    func recordDelivery(identifier: String, date: Date, triggerComponents: DateComponents? = nil) {
        guard Self.owns(identifier) else { return }
        record([StudyReminderDelivery(identifier: identifier, date: date, triggerComponents: triggerComponents)],
               calendar: calendar())
    }

    @MainActor
    private func record(_ deliveries: [StudyReminderDelivery], calendar: Calendar,
                        legacyTriggerComponents: DateComponents? = nil) {
        guard !deliveries.isEmpty else { return }
        _ = editHistory { history in
            let currentTZID = calendar.timeZone.identifier
            for delivery in deliveries.sorted(by: { $0.date < $1.date }) {
                let dayID = Self.dayIdentifier(for: delivery.date, calendar: calendar)
                var timeZoneIDs: Set<String> = [currentTZID]
                if let existingDayTZs = history.remindedTimeZones[dayID] {
                    timeZoneIDs.formUnion(existingDayTZs)
                }
                if let existingDeliveryTZs = history.remindedTimeZones[delivery.identifier] {
                    timeZoneIDs.formUnion(existingDeliveryTZs)
                }
                if let scheduledTZ = history.scheduledTimeZones[delivery.identifier] {
                    timeZoneIDs.insert(scheduledTZ)
                }
                let triggerComponents: DateComponents?
                if let explicit = delivery.triggerComponents {
                    triggerComponents = explicit
                } else if delivery.identifier == Self.identifier {
                    triggerComponents = legacyTriggerComponents
                } else {
                    triggerComponents = history.scheduled[delivery.identifier]
                }
                timeZoneIDs.formUnion(Self.inferredDeliveryTimeZoneIDs(for: delivery.date, components: triggerComponents))
                history.markReminded(dayID, at: delivery.date, timeZoneIDs: timeZoneIDs)
                if delivery.identifier != Self.identifier {
                    if delivery.identifier != dayID {
                        history.markReminded(delivery.identifier, at: delivery.date, timeZoneIDs: timeZoneIDs)
                    }
                    history.scheduled.removeValue(forKey: delivery.identifier)
                    history.scheduledTimeZones.removeValue(forKey: delivery.identifier)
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
    private func update(_ desired: [UNNotificationRequest]) async -> Error? {
        let calendar = calendar()
        let existing = await center.pendingNotificationRequests().filter { Self.owns($0.identifier) }
        let delivered = await center.deliveredStudyReminders()
        let legacyTrigger = existing.first { $0.identifier == Self.identifier }?.trigger as? UNCalendarNotificationTrigger
        record(delivered, calendar: calendar, legacyTriggerComponents: legacyTrigger?.dateComponents)

        let date = now()
        let todayID = Self.dayIdentifier(for: date, calendar: calendar)
        let existingIDs = Set(existing.map(\.identifier))
        var blockedDuePendingIDs = Set<String>()
        var scheduledTZsBeforeAdvance: [String: String] = [:]
        let history = editHistory { history in
            let currentTZID = calendar.timeZone.identifier
            // A repeating request survives delivery even if its banner was cleared, and the old
            // app replaced the same identifier in place for any chosen hour (00:00-23:00).
            // The old app's cancel() also cleared both pending and delivered notifications when
            // notifications were toggled off or permission was revoked. Because an already-delivered
            // reminder on upgrade day is indistinguishable in stored state from an undelivered one,
            // reserve upgrade day whenever legacy repeating or legacy notification-preference state
            // exists; dated daily reminders resume from the next day onward.
            if let legacyTrigger, legacyTrigger.repeats {
                if !history.legacyChecked {
                    for (remindedID, remindedDate) in history.reminded {
                        let inferred = Self.inferredDeliveryTimeZoneIDs(for: remindedDate,
                                                                        components: legacyTrigger.dateComponents)
                        if !inferred.isEmpty {
                            history.markReminded(remindedID, at: remindedDate, timeZoneIDs: inferred)
                        }
                    }
                }
                if let occurrence = Self.legacyOccurrence(legacyTrigger, on: date, calendar: calendar) {
                    history.scheduled[Self.identifier] = occurrence
                    history.scheduledTimeZones[Self.identifier] = currentTZID
                }
                history.markReminded(todayID, at: date, timeZoneID: currentTZID)
            }
            if !history.legacyChecked {
                if Self.hasLegacyNotificationState(in: defaults) {
                    history.markReminded(todayID, at: date, timeZoneID: currentTZID)
                }
                history.legacyChecked = true
            }
            // Import pending requests created by an older build and keep tracked time zones
            // aligned with the device's current time zone while a request is still in the future.
            for request in existing where request.identifier != Self.identifier {
                if history.scheduled[request.identifier] == nil && history.reminded[request.identifier] == nil {
                    history.scheduled[request.identifier] = Self.fireComponents(request)
                }
                if let components = history.scheduled[request.identifier] {
                    if history.scheduledTimeZones[request.identifier] == nil
                        || (calendar.date(from: components).map { $0 > date } ?? false) {
                        history.scheduledTimeZones[request.identifier] = currentTZID
                    }
                }
            }
            scheduledTZsBeforeAdvance = history.scheduledTimeZones
            // Advance disappeared (already-delivered) requests first so we can determine whether
            // a still-pending due request is already blocked by another delivery before advancing
            // the due request itself.
            history.advanceDisappeared(to: date, calendar: calendar, pendingIDs: existingIDs)
            for request in existing where request.identifier == todayID {
                if let components = Self.fireComponents(request),
                   let fire = calendar.date(from: components), fire <= date,
                   history.isBlocked(identifier: request.identifier, fireDate: fire, calendar: calendar) {
                    blockedDuePendingIDs.insert(request.identifier)
                }
            }
            history.advance(to: date, calendar: calendar, pendingIDs: existingIDs)
        }
        let eligible = desired.filter { request in
            guard let components = Self.fireComponents(request),
                  let fire = calendar.date(from: components) else { return false }
            return !history.isBlocked(identifier: request.identifier, fireDate: fire, calendar: calendar)
        }
        let desiredByID = Dictionary(uniqueKeysWithValues: eligible.map { ($0.identifier, $0) })
        let removals = Set(existing.filter { old in
            let oldComponents = Self.fireComponents(old)
            if let new = desiredByID[old.identifier] { return oldComponents != Self.fireComponents(new) }
            // A due request can still be pending while iOS delivers it. Leave that
            // occurrence alone only when reconciling an enabled schedule at the cutoff
            // in the same time zone and no prior delivery already blocks it.
            if !desired.isEmpty, old.identifier == todayID,
               let oldComponents, let fire = calendar.date(from: oldComponents), fire <= date,
               !blockedDuePendingIDs.contains(old.identifier),
               scheduledTZsBeforeAdvance[old.identifier] == calendar.timeZone.identifier {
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
                history.scheduledTimeZones[Self.identifier] = calendar.timeZone.identifier
                history.advance(to: confirmedAt, calendar: calendar)
            }
            for id in removals.union([Self.identifier]) where pendingByID[id] == nil {
                history.scheduled.removeValue(forKey: id)
                history.scheduledTimeZones.removeValue(forKey: id)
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
                if !history.isBlocked(identifier: id, fireDate: fire, calendar: calendar) {
                    history.scheduled[id] = components
                    history.scheduledTimeZones[id] = calendar.timeZone.identifier
                }
            }
            guard !history.isBlocked(identifier: id, fireDate: fire, calendar: calendar) else { continue }
            do {
                try await center.add(request)
            } catch {
                if old == nil {
                    // An add the system rejected does not use up the day.
                    _ = editHistory {
                        $0.scheduled.removeValue(forKey: id)
                        $0.scheduledTimeZones.removeValue(forKey: id)
                    }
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
            let desired: [UNNotificationRequest]
            if Self.canSchedule(enabled: preferences.isNotificationEnabled, authorization: authorization) {
                desired = Self.requests(hour: preferences.reminderHour, soundEnabled: preferences.isSoundEnabled,
                                        snapshot: store.load(), now: self.now(), calendar: self.calendar(), ownerKey: AuthSession.shared.currentUser?.id ?? "")
            } else {
                desired = []
            }
            // Reconcile before caching authorization so a fresh install does not look like
            // pre-existing legacy notification state on its very first run.
            let error = await self.update(desired)
            preferences.notificationAuthorizationStatus = authorization
            return error
        }
    }
}
