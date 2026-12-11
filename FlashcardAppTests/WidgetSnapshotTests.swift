import RealmSwift
import UserNotifications
import XCTest
@testable import FlashcardApp

// MARK: - Fixtures

private var tokyo: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
    return calendar
}

/// 2027-01-15 12:00 in Tokyo (a Friday).
private let noon = Date(timeIntervalSince1970: 1_799_982_000)
private let day: TimeInterval = 86_400

private func snapshot(generatedAt: Date = noon, due: Int = 12, tomorrow: Int = 5, reviewed: Int = 4, streak: Int = 6, countsToday: Bool = true,
                      stations: [StudySnapshot.Station]? = nil) -> StudySnapshot {
    StudySnapshot(generatedAt: generatedAt, language: "vi", dueToday: due, dueTomorrow: tomorrow, reviewedToday: reviewed, streakDays: streak,
                  streakCountsToday: countsToday, lastStudyDate: generatedAt.addingTimeInterval(-3600),
                  stations: stations ?? [
                    .init(id: "workAM", name: "Work AM", startMinute: 570, isDone: true),
                    .init(id: "workPM", name: "Work PM", startMinute: 810, isDone: false),
                    .init(id: "shopping", name: "Shopping", startMinute: 1050, isDone: false),
                    .init(id: "evening", name: "Evening", startMinute: 1170, isDone: false)])
}

private final class MemorySnapshotStore: StudySnapshotStoring {
    var stored: StudySnapshot?
    var saves = 0
    func load() -> StudySnapshot? { stored }
    @discardableResult func save(_ snapshot: StudySnapshot) -> Bool { stored = snapshot; saves += 1; return true }
    func discard() { stored = nil }
}

// MARK: - Snapshot model, store and derivations

final class StudySnapshotTests: XCTestCase {

    func test_dueCountsDeriveTomorrowFromCumulativeCountsAndNeverGoNegative() {
        XCTAssertEqual(DueCounts(byEndOfToday: 12, byEndOfTomorrow: 17), DueCounts(today: 12, tomorrow: 5))
        XCTAssertEqual(DueCounts(byEndOfToday: 0, byEndOfTomorrow: 0), DueCounts(today: 0, tomorrow: 0))
        XCTAssertEqual(DueCounts(byEndOfToday: 9, byEndOfTomorrow: 4), DueCounts(today: 9, tomorrow: 0), "A glitch must not give a negative number")
        XCTAssertEqual(DueCounts(today: -3, tomorrow: -1), DueCounts(today: 0, tomorrow: 0))
    }

    func test_storeRoundTripsTheSnapshotThroughJSON() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = StudySnapshotStore(url: url)
        XCTAssertNil(store.load())
        let original = snapshot()
        XCTAssertTrue(store.save(original))
        XCTAssertEqual(StudySnapshotStore(url: url).load(), original)
        try store.discard()
        try store.discard()
        XCTAssertNil(store.load())
    }

    func test_storeIgnoresASnapshotFromANewerSchemaAndGarbage() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = StudySnapshotStore(url: url)
        var future = snapshot()
        future.schemaVersion = StudySnapshot.currentSchemaVersion + 1
        store.save(future)
        XCTAssertNil(store.load())
        try Data("not json".utf8).write(to: url)
        XCTAssertNil(store.load())
    }

    func test_withoutAnAppGroupTheStoreDoesNothing() {
        let store = StudySnapshotStore(url: nil)
        XCTAssertFalse(store.save(snapshot()))
        XCTAssertNil(store.load())
    }

    func test_sameDayShowsTheStoredNumbersAndTheNextUpcomingUnfinishedStation() {
        let display = snapshot().display(at: noon, calendar: tokyo)!
        XCTAssertEqual([display.dueToday, display.reviewedToday, display.streakDays], [12, 4, 6])
        XCTAssertEqual(display.dueTomorrow, 5)
        XCTAssertEqual(display.nextStation?.id, "workPM", "12:00 → 13:30 Work PM is next; the finished 09:30 stop is behind us")
        XCTAssertEqual(display.nextStation?.startTimeText, "13:30")
        XCTAssertEqual([display.stationsDone, display.stationsTotal], [1, 4])
        XCTAssertFalse(display.isFromEarlierDay)
    }

    func test_nextStationRollsForwardAsTheDayPassesAndEndsWithNone() {
        let s = snapshot()
        let evening = noon.addingTimeInterval(7 * 3600 + 15 * 60)   // 19:15
        XCTAssertEqual(s.display(at: evening, calendar: tokyo)?.nextStation?.id, "evening")
        let late = noon.addingTimeInterval(9 * 3600)                // 21:00
        XCTAssertNil(s.display(at: late, calendar: tokyo)?.nextStation)
    }

    func test_nextDayDueTomorrowBecomesDueTodayAndTheDaysAnswersAreForgotten() {
        let display = snapshot(due: 12, tomorrow: 5).display(at: noon.addingTimeInterval(day), calendar: tokyo)!
        XCTAssertEqual(display.dueToday, 17)
        XCTAssertNil(display.dueTomorrow, "Tomorrow's tomorrow is not known")
        XCTAssertEqual(display.reviewedToday, 0)
        XCTAssertEqual(display.stationsDone, 0)
        XCTAssertTrue(display.isFromEarlierDay)
    }

    func test_midnightRollsTheDueCountsButOnlyFourResetsAnswersAndStations() throws {
        let midnight = try XCTUnwrap(tokyo.date(byAdding: .day, value: 1, to: tokyo.startOfDay(for: noon)))
        let four = midnight.addingTimeInterval(4 * 3_600)
        let saved = snapshot()
        for date in [midnight, four.addingTimeInterval(-60)] {
            let overnight = try XCTUnwrap(saved.display(at: date, calendar: tokyo))
            XCTAssertEqual(overnight.dueToday, 17)
            XCTAssertEqual(overnight.reviewedToday, 4)
            XCTAssertEqual(overnight.stationsDone, 1)
            XCTAssertNil(overnight.nextStation)
        }
        for date in [four, four.addingTimeInterval(60)] {
            let morning = try XCTUnwrap(saved.display(at: date, calendar: tokyo))
            XCTAssertEqual(morning.reviewedToday, 0)
            XCTAssertEqual(morning.stationsDone, 0)
            XCTAssertEqual(morning.nextStation?.id, "workAM")
        }
        XCTAssertTrue(saved.refreshDates(after: midnight, calendar: tokyo).contains(four))
    }

    func test_snapshotDoesNotReuseCountsComputedInAnotherTimeZone() {
        let overview = StudyOverview(counts: DueCounts(today: 7, tomorrow: 2), reviewedToday: 3, lastStudyDate: noon,
                                     reviewDoneToday: false)
        let built = StudySnapshotBuilder.make(overview: overview, streak: nil, completed: [], now: noon,
                                              calendar: tokyo, language: .english)
        var hanoi = tokyo
        hanoi.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
        XCTAssertNotNil(built.display(at: noon, calendar: tokyo))
        XCTAssertNil(built.display(at: noon, calendar: hanoi))
    }

    func test_streakSurvivesOneDayOnlyWhenTheLastDayWasCounted() {
        let counted = snapshot(streak: 6, countsToday: true)
        XCTAssertEqual(counted.display(at: noon.addingTimeInterval(day), calendar: tokyo)?.streakDays, 6, "Yesterday counted: still keepable today")
        XCTAssertNil(counted.display(at: noon.addingTimeInterval(2 * day), calendar: tokyo), "The count is unknown beyond tomorrow")
        let notCounted = snapshot(streak: 6, countsToday: false)
        XCTAssertEqual(notCounted.display(at: noon, calendar: tokyo)?.streakDays, 6)
        XCTAssertEqual(notCounted.display(at: noon.addingTimeInterval(day), calendar: tokyo)?.streakDays, 0)
    }

    func test_aSnapshotFromAFutureDayCannotTellUsWhatIsDueToday() {
        XCTAssertNil(snapshot().display(at: noon.addingTimeInterval(-3 * day), calendar: tokyo))
    }

    func test_refreshDatesIncludeTheStationsAheadMidnightAndFourAM() {
        let dates = snapshot().refreshDates(after: noon, calendar: tokyo)
        let minutes = dates.map { tokyo.dateComponents([.hour, .minute], from: $0) }.map { ($0.hour ?? 0) * 60 + ($0.minute ?? 0) }
        XCTAssertEqual(minutes, [810, 1050, 1170, 0, 240])
        XCTAssertEqual(dates, dates.sorted())
        XCTAssertGreaterThan(dates.first!, noon)
    }

    func test_builderNamesStationsMarksDoneAndNeverInventsAStreak() {
        let overview = StudyOverview(counts: DueCounts(today: 7, tomorrow: 2), reviewedToday: 3, lastStudyDate: noon, reviewDoneToday: true)
        let built = StudySnapshotBuilder.make(overview: overview, streak: nil, completed: [.wake], now: noon, calendar: tokyo, language: .vietnamese)
        XCTAssertEqual([built.dueToday, built.dueTomorrow, built.reviewedToday], [7, 2, 3])
        XCTAssertEqual(built.streakDays, 0)
        XCTAssertFalse(built.streakCountsToday)
        XCTAssertEqual(built.language, "vi")
        XCTAssertEqual(built.stations.map(\.id), DayStationID.allCases.map(\.rawValue))
        XCTAssertEqual(built.stations.filter(\.isDone).map(\.id).sorted(), ["wake", "workPM"], "Stored marks plus the review the plan says is done")
        XCTAssertEqual(built.stations.first { $0.id == "workPM" }?.startTimeText, "13:30")
        XCTAssertEqual(built.lastStudyDate, noon)
    }

    func test_builderDoesNotTreatAnOldManualReviewStampAsACompletedReview() {
        let overview = StudyOverview(counts: DueCounts(today: 1, tomorrow: 0), reviewedToday: 0, lastStudyDate: nil,
                                     reviewDoneToday: false)
        let built = StudySnapshotBuilder.make(overview: overview, streak: nil, completed: [.workPM, .wake],
                                              now: noon, calendar: tokyo, language: .english)
        XCTAssertEqual(built.stations.filter(\.isDone).map(\.id), ["wake"])
    }

    func test_builderCarriesTheServersStreak() {
        let overview = StudyOverview(counts: DueCounts(today: 0, tomorrow: 0), reviewedToday: 0, lastStudyDate: nil, reviewDoneToday: false)
        let built = StudySnapshotBuilder.make(overview: overview, streak: AccountStreak(days: 9, countsToday: false), completed: [], now: noon,
                                              calendar: tokyo, language: .english)
        XCTAssertEqual(built.streakDays, 9)
        XCTAssertFalse(built.streakCountsToday)
    }

    func test_equivalenceIgnoresTheTimeOfDayButNotTheDayOrTheContent() {
        let a = snapshot()
        var regenerated = a
        regenerated.generatedAt = noon.addingTimeInterval(600)
        XCTAssertTrue(StudySnapshotBuilder.isEquivalent(a, regenerated, calendar: tokyo))
        regenerated.generatedAt = noon.addingTimeInterval(day)
        XCTAssertFalse(StudySnapshotBuilder.isEquivalent(a, regenerated, calendar: tokyo))
        XCTAssertFalse(StudySnapshotBuilder.isEquivalent(a, snapshot(due: 11), calendar: tokyo))
    }
}

// MARK: - Deep links, router and intents

final class StudyDeepLinkTests: XCTestCase {

    func test_reviewLinkRoundTrips() throws {
        XCTAssertEqual(StudyDeepLink.reviewDue.url.absoluteString, "kiokoto://review/due")
        XCTAssertEqual(StudyDeepLink(url: try XCTUnwrap(URL(string: "kiokoto://review/due"))), .reviewDue)
        XCTAssertEqual(StudyDeepLink(url: StudyDeepLink.reviewDue.url), .reviewDue)
    }

    func test_dictionaryLinkCarriesTheQueryIncludingJapaneseAndSpaces() throws {
        for query in ["食べる", "to eat", "a&b=c"] {
            let url = StudyDeepLink.dictionarySearch(query: query).url
            XCTAssertEqual(StudyDeepLink(url: url), .dictionarySearch(query: query), query)
        }
        XCTAssertEqual(StudyDeepLink(url: try XCTUnwrap(URL(string: "kiokoto://dictionary"))), .dictionarySearch(query: nil))
        XCTAssertEqual(StudyDeepLink(url: StudyDeepLink.dictionarySearch(query: "  ").url), .dictionarySearch(query: nil), "A blank query opens the Dictionary only")
    }

    func test_otherSchemesAndUnknownLinksAreNotOurs() throws {
        XCTAssertNil(StudyDeepLink(url: try XCTUnwrap(URL(string: "com.googleusercontent.apps.123:/oauth2redirect"))))
        XCTAssertNil(StudyDeepLink(url: try XCTUnwrap(URL(string: "https://kiokoto.com/review/due"))))
        XCTAssertNil(StudyDeepLink(url: try XCTUnwrap(URL(string: "kiokoto://review/other"))))
        XCTAssertNil(StudyDeepLink(url: try XCTUnwrap(URL(string: "kiokoto://unknown"))))
    }

    func test_routerHoldsARequestUntilItIsConsumedOnce() throws {
        let router = DeepLinkRouter()
        let center = NotificationCenter()
        var posted = 0
        let observer = center.addObserver(forName: DeepLinkRouter.didRequest, object: nil, queue: nil) { _ in posted += 1 }
        defer { center.removeObserver(observer) }

        XCTAssertNil(router.consume())
        router.request(.reviewDue, center: center)
        XCTAssertEqual(posted, 1)
        XCTAssertEqual(router.pending, .reviewDue)
        XCTAssertEqual(router.consume(), .reviewDue)
        XCTAssertNil(router.consume(), "A link is acted on once")
    }

    func test_routerHandlesOnlyOurURLs() throws {
        let router = DeepLinkRouter()
        let center = NotificationCenter()
        XCTAssertFalse(router.handle(url: try XCTUnwrap(URL(string: "com.googleusercontent.apps.1:/cb")), center: center))
        XCTAssertNil(router.pending)
        XCTAssertTrue(router.handle(url: StudyDeepLink.dictionarySearch(query: "水").url, center: center))
        XCTAssertEqual(router.consume(), .dictionarySearch(query: "水"))
    }

    func test_dueCountIntentReadsTheSnapshotWithoutTheAppAndRollsOverMidnight() throws {
        let store = MemorySnapshotStore()
        XCTAssertThrowsError(try DueCountIntent.dueCount(store: store, now: noon, calendar: tokyo), "No snapshot: no number is invented") {
            XCTAssertEqual($0 as? StudyIntentError, StudyIntentError.noSnapshot)
        }
        store.stored = snapshot(due: 12, tomorrow: 5)
        XCTAssertEqual(try DueCountIntent.dueCount(store: store, now: noon, calendar: tokyo), 12)
        XCTAssertEqual(try DueCountIntent.dueCount(store: store, now: noon.addingTimeInterval(day), calendar: tokyo), 17)
        XCTAssertThrowsError(try DueCountIntent.dueCount(store: store, now: noon.addingTimeInterval(2 * day), calendar: tokyo))
    }

    func test_searchDictionaryIntentOpensTheDictionaryLinkForItsQuery() {
        XCTAssertEqual(SearchDictionaryIntent(query: "食べる").query, "食べる")
        XCTAssertEqual(SearchDictionaryIntent.link(for: "食べる"), .dictionarySearch(query: "食べる"))
        XCTAssertEqual(SearchDictionaryIntent.link(for: ""), .dictionarySearch(query: ""))
        XCTAssertEqual(StudyDeepLink(url: SearchDictionaryIntent.link(for: "").url), .dictionarySearch(query: nil))
    }
}

// MARK: - The one daily reminder

final class DailyStudyReminderScheduleTests: XCTestCase {

    private func requests(hour: Int = 19, sound: Bool = false, due: StudySnapshot? = snapshot(),
                          now: Date = noon) -> [UNNotificationRequest] {
        DailyStudyReminder.requests(hour: hour, soundEnabled: sound, snapshot: due, now: now, calendar: tokyo)
    }

    func test_zeroDueStillRemindsWithNeutralCopy() throws {
        let first = try XCTUnwrap(requests(due: snapshot(due: 0)).first)
        XCTAssertEqual(first.content.body, NSLocalizedString("A few minutes of review today will help you remember more.", comment: ""))
    }

    func test_completionSuppressesOnlyTheMatchingLearnerAndStudyDay() throws {
        var completed = snapshot(due: 0)
        completed.reviewCompletedTimeZone = tokyo.timeZone.identifier
        completed.ownerKey = ""
        let reminders = requests(due: completed)
        let first = try XCTUnwrap(reminders.first?.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(first.dateComponents.day, 16)

        let other = DailyStudyReminder.requests(hour: 19, soundEnabled: false, snapshot: completed,
                                                now: noon, calendar: tokyo, ownerKey: "another-learner")
        XCTAssertEqual((other.first?.trigger as? UNCalendarNotificationTrigger)?.dateComponents.day, 15)
        XCTAssertEqual(other.first?.content.body, NSLocalizedString("A few minutes of review today will help you remember more.", comment: ""))

        completed.reviewCompletedTimeZone = "America/Los_Angeles"
        XCTAssertEqual((requests(due: completed).first?.trigger as? UNCalendarNotificationTrigger)?.dateComponents.day, 15)
        completed.reviewCompletedTimeZone = tokyo.timeZone.identifier
        completed.generatedAt = noon.addingTimeInterval(-day)
        XCTAssertEqual((requests(due: completed).first?.trigger as? UNCalendarNotificationTrigger)?.dateComponents.day, 15)
    }

    func test_oneReminderPerCalendarDayWithNumbersOnlyForKnownDays() throws {
        let reminders = requests()
        XCTAssertEqual(reminders.count, 14)
        XCTAssertEqual(Set(reminders.map(\.identifier)).count, reminders.count)
        let triggers = try reminders.map { try XCTUnwrap($0.trigger as? UNCalendarNotificationTrigger) }
        XCTAssertTrue(triggers.allSatisfy { !$0.repeats && $0.dateComponents.hour == 19 })
        XCTAssertEqual(triggers.prefix(3).compactMap { $0.dateComponents.day }, [15, 16, 17])
        XCTAssertTrue(reminders.allSatisfy { DailyStudyReminder.owns($0.identifier) && $0.content.sound == nil })
        XCTAssertTrue(reminders[0].content.body.contains("12"))
        XCTAssertTrue(reminders[1].content.body.contains("17"))
        XCTAssertEqual(reminders[2].content.body, NSLocalizedString("A few minutes of review today will help you remember more.", comment: ""))
        XCTAssertEqual(reminders[0].content.userInfo["url"] as? String, "kiokoto://review/due")
    }

    func test_afterTheChosenHourTheFirstReminderIsTomorrow() throws {
        let first = try XCTUnwrap(requests(now: noon.addingTimeInterval(8 * 3600)).first)
        let trigger = try XCTUnwrap(first.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(trigger.dateComponents.day, 16)
        XCTAssertTrue(first.content.body.contains("17"))
    }

    func test_reschedulingTracksTimeTextAndSound() throws {
        let current = try XCTUnwrap(requests().first)
        XCTAssertFalse(DailyStudyReminder.needsRescheduling(existing: current, desired: try XCTUnwrap(requests().first)))
        XCTAssertTrue(DailyStudyReminder.needsRescheduling(existing: current, desired: try XCTUnwrap(requests(hour: 14).first)))
        XCTAssertTrue(DailyStudyReminder.needsRescheduling(existing: current, desired: try XCTUnwrap(requests(sound: true).first)))
        XCTAssertTrue(DailyStudyReminder.needsRescheduling(existing: current, desired: try XCTUnwrap(requests(due: snapshot(due: 3)).first)))
        XCTAssertTrue(DailyStudyReminder.needsRescheduling(existing: nil, desired: current))
    }

    func test_defaultReminderHourIsSevenInTheEvening() {
        let defaults = UserDefaults.standard
        let key = "com.flashcardapp.settings.reminderHour"
        let saved = defaults.object(forKey: key)
        defer { defaults.set(saved, forKey: key) }
        defaults.removeObject(forKey: key)
        XCTAssertEqual(UserDefaultsPreferences.shared.reminderHour, 19)
    }
}

@MainActor
final class DailyStudyReminderReconciliationTests: XCTestCase {
    private final class NotificationCenterStub: StudyReminderNotifications {
        var pending: [String: UNNotificationRequest] = [:]
        var nextAdd: (() async -> Void)?
        var deliveries: [StudyReminderDelivery] = []
        var beforeRemoval: (() -> Void)?
        var authorization: UNAuthorizationStatus = .authorized

        func authorizationStatus() async -> UNAuthorizationStatus { authorization }
        func pendingNotificationRequests() async -> [UNNotificationRequest] { Array(pending.values) }
        func deliveredStudyReminders() async -> [StudyReminderDelivery] { deliveries }
        func removePendingNotificationRequests(withIdentifiers ids: [String]) {
            beforeRemoval?()
            for id in ids { pending.removeValue(forKey: id) }
        }
        func removeDeliveredNotifications(withIdentifiers ids: [String]) {}

        func add(_ request: UNNotificationRequest) async throws {
            let pause = nextAdd
            nextAdd = nil
            await pause?()
            pending[request.identifier] = request
        }
    }

    private final class Preferences: UserPreferencesInterface {
        var appearance = "system"
        var language = "system"
        var isNotificationEnabled = true
        var reminderHour = 19
        var notificationAuthorizationStatus: UNAuthorizationStatus = .authorized
        var isSoundEnabled = false
    }

    func test_restoreQueuedDuringSettingsAddUsesTheHourCommittedBySettings() async {
        let suite = "reminder-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let center = NotificationCenterStub()
        let preferences = Preferences()
        let reminder = DailyStudyReminder(center: center, defaults: defaults, now: { noon }, calendar: { tokyo })
        let adding = expectation(description: "Settings add suspended before committing its hour")
        var resumeAdd: CheckedContinuation<Void, Never>?
        center.nextAdd = {
            await withCheckedContinuation { continuation in
                resumeAdd = continuation
                adding.fulfill()
            }
        }
        let saved = expectation(description: "Settings saved")
        reminder.schedule(hour: 20, soundEnabled: false, store: MemorySnapshotStore()) { error in
            XCTAssertNil(error)
            preferences.reminderHour = 20
            saved.fulfill()
        }
        await fulfillment(of: [adding], timeout: 5)
        XCTAssertEqual(preferences.reminderHour, 19)

        let restored = expectation(description: "Snapshot restore finished")
        reminder.restoreIfNeeded(preferences: preferences, store: MemorySnapshotStore()) { error in
            XCTAssertNil(error)
            restored.fulfill()
        }
        resumeAdd?.resume()
        await fulfillment(of: [saved, restored], timeout: 5, enforceOrder: true)
        let hours = center.pending.values.compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.dateComponents.hour }
        XCTAssertEqual(hours.count, 14)
        XCTAssertEqual(Set(hours), [20])
    }

    func test_acceptedHourIsSavedAfterLanguageReloadReleasesTheSettingsScreen() {
        let interactor = MockSettingInteractor()
        interactor.language = "en"
        interactor.reminderHour = 19
        interactor.deferSchedules = true
        let wireframe = MockSettingWireframe()
        var presenter: SettingPresenter? = SettingPresenter(interactor: interactor, wireframe: wireframe)
        presenter?.selectChoice(id: "reminder_time", optionID: "20")
        presenter?.selectChoice(id: "language", optionID: "vi")
        if wireframe.languageReloadCount > 0 { presenter = nil } // Rebuilding Main releases Settings.

        interactor.finishNextSchedule()
        XCTAssertEqual(interactor.reminderHour, 20)
        XCTAssertEqual(wireframe.languageReloadCount, 1)
    }

    private func restore(_ reminder: DailyStudyReminder, preferences: Preferences) async {
        await withCheckedContinuation { continuation in
            reminder.restoreIfNeeded(preferences: preferences, store: MemorySnapshotStore()) { error in
                XCTAssertNil(error)
                continuation.resume()
            }
        }
    }

    private var todayID: String {
        DailyStudyReminder.identifier + "." + AccountStreak.dayKey(noon, calendar: tokyo)
    }

    private func upgradeFixture(hasLegacySchedule: Bool = true) throws
        -> (NotificationCenterStub, Preferences, UserDefaults) {
        let suite = "reminder-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        let center = NotificationCenterStub()
        if hasLegacySchedule {
            let id = DailyStudyReminder.identifier
            center.pending[id] = UNNotificationRequest(identifier: id, content: UNMutableNotificationContent(),
                trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 19, minute: 0), repeats: true))
        }
        return (center, Preferences(), defaults)
    }

    func test_upgradeAfterDismissedLegacyReminderKeepsTodayConsumedAcrossHourChangeAndToggle() async throws {
        let (center, preferences, defaults) = try upgradeFixture()
        let now = noon.addingTimeInterval(7.5 * 3600)
        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { tokyo })
        }

        await restore(makeReminder(), preferences: preferences)
        XCTAssertNil(center.pending[DailyStudyReminder.identifier])

        preferences.reminderHour = 20
        await restore(makeReminder(), preferences: preferences)
        XCTAssertNil(center.pending[todayID])
        preferences.isNotificationEnabled = false
        await restore(makeReminder(), preferences: preferences)
        XCTAssertTrue(center.pending.isEmpty)
        preferences.isNotificationEnabled = true
        await restore(makeReminder(), preferences: preferences)
        XCTAssertNil(center.pending[todayID])
        let tomorrow = try XCTUnwrap(tokyo.date(byAdding: .day, value: 1, to: now))
        let tomorrowID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(tomorrow, calendar: tokyo)
        let trigger = center.pending[tomorrowID]?.trigger as? UNCalendarNotificationTrigger
        XCTAssertEqual(trigger?.dateComponents.hour, 20)
    }

    func test_upgradeDoesNotRebookTodayAfterTheOldAppReplacedItsRepeatingReminder() async throws {
        let (center, preferences, defaults) = try upgradeFixture()
        let legacyID = DailyStudyReminder.identifier
        let deliveredAt = noon.addingTimeInterval(7 * 3600)
        center.deliveries = [StudyReminderDelivery(identifier: legacyID, date: deliveredAt)]
        center.deliveries = [] // Simulate the user clearing the delivered banner from Notification Center.
        try await center.add(UNNotificationRequest(identifier: legacyID, content: UNMutableNotificationContent(),
            trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 20, minute: 0), repeats: true)))
        preferences.reminderHour = 20
        let now = deliveredAt.addingTimeInterval(30 * 60)
        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { tokyo })
        }

        await restore(makeReminder(), preferences: preferences)
        XCTAssertNil(center.pending[legacyID])
        XCTAssertNil(center.pending[todayID])

        preferences.isNotificationEnabled = false
        await restore(makeReminder(), preferences: preferences)
        preferences.isNotificationEnabled = true
        preferences.reminderHour = 21
        await restore(makeReminder(), preferences: preferences)
        XCTAssertNil(center.pending[todayID])
        let tomorrow = try XCTUnwrap(tokyo.date(byAdding: .day, value: 1, to: now))
        let tomorrowID = legacyID + "." + AccountStreak.dayKey(tomorrow, calendar: tokyo)
        let trigger = center.pending[tomorrowID]?.trigger as? UNCalendarNotificationTrigger
        XCTAssertEqual(trigger?.dateComponents.hour, 21)
    }

    func test_upgradeBeforeFireWithMatchingSavedHourSkipsTodayAndResumesTomorrow() async throws {
        let (center, preferences, defaults) = try upgradeFixture()
        let reminder = DailyStudyReminder(center: center, defaults: defaults, now: { noon }, calendar: { tokyo })

        await restore(reminder, preferences: preferences)

        XCTAssertNil(center.pending[DailyStudyReminder.identifier])
        XCTAssertNil(center.pending[todayID])
        let tomorrow = try XCTUnwrap(tokyo.date(byAdding: .day, value: 1, to: noon))
        let tomorrowID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(tomorrow, calendar: tokyo)
        let trigger = center.pending[tomorrowID]?.trigger as? UNCalendarNotificationTrigger
        XCTAssertEqual(trigger?.dateComponents.hour, 19)
        XCTAssertEqual(trigger?.repeats, false)
        XCTAssertEqual(center.pending.count, 13)
    }

    func test_upgradeBeforeFireThenSettingsHourChangeKeepsTodayConsumedAndUpdatesTomorrow() async throws {
        let (center, preferences, defaults) = try upgradeFixture()
        let reminder = DailyStudyReminder(center: center, defaults: defaults, now: { noon }, calendar: { tokyo })
        await restore(reminder, preferences: preferences)

        await withCheckedContinuation { continuation in
            reminder.schedule(hour: 21, soundEnabled: false, store: MemorySnapshotStore()) { error in
                XCTAssertNil(error)
                continuation.resume()
            }
        }

        XCTAssertNil(center.pending[todayID])
        let tomorrow = try XCTUnwrap(tokyo.date(byAdding: .day, value: 1, to: noon))
        let tomorrowID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(tomorrow, calendar: tokyo)
        let trigger = center.pending[tomorrowID]?.trigger as? UNCalendarNotificationTrigger
        XCTAssertEqual(trigger?.dateComponents.hour, 21)
        XCTAssertEqual(center.pending.count, 13)
    }

    func test_upgradeBeforeLegacyFireWithDifferentSavedHourReservesUpgradeDayAndResumesTomorrow() async throws {
        let (center, preferences, defaults) = try upgradeFixture()
        preferences.reminderHour = 20
        var now = noon
        let reminder = DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { tokyo })
        await restore(reminder, preferences: preferences)
        XCTAssertNil(center.pending[DailyStudyReminder.identifier])
        XCTAssertNil(center.pending[todayID])
        let tomorrow = try XCTUnwrap(tokyo.date(byAdding: .day, value: 1, to: noon))
        let tomorrowID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(tomorrow, calendar: tokyo)
        let trigger = try XCTUnwrap(center.pending[tomorrowID]?.trigger as? UNCalendarNotificationTrigger)
        XCTAssertFalse(trigger.repeats)
        XCTAssertEqual(trigger.dateComponents.hour, 20)
        XCTAssertEqual(center.pending.count, 13)

        now = noon.addingTimeInterval(7.5 * 3600)
        preferences.reminderHour = 21
        await restore(reminder, preferences: preferences)
        XCTAssertNil(center.pending[todayID])
        let replacement = try XCTUnwrap(center.pending[tomorrowID]?.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(replacement.dateComponents.hour, 21)
        XCTAssertEqual(center.pending.count, 13)
    }

    func test_upgradeBoundaryMatrixNeverProducesTwoRemindersAndResumesDailyFromTomorrow() async throws {
        struct Scenario {
            let name: String
            let legacyHour: Int
            let chosenHour: Int
            let upgradeHour: Int
            let upgradeMinute: Int
            let priorDeliveriesToday: Int
        }

        let scenarios: [Scenario] = [
            // Round 6 4x3 boundary matrix around legacy 19:00
            Scenario(name: "before 18:00 chosen 17:00", legacyHour: 19, chosenHour: 17, upgradeHour: 18, upgradeMinute: 0, priorDeliveriesToday: 0),
            Scenario(name: "before 18:00 chosen 18:00", legacyHour: 19, chosenHour: 18, upgradeHour: 18, upgradeMinute: 0, priorDeliveriesToday: 0),
            Scenario(name: "before 18:00 chosen 20:00", legacyHour: 19, chosenHour: 20, upgradeHour: 18, upgradeMinute: 0, priorDeliveriesToday: 0),
            Scenario(name: "cutoff 19:00 delivered first chosen 18:00", legacyHour: 19, chosenHour: 18, upgradeHour: 19, upgradeMinute: 0, priorDeliveriesToday: 1),
            Scenario(name: "cutoff 19:00 delivered first chosen 19:00", legacyHour: 19, chosenHour: 19, upgradeHour: 19, upgradeMinute: 0, priorDeliveriesToday: 1),
            Scenario(name: "cutoff 19:00 delivered first chosen 20:00", legacyHour: 19, chosenHour: 20, upgradeHour: 19, upgradeMinute: 0, priorDeliveriesToday: 1),
            Scenario(name: "cutoff 19:00 removed before delivery chosen 18:00", legacyHour: 19, chosenHour: 18, upgradeHour: 19, upgradeMinute: 0, priorDeliveriesToday: 0),
            Scenario(name: "cutoff 19:00 removed before delivery chosen 19:00", legacyHour: 19, chosenHour: 19, upgradeHour: 19, upgradeMinute: 0, priorDeliveriesToday: 0),
            Scenario(name: "cutoff 19:00 removed before delivery chosen 20:00", legacyHour: 19, chosenHour: 20, upgradeHour: 19, upgradeMinute: 0, priorDeliveriesToday: 0),
            Scenario(name: "after 20:00 cleared 19:00 chosen 19:00", legacyHour: 19, chosenHour: 19, upgradeHour: 20, upgradeMinute: 0, priorDeliveriesToday: 1),
            Scenario(name: "after 20:00 cleared 19:00 chosen 20:00", legacyHour: 19, chosenHour: 20, upgradeHour: 20, upgradeMinute: 0, priorDeliveriesToday: 1),
            Scenario(name: "after 20:00 cleared 19:00 chosen 21:00", legacyHour: 19, chosenHour: 21, upgradeHour: 20, upgradeMinute: 0, priorDeliveriesToday: 1),
            // Indistinguishable empty-delivered pairs across hours
            Scenario(name: "19:30 always 20:00", legacyHour: 20, chosenHour: 20, upgradeHour: 19, upgradeMinute: 30, priorDeliveriesToday: 0),
            Scenario(name: "19:30 cleared 19:00 changed to 20:00", legacyHour: 20, chosenHour: 20, upgradeHour: 19, upgradeMinute: 30, priorDeliveriesToday: 1),
            Scenario(name: "17:30 always 18:00", legacyHour: 18, chosenHour: 18, upgradeHour: 17, upgradeMinute: 30, priorDeliveriesToday: 0),
            Scenario(name: "17:30 cleared 17:00 changed to 18:00", legacyHour: 18, chosenHour: 18, upgradeHour: 17, upgradeMinute: 30, priorDeliveriesToday: 1),
            Scenario(name: "12:00 always 19:00", legacyHour: 19, chosenHour: 19, upgradeHour: 12, upgradeMinute: 0, priorDeliveriesToday: 0),
            Scenario(name: "12:00 cleared 08:00 changed to 19:00", legacyHour: 19, chosenHour: 19, upgradeHour: 12, upgradeMinute: 0, priorDeliveriesToday: 1),
            Scenario(name: "00:30 cleared 00:00 changed to 19:00", legacyHour: 19, chosenHour: 19, upgradeHour: 0, upgradeMinute: 30, priorDeliveriesToday: 1),
            // Legacy default 20:00 migrating to new default 19:00
            Scenario(name: "18:00 legacy default 20:00 to new default 19:00", legacyHour: 20, chosenHour: 19, upgradeHour: 18, upgradeMinute: 0, priorDeliveriesToday: 0),
            Scenario(name: "20:30 cleared legacy default 20:00 to new default 19:00", legacyHour: 20, chosenHour: 19, upgradeHour: 20, upgradeMinute: 30, priorDeliveriesToday: 1)
        ]

        let dayStart = tokyo.startOfDay(for: noon)
        for scenario in scenarios {
            let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
            let legacyID = DailyStudyReminder.identifier
            center.pending[legacyID] = UNNotificationRequest(
                identifier: legacyID,
                content: UNMutableNotificationContent(),
                trigger: UNCalendarNotificationTrigger(
                    dateMatching: DateComponents(hour: scenario.legacyHour, minute: 0),
                    repeats: true
                )
            )
            preferences.reminderHour = scenario.chosenHour
            let upgradeNow = try XCTUnwrap(tokyo.date(bySettingHour: scenario.upgradeHour, minute: scenario.upgradeMinute, second: 0, of: dayStart))

            // Run restoreIfNeeded twice with fresh coordinators sharing UserDefaults.
            for _ in 0..<2 {
                let coordinator = DailyStudyReminder(center: center, defaults: defaults, now: { upgradeNow }, calendar: { tokyo })
                await restore(coordinator, preferences: preferences)
            }

            XCTAssertNil(center.pending[legacyID], "Legacy trigger must be removed for \(scenario.name)")
            let pendingToday = center.pending[todayID] == nil ? 0 : 1
            let totalToday = scenario.priorDeliveriesToday + pendingToday
            XCTAssertLessThanOrEqual(totalToday, 1, "Never two reminders in one day for \(scenario.name)")
            XCTAssertEqual(totalToday, scenario.priorDeliveriesToday, "Upgrade day reserves against duplicates for \(scenario.name)")

            // Every day from tomorrow through day +13 has exactly one non-repeating reminder at chosenHour.
            for offset in 1...13 {
                let targetDay = try XCTUnwrap(tokyo.date(byAdding: .day, value: offset, to: dayStart))
                let id = legacyID + "." + AccountStreak.dayKey(targetDay, calendar: tokyo)
                let request = try XCTUnwrap(center.pending[id], "Missing day +\(offset) reminder for \(scenario.name)")
                let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
                XCTAssertFalse(trigger.repeats, "Day +\(offset) must be non-repeating for \(scenario.name)")
                XCTAssertEqual(trigger.dateComponents.hour, scenario.chosenHour, "Wrong hour on day +\(offset) for \(scenario.name)")
                XCTAssertEqual(trigger.dateComponents.minute, 0, "Wrong minute on day +\(offset) for \(scenario.name)")
                let fireDate = try XCTUnwrap(tokyo.date(from: trigger.dateComponents))
                XCTAssertGreaterThan(fireDate, upgradeNow, "Pending trigger must be in the future for \(scenario.name)")
            }
        }
    }

    func test_missedReminderOccursOnlyOnAmbiguousUpgradeDayAndNeverFromNextDayOnward() async throws {
        let (center, preferences, defaults) = try upgradeFixture() // legacy 19:00, default chosen 19:00
        let dayStart = tokyo.startOfDay(for: noon)
        var now = noon

        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { tokyo })
        }

        // Day 0 (upgrade day, 12:00): ambiguous legacy trigger reserves today so no duplicate can occur.
        await restore(makeReminder(), preferences: preferences)
        XCTAssertNil(center.pending[DailyStudyReminder.identifier])
        XCTAssertNil(center.pending[todayID])

        // Day +1 (12:00, before default 19:00): exactly one reminder scheduled for day +1, never skipped.
        let day1 = try XCTUnwrap(tokyo.date(byAdding: .day, value: 1, to: dayStart))
        let day1ID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(day1, calendar: tokyo)
        now = try XCTUnwrap(tokyo.date(bySettingHour: 12, minute: 0, second: 0, of: day1))
        await restore(makeReminder(), preferences: preferences)
        let day1Trigger = try XCTUnwrap(center.pending[day1ID]?.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(day1Trigger.dateComponents.hour, 19)
        XCTAssertFalse(day1Trigger.repeats)
        XCTAssertEqual(center.pending.count, 14)

        // Changing hour before fire on day +1 keeps one reminder for day +1 at the new time.
        preferences.reminderHour = 21
        await restore(makeReminder(), preferences: preferences)
        let movedDay1 = try XCTUnwrap(center.pending[day1ID]?.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(movedDay1.dateComponents.hour, 21)

        // After day +1 delivers at 21:00 and is cleared, day +1 stays consumed and day +2 stays scheduled.
        now = try XCTUnwrap(tokyo.date(bySettingHour: 21, minute: 30, second: 0, of: day1))
        center.pending.removeValue(forKey: day1ID)
        preferences.reminderHour = 22
        await restore(makeReminder(), preferences: preferences)
        XCTAssertNil(center.pending[day1ID])

        let day2 = try XCTUnwrap(tokyo.date(byAdding: .day, value: 2, to: dayStart))
        let day2ID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(day2, calendar: tokyo)
        now = try XCTUnwrap(tokyo.date(bySettingHour: 10, minute: 0, second: 0, of: day2))
        await restore(makeReminder(), preferences: preferences)
        let day2Trigger = try XCTUnwrap(center.pending[day2ID]?.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(day2Trigger.dateComponents.hour, 22)
        XCTAssertEqual(center.pending.count, 14)
    }

    func test_freshInstallBeforeChosenHourSchedulesTodayAndDoesNotSkip() async throws {
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        let reminder = DailyStudyReminder(center: center, defaults: defaults, now: { noon }, calendar: { tokyo })

        await restore(reminder, preferences: preferences)

        let trigger = try XCTUnwrap(center.pending[todayID]?.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(trigger.dateComponents.hour, 19)
        XCTAssertFalse(trigger.repeats)
        XCTAssertEqual(center.pending.count, 14)

        await withCheckedContinuation { continuation in
            reminder.schedule(hour: 21, soundEnabled: false, store: MemorySnapshotStore()) { error in
                XCTAssertNil(error)
                continuation.resume()
            }
        }
        let updated = try XCTUnwrap(center.pending[todayID]?.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(updated.dateComponents.hour, 21)
        XCTAssertEqual(center.pending.count, 14)
    }

    func test_upgradeWhileRemovingLegacyScheduleCanCrossItsFireTime() async throws {
        let (center, preferences, defaults) = try upgradeFixture()
        preferences.reminderHour = 20
        var now = noon.addingTimeInterval(7 * 3600 - 1)
        center.beforeRemoval = { now = noon.addingTimeInterval(7 * 3600) }
        let reminder = DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { tokyo })
        await restore(reminder, preferences: preferences)
        XCTAssertNil(center.pending[DailyStudyReminder.identifier])
        XCTAssertNil(center.pending[todayID])
        XCTAssertEqual(center.pending.count, 13)
    }

    func test_upgradeUsesSameDayDeliveryEvenWithoutTheLegacySchedule() async throws {
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        center.deliveries = [StudyReminderDelivery(identifier: DailyStudyReminder.identifier, date: noon)]
        let reminder = DailyStudyReminder(center: center, defaults: defaults, now: { noon }, calendar: { tokyo })
        await restore(reminder, preferences: preferences)
        XCTAssertNil(center.pending[todayID])
        XCTAssertEqual(center.pending.count, 13)
    }

    func test_dismissedReminderSurvivesCoordinatorRecreationAndAToggleCycle() async {
        let suite = "reminder-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let center = NotificationCenterStub()
        let preferences = Preferences()
        var now = noon
        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: UserDefaults(suiteName: suite)!, now: { now }, calendar: { tokyo })
        }
        await restore(makeReminder(), preferences: preferences)
        XCTAssertNotNil(center.pending[todayID])

        now = noon.addingTimeInterval(7.5 * 3600)
        center.pending.removeValue(forKey: todayID) // iOS fired at 19:00 and the user cleared the banner.
        preferences.reminderHour = 20
        await restore(makeReminder(), preferences: preferences)
        XCTAssertNil(center.pending[todayID])
        preferences.isNotificationEnabled = false
        await restore(makeReminder(), preferences: preferences)
        XCTAssertTrue(center.pending.isEmpty)
        preferences.isNotificationEnabled = true
        await restore(makeReminder(), preferences: preferences)
        XCTAssertNil(center.pending[todayID])
        XCTAssertTrue(center.pending.values.contains {
            ($0.trigger as? UNCalendarNotificationTrigger)?.dateComponents.day == 16
        })
    }

    func test_dismissedReminderUsesTheTriggerLocalHourAfterATimeZoneChange() async {
        let suite = "reminder-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let center = NotificationCenterStub()
        let preferences = Preferences()
        var calendar = tokyo
        var now = noon
        let reminder = DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
        await restore(reminder, preferences: preferences)
        XCTAssertNotNil(center.pending[todayID])

        calendar.timeZone = TimeZone(identifier: "Australia/Sydney")!
        now = noon.addingTimeInterval(5.5 * 3600) // 19:30 Sydney, 17:30 Tokyo.
        center.pending.removeValue(forKey: todayID)
        preferences.reminderHour = 20
        await restore(reminder, preferences: preferences)
        XCTAssertNil(center.pending[todayID])
    }

    func test_cancelBeforeFireAllowsANewReminderForToday() async {
        let suite = "reminder-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let center = NotificationCenterStub()
        let preferences = Preferences()
        var now = noon
        let reminder = DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { tokyo })
        await restore(reminder, preferences: preferences)
        preferences.isNotificationEnabled = false
        await restore(reminder, preferences: preferences)
        XCTAssertTrue(center.pending.isEmpty)

        now = noon.addingTimeInterval(7.5 * 3600)
        preferences.isNotificationEnabled = true
        preferences.reminderHour = 20
        await restore(reminder, preferences: preferences)
        let trigger = center.pending[todayID]?.trigger as? UNCalendarNotificationTrigger
        XCTAssertEqual(trigger?.dateComponents.hour, 20)
    }

    func test_dismissedReminderStaysConsumedWhenTheLocalClockMovesBack() async {
        let suite = "reminder-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let center = NotificationCenterStub()
        let preferences = Preferences()
        var calendar = tokyo
        var now = noon
        let reminder = DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
        await restore(reminder, preferences: preferences)
        XCTAssertNotNil(center.pending[todayID])

        now = noon.addingTimeInterval(7.5 * 3600) // 19:30 Tokyo, after the dismissed reminder.
        center.pending.removeValue(forKey: todayID)
        calendar.timeZone = TimeZone(identifier: "Asia/Singapore")! // 18:30, on the same date.
        preferences.reminderHour = 20
        await restore(reminder, preferences: preferences)
        XCTAssertNil(center.pending[todayID])
    }

    func test_reconciliationLetsAnAlreadyDuePendingReminderFinish() async {
        let suite = "reminder-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let center = NotificationCenterStub()
        let preferences = Preferences()
        var now = noon
        let reminder = DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { tokyo })
        await restore(reminder, preferences: preferences)
        XCTAssertNotNil(center.pending[todayID])

        now = noon.addingTimeInterval(7 * 3600)
        preferences.reminderHour = 20
        await restore(reminder, preferences: preferences)
        let trigger = center.pending[todayID]?.trigger as? UNCalendarNotificationTrigger
        XCTAssertEqual(trigger?.dateComponents.hour, 19)
    }

    func test_upgradeAfterLegacyToggleOffDoesNotRebookUpgradeDayWhenReenabled() async throws {
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        // Legacy 061d0e6 delivered at 17:00, then user toggled notifications OFF at 17:10 (cancel() cleared pending & delivered).
        defaults.set(false, forKey: "com.flashcardapp.settings.notification")
        defaults.set(UNAuthorizationStatus.authorized.rawValue, forKey: "com.flashcardapp.settings.notificationAuthStatus")
        defaults.set(17, forKey: "com.flashcardapp.settings.reminderHour")
        preferences.isNotificationEnabled = false
        preferences.reminderHour = 17
        preferences.notificationAuthorizationStatus = .authorized

        let dayStart = tokyo.startOfDay(for: noon)
        let upgradeNow = try XCTUnwrap(tokyo.date(bySettingHour: 17, minute: 30, second: 0, of: dayStart))
        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { upgradeNow }, calendar: { tokyo })
        }

        await restore(makeReminder(), preferences: preferences)
        XCTAssertTrue(center.pending.isEmpty)

        // User re-enables notifications on upgrade day and picks 18:00.
        preferences.isNotificationEnabled = true
        preferences.reminderHour = 18
        await withCheckedContinuation { continuation in
            makeReminder().schedule(hour: 18, soundEnabled: false, store: MemorySnapshotStore()) { error in
                XCTAssertNil(error)
                continuation.resume()
            }
        }
        XCTAssertNil(center.pending[todayID], "Re-enabling after legacy toggle-off must not create a second reminder on upgrade day")
        let tomorrow = try XCTUnwrap(tokyo.date(byAdding: .day, value: 1, to: dayStart))
        let tomorrowID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(tomorrow, calendar: tokyo)
        let trigger = try XCTUnwrap(center.pending[tomorrowID]?.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(trigger.dateComponents.hour, 18)
        XCTAssertFalse(trigger.repeats)
        XCTAssertEqual(center.pending.count, 13)
    }

    func test_upgradeAfterLegacySystemRevocationDoesNotRebookUpgradeDayWhenReauthorized() async throws {
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        // Legacy 061d0e6 delivered at 17:00, hour changed to 20:00, then permission revoked in iOS Settings and old app reopened
        // (cancel() cleared pending & delivered while leaving notification=true, authStatus=denied, reminderHour=20).
        defaults.set(true, forKey: "com.flashcardapp.settings.notification")
        defaults.set(UNAuthorizationStatus.denied.rawValue, forKey: "com.flashcardapp.settings.notificationAuthStatus")
        defaults.set(20, forKey: "com.flashcardapp.settings.reminderHour")
        preferences.isNotificationEnabled = true
        preferences.reminderHour = 20
        preferences.notificationAuthorizationStatus = .denied

        let dayStart = tokyo.startOfDay(for: noon)
        let upgradeNow = try XCTUnwrap(tokyo.date(bySettingHour: 17, minute: 30, second: 0, of: dayStart))
        let reminder = DailyStudyReminder(center: center, defaults: defaults, now: { upgradeNow }, calendar: { tokyo })

        // User re-enables permission in iOS Settings (stub returns .authorized) and opens the upgraded app.
        await restore(reminder, preferences: preferences)

        XCTAssertNil(center.pending[todayID], "Re-authorizing after legacy revocation must not create a second reminder on upgrade day")
        let tomorrow = try XCTUnwrap(tokyo.date(byAdding: .day, value: 1, to: dayStart))
        let tomorrowID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(tomorrow, calendar: tokyo)
        let trigger = try XCTUnwrap(center.pending[tomorrowID]?.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(trigger.dateComponents.hour, 20)
        XCTAssertFalse(trigger.repeats)
        XCTAssertEqual(center.pending.count, 13)
    }

    func test_dismissedMidnightReminderStaysConsumedWhenClockRollsBackAcrossMidnight() async throws {
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        preferences.reminderHour = 0
        let dayStart = tokyo.startOfDay(for: noon)
        var now = noon
        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { tokyo })
        }

        // Day 0 noon: schedules 00:00 for Day +1 (2027-01-16) through Day +14.
        await restore(makeReminder(), preferences: preferences)
        let day1 = try XCTUnwrap(tokyo.date(byAdding: .day, value: 1, to: dayStart))
        let day1ID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(day1, calendar: tokyo)
        let day2 = try XCTUnwrap(tokyo.date(byAdding: .day, value: 2, to: dayStart))
        let day2ID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(day2, calendar: tokyo)
        XCTAssertNotNil(center.pending[day1ID])

        // 2027-01-16 00:00 fires and user clears the banner; at 00:30 local clock rolls back 1h to 2027-01-15 23:30.
        center.pending.removeValue(forKey: day1ID)
        now = try XCTUnwrap(tokyo.date(bySettingHour: 23, minute: 30, second: 0, of: dayStart))
        await restore(makeReminder(), preferences: preferences)

        XCTAssertNil(center.pending[day1ID], "Dismissed 00:00 reminder must not be re-scheduled when clock moves back across midnight")
        XCTAssertNotNil(center.pending[day2ID], "Following day reminder must remain scheduled")
    }

    func test_dismissedMidnightReminderStaysConsumedWhenTimeZoneMovesBackAcrossMidnight() async throws {
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        preferences.reminderHour = 0
        let dayStart = tokyo.startOfDay(for: noon)
        var calendar = tokyo
        var now = noon
        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
        }

        await restore(makeReminder(), preferences: preferences)
        let day1 = try XCTUnwrap(tokyo.date(byAdding: .day, value: 1, to: dayStart))
        let day1ID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(day1, calendar: tokyo)
        let day2 = try XCTUnwrap(tokyo.date(byAdding: .day, value: 2, to: dayStart))
        let day2ID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(day2, calendar: tokyo)
        XCTAssertNotNil(center.pending[day1ID])

        // 2027-01-16 00:00 Tokyo fires and user clears banner; at 00:30 Tokyo, time zone changes to Asia/Singapore (2027-01-15 23:30).
        center.pending.removeValue(forKey: day1ID)
        now = try XCTUnwrap(tokyo.date(bySettingHour: 0, minute: 30, second: 0, of: day1))
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Singapore"))
        await restore(makeReminder(), preferences: preferences)

        XCTAssertNil(center.pending[day1ID], "Dismissed 00:00 reminder must not be re-scheduled when time zone shifts back across midnight")
        XCTAssertNotNil(center.pending[day2ID], "Following day reminder must remain scheduled")
    }

    func test_freshInstallWithRealUserDefaultsPreferencesSchedulesTodayAfterInitialLaunchRestore() async throws {
        let suite = "reminder-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        let preferences = UserDefaultsPreferences(defaults: defaults)
        let center = NotificationCenterStub()
        center.authorization = .notDetermined

        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { noon }, calendar: { tokyo })
        }

        // First launch on a fresh install: notifications off and permission .notDetermined.
        await withCheckedContinuation { continuation in
            makeReminder().restoreIfNeeded(preferences: preferences, store: MemorySnapshotStore()) { error in
                XCTAssertNil(error)
                continuation.resume()
            }
        }
        XCTAssertTrue(center.pending.isEmpty)

        // Later on the same day, user enables notifications for the first time before 19:00.
        center.authorization = .authorized
        preferences.notificationAuthorizationStatus = .authorized
        preferences.isNotificationEnabled = true
        await withCheckedContinuation { continuation in
            makeReminder().schedule(hour: 19, soundEnabled: false, store: MemorySnapshotStore()) { error in
                XCTAssertNil(error)
                continuation.resume()
            }
        }

        let trigger = try XCTUnwrap(center.pending[todayID]?.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(trigger.dateComponents.hour, 19)
        XCTAssertFalse(trigger.repeats)
        XCTAssertEqual(center.pending.count, 14)
    }

    func test_legacyHistoryMatrixNeverProducesTwoRemindersAcrossAllHistoriesAndResumesDaily() async throws {
        enum HistoryKind {
            case legacyPendingRepeating(hour: Int)
            case legacyToggledOff(savedHour: Int?, hadPriorYesterdayDelivery: Bool)
            case legacyPermissionRevoked(savedHour: Int?)
            case freshInstall
        }
        struct MatrixCase {
            let name: String
            let kind: HistoryKind
            let upgradeHour: Int
            let upgradeMinute: Int
            let reenabledHour: Int
            let priorDeliveriesToday: Int
            let expectsUpgradeDayReservation: Bool
        }

        let cases: [MatrixCase] = [
            MatrixCase(name: "legacy repeating cleared before upgrade", kind: .legacyPendingRepeating(hour: 17), upgradeHour: 17, upgradeMinute: 30, reenabledHour: 19, priorDeliveriesToday: 1, expectsUpgradeDayReservation: true),
            MatrixCase(name: "legacy repeating undelivered ambiguous", kind: .legacyPendingRepeating(hour: 20), upgradeHour: 12, upgradeMinute: 0, reenabledHour: 21, priorDeliveriesToday: 0, expectsUpgradeDayReservation: true),
            MatrixCase(name: "legacy toggled off after 17:00 delivery", kind: .legacyToggledOff(savedHour: 17, hadPriorYesterdayDelivery: false), upgradeHour: 17, upgradeMinute: 30, reenabledHour: 18, priorDeliveriesToday: 1, expectsUpgradeDayReservation: true),
            MatrixCase(name: "legacy toggled off with default nil hour", kind: .legacyToggledOff(savedHour: nil, hadPriorYesterdayDelivery: false), upgradeHour: 20, upgradeMinute: 15, reenabledHour: 21, priorDeliveriesToday: 1, expectsUpgradeDayReservation: true),
            MatrixCase(name: "legacy toggled off with yesterday delivery recorded first", kind: .legacyToggledOff(savedHour: 17, hadPriorYesterdayDelivery: true), upgradeHour: 17, upgradeMinute: 30, reenabledHour: 18, priorDeliveriesToday: 1, expectsUpgradeDayReservation: true),
            MatrixCase(name: "legacy toggled off without prior delivery (ambiguous)", kind: .legacyToggledOff(savedHour: 19, hadPriorYesterdayDelivery: false), upgradeHour: 12, upgradeMinute: 0, reenabledHour: 20, priorDeliveriesToday: 0, expectsUpgradeDayReservation: true),
            MatrixCase(name: "legacy permission revoked after 17:00 delivery", kind: .legacyPermissionRevoked(savedHour: 20), upgradeHour: 17, upgradeMinute: 30, reenabledHour: 21, priorDeliveriesToday: 1, expectsUpgradeDayReservation: true),
            MatrixCase(name: "legacy permission revoked with default nil hour", kind: .legacyPermissionRevoked(savedHour: nil), upgradeHour: 17, upgradeMinute: 30, reenabledHour: 19, priorDeliveriesToday: 1, expectsUpgradeDayReservation: true),
            MatrixCase(name: "fresh install schedules upgrade day when before chosen hour", kind: .freshInstall, upgradeHour: 12, upgradeMinute: 0, reenabledHour: 19, priorDeliveriesToday: 0, expectsUpgradeDayReservation: false)
        ]

        let dayStart = tokyo.startOfDay(for: noon)
        let yesterday = try XCTUnwrap(tokyo.date(byAdding: .day, value: -1, to: dayStart))
        for item in cases {
            let suite = "reminder-\(UUID().uuidString)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let preferences = UserDefaultsPreferences(defaults: defaults)
            let center = NotificationCenterStub()
            var now = try XCTUnwrap(tokyo.date(bySettingHour: item.upgradeHour, minute: item.upgradeMinute, second: 0, of: dayStart))

            func makeReminder() -> DailyStudyReminder {
                DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { tokyo })
            }

            switch item.kind {
            case .legacyPendingRepeating(let hour):
                defaults.set(true, forKey: UserDefaultsPreferences.Keys.notification)
                defaults.set(UNAuthorizationStatus.authorized.rawValue, forKey: UserDefaultsPreferences.Keys.notificationAuthStatus)
                defaults.set(hour, forKey: UserDefaultsPreferences.Keys.reminderHour)
                center.pending[DailyStudyReminder.identifier] = UNNotificationRequest(
                    identifier: DailyStudyReminder.identifier,
                    content: UNMutableNotificationContent(),
                    trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: hour, minute: 0), repeats: true)
                )
            case .legacyToggledOff(let savedHour, let hadYesterday):
                defaults.set(false, forKey: UserDefaultsPreferences.Keys.notification)
                defaults.set(UNAuthorizationStatus.authorized.rawValue, forKey: UserDefaultsPreferences.Keys.notificationAuthStatus)
                if let savedHour { defaults.set(savedHour, forKey: UserDefaultsPreferences.Keys.reminderHour) }
                if hadYesterday {
                    let yesterdayFire = try XCTUnwrap(tokyo.date(bySettingHour: 17, minute: 0, second: 0, of: yesterday))
                    makeReminder().recordDelivery(identifier: DailyStudyReminder.identifier, date: yesterdayFire)
                }
            case .legacyPermissionRevoked(let savedHour):
                defaults.set(true, forKey: UserDefaultsPreferences.Keys.notification)
                defaults.set(UNAuthorizationStatus.denied.rawValue, forKey: UserDefaultsPreferences.Keys.notificationAuthStatus)
                if let savedHour { defaults.set(savedHour, forKey: UserDefaultsPreferences.Keys.reminderHour) }
            case .freshInstall:
                center.authorization = .notDetermined
                await withCheckedContinuation { continuation in
                    makeReminder().restoreIfNeeded(preferences: preferences, store: MemorySnapshotStore()) { error in
                        XCTAssertNil(error)
                        continuation.resume()
                    }
                }
                center.authorization = .authorized
            }

            // Upgrade launch restore.
            await withCheckedContinuation { continuation in
                makeReminder().restoreIfNeeded(preferences: preferences, store: MemorySnapshotStore()) { error in
                    XCTAssertNil(error)
                    continuation.resume()
                }
            }

            // Toggle off/on and change time on day 0.
            preferences.isNotificationEnabled = false
            await withCheckedContinuation { continuation in
                makeReminder().restoreIfNeeded(preferences: preferences, store: MemorySnapshotStore()) { error in
                    XCTAssertNil(error)
                    continuation.resume()
                }
            }
            preferences.isNotificationEnabled = true
            preferences.reminderHour = item.reenabledHour
            await withCheckedContinuation { continuation in
                makeReminder().restoreIfNeeded(preferences: preferences, store: MemorySnapshotStore()) { error in
                    XCTAssertNil(error)
                    continuation.resume()
                }
            }

            let pendingToday = center.pending[todayID] == nil ? 0 : 1
            XCTAssertLessThanOrEqual(item.priorDeliveriesToday + pendingToday, 1, "Never two reminders on day 0 for \(item.name)")
            if item.expectsUpgradeDayReservation {
                XCTAssertEqual(pendingToday, 0, "Upgrade day must stay reserved for \(item.name)")
            } else {
                XCTAssertEqual(pendingToday, 1, "Fresh install must not skip day 0 for \(item.name)")
            }

            // Simulate days +1 through +4: each day fires once, banner is deleted, hour changes + toggle off/on never duplicate.
            for offset in 1...4 {
                let day = try XCTUnwrap(tokyo.date(byAdding: .day, value: offset, to: dayStart))
                let dayID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(day, calendar: tokyo)
                now = try XCTUnwrap(tokyo.date(bySettingHour: max(0, item.reenabledHour - 1), minute: 0, second: 0, of: day))
                await withCheckedContinuation { continuation in
                    makeReminder().restoreIfNeeded(preferences: preferences, store: MemorySnapshotStore()) { error in
                        XCTAssertNil(error)
                        continuation.resume()
                    }
                }
                let scheduled = try XCTUnwrap(center.pending[dayID], "Expected exactly one reminder on day +\(offset) for \(item.name)")
                let trigger = try XCTUnwrap(scheduled.trigger as? UNCalendarNotificationTrigger)
                XCTAssertEqual(trigger.dateComponents.hour, item.reenabledHour, "Wrong hour on day +\(offset) for \(item.name)")
                XCTAssertFalse(trigger.repeats)

                // Deliver and clear banner; changing hour and toggling off/on must not schedule a second reminder for this day.
                center.pending.removeValue(forKey: dayID)
                now = try XCTUnwrap(tokyo.date(bySettingHour: item.reenabledHour, minute: 30, second: 0, of: day))
                let laterHour = min(23, item.reenabledHour + 1)
                preferences.reminderHour = laterHour
                await withCheckedContinuation { continuation in
                    makeReminder().restoreIfNeeded(preferences: preferences, store: MemorySnapshotStore()) { error in
                        XCTAssertNil(error)
                        continuation.resume()
                    }
                }
                XCTAssertNil(center.pending[dayID], "Never two reminders after dismissal on day +\(offset) for \(item.name)")

                preferences.isNotificationEnabled = false
                await withCheckedContinuation { continuation in
                    makeReminder().restoreIfNeeded(preferences: preferences, store: MemorySnapshotStore()) { error in
                        XCTAssertNil(error)
                        continuation.resume()
                    }
                }
                preferences.isNotificationEnabled = true
                preferences.reminderHour = item.reenabledHour
                await withCheckedContinuation { continuation in
                    makeReminder().restoreIfNeeded(preferences: preferences, store: MemorySnapshotStore()) { error in
                        XCTAssertNil(error)
                        continuation.resume()
                    }
                }
                XCTAssertNil(center.pending[dayID], "Never two reminders after toggle off/on on day +\(offset) for \(item.name)")
            }
        }
    }

    func test_dismissedMidnightReminderWithMultiHourTimeZoneShiftAndToggleNeverDuplicates() async throws {
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        preferences.reminderHour = 0
        let dayStart = tokyo.startOfDay(for: noon)
        var calendar = tokyo
        var now = noon
        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
        }

        await restore(makeReminder(), preferences: preferences)
        let day1 = try XCTUnwrap(tokyo.date(byAdding: .day, value: 1, to: dayStart))
        let day1ID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(day1, calendar: tokyo)
        let day2 = try XCTUnwrap(tokyo.date(byAdding: .day, value: 2, to: dayStart))
        let day2ID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(day2, calendar: tokyo)

        // 2027-01-16 00:00 Tokyo (15:00 UTC) fires and banner is cleared.
        center.pending.removeValue(forKey: day1ID)
        // At 15:30 UTC, user shifts timezone to Asia/Dubai (UTC+4 -> 2027-01-15 19:30) and changes hour to 21:00.
        now = try XCTUnwrap(tokyo.date(bySettingHour: 0, minute: 30, second: 0, of: day1))
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Dubai"))
        preferences.reminderHour = 21
        await restore(makeReminder(), preferences: preferences)

        XCTAssertNil(center.pending[todayID], "Must not fire a second reminder on the shifted calendar day")
        XCTAssertNil(center.pending[day1ID], "Must not re-book the dismissed 00:00 day")

        // Toggle off/on must preserve consumption, and day +2 resumes daily.
        preferences.isNotificationEnabled = false
        await restore(makeReminder(), preferences: preferences)
        preferences.isNotificationEnabled = true
        await restore(makeReminder(), preferences: preferences)

        XCTAssertNil(center.pending[todayID])
        XCTAssertNil(center.pending[day1ID])
        let day2Trigger = try XCTUnwrap(center.pending[day2ID]?.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(day2Trigger.dateComponents.hour, 21)
        XCTAssertFalse(day2Trigger.repeats)
    }

    func test_tappedMidnightReminderThenWestwardTimeZoneShiftAndHourChangeNeverDuplicates() async throws {
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        preferences.reminderHour = 0
        let dayStart = tokyo.startOfDay(for: noon)
        var calendar = tokyo
        var now = noon
        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
        }

        await restore(makeReminder(), preferences: preferences)
        let day1 = try XCTUnwrap(tokyo.date(byAdding: .day, value: 1, to: dayStart))
        let day1ID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(day1, calendar: tokyo)

        // 2027-01-16 00:00 Tokyo (15:00 UTC) fires and user taps banner (recordDelivery; iOS clears pending & delivered).
        now = day1
        center.pending.removeValue(forKey: day1ID)
        await MainActor.run {
            makeReminder().recordDelivery(identifier: day1ID, date: day1)
        }

        // At 15:30 UTC (00:30 Tokyo), user shifts timezone to Asia/Ho_Chi_Minh (2027-01-15 22:30 ICT) and selects 23:00.
        now = try XCTUnwrap(tokyo.date(bySettingHour: 0, minute: 30, second: 0, of: day1))
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Ho_Chi_Minh"))
        preferences.reminderHour = 23
        await restore(makeReminder(), preferences: preferences)

        XCTAssertNil(
            center.pending[todayID],
            "Tapped 00:00 Tokyo reminder (22:00 ICT on 2027-01-15) must not allow a second reminder at 23:00 ICT on 2027-01-15"
        )
        XCTAssertNil(center.pending[day1ID])
    }

    func test_reconciledMidnightReminderThenSameTimeZoneClockRollbackAcrossMidnightNeverDuplicates() async throws {
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        preferences.reminderHour = 0
        let dayStart = tokyo.startOfDay(for: noon)
        var now = noon
        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { tokyo })
        }

        await restore(makeReminder(), preferences: preferences)
        let day1 = try XCTUnwrap(tokyo.date(byAdding: .day, value: 1, to: dayStart))
        let day1ID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(day1, calendar: tokyo)

        // 2027-01-16 00:00 Tokyo fires, user clears banner and opens app at 00:05 Tokyo (moves day1ID to history.reminded).
        center.pending.removeValue(forKey: day1ID)
        now = try XCTUnwrap(tokyo.date(bySettingHour: 0, minute: 5, second: 0, of: day1))
        await restore(makeReminder(), preferences: preferences)

        // Local clock rolls back 2 hours on the SAME Asia/Tokyo timezone to 2027-01-15 22:30 and user selects 23:00.
        now = try XCTUnwrap(tokyo.date(bySettingHour: 22, minute: 30, second: 0, of: dayStart))
        preferences.reminderHour = 23
        await restore(makeReminder(), preferences: preferences)

        XCTAssertNil(
            center.pending[todayID],
            "Clock rollback across midnight after reconciled 00:00 delivery must not schedule a second reminder 1h later"
        )
        XCTAssertNil(center.pending[day1ID])
    }

    func test_legacyMorningUpgradeThenWestwardTimeZoneShiftWithoutSettingsChangeNeverDuplicates() async throws {
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        defaults.set(true, forKey: UserDefaultsPreferences.Keys.notification)
        defaults.set(UNAuthorizationStatus.authorized.rawValue, forKey: UserDefaultsPreferences.Keys.notificationAuthStatus)
        defaults.set(19, forKey: UserDefaultsPreferences.Keys.reminderHour)
        let legacyID = DailyStudyReminder.identifier
        center.pending[legacyID] = UNNotificationRequest(
            identifier: legacyID,
            content: UNMutableNotificationContent(),
            trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 19, minute: 0), repeats: true)
        )
        preferences.reminderHour = 19

        let dayStart = tokyo.startOfDay(for: noon)
        var calendar = tokyo
        // Legacy delivered 08:00 Tokyo (2027-01-14 23:00 UTC); user upgrades at 08:30 Tokyo (2027-01-14 23:30 UTC).
        var now = try XCTUnwrap(tokyo.date(bySettingHour: 8, minute: 30, second: 0, of: dayStart))
        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
        }

        await restore(makeReminder(), preferences: preferences)
        XCTAssertNil(center.pending[todayID])

        // 15 minutes later (2027-01-14 23:45 UTC), timezone shifts to America/New_York (2027-01-14 18:45 EST) with no Settings change.
        now = now.addingTimeInterval(15 * 60)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let nyTodayID = legacyID + "." + AccountStreak.dayKey(now, calendar: calendar)
        await restore(makeReminder(), preferences: preferences)

        XCTAssertNil(
            center.pending[nyTodayID],
            "Morning upgrade reservation must not fire a second reminder at 19:00 EST on the same shifted day"
        )
    }

    func test_tappedLateEveningReminderThenEastwardTimeZoneShiftAcrossMidnightNeverDuplicates() async throws {
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        preferences.reminderHour = 23
        var hcm = Calendar(identifier: .gregorian)
        hcm.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Ho_Chi_Minh"))
        var calendar = hcm

        let dayStart = hcm.startOfDay(for: noon)
        var now = try XCTUnwrap(hcm.date(bySettingHour: 12, minute: 0, second: 0, of: dayStart))
        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
        }

        await restore(makeReminder(), preferences: preferences)
        let hcmTodayID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(dayStart, calendar: hcm)

        // 2027-01-15 23:00 ICT (16:00 UTC = 2027-01-16 01:00 JST) fires and user taps banner.
        let fireInstant = try XCTUnwrap(hcm.date(bySettingHour: 23, minute: 0, second: 0, of: dayStart))
        now = fireInstant
        center.pending.removeValue(forKey: hcmTodayID)
        await MainActor.run {
            makeReminder().recordDelivery(identifier: hcmTodayID, date: fireInstant)
        }

        // 30 minutes later (16:30 UTC = 2027-01-16 01:30 JST), timezone shifts to Asia/Tokyo and user selects 02:00 JST.
        now = fireInstant.addingTimeInterval(30 * 60)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        preferences.reminderHour = 2
        let tokyoTodayID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(now, calendar: calendar)
        await restore(makeReminder(), preferences: preferences)

        XCTAssertNil(
            center.pending[tokyoTodayID],
            "Reminder delivered at 01:00 JST on 2027-01-16 must not schedule a second reminder at 02:00 JST on 2027-01-16"
        )
    }

    func test_suspendedEastwardTimeZoneShiftAfterDismissedLateNightReminderNeverDuplicates() async throws {
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        preferences.reminderHour = 23
        var hcm = Calendar(identifier: .gregorian)
        hcm.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Ho_Chi_Minh"))
        var calendar = hcm

        let dayStart = hcm.startOfDay(for: noon)
        var now = try XCTUnwrap(hcm.date(bySettingHour: 12, minute: 0, second: 0, of: dayStart))
        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
        }

        await restore(makeReminder(), preferences: preferences)
        let hcmTodayID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(dayStart, calendar: hcm)
        let hcmTomorrow = try XCTUnwrap(hcm.date(byAdding: .day, value: 1, to: dayStart))
        let hcmTomorrowID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(hcmTomorrow, calendar: hcm)
        XCTAssertNotNil(center.pending[hcmTodayID])
        XCTAssertNotNil(center.pending[hcmTomorrowID])

        // 2027-01-15 23:00 ICT (16:00 UTC = 2027-01-16 01:00 JST) fires while suspended and user clears banner without opening app.
        let fireInstant = try XCTUnwrap(hcm.date(bySettingHour: 23, minute: 0, second: 0, of: dayStart))
        center.pending.removeValue(forKey: hcmTodayID)

        // 30 minutes later (16:30 UTC = 2027-01-16 01:30 JST), device shifts to Asia/Tokyo; app opens without even changing hour.
        now = fireInstant.addingTimeInterval(30 * 60)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let tokyoTodayID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(now, calendar: calendar)
        await restore(makeReminder(), preferences: preferences)

        // Pre-scheduled 2027-01-16 23:00 must be removed so 2027-01-16 JST never fires twice.
        XCTAssertNil(center.pending[tokyoTodayID])

        // Even selecting 02:00 JST or toggling off/on must not schedule a second reminder on 2027-01-16 JST.
        preferences.reminderHour = 2
        await restore(makeReminder(), preferences: preferences)
        XCTAssertNil(center.pending[tokyoTodayID])

        preferences.isNotificationEnabled = false
        await restore(makeReminder(), preferences: preferences)
        preferences.isNotificationEnabled = true
        await restore(makeReminder(), preferences: preferences)
        XCTAssertNil(center.pending[tokyoTodayID])

        // Day +1 in Tokyo (2027-01-17) resumes cleanly.
        let tokyoTomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)))
        let tokyoTomorrowID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(tokyoTomorrow, calendar: calendar)
        let nextTrigger = try XCTUnwrap(center.pending[tokyoTomorrowID]?.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(nextTrigger.dateComponents.hour, 2)
        XCTAssertFalse(nextTrigger.repeats)
    }

    func test_timezoneAndClockBoundaryMatrixNeverProducesTwoRemindersInOneLocalDay() async throws {
        enum DeliveryMode {
            case tapped
            case foregroundCleared
            case reconciledCleared
            case suspendedCleared
            case legacyUpgradeRepeating
            case legacyUpgradeToggledOff
        }
        struct Case {
            let name: String
            let initialTZ: String
            let initialHour: Int
            let deliveryMode: DeliveryMode
            let shiftedTZ: String
            let clockDeltaSeconds: TimeInterval // relative to real elapsed time (negative = rollback, positive = forward)
            let newHour: Int
        }

        let cases: [Case] = [
            // Westward timezone shifts across midnight
            Case(name: "tapped 00:00 Tokyo -> HCM 23:00", initialTZ: "Asia/Tokyo", initialHour: 0, deliveryMode: .tapped, shiftedTZ: "Asia/Ho_Chi_Minh", clockDeltaSeconds: 0, newHour: 23),
            Case(name: "foreground 00:00 Tokyo -> Dubai 21:00", initialTZ: "Asia/Tokyo", initialHour: 0, deliveryMode: .foregroundCleared, shiftedTZ: "Asia/Dubai", clockDeltaSeconds: 0, newHour: 21),
            Case(name: "reconciled 00:00 Tokyo -> Singapore 00:00", initialTZ: "Asia/Tokyo", initialHour: 0, deliveryMode: .reconciledCleared, shiftedTZ: "Asia/Singapore", clockDeltaSeconds: 0, newHour: 0),
            Case(name: "suspended 00:00 Tokyo -> NY 11:00", initialTZ: "Asia/Tokyo", initialHour: 0, deliveryMode: .suspendedCleared, shiftedTZ: "America/New_York", clockDeltaSeconds: 0, newHour: 11),
            Case(name: "extreme 26h shift Kiritimati -> GMT+12", initialTZ: "Pacific/Kiritimati", initialHour: 0, deliveryMode: .tapped, shiftedTZ: "Etc/GMT+12", clockDeltaSeconds: 0, newHour: 23),
            // Eastward timezone shifts across midnight
            Case(name: "tapped 23:00 HCM -> Tokyo 02:00", initialTZ: "Asia/Ho_Chi_Minh", initialHour: 23, deliveryMode: .tapped, shiftedTZ: "Asia/Tokyo", clockDeltaSeconds: 0, newHour: 2),
            Case(name: "reconciled 23:00 HCM -> Tokyo 23:00", initialTZ: "Asia/Ho_Chi_Minh", initialHour: 23, deliveryMode: .reconciledCleared, shiftedTZ: "Asia/Tokyo", clockDeltaSeconds: 0, newHour: 23),
            Case(name: "suspended 23:00 HCM -> Tokyo 02:00", initialTZ: "Asia/Ho_Chi_Minh", initialHour: 23, deliveryMode: .suspendedCleared, shiftedTZ: "Asia/Tokyo", clockDeltaSeconds: 0, newHour: 2),
            Case(name: "tapped 06:00 LA -> Tokyo 01:00 same LA day", initialTZ: "America/Los_Angeles", initialHour: 6, deliveryMode: .tapped, shiftedTZ: "Asia/Tokyo", clockDeltaSeconds: 0, newHour: 1),
            // Clock rollbacks (same TZ & shifted TZ)
            Case(name: "reconciled 00:00 Tokyo rollback -2h -> 23:00", initialTZ: "Asia/Tokyo", initialHour: 0, deliveryMode: .reconciledCleared, shiftedTZ: "Asia/Tokyo", clockDeltaSeconds: -2 * 3600, newHour: 23),
            Case(name: "tapped 00:00 Tokyo rollback -15h -> 10:00", initialTZ: "Asia/Tokyo", initialHour: 0, deliveryMode: .tapped, shiftedTZ: "Asia/Tokyo", clockDeltaSeconds: -15 * 3600, newHour: 10),
            Case(name: "suspended 19:00 Tokyo rollback -25h -> 19:00", initialTZ: "Asia/Tokyo", initialHour: 19, deliveryMode: .suspendedCleared, shiftedTZ: "Asia/Tokyo", clockDeltaSeconds: -25 * 3600, newHour: 19),
            Case(name: "tapped 19:00 Tokyo rollback -2h -> 18:00", initialTZ: "Asia/Tokyo", initialHour: 19, deliveryMode: .tapped, shiftedTZ: "Asia/Tokyo", clockDeltaSeconds: -2 * 3600, newHour: 18),
            Case(name: "reconciled 00:00 Tokyo rollback -2h + Dubai 18:00", initialTZ: "Asia/Tokyo", initialHour: 0, deliveryMode: .reconciledCleared, shiftedTZ: "Asia/Dubai", clockDeltaSeconds: -2 * 3600, newHour: 18),
            // Clock forward within same day
            Case(name: "tapped 08:00 Tokyo forward +3h -> 12:00", initialTZ: "Asia/Tokyo", initialHour: 8, deliveryMode: .tapped, shiftedTZ: "Asia/Tokyo", clockDeltaSeconds: 3 * 3600, newHour: 12),
            Case(name: "reconciled 08:00 Tokyo forward +3h + NY -> 19:00", initialTZ: "Asia/Tokyo", initialHour: 8, deliveryMode: .reconciledCleared, shiftedTZ: "America/New_York", clockDeltaSeconds: 3 * 3600, newHour: 19),
            // Legacy upgrade + timezone shift / rollback
            Case(name: "legacy repeating 08:30 Tokyo -> NY 19:00", initialTZ: "Asia/Tokyo", initialHour: 19, deliveryMode: .legacyUpgradeRepeating, shiftedTZ: "America/New_York", clockDeltaSeconds: 0, newHour: 19),
            Case(name: "legacy toggled off 08:30 Tokyo -> NY 19:00", initialTZ: "Asia/Tokyo", initialHour: 19, deliveryMode: .legacyUpgradeToggledOff, shiftedTZ: "America/New_York", clockDeltaSeconds: 0, newHour: 19),
            Case(name: "legacy repeating 08:30 Tokyo rollback -10h -> 23:00", initialTZ: "Asia/Tokyo", initialHour: 19, deliveryMode: .legacyUpgradeRepeating, shiftedTZ: "Asia/Tokyo", clockDeltaSeconds: -10 * 3600, newHour: 23),
            Case(name: "legacy repeating 23:30 HCM -> Tokyo 02:00", initialTZ: "Asia/Ho_Chi_Minh", initialHour: 19, deliveryMode: .legacyUpgradeRepeating, shiftedTZ: "Asia/Tokyo", clockDeltaSeconds: 0, newHour: 2)
        ]

        for item in cases {
            let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
            var initialCalendar = Calendar(identifier: .gregorian)
            initialCalendar.timeZone = try XCTUnwrap(TimeZone(identifier: item.initialTZ))
            var currentCalendar = initialCalendar
            let baseDayStart = initialCalendar.startOfDay(for: noon)
            var now = try XCTUnwrap(initialCalendar.date(bySettingHour: 12, minute: 0, second: 0, of: baseDayStart))
            func makeReminder() -> DailyStudyReminder {
                DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { currentCalendar })
            }

            let recordedDeliveryInstant: Date
            switch item.deliveryMode {
            case .legacyUpgradeRepeating:
                defaults.set(true, forKey: UserDefaultsPreferences.Keys.notification)
                defaults.set(UNAuthorizationStatus.authorized.rawValue, forKey: UserDefaultsPreferences.Keys.notificationAuthStatus)
                defaults.set(item.initialHour, forKey: UserDefaultsPreferences.Keys.reminderHour)
                center.pending[DailyStudyReminder.identifier] = UNNotificationRequest(
                    identifier: DailyStudyReminder.identifier,
                    content: UNMutableNotificationContent(),
                    trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: item.initialHour, minute: 0), repeats: true)
                )
                preferences.reminderHour = item.initialHour
                let upgradeHour = item.initialTZ == "Asia/Ho_Chi_Minh" ? 23 : 8
                now = try XCTUnwrap(initialCalendar.date(bySettingHour: upgradeHour, minute: 30, second: 0, of: baseDayStart))
                recordedDeliveryInstant = now
                await restore(makeReminder(), preferences: preferences)
            case .legacyUpgradeToggledOff:
                defaults.set(false, forKey: UserDefaultsPreferences.Keys.notification)
                defaults.set(UNAuthorizationStatus.authorized.rawValue, forKey: UserDefaultsPreferences.Keys.notificationAuthStatus)
                defaults.set(item.initialHour, forKey: UserDefaultsPreferences.Keys.reminderHour)
                preferences.isNotificationEnabled = false
                preferences.reminderHour = item.initialHour
                now = try XCTUnwrap(initialCalendar.date(bySettingHour: 8, minute: 30, second: 0, of: baseDayStart))
                recordedDeliveryInstant = now
                await restore(makeReminder(), preferences: preferences)
                preferences.isNotificationEnabled = true
            case .tapped, .foregroundCleared, .reconciledCleared, .suspendedCleared:
                preferences.reminderHour = item.initialHour
                // Start 2 hours before the target fire instant so the target day is scheduled cleanly.
                let targetDay = item.initialHour == 0
                    ? try XCTUnwrap(initialCalendar.date(byAdding: .day, value: 1, to: baseDayStart))
                    : baseDayStart
                let fireInstant = try XCTUnwrap(initialCalendar.date(bySettingHour: item.initialHour, minute: 0, second: 0, of: targetDay))
                now = fireInstant.addingTimeInterval(-2 * 3600)
                await restore(makeReminder(), preferences: preferences)
                let fireID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(fireInstant, calendar: initialCalendar)
                XCTAssertNotNil(center.pending[fireID], "Initial schedule missing for \(item.name)")

                recordedDeliveryInstant = fireInstant
                center.pending.removeValue(forKey: fireID)
                switch item.deliveryMode {
                case .tapped:
                    now = fireInstant
                    await MainActor.run {
                        makeReminder().recordDelivery(identifier: fireID, date: fireInstant)
                    }
                case .foregroundCleared:
                    now = fireInstant
                    center.deliveries = [StudyReminderDelivery(identifier: fireID, date: fireInstant)]
                    await MainActor.run {
                        makeReminder().recordDelivery(identifier: fireID, date: fireInstant)
                    }
                    center.deliveries = []
                case .reconciledCleared:
                    now = fireInstant.addingTimeInterval(5 * 60)
                    await restore(makeReminder(), preferences: preferences)
                case .suspendedCleared:
                    break
                case .legacyUpgradeRepeating, .legacyUpgradeToggledOff:
                    break
                }
            }

            // Apply timezone shift + clock offset (30 minutes real elapsed time + clockDeltaSeconds).
            now = recordedDeliveryInstant.addingTimeInterval(30 * 60 + item.clockDeltaSeconds)
            currentCalendar.timeZone = try XCTUnwrap(TimeZone(identifier: item.shiftedTZ))
            preferences.reminderHour = item.newHour
            await restore(makeReminder(), preferences: preferences)

            // Also run toggle off/on + delivered-notification deletion + hour re-selection.
            center.deliveries = []
            preferences.isNotificationEnabled = false
            await restore(makeReminder(), preferences: preferences)
            preferences.isNotificationEnabled = true
            preferences.reminderHour = item.newHour
            await restore(makeReminder(), preferences: preferences)

            // Assert hard invariant across ALL pending reminders:
            // 1. No pending reminder fires at or before the recorded delivery instant.
            // 2. No pending reminder falls on the same local day as recordedDeliveryInstant in currentCalendar.
            // 3. No pending reminder falls on the same local day as recordedDeliveryInstant in initialCalendar.
            // 4. All pending reminders are non-repeating and map to distinct local days.
            var seenCurrentDays = Set<String>()
            for request in center.pending.values {
                let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger, "Non-calendar trigger in \(item.name)")
                XCTAssertFalse(trigger.repeats, "Must be non-repeating in \(item.name)")
                let pendingFire = try XCTUnwrap(currentCalendar.date(from: trigger.dateComponents))
                XCTAssertGreaterThan(
                    pendingFire,
                    recordedDeliveryInstant,
                    "Scheduled reminder must be strictly after recorded delivery in \(item.name)"
                )
                XCTAssertFalse(
                    currentCalendar.isDate(pendingFire, inSameDayAs: recordedDeliveryInstant),
                    "Duplicate reminder on same local day in current TZ for \(item.name)"
                )
                XCTAssertFalse(
                    initialCalendar.isDate(pendingFire, inSameDayAs: recordedDeliveryInstant),
                    "Duplicate reminder on same local day in original TZ for \(item.name)"
                )
                let dayKey = AccountStreak.dayKey(pendingFire, calendar: currentCalendar)
                XCTAssertTrue(seenCurrentDays.insert(dayKey).inserted, "Two pending reminders share day \(dayKey) in \(item.name)")
            }
            // Must still resume daily on subsequent days within the rolling window.
            XCTAssertGreaterThanOrEqual(center.pending.count, 10, "Schedule must resume daily after blocked day(s) in \(item.name)")
        }
    }

    func test_dstTransitionsAndForwardClockJumpKeepOneReminderPerLocalDay() async throws {
        // Spring forward (2027-03-14, 23-hour day in America/New_York): next day still schedules normally.
        do {
            let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
            var ny = Calendar(identifier: .gregorian)
            ny.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
            preferences.reminderHour = 19
            var now = try XCTUnwrap(ny.date(from: DateComponents(year: 2027, month: 3, day: 13, hour: 12, minute: 0)))
            func makeReminder() -> DailyStudyReminder {
                DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { ny })
            }

            await restore(makeReminder(), preferences: preferences)
            let mar13ID = DailyStudyReminder.identifier + ".2027-03-13"
            let mar14ID = DailyStudyReminder.identifier + ".2027-03-14"
            let mar13Fire = try XCTUnwrap(ny.date(from: DateComponents(year: 2027, month: 3, day: 13, hour: 19, minute: 0)))

            center.pending.removeValue(forKey: mar13ID)
            now = mar13Fire
            await MainActor.run { makeReminder().recordDelivery(identifier: mar13ID, date: mar13Fire) }

            now = try XCTUnwrap(ny.date(from: DateComponents(year: 2027, month: 3, day: 14, hour: 10, minute: 0)))
            await restore(makeReminder(), preferences: preferences)
            XCTAssertNil(center.pending[mar13ID])
            XCTAssertNotNil(center.pending[mar14ID], "DST spring-forward day must still receive its daily reminder")
        }

        // Fall back (2027-11-07, repeated 01:00 in America/New_York): never schedules a second reminder.
        do {
            let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
            var ny = Calendar(identifier: .gregorian)
            ny.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
            preferences.reminderHour = 1
            var now = try XCTUnwrap(ny.date(from: DateComponents(year: 2027, month: 11, day: 6, hour: 12, minute: 0)))
            func makeReminder() -> DailyStudyReminder {
                DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { ny })
            }

            await restore(makeReminder(), preferences: preferences)
            let nov7ID = DailyStudyReminder.identifier + ".2027-11-07"
            let nov8ID = DailyStudyReminder.identifier + ".2027-11-08"
            let first1AM = try XCTUnwrap(ny.date(from: DateComponents(year: 2027, month: 11, day: 7, hour: 1, minute: 0)))
            center.pending.removeValue(forKey: nov7ID)
            now = first1AM
            await MainActor.run { makeReminder().recordDelivery(identifier: nov7ID, date: first1AM) }

            // 90 minutes later (01:30 EST after fall-back), change hour to 02:00 EST -> must NOT duplicate on 2027-11-07.
            now = first1AM.addingTimeInterval(90 * 60)
            preferences.reminderHour = 2
            await restore(makeReminder(), preferences: preferences)
            XCTAssertNil(center.pending[nov7ID], "DST fall-back day must never get a second reminder")
            XCTAssertNotNil(center.pending[nov8ID])
        }

        // Forward clock jump (+2 days) followed by rollback (-2 days) never duplicates on any local day.
        do {
            let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
            preferences.reminderHour = 19
            let dayStart = tokyo.startOfDay(for: noon)
            var now = noon
            func makeReminder() -> DailyStudyReminder {
                DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { tokyo })
            }

            await restore(makeReminder(), preferences: preferences)
            let day2 = try XCTUnwrap(tokyo.date(byAdding: .day, value: 2, to: dayStart))
            let day2ID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(day2, calendar: tokyo)
            let day2Fire = try XCTUnwrap(tokyo.date(bySettingHour: 19, minute: 0, second: 0, of: day2))
            let day3 = try XCTUnwrap(tokyo.date(byAdding: .day, value: 3, to: dayStart))
            let day3ID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(day3, calendar: tokyo)

            // Jump forward to day +2, deliver day +2 reminder.
            now = day2Fire
            center.pending.removeValue(forKey: day2ID)
            await MainActor.run { makeReminder().recordDelivery(identifier: day2ID, date: day2Fire) }
            await restore(makeReminder(), preferences: preferences)

            // Roll clock back to day 0 evening (before 19:00) and change hour to 20:00.
            now = try XCTUnwrap(tokyo.date(bySettingHour: 18, minute: 30, second: 0, of: dayStart))
            preferences.reminderHour = 20
            await restore(makeReminder(), preferences: preferences)
            XCTAssertNil(center.pending[todayID])
            XCTAssertNil(center.pending[day2ID])
            XCTAssertNotNil(center.pending[day3ID])
        }
    }

    func test_legacySerializedHistoryBlobWithoutTimeZonesStillBlocksShiftedDayAndRollback() async throws {
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        struct PreRound9History: Encodable {
            let scheduled: [String: DateComponents]
            let reminded: [String: Date]
            let legacyChecked: Bool
        }
        let dayStart = tokyo.startOfDay(for: noon)
        let day1 = try XCTUnwrap(tokyo.date(byAdding: .day, value: 1, to: dayStart))
        let day1ID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(day1, calendar: tokyo)
        let blob = try PropertyListEncoder().encode(
            PreRound9History(scheduled: [:], reminded: [day1ID: day1], legacyChecked: true)
        )
        defaults.set(blob, forKey: "com.flashcardapp.settings.reminderHistory")

        // Westward timezone shift right after 00:00 Tokyo (15:00 UTC) -> 22:30 ICT.
        var calendar = tokyo
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Ho_Chi_Minh"))
        var now = day1.addingTimeInterval(30 * 60)
        preferences.reminderHour = 23
        await restore(
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar }),
            preferences: preferences
        )
        XCTAssertNil(center.pending[todayID], "Pre-round-9 stored history must block shifted local day")

        // Same-timezone clock rollback -2h -> 22:30 Tokyo.
        calendar = tokyo
        now = day1.addingTimeInterval(-90 * 60)
        await restore(
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar }),
            preferences: preferences
        )
        XCTAssertNil(center.pending[todayID], "Pre-round-9 stored history must block rolled-back local day")
    }

    func test_round9SerializedSingleTimeZoneBlobMigratesAndSurvivesPrune() async throws {
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        struct Round9History: Encodable {
            let scheduled: [String: DateComponents]
            let scheduledTimeZones: [String: String]
            let reminded: [String: Date]
            let remindedTimeZones: [String: String]
            let legacyChecked: Bool
        }
        var la = Calendar(identifier: .gregorian)
        la.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let laFire = try XCTUnwrap(la.date(from: DateComponents(year: 2027, month: 1, day: 14, hour: 6, minute: 0)))
        let laDayID = DailyStudyReminder.identifier + ".2027-01-14"
        let blob = try PropertyListEncoder().encode(
            Round9History(
                scheduled: [:],
                scheduledTimeZones: [:],
                reminded: [laDayID: laFire],
                remindedTimeZones: [laDayID: "America/Los_Angeles"],
                legacyChecked: true
            )
        )
        defaults.set(blob, forKey: "com.flashcardapp.settings.reminderHistory")

        // Jump +45 days while notifications are off so prune clears `reminded`, leaving only the bootstrapped tombstone.
        let calendar = tokyo
        var now = laFire.addingTimeInterval(45 * 86_400)
        preferences.isNotificationEnabled = false
        await restore(
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar }),
            preferences: preferences
        )

        // Return to real time in Asia/Tokyo (23:30 JST on 2027-01-14 = 06:30 PST) and re-enable at 06:00.
        now = laFire.addingTimeInterval(30 * 60)
        preferences.isNotificationEnabled = true
        preferences.reminderHour = 6
        await restore(
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar }),
            preferences: preferences
        )
        XCTAssertNil(
            center.pending[DailyStudyReminder.identifier + ".2027-01-15"],
            "Migrated round-9 delivery timezone must survive pruning and block 06:00 JST (13:00 PST same LA day)"
        )
        XCTAssertNotNil(center.pending[DailyStudyReminder.identifier + ".2027-01-16"])
    }

    func test_unclearedBannerAcrossEastwardTimeZoneShiftNeverOverwritesDeliveryTimeZone() async throws {
        // Tests both foreground (willPresent recorded in LA, banner stays in Notification Center)
        // and locked-screen (no willPresent, banner stays in Notification Center) flows with NO Settings change.
        for deliveredInForeground in [true, false] {
            let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
            var la = Calendar(identifier: .gregorian)
            la.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
            var calendar = la
            preferences.reminderHour = 6

            let laDay14Fire = try XCTUnwrap(la.date(from: DateComponents(year: 2027, month: 1, day: 14, hour: 6, minute: 0)))
            let day14ID = DailyStudyReminder.identifier + ".2027-01-14"
            let day15ID = DailyStudyReminder.identifier + ".2027-01-15"
            let day16ID = DailyStudyReminder.identifier + ".2027-01-16"
            var now = laDay14Fire.addingTimeInterval(-2 * 3600)

            func makeReminder() -> DailyStudyReminder {
                DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
            }

            await restore(makeReminder(), preferences: preferences)
            XCTAssertNotNil(center.pending[day14ID])
            XCTAssertNotNil(center.pending[day15ID])

            // 06:00 PST (14:00 UTC = 23:00 JST on 2027-01-14) delivers; banner remains in Notification Center.
            center.pending.removeValue(forKey: day14ID)
            center.deliveries = [StudyReminderDelivery(identifier: day14ID, date: laDay14Fire)]
            if deliveredInForeground {
                now = laDay14Fire
                await MainActor.run {
                    makeReminder().recordDelivery(identifier: day14ID, date: laDay14Fire)
                }
            }

            // 30 minutes later (06:30 PST = 23:30 JST), device switches to Asia/Tokyo with NO Settings change.
            now = laDay14Fire.addingTimeInterval(30 * 60)
            calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
            await restore(makeReminder(), preferences: preferences)

            // 2027-01-15 06:00 JST = 21:00 UTC = 2027-01-14 13:00 PST (same LA day) MUST be removed/blocked.
            XCTAssertNil(
                center.pending[day15ID],
                "Uncleared banner (foreground=\(deliveredInForeground)) must not allow 06:00 JST (13:00 PST same LA day)"
            )
            XCTAssertNotNil(center.pending[day16ID], "Next day (2027-01-16 06:00 JST) must resume cleanly")
        }
    }

    func test_tappedBannerAfterEastwardTimeZoneShiftAndReturnNeverDuplicates() async throws {
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        var la = Calendar(identifier: .gregorian)
        la.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        var calendar = la
        preferences.reminderHour = 6

        let laDay14Fire = try XCTUnwrap(la.date(from: DateComponents(year: 2027, month: 1, day: 14, hour: 6, minute: 0)))
        let day14ID = DailyStudyReminder.identifier + ".2027-01-14"
        let day15ID = DailyStudyReminder.identifier + ".2027-01-15"
        var now = laDay14Fire.addingTimeInterval(-2 * 3600)

        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
        }

        await restore(makeReminder(), preferences: preferences)
        center.pending.removeValue(forKey: day14ID)

        // 30 minutes later (06:30 PST = 23:30 JST), device shifts to Asia/Tokyo BEFORE user taps the banner.
        now = laDay14Fire.addingTimeInterval(30 * 60)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        await MainActor.run {
            makeReminder().recordDelivery(identifier: day14ID, date: laDay14Fire)
        }
        preferences.reminderHour = 0
        await restore(makeReminder(), preferences: preferences)

        // 2027-01-15 00:00 JST = 15:00 UTC = 2027-01-14 07:00 PST (only 60 min later, same LA day) MUST be blocked.
        XCTAssertNil(
            center.pending[day15ID],
            "Banner tapped after switching LA -> Tokyo must preserve LA timezone and block 00:00 JST (07:00 PST)"
        )

        // Even if device returns to America/Los_Angeles at 06:45 PST and picks 07:00 PST, must never duplicate.
        now = laDay14Fire.addingTimeInterval(45 * 60)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        preferences.reminderHour = 7
        await restore(makeReminder(), preferences: preferences)
        XCTAssertNil(center.pending[day14ID], "Returning to LA must still block 07:00 PST on 2027-01-14")
        XCTAssertNotNil(center.pending[day15ID], "Next LA day (2027-01-15 07:00 PST) must resume cleanly")
    }

    func test_legacyUpgradeWithUnclearedBannerThenEastwardTimeZoneShiftNeverDuplicates() async throws {
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        var la = Calendar(identifier: .gregorian)
        la.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        var calendar = la

        defaults.set(true, forKey: UserDefaultsPreferences.Keys.notification)
        defaults.set(UNAuthorizationStatus.authorized.rawValue, forKey: UserDefaultsPreferences.Keys.notificationAuthStatus)
        defaults.set(6, forKey: UserDefaultsPreferences.Keys.reminderHour)
        let legacyID = DailyStudyReminder.identifier
        center.pending[legacyID] = UNNotificationRequest(
            identifier: legacyID,
            content: UNMutableNotificationContent(),
            trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 6, minute: 0), repeats: true)
        )
        preferences.reminderHour = 6

        // Legacy delivered at 06:00 PST (14:00 UTC) and banner remains in Notification Center.
        let laDay14Fire = try XCTUnwrap(la.date(from: DateComponents(year: 2027, month: 1, day: 14, hour: 6, minute: 0)))
        center.deliveries = [StudyReminderDelivery(identifier: legacyID, date: laDay14Fire)]
        var now = laDay14Fire.addingTimeInterval(15 * 60) // 06:15 PST upgrade launch

        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
        }

        await restore(makeReminder(), preferences: preferences)
        XCTAssertNil(center.pending[legacyID])
        XCTAssertNil(center.pending[legacyID + ".2027-01-14"])

        // 06:30 PST (23:30 JST), device moves to Asia/Tokyo while legacy banner is still in Notification Center.
        now = laDay14Fire.addingTimeInterval(30 * 60)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        await restore(makeReminder(), preferences: preferences)

        XCTAssertNil(
            center.pending[legacyID + ".2027-01-15"],
            "Legacy uncleared banner must not overwrite LA delivery timezone and schedule 06:00 JST (13:00 PST same upgrade day)"
        )
        XCTAssertNotNil(center.pending[legacyID + ".2027-01-16"])
    }

    func test_multipleTimeZoneHopsSameDayPreserveAllVisitedTimeZones() async throws {
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        var la = Calendar(identifier: .gregorian)
        la.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        var calendar = la
        preferences.reminderHour = 6

        let laDay14Fire = try XCTUnwrap(la.date(from: DateComponents(year: 2027, month: 1, day: 14, hour: 6, minute: 0)))
        let day14ID = DailyStudyReminder.identifier + ".2027-01-14"
        var now = laDay14Fire.addingTimeInterval(-2 * 3600)

        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
        }

        await restore(makeReminder(), preferences: preferences)
        center.pending.removeValue(forKey: day14ID)
        center.deliveries = [StudyReminderDelivery(identifier: day14ID, date: laDay14Fire)]
        now = laDay14Fire
        await MainActor.run {
            makeReminder().recordDelivery(identifier: day14ID, date: laDay14Fire)
        }

        // Hop LA -> Tokyo -> London -> Auckland -> LA while banner stays uncleared, then clear and toggle.
        let hops: [(tz: String, minutesAfter: Double, hour: Int)] = [
            ("Asia/Tokyo", 20, 6),        // 23:20 JST on 2027-01-14; 06:00 JST next Tokyo day is still 2027-01-14 LA
            ("Europe/London", 30, 15),    // 14:30 GMT on 2027-01-14
            ("Pacific/Auckland", 40, 4),  // 03:40 NZDT on 2027-01-15 (still 06:40 PST 2027-01-14 LA)
            ("Asia/Tokyo", 50, 0),        // 23:50 JST on 2027-01-14; 00:00 JST is 07:00 PST LA
            ("America/Los_Angeles", 60, 8) // 07:00 PST on 2027-01-14
        ]
        var visitedCalendars: [Calendar] = [la]
        for hop in hops {
            now = laDay14Fire.addingTimeInterval(hop.minutesAfter * 60)
            let tz = try XCTUnwrap(TimeZone(identifier: hop.tz))
            calendar.timeZone = tz
            var visited = Calendar(identifier: .gregorian)
            visited.timeZone = tz
            visitedCalendars.append(visited)
            preferences.reminderHour = hop.hour
            await restore(makeReminder(), preferences: preferences)

            for request in center.pending.values {
                let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
                let fire = try XCTUnwrap(calendar.date(from: trigger.dateComponents))
                XCTAssertGreaterThan(fire, laDay14Fire)
                for visitedCal in visitedCalendars {
                    XCTAssertFalse(
                        visitedCal.isDate(fire, inSameDayAs: laDay14Fire),
                        "Hop to \(hop.tz) allowed duplicate on same local day in \(visitedCal.timeZone.identifier)"
                    )
                }
            }
        }

        // Clear banner and toggle off/on in Tokyo -> LA timezone must STILL be remembered.
        center.deliveries = []
        now = laDay14Fire.addingTimeInterval(70 * 60) // 07:10 PST = 2027-01-15 00:10 JST
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        preferences.isNotificationEnabled = false
        await restore(makeReminder(), preferences: preferences)
        preferences.isNotificationEnabled = true
        preferences.reminderHour = 6
        await restore(makeReminder(), preferences: preferences)
        XCTAssertNil(center.pending[DailyStudyReminder.identifier + ".2027-01-15"])
        XCTAssertNotNil(center.pending[DailyStudyReminder.identifier + ".2027-01-16"])
    }

    func test_forwardClockJumpPastPruneWindowThenReturnToRealTimeNeverDuplicates() async throws {
        // Reviewer case: delivered 2027-01-15 19:00 Tokyo -> jump +45 days (2027-03-01) -> return to 19:15 & pick 20:00.
        // Tested both with active pending schedule (advancing + pruning) AND with notifications toggled off before jump.
        for toggleOffBeforeJump in [false, true] {
            let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
            preferences.reminderHour = 19
            let dayStart = tokyo.startOfDay(for: noon)
            let fire19 = try XCTUnwrap(tokyo.date(bySettingHour: 19, minute: 0, second: 0, of: dayStart))
            var now = noon

            func makeReminder() -> DailyStudyReminder {
                DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { tokyo })
            }

            await restore(makeReminder(), preferences: preferences)
            XCTAssertNotNil(center.pending[todayID])

            // 19:00 Tokyo: reminder fires and user taps banner.
            now = fire19
            center.pending.removeValue(forKey: todayID)
            await MainActor.run {
                makeReminder().recordDelivery(identifier: todayID, date: fire19)
            }

            if toggleOffBeforeJump {
                now = fire19.addingTimeInterval(5 * 60)
                preferences.isNotificationEnabled = false
                await restore(makeReminder(), preferences: preferences)
            }

            // 19:10 Tokyo + 45 days (2027-03-01 19:10 Tokyo): prune runs and removes aged reminded entries.
            now = fire19.addingTimeInterval(10 * 60 + 45 * 86_400)
            await restore(makeReminder(), preferences: preferences)

            // 19:15 Tokyo real time restored ("Set Automatically") and user chooses 20:00.
            now = fire19.addingTimeInterval(15 * 60)
            preferences.isNotificationEnabled = true
            preferences.reminderHour = 20
            await restore(makeReminder(), preferences: preferences)

            XCTAssertNil(
                center.pending[todayID],
                "Returning from +45d clock jump (toggleOff=\(toggleOffBeforeJump)) must never schedule a second reminder at 20:00 on 2027-01-15"
            )
            for request in center.pending.values {
                let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
                let fire = try XCTUnwrap(tokyo.date(from: trigger.dateComponents))
                XCTAssertGreaterThan(fire, fire19)
                XCTAssertFalse(tokyo.isDate(fire, inSameDayAs: fire19))
            }

            if toggleOffBeforeJump {
                let tomorrow = try XCTUnwrap(tokyo.date(byAdding: .day, value: 1, to: dayStart))
                let tomorrowID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(tomorrow, calendar: tokyo)
                XCTAssertNotNil(center.pending[tomorrowID], "Next day must resume cleanly when only day 0 was delivered")
            }
        }
    }

    func test_pruneBoundariesAndBackwardClockJumpNeverDropSuppression() async throws {
        // Test exact retention window boundaries (-45d backward, +30d-1s, +30d+1s, +44d, +45d, +365d).
        let deltas: [(name: String, seconds: TimeInterval)] = [
            ("backward -45d", -45 * 86_400),
            ("forward +30d - 1s", 30 * 86_400 - 1),
            ("forward +30d + 1s", 30 * 86_400 + 1),
            ("forward +44d", 44 * 86_400),
            ("forward +45d", 45 * 86_400),
            ("forward +365d", 365 * 86_400)
        ]

        let dayStart = tokyo.startOfDay(for: noon)
        let fire19 = try XCTUnwrap(tokyo.date(bySettingHour: 19, minute: 0, second: 0, of: dayStart))
        let tomorrow = try XCTUnwrap(tokyo.date(byAdding: .day, value: 1, to: dayStart))
        let tomorrowID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(tomorrow, calendar: tokyo)

        for delta in deltas {
            let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
            preferences.reminderHour = 19
            var now = noon

            func makeReminder() -> DailyStudyReminder {
                DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { tokyo })
            }

            await restore(makeReminder(), preferences: preferences)
            now = fire19
            center.pending.removeValue(forKey: todayID)
            await MainActor.run {
                makeReminder().recordDelivery(identifier: todayID, date: fire19)
            }

            // Turn notifications off so scheduled[] does not mask prune behavior on day 0's record.
            preferences.isNotificationEnabled = false
            await restore(makeReminder(), preferences: preferences)

            // Jump clock to the boundary and reconcile (triggers prune).
            now = fire19.addingTimeInterval(delta.seconds)
            await restore(makeReminder(), preferences: preferences)

            // Return to real time (19:15 Tokyo) and re-enable at 20:00.
            now = fire19.addingTimeInterval(15 * 60)
            preferences.isNotificationEnabled = true
            preferences.reminderHour = 20
            await restore(makeReminder(), preferences: preferences)

            XCTAssertNil(center.pending[todayID], "Boundary \(delta.name) must block duplicate on 2027-01-15")
            XCTAssertNotNil(center.pending[tomorrowID], "Boundary \(delta.name) must resume cleanly on 2027-01-16")
        }
    }

    func test_rollbackAcrossMidnightAfterPruneNeverDuplicates() async throws {
        // Deliver 2027-01-16 00:00 Tokyo -> jump +45 days (prunes reminded) -> roll back across midnight
        // to 2027-01-15 22:30 Tokyo (and also shifted Asia/Ho_Chi_Minh 20:30 ICT) and select 23:00.
        for toggleOffBeforeJump in [false, true] {
            let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
            preferences.reminderHour = 0
            let dayStart = tokyo.startOfDay(for: noon)
            let day1 = try XCTUnwrap(tokyo.date(byAdding: .day, value: 1, to: dayStart)) // 2027-01-16 00:00 Tokyo
            let day1ID = DailyStudyReminder.identifier + "." + AccountStreak.dayKey(day1, calendar: tokyo)
            var calendar = tokyo
            var now = noon

            func makeReminder() -> DailyStudyReminder {
                DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
            }

            await restore(makeReminder(), preferences: preferences)
            XCTAssertNotNil(center.pending[day1ID])

            // 2027-01-16 00:00 Tokyo fires and user clears/taps banner.
            now = day1
            center.pending.removeValue(forKey: day1ID)
            await MainActor.run {
                makeReminder().recordDelivery(identifier: day1ID, date: day1)
            }

            if toggleOffBeforeJump {
                preferences.isNotificationEnabled = false
                await restore(makeReminder(), preferences: preferences)
            }

            // Jump +45 days so prune clears reminded[].
            now = day1.addingTimeInterval(45 * 86_400 + 600)
            await restore(makeReminder(), preferences: preferences)

            // Roll clock back across midnight to 2027-01-15 22:30 Tokyo and choose 23:00.
            now = try XCTUnwrap(tokyo.date(bySettingHour: 22, minute: 30, second: 0, of: dayStart))
            preferences.isNotificationEnabled = true
            preferences.reminderHour = 23
            await restore(makeReminder(), preferences: preferences)
            XCTAssertNil(
                center.pending[todayID],
                "Rollback across midnight after prune (toggleOff=\(toggleOffBeforeJump)) must block 2027-01-15 23:00 Tokyo"
            )
            XCTAssertNil(center.pending[day1ID])

            // Also shift westward to Asia/Ho_Chi_Minh (where 2027-01-16 00:00 Tokyo == 2027-01-15 22:00 ICT)
            // at 22:30 ICT (00:30 Tokyo) and choose 23:00 ICT -> must STILL be blocked by tombstone.
            calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Ho_Chi_Minh"))
            now = day1.addingTimeInterval(30 * 60)
            preferences.reminderHour = 23
            await restore(makeReminder(), preferences: preferences)
            XCTAssertNil(
                center.pending[todayID],
                "Westward shift after prune (toggleOff=\(toggleOffBeforeJump)) must block 2027-01-15 23:00 ICT"
            )
            XCTAssertNil(center.pending[day1ID])
        }
    }

    func test_previousTravelTimeZoneDoesNotBleedIntoLaterDaysTombstone() async throws {
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        var la = Calendar(identifier: .gregorian)
        la.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        var calendar = la
        preferences.reminderHour = 19

        // Day 0 in Los Angeles: 2027-01-14 19:00 PST (2027-01-15 03:00 UTC).
        let laDay14Fire = try XCTUnwrap(la.date(from: DateComponents(year: 2027, month: 1, day: 14, hour: 19, minute: 0)))
        let day14ID = DailyStudyReminder.identifier + ".2027-01-14"
        var now = laDay14Fire.addingTimeInterval(-2 * 3600)

        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
        }

        await restore(makeReminder(), preferences: preferences)
        now = laDay14Fire
        center.pending.removeValue(forKey: day14ID)
        await MainActor.run {
            makeReminder().recordDelivery(identifier: day14ID, date: laDay14Fire)
        }

        // Move back to Tokyo and receive a later day's reminder on 2027-01-16 19:00 JST (10:00 UTC = 02:00 PST).
        calendar = tokyo
        let tokyoDay16Fire = try XCTUnwrap(tokyo.date(from: DateComponents(year: 2027, month: 1, day: 16, hour: 19, minute: 0)))
        let day16ID = DailyStudyReminder.identifier + ".2027-01-16"
        let day17ID = DailyStudyReminder.identifier + ".2027-01-17"
        now = tokyoDay16Fire.addingTimeInterval(-2 * 3600)
        await restore(makeReminder(), preferences: preferences)
        XCTAssertNotNil(center.pending[day16ID])

        now = tokyoDay16Fire
        center.pending.removeValue(forKey: day16ID)
        await MainActor.run {
            makeReminder().recordDelivery(identifier: day16ID, date: tokyoDay16Fire)
        }

        // Next morning in Tokyo (2027-01-17 05:00 JST), user changes hour to 06:00 JST
        // (2027-01-16 21:00 UTC = 2027-01-16 13:00 PST). Because the user was already in Tokyo
        // on 2027-01-16, LA from 2027-01-14 must NOT bleed into 2027-01-16's tombstone and block 2027-01-17 06:00 JST.
        now = try XCTUnwrap(tokyo.date(from: DateComponents(year: 2027, month: 1, day: 17, hour: 5, minute: 0)))
        preferences.reminderHour = 6
        await restore(makeReminder(), preferences: preferences)
        XCTAssertNotNil(center.pending[day17ID], "Stale prior-travel timezone must not block a later day in current timezone")
    }

    func test_eastwardTimeZoneShiftWithClockRollbackPreservesOriginalFireDateAndNeverDuplicates() async throws {
        // Reviewer P1 #1: LA 10:00 PST (18:00 UTC = 2027-01-15 03:00 JST) fires while suspended and banner is cleared;
        // device moves to Asia/Tokyo with clock rolled back -10h to 08:05 UTC (2027-01-14 17:05 JST),
        // then "Set Automatically" restores real time 18:10 UTC (2027-01-15 03:10 JST = 2027-01-14 10:10 PST).
        // No Settings change required (`reminderHour = 10` throughout).
        for pruneBeforeAutoTime in [false, true] {
            let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
            var la = Calendar(identifier: .gregorian)
            la.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
            var calendar = la
            preferences.reminderHour = 10

            let laDay14Fire = try XCTUnwrap(la.date(from: DateComponents(year: 2027, month: 1, day: 14, hour: 10, minute: 0)))
            let day14ID = DailyStudyReminder.identifier + ".2027-01-14"
            let day15ID = DailyStudyReminder.identifier + ".2027-01-15"
            let day16ID = DailyStudyReminder.identifier + ".2027-01-16"
            var now = laDay14Fire.addingTimeInterval(-2 * 3600)

            func makeReminder() -> DailyStudyReminder {
                DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
            }

            await restore(makeReminder(), preferences: preferences)
            XCTAssertNotNil(center.pending[day14ID])
            XCTAssertNotNil(center.pending[day15ID])

            // 10:00 PST (18:00 UTC) fires while app is suspended and user clears banner.
            center.pending.removeValue(forKey: day14ID)
            center.deliveries = []

            // Switch to Asia/Tokyo and roll local clock back -10h to 08:05 UTC (2027-01-14 17:05 JST).
            calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
            now = laDay14Fire.addingTimeInterval(-10 * 3600 + 5 * 60)
            await restore(makeReminder(), preferences: preferences)
            XCTAssertNil(
                center.pending[day15ID],
                "Eastward shift + rollback must record originalFire (18:00 UTC) and remove 2027-01-15 immediately"
            )

            if pruneBeforeAutoTime {
                // Toggle off before jumping +45d so only day 14's record is pruned (leaving day 16+ unconsumed),
                // proving the tombstone itself persisted originalFire (18:00 UTC) across pruning.
                preferences.isNotificationEnabled = false
                await restore(makeReminder(), preferences: preferences)
                now = laDay14Fire.addingTimeInterval(45 * 86_400)
                await restore(makeReminder(), preferences: preferences)
                preferences.isNotificationEnabled = true
            }

            // Re-enable "Set Automatically" -> 18:10 UTC (2027-01-15 03:10 JST = 2027-01-14 10:10 PST).
            now = laDay14Fire.addingTimeInterval(10 * 60)
            await restore(makeReminder(), preferences: preferences)
            XCTAssertNil(
                center.pending[day15ID],
                "Restoring automatic time (pruned=\(pruneBeforeAutoTime)) must not schedule duplicate 10:00 JST (17:00 PST)"
            )
            XCTAssertNotNil(center.pending[day16ID], "Next day (2027-01-16 10:00 JST) must resume cleanly")

            // Variant: choosing 04:00 JST (11:00 PST, only 60 min after 10:00 PST) must also be blocked.
            preferences.reminderHour = 4
            await restore(makeReminder(), preferences: preferences)
            XCTAssertNil(center.pending[day15ID], "04:00 JST (11:00 PST) must be blocked after eastward shift + rollback")
            XCTAssertNotNil(center.pending[day16ID])
        }
    }

    func test_westwardTimeZoneShiftWithClockRollbackUsesLatestPlausibleFireDateAndNeverDuplicates() async throws {
        // Symmetric variant of P1 #1: scheduled 2027-01-14 10:00 in Asia/Tokyo (01:00 UTC),
        // moved westward to America/Los_Angeles while suspended, delivered at 10:00 PST (18:00 UTC),
        // banner cleared, clock rolled back -10h to 08:05 UTC (2027-01-14 00:05 PST).
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        var la = Calendar(identifier: .gregorian)
        la.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        var calendar = tokyo
        preferences.reminderHour = 10

        let tokyoDay14Fire = try XCTUnwrap(tokyo.date(from: DateComponents(year: 2027, month: 1, day: 14, hour: 10, minute: 0)))
        let laDay14Fire = try XCTUnwrap(la.date(from: DateComponents(year: 2027, month: 1, day: 14, hour: 10, minute: 0)))
        let day14ID = DailyStudyReminder.identifier + ".2027-01-14"
        let day15ID = DailyStudyReminder.identifier + ".2027-01-15"
        let day16ID = DailyStudyReminder.identifier + ".2027-01-16"
        var now = tokyoDay14Fire.addingTimeInterval(-2 * 3600)

        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
        }

        await restore(makeReminder(), preferences: preferences)
        XCTAssertNotNil(center.pending[day14ID])

        // Moved to LA while suspended, delivered at 10:00 PST (18:00 UTC), banner cleared.
        center.pending.removeValue(forKey: day14ID)
        center.deliveries = []

        // Clock rolled back -10h to 08:05 UTC (2027-01-14 00:05 PST) in LA.
        calendar = la
        now = laDay14Fire.addingTimeInterval(-10 * 3600 + 5 * 60)
        await restore(makeReminder(), preferences: preferences)

        // Clock returns to real time 18:10 UTC (2027-01-15 03:10 JST = 2027-01-14 10:10 PST) and device returns to Tokyo.
        calendar = tokyo
        now = laDay14Fire.addingTimeInterval(10 * 60)
        await restore(makeReminder(), preferences: preferences)
        XCTAssertNil(
            center.pending[day15ID],
            "Westward shift + rollback must use latest plausible fire (18:00 UTC) and block 2027-01-15 10:00 JST (17:00 PST)"
        )
        XCTAssertNotNil(center.pending[day16ID])
    }

    func test_legacyUpgradeAfterEastwardTimeZoneShiftWithUnclearedOrTappedBannerNeverDuplicates() async throws {
        // Reviewer P1 #2 (legacy upgrade): old app delivered repeating 06:00 at 06:00 PST (14:00 UTC = 23:00 JST)
        // in America/Los_Angeles; 30 minutes later device switches to Asia/Tokyo before upgraded app opens
        // (or user taps the old banner). Test all entry paths + delivery jitter + quarter-hour offset.
        enum EntryMode: CaseIterable {
            case unclearedWithTriggerComponents
            case unclearedWithoutTriggerComponents
            case tappedWithTriggerComponents
            case tappedWithoutTriggerComponents
            case unclearedWithJitter
        }

        for mode in EntryMode.allCases {
            let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
            var la = Calendar(identifier: .gregorian)
            la.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
            let calendar = tokyo

            defaults.set(true, forKey: UserDefaultsPreferences.Keys.notification)
            defaults.set(UNAuthorizationStatus.authorized.rawValue, forKey: UserDefaultsPreferences.Keys.notificationAuthStatus)
            defaults.set(6, forKey: UserDefaultsPreferences.Keys.reminderHour)
            let legacyID = DailyStudyReminder.identifier
            let legacyComponents = DateComponents(hour: 6, minute: 0)
            center.pending[legacyID] = UNNotificationRequest(
                identifier: legacyID,
                content: UNMutableNotificationContent(),
                trigger: UNCalendarNotificationTrigger(dateMatching: legacyComponents, repeats: true)
            )
            preferences.reminderHour = 6

            let laDay14Fire = try XCTUnwrap(la.date(from: DateComponents(year: 2027, month: 1, day: 14, hour: 6, minute: 0)))
            let deliveredAt = mode == .unclearedWithJitter ? laDay14Fire.addingTimeInterval(95) : laDay14Fire
            let now = laDay14Fire.addingTimeInterval(30 * 60) // 06:30 PST = 23:30 JST in Asia/Tokyo

            func makeReminder() -> DailyStudyReminder {
                DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
            }

            switch mode {
            case .unclearedWithTriggerComponents, .unclearedWithJitter:
                center.deliveries = [StudyReminderDelivery(identifier: legacyID, date: deliveredAt, triggerComponents: legacyComponents)]
            case .unclearedWithoutTriggerComponents:
                center.deliveries = [StudyReminderDelivery(identifier: legacyID, date: deliveredAt)]
            case .tappedWithTriggerComponents:
                await MainActor.run {
                    makeReminder().recordDelivery(identifier: legacyID, date: deliveredAt, triggerComponents: legacyComponents)
                }
            case .tappedWithoutTriggerComponents:
                await MainActor.run {
                    makeReminder().recordDelivery(identifier: legacyID, date: deliveredAt)
                }
            }

            await restore(makeReminder(), preferences: preferences)
            let day15ID = DailyStudyReminder.identifier + ".2027-01-15"
            let day16ID = DailyStudyReminder.identifier + ".2027-01-16"
            XCTAssertNil(center.pending[legacyID])
            XCTAssertNil(
                center.pending[day15ID],
                "Legacy upgrade mode \(mode) must infer GMT-0800 and block 06:00 JST (13:00 PST same LA day)"
            )
            XCTAssertNotNil(center.pending[day16ID], "Legacy upgrade mode \(mode) must resume on 2027-01-16")

            // Choosing 00:00 JST (07:00 PST, 60 min after 06:00 PST) must also be blocked.
            preferences.reminderHour = 0
            await restore(makeReminder(), preferences: preferences)
            XCTAssertNil(center.pending[day15ID], "Legacy upgrade mode \(mode) must block 00:00 JST (07:00 PST)")
            XCTAssertNotNil(center.pending[day16ID])
        }

        // Quarter-hour offset variant: Asia/Kathmandu (UTC+5:45) -> Pacific/Kiritimati (UTC+14:00).
        do {
            let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
            var kathmandu = Calendar(identifier: .gregorian)
            kathmandu.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Kathmandu"))
            var kiritimati = Calendar(identifier: .gregorian)
            kiritimati.timeZone = try XCTUnwrap(TimeZone(identifier: "Pacific/Kiritimati"))

            let legacyID = DailyStudyReminder.identifier
            let legacyComponents = DateComponents(hour: 6, minute: 0)
            center.pending[legacyID] = UNNotificationRequest(
                identifier: legacyID,
                content: UNMutableNotificationContent(),
                trigger: UNCalendarNotificationTrigger(dateMatching: legacyComponents, repeats: true)
            )
            preferences.reminderHour = 0

            // 2027-01-14 06:00 NPT = 2027-01-14 00:15 UTC = 2027-01-14 14:15 LINT.
            let nptFire = try XCTUnwrap(kathmandu.date(from: DateComponents(year: 2027, month: 1, day: 14, hour: 6, minute: 0)))
            center.deliveries = [StudyReminderDelivery(identifier: legacyID, date: nptFire, triggerComponents: legacyComponents)]
            let now = nptFire.addingTimeInterval(30 * 60) // 14:45 LINT on 2027-01-14
            let reminder = DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { kiritimati })
            await restore(reminder, preferences: preferences)

            // 2027-01-15 00:00 LINT = 2027-01-14 10:00 UTC = 2027-01-14 15:45 NPT (same Kathmandu day!) must be blocked.
            XCTAssertNil(center.pending[DailyStudyReminder.identifier + ".2027-01-15"])
            XCTAssertNotNil(center.pending[DailyStudyReminder.identifier + ".2027-01-16"])
        }
    }

    func test_suspendedIntermediateTimeZoneHopWithUnclearedBannerNeverDuplicates() async throws {
        // Reviewer P1 #2 (Tokyo -> LA -> Tokyo suspended hop, no Settings change, reminderHour = 6):
        // Scheduled on Jan 13 in Tokyo, delivered at 06:00 PST on Jan 14 (14:00 UTC) in LA with banner uncleared,
        // device returns to Asia/Tokyo at 06:30 PST (23:30 JST) and reconciles (or taps banner).
        for (tapped, includeExplicitTrigger) in [(false, false), (false, true), (true, false), (true, true)] {
            let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
            var la = Calendar(identifier: .gregorian)
            la.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
            let calendar = tokyo
            preferences.reminderHour = 6

            let day14ID = DailyStudyReminder.identifier + ".2027-01-14"
            let day15ID = DailyStudyReminder.identifier + ".2027-01-15"
            let day16ID = DailyStudyReminder.identifier + ".2027-01-16"
            let day14Components = DateComponents(year: 2027, month: 1, day: 14, hour: 6, minute: 0)
            var now = try XCTUnwrap(tokyo.date(from: DateComponents(year: 2027, month: 1, day: 13, hour: 12, minute: 0)))

            func makeReminder() -> DailyStudyReminder {
                DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
            }

            await restore(makeReminder(), preferences: preferences)
            XCTAssertNotNil(center.pending[day14ID])
            XCTAssertNotNil(center.pending[day15ID])

            // While app is suspended, device travels Tokyo -> LA -> Tokyo; day14 fires at 06:00 PST (14:00 UTC).
            let laDay14Fire = try XCTUnwrap(la.date(from: day14Components))
            center.pending.removeValue(forKey: day14ID)
            now = laDay14Fire.addingTimeInterval(30 * 60) // 06:30 PST = 23:30 JST back in Asia/Tokyo
            let trigger: DateComponents? = includeExplicitTrigger ? day14Components : nil

            if tapped {
                await MainActor.run {
                    makeReminder().recordDelivery(identifier: day14ID, date: laDay14Fire, triggerComponents: trigger)
                }
            } else {
                center.deliveries = [StudyReminderDelivery(identifier: day14ID, date: laDay14Fire, triggerComponents: trigger)]
            }

            await restore(makeReminder(), preferences: preferences)
            XCTAssertNil(
                center.pending[day15ID],
                "Tokyo->LA->Tokyo hop (tapped=\(tapped), explicit=\(includeExplicitTrigger)) must infer GMT-0800 and remove 06:00 JST (13:00 PST)"
            )
            XCTAssertNotNil(center.pending[day16ID], "Next day (2027-01-16 06:00 JST) must resume cleanly")

            // Also verify survival across banner clear + toggle off/on + choosing 00:00 JST (07:00 PST).
            center.deliveries = []
            preferences.isNotificationEnabled = false
            await restore(makeReminder(), preferences: preferences)
            preferences.isNotificationEnabled = true
            preferences.reminderHour = 0
            await restore(makeReminder(), preferences: preferences)
            XCTAssertNil(center.pending[day15ID])
            XCTAssertNotNil(center.pending[day16ID])
        }
    }

    func test_duePendingRequestBlockedByPriorDeliveryIsRemovedAcrossEastwardShift() async throws {
        // Reviewer P1 #3 (variant 1): Pacific/Honolulu (UTC-10) -> Pacific/Kiritimati (UTC+14), reminderHour = 6, no Settings change.
        // 2027-01-14 fires at 06:00 HST (16:00 UTC); 15 min later (06:15 HST = 2027-01-15 06:15 LINT) device switches
        // to Kiritimati -> pre-scheduled 2027-01-15 (06:00) MUST be removed from pending so a subsequent suspended shift
        // westward (e.g. Asia/Tokyo at 16:30 UTC = 01:30 JST) cannot fire 06:00 JST (11:00 HST same Honolulu day).
        for bannerCleared in [false, true] {
            let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
            var honolulu = Calendar(identifier: .gregorian)
            honolulu.timeZone = try XCTUnwrap(TimeZone(identifier: "Pacific/Honolulu"))
            var kiritimati = Calendar(identifier: .gregorian)
            kiritimati.timeZone = try XCTUnwrap(TimeZone(identifier: "Pacific/Kiritimati"))
            var calendar = honolulu
            preferences.reminderHour = 6

            let day14ID = DailyStudyReminder.identifier + ".2027-01-14"
            let day15ID = DailyStudyReminder.identifier + ".2027-01-15"
            let day16ID = DailyStudyReminder.identifier + ".2027-01-16"
            let hstFire = try XCTUnwrap(honolulu.date(from: DateComponents(year: 2027, month: 1, day: 14, hour: 6, minute: 0)))
            var now = hstFire.addingTimeInterval(-2 * 3600)

            func makeReminder() -> DailyStudyReminder {
                DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
            }

            await restore(makeReminder(), preferences: preferences)
            XCTAssertNotNil(center.pending[day14ID])
            XCTAssertNotNil(center.pending[day15ID])

            // 06:00 HST (16:00 UTC) fires.
            center.pending.removeValue(forKey: day14ID)
            center.deliveries = bannerCleared ? [] : [StudyReminderDelivery(identifier: day14ID, date: hstFire)]

            // 15 minutes later (16:15 UTC = 2027-01-15 06:15 LINT), switch to Pacific/Kiritimati.
            calendar = kiritimati
            now = hstFire.addingTimeInterval(15 * 60)
            await restore(makeReminder(), preferences: preferences)

            XCTAssertNil(
                center.pending[day15ID],
                "Due pending 2027-01-15 (bannerCleared=\(bannerCleared)) must be removed in Kiritimati when blocked by 06:00 HST delivery"
            )
            XCTAssertNotNil(center.pending[day16ID], "2027-01-16 06:00 LINT must resume cleanly")
        }
    }

    func test_dueMidnightPendingRequestBlockedByEarlierSameDayDeliveryIsRemovedOnEastwardShift() async throws {
        // Reviewer P1 #3 (variant 2): LA 06:00 PST fires -> at 06:05 PST user picks 00:00 (schedules 2027-01-15 00:00) ->
        // at 07:00 PST (2027-01-15 00:00 JST) or 07:05 PST (00:05 JST) switches to Asia/Tokyo.
        // 2027-01-15 00:00 is blocked by 06:00 PST (same LA day) and MUST be removed from pending.
        for (minutesAfterMidnightJST, bannerCleared) in [(0, false), (5, false), (0, true), (5, true)] {
            let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
            var la = Calendar(identifier: .gregorian)
            la.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
            var calendar = la
            preferences.reminderHour = 6

            let day14ID = DailyStudyReminder.identifier + ".2027-01-14"
            let day15ID = DailyStudyReminder.identifier + ".2027-01-15"
            let day16ID = DailyStudyReminder.identifier + ".2027-01-16"
            let laFire = try XCTUnwrap(la.date(from: DateComponents(year: 2027, month: 1, day: 14, hour: 6, minute: 0)))
            var now = laFire.addingTimeInterval(-2 * 3600)

            func makeReminder() -> DailyStudyReminder {
                DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { calendar })
            }

            await restore(makeReminder(), preferences: preferences)
            XCTAssertNotNil(center.pending[day14ID])

            // 06:00 PST (14:00 UTC) fires.
            center.pending.removeValue(forKey: day14ID)
            center.deliveries = bannerCleared ? [] : [StudyReminderDelivery(identifier: day14ID, date: laFire)]

            // 06:05 PST: user picks 00:00 for future days -> schedules 2027-01-15 00:00 in LA.
            now = laFire.addingTimeInterval(5 * 60)
            preferences.reminderHour = 0
            await restore(makeReminder(), preferences: preferences)
            XCTAssertNotNil(center.pending[day15ID])

            // 07:00 PST (15:00 UTC = 2027-01-15 00:00 JST) or 07:05 PST (00:05 JST): switch to Asia/Tokyo.
            calendar = tokyo
            now = laFire.addingTimeInterval(TimeInterval((60 + minutesAfterMidnightJST) * 60))
            await restore(makeReminder(), preferences: preferences)

            XCTAssertNil(
                center.pending[day15ID],
                "Blocked due 2027-01-15 00:00 (+\(minutesAfterMidnightJST)m, bannerCleared=\(bannerCleared)) must be removed in Tokyo"
            )
            XCTAssertNotNil(center.pending[day16ID], "2027-01-16 00:00 JST must resume cleanly")
        }
    }

    func test_duePendingRequestScheduledInSameTimeZoneBlockedByIntermediateHopDeliveryIsRemoved() async throws {
        // Combined P1 #2 + P1 #3: scheduled in Asia/Tokyo on Jan 13, delivered in LA at 06:00 PST (14:00 UTC)
        // while suspended with banner uncleared, then device returns to Asia/Tokyo right at 2027-01-15 06:00 JST
        // (21:00 UTC = 2027-01-14 13:00 PST) when 2027-01-15 (scheduled in Tokyo!) is due.
        let (center, preferences, defaults) = try upgradeFixture(hasLegacySchedule: false)
        var la = Calendar(identifier: .gregorian)
        la.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        var now = try XCTUnwrap(tokyo.date(from: DateComponents(year: 2027, month: 1, day: 13, hour: 12, minute: 0)))
        preferences.reminderHour = 6

        let day14ID = DailyStudyReminder.identifier + ".2027-01-14"
        let day15ID = DailyStudyReminder.identifier + ".2027-01-15"
        let day16ID = DailyStudyReminder.identifier + ".2027-01-16"

        func makeReminder() -> DailyStudyReminder {
            DailyStudyReminder(center: center, defaults: defaults, now: { now }, calendar: { tokyo })
        }

        await restore(makeReminder(), preferences: preferences)
        XCTAssertNotNil(center.pending[day14ID])
        XCTAssertNotNil(center.pending[day15ID])

        // Delivered in LA at 2027-01-14 06:00 PST (14:00 UTC), banner uncleared.
        let laFire = try XCTUnwrap(la.date(from: DateComponents(year: 2027, month: 1, day: 14, hour: 6, minute: 0)))
        center.pending.removeValue(forKey: day14ID)
        center.deliveries = [StudyReminderDelivery(identifier: day14ID, date: laFire)]

        // Back in Asia/Tokyo right at 2027-01-15 06:00 JST (21:00 UTC = 2027-01-14 13:00 PST).
        now = try XCTUnwrap(tokyo.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: 6, minute: 0)))
        await restore(makeReminder(), preferences: preferences)

        XCTAssertNil(
            center.pending[day15ID],
            "Same-TZ due 2027-01-15 06:00 JST must still be removed when blocked by inferred GMT-0800 delivery"
        )
        XCTAssertNotNil(center.pending[day16ID])
    }
}

// MARK: - Refresher

final class StudySnapshotRefresherTests: XCTestCase {

    private final class StubOverview: StudyOverviewProviding {
        var result: Result<StudyOverview, Error>
        init(_ result: Result<StudyOverview, Error>) { self.result = result }
        func studyOverview(ownerKey: String, now: Date) throws -> StudyOverview { try result.get() }
    }

    private final class StubLessons: TodayLessonSlotProviding {
        var completed = false
        func slot(ownerKey: String) -> TodayLessonSlot { .start }
        func completedToday(ownerKey: String, now: Date, calendar: Calendar) -> Bool { completed }
    }

    private final class StubStreak: TodayStreakLoading {
        var streak: AccountStreak?
        var onChange: (() -> Void)?
        var refreshes = 0
        func refresh() { refreshes += 1 }
    }

    private var suite = ""
    private var store: MemorySnapshotStore!
    private var overview: StubOverview!
    private var lessons: StubLessons!
    private var streak: StubStreak!
    private var reloads = 0
    private var restores = 0
    private var ready = true

    override func setUp() {
        suite = "refresher-\(UUID().uuidString)"
        store = MemorySnapshotStore()
        overview = StubOverview(.success(StudyOverview(counts: DueCounts(today: 12, tomorrow: 5), reviewedToday: 4, lastStudyDate: noon, reviewDoneToday: false)))
        lessons = StubLessons()
        streak = StubStreak()
        streak.streak = AccountStreak(days: 6, countsToday: true)
        reloads = 0
        restores = 0
        ready = true
    }

    override func tearDown() {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
    }

    private func makeRefresher(now: Date = noon, owner: @escaping () -> String = { "owner" }) -> StudySnapshotRefresher {
        StudySnapshotRefresher(store: store, overview: overview,
                               journeyStore: UserDefaultsDayJourneyStore(defaults: UserDefaults(suiteName: suite)!), lessons: lessons, streak: streak,
                               ownerKey: owner, clock: FixedDaypartProvider(date: now, calendar: tokyo), language: { .vietnamese },
                               isReady: { self.ready }, reloadWidgets: { self.reloads += 1 }, restoreReminder: { self.restores += 1 },
                               notificationCenter: NotificationCenter())
    }

    func test_refreshWritesTheRealNumbersReloadsWidgetsAndRestoresTheReminder() throws {
        makeRefresher().refresh()
        let written = try XCTUnwrap(store.stored)
        XCTAssertEqual([written.dueToday, written.dueTomorrow, written.reviewedToday, written.streakDays], [12, 5, 4, 6])
        XCTAssertEqual(written.language, "vi")
        XCTAssertEqual(written.generatedAt, noon)
        XCTAssertEqual([reloads, restores, streak.refreshes], [1, 1, 1])
    }

    func test_anUnchangedSnapshotIsNotRewrittenAndDoesNotWakeTheWidget() {
        let refresher = makeRefresher()
        refresher.refresh()
        refresher.refresh()
        XCTAssertEqual([store.saves, reloads], [1, 1])
        XCTAssertEqual(restores, 2, "The reminder is still reconciled every time")
    }

    func test_aChangeInTheStudyDataIsWrittenAgain() {
        let refresher = makeRefresher()
        refresher.refresh()
        overview.result = .success(StudyOverview(counts: DueCounts(today: 11, tomorrow: 5), reviewedToday: 5, lastStudyDate: noon, reviewDoneToday: false))
        refresher.refresh()
        XCTAssertEqual([store.saves, reloads], [2, 2])
        XCTAssertEqual(store.stored?.dueToday, 11)
    }

    func test_whenTheStudyDataCannotBeReadNothingIsWrittenInsteadOfZeros() {
        struct Unreadable: Error {}
        let refresher = makeRefresher()
        refresher.refresh()
        let before = store.stored
        overview.result = .failure(Unreadable())
        refresher.refresh()
        XCTAssertEqual(store.stored, before)
        XCTAssertEqual(store.saves, 1)
    }

    func test_aFailedReadAfterSignInHidesThePreviousOwnersSnapshot() {
        struct Unreadable: Error {}
        var owner = ""
        let refresher = makeRefresher(owner: { owner })
        refresher.refresh()
        XCTAssertEqual(store.stored?.ownerKey, "")

        owner = "account"
        overview.result = .failure(Unreadable())
        refresher.refresh()
        XCTAssertNil(store.stored)
        XCTAssertEqual(store.saves, 1, "A failed read never writes a zero-count snapshot")
        XCTAssertEqual(reloads, 2, "The previous owner's widget timeline must be reloaded")
    }

    func test_nothingIsReadBeforeTheDatabaseIsOpen() {
        ready = false
        makeRefresher().refresh()
        XCTAssertNil(store.stored)
        XCTAssertEqual([reloads, restores], [0, 0])
    }

    func test_aFinishedLessonAndAStoredMarkCountAsDoneStops() throws {
        lessons.completed = true
        let journey = UserDefaultsDayJourneyStore(defaults: UserDefaults(suiteName: suite)!)
        journey.markCompleted(.wake, ownerKey: "owner", on: noon, calendar: tokyo)
        makeRefresher().refresh()
        let done = try XCTUnwrap(store.stored).stations.filter(\.isDone).map(\.id)
        XCTAssertEqual(Set(done), ["wake", "workAM"])
    }

    func test_guestsHaveNoStreakInTheSnapshot() {
        streak.streak = nil
        makeRefresher().refresh()
        XCTAssertEqual(store.stored?.streakDays, 0)
    }
}

// MARK: - Overview from a real in-memory Realm

final class StudyOverviewTests: XCTestCase {
    private var realm: Realm!
    private var decks: DeskManagement!
    private var history: RealmReviewHistoryStore!
    private var preferences: UserDefaultsTodayPreferences!
    private var suite = ""
    private var interactor: TodayInteractor!
    private let owner = "11111111-1111-1111-1111-111111111111"

    override func setUpWithError() throws {
        realm = try Realm(configuration: Realm.Configuration(inMemoryIdentifier: "overview-\(UUID().uuidString)", objectTypes: RealmService.storedTypes))
        RealmService.shared.realm = realm
        decks = DeskManagement()
        history = RealmReviewHistoryStore()
        suite = "overview-\(UUID().uuidString)"
        preferences = UserDefaultsTodayPreferences(defaults: UserDefaults(suiteName: suite)!)
        interactor = TodayInteractor(decks: decks, schedules: history, preferences: preferences, calendar: tokyo)
    }

    override func tearDownWithError() throws {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        interactor = nil
        history = nil
        decks = nil
        realm = nil
        RealmService.shared.realm = nil
    }

    private func addDeck(_ id: String, cards count: Int = 3) throws {
        let desk = DeskEntity()
        desk.id = id
        desk.name = "Deck \(id)"
        desk.date = Date(timeIntervalSince1970: 1_700_000_000)
        desk.cards = (1...count).map { index in
            let card = CardEntity()
            card.id = "\(id)-c\(index)"
            card.frontText = "F\(index)"
            card.backText = "B\(index)"
            return card
        }
        try decks.add(desk)
    }

    private func answer(_ deck: String, _ index: Int, at date: Date, ownerKey: String? = nil) throws {
        let card = try XCTUnwrap(decks.desk(withId: deck)?.cards.first { $0.id == "\(deck)-c\(index)" })
        let attempt = ReviewAttempt(id: "\(deck)-\(index)-\(date.timeIntervalSince1970)", cardID: "\(deck)-c\(index)", result: .remembered, hints: [],
                                    contentVersion: StudyCard(entity: card).contentVersion, answeredAt: date)
        try history.save(attempt, ownerKey: ownerKey ?? owner)
    }

    func test_deletingADueDeckRefreshesTheSnapshotForGuestAndAccount() throws {
        for ownerKey in ["", owner] {
            decks = DeskManagement(ownerKey: { ownerKey })
            interactor = TodayInteractor(decks: decks, schedules: history, preferences: preferences, calendar: tokyo)
            let store = MemorySnapshotStore()
            var reloads = 0
            var reminderCounts: [Int] = []
            let refresher = StudySnapshotRefresher(store: store, overview: interactor, ownerKey: { ownerKey },
                                                   clock: FixedDaypartProvider(date: noon, calendar: tokyo),
                                                   reloadWidgets: { reloads += 1 },
                                                   restoreReminder: { reminderCounts.append(store.stored?.dueToday ?? -1) })
            let id = "due-deck"
            try addDeck(id)
            if !ownerKey.isEmpty {
                try realm.write { decks.deskFromId(id)?.serverDeckId = UUID().uuidString }
            }
            try answer(id, 1, at: noon.addingTimeInterval(-5 * day), ownerKey: ownerKey)
            refresher.start()
            XCTAssertGreaterThan(try XCTUnwrap(store.stored?.dueToday), 0, "Owner: \(ownerKey)")
            let before = reloads
            try DeskInteractor(repository: decks).deleteDesk(withId: id)
            XCTAssertEqual(store.stored?.dueToday, 0, "Owner: \(ownerKey)")
            XCTAssertEqual(reloads, before + 1)
            XCTAssertEqual(reminderCounts.last, 0)
            withExtendedLifetime(refresher) {}
        }
    }

    func test_noDeckMeansNothingIsDueAndNothingStudied() throws {
        let overview = try interactor.studyOverview(ownerKey: owner, now: noon)
        XCTAssertEqual(overview, StudyOverview(counts: DueCounts(today: 0, tomorrow: 0), reviewedToday: 0, lastStudyDate: nil, reviewDoneToday: false))
    }

    func test_countsMatchTodaysPlanAndTomorrowIsOnlyWhatComesDueAfterToday() throws {
        try addDeck("d", cards: 3)
        try answer("d", 1, at: noon.addingTimeInterval(-5 * day))
        try answer("d", 2, at: noon.addingTimeInterval(-5 * day + 60))
        let plan = try interactor.plan(ownerKey: owner, now: noon)
        let overview = try interactor.studyOverview(ownerKey: owner, now: noon)
        XCTAssertGreaterThan(plan.dueCount, 0)
        XCTAssertEqual(overview.counts.today, plan.dueCount, "The widget states the number Today shows")
        XCTAssertGreaterThanOrEqual(overview.counts.tomorrow, 0)
        XCTAssertEqual(overview.lastStudyDate, history.schedules(ownerKey: owner).map(\.state.lastReview).max())
    }

    func test_withSeveralDecksAndNoneChosenEveryDecksDueCardsAreCounted() throws {
        try addDeck("a")
        try addDeck("b")
        try answer("a", 1, at: noon.addingTimeInterval(-5 * day))
        try answer("b", 1, at: noon.addingTimeInterval(-5 * day))
        try answer("b", 2, at: noon.addingTimeInterval(-5 * day))
        XCTAssertEqual(try interactor.plan(ownerKey: owner, now: noon).kind, .chooseDeck)

        let counted = try interactor.studyOverview(ownerKey: owner, now: noon).counts.today

        preferences.setSelectedDeckID("a", ownerKey: owner)
        let dueA = try interactor.plan(ownerKey: owner, now: noon).dueCount
        preferences.setSelectedDeckID("b", ownerKey: owner)
        let dueB = try interactor.plan(ownerKey: owner, now: noon).dueCount
        XCTAssertEqual(counted, dueA + dueB)
        XCTAssertGreaterThan(counted, 0, "A widget never shows zero while cards are due")
    }

    func test_answersSavedTodayAreCountedAsReviewedToday() throws {
        try addDeck("d", cards: 3)
        try answer("d", 1, at: noon.addingTimeInterval(-3600))
        try answer("d", 2, at: noon.addingTimeInterval(-1800))
        let overview = try interactor.studyOverview(ownerKey: owner, now: noon)
        XCTAssertEqual(overview.reviewedToday, 2)
    }

    /// "Answered today" on the widget is every answer saved today, like the daily goal on Today: not only the chosen deck's.
    func test_answersInAnotherDeckAreCountedAsReviewedToday() throws {
        try addDeck("a")
        try addDeck("b")
        preferences.setSelectedDeckID("a", ownerKey: owner)
        try answer("a", 1, at: noon.addingTimeInterval(-3600))
        try answer("b", 1, at: noon.addingTimeInterval(-1800))
        try answer("b", 2, at: noon.addingTimeInterval(-900))

        let overview = try interactor.studyOverview(ownerKey: owner, now: noon)
        let plan = try interactor.plan(ownerKey: owner, now: noon)
        XCTAssertEqual(plan.totalReviewedToday, 3)
        XCTAssertEqual(overview.reviewedToday, 3, "The widget states the number the daily goal on Today shows")
    }

    func test_reviewedTodayMatchesTheStudyDayAcrossMidnightAndFourAM() throws {
        try addDeck("review")
        let midnight = tokyo.startOfDay(for: noon)
        let four = midnight.addingTimeInterval(4 * 3_600)
        try answer("review", 1, at: midnight.addingTimeInterval(-60))
        try answer("review", 1, at: four.addingTimeInterval(-60))
        try answer("review", 2, at: four.addingTimeInterval(60))

        for (date, expected) in [(four.addingTimeInterval(-60), 2), (four, 0), (four.addingTimeInterval(60), 1)] {
            XCTAssertEqual(try interactor.plan(ownerKey: owner, now: date).totalReviewedToday, expected)
            XCTAssertEqual(try interactor.studyOverview(ownerKey: owner, now: date).reviewedToday, expected)
        }
    }

    func test_reviewStationWaitsForTheDeckChoiceJustLikeToday() throws {
        try addDeck("a")
        try addDeck("b")
        try answer("a", 1, at: noon.addingTimeInterval(-60))
        XCTAssertEqual(try interactor.plan(ownerKey: owner, now: noon).kind, .chooseDeck)
        XCTAssertFalse(try interactor.studyOverview(ownerKey: owner, now: noon).reviewDoneToday)

        preferences.setSelectedDeckID("a", ownerKey: owner)
        XCTAssertEqual(try interactor.plan(ownerKey: owner, now: noon).kind, .doneToday)
        XCTAssertTrue(try interactor.studyOverview(ownerKey: owner, now: noon).reviewDoneToday)
    }
}
