//
//  StudySnapshotRefresher.swift
//  FlashcardApp
//
//  Writes the App Group snapshot the widget and the App Intents read, tells WidgetKit about it and brings the daily reminder in step
//  (same fresh counts). It runs at launch, when the app returns to the foreground, after a deck is deleted, after answers are saved or synced, after the
//  streak or the account changes, and at midnight. The widget never opens Realm: this is the only writer.
//

import Foundation
import RxSwift
import UIKit
import WidgetKit

enum StudySnapshotBuilder {
    /// `completed`: Day Journey stops done today (stored marks plus what the study data shows). Nothing here is estimated: a stop that cannot
    /// be shown as done is not done.
    static func make(overview: StudyOverview, streak: AccountStreak?, completed: Set<DayStationID>, now: Date,
                     calendar: Calendar, language: AppLanguage, ownerKey: String? = nil) -> StudySnapshot {
        var done = completed.subtracting([.workPM])
        if overview.reviewDoneToday { done.insert(.workPM) }
        let stations = DayJourneyAssembler.snapshotStations(on: now, calendar: calendar, completed: done)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now).map {
            DayJourneyAssembler.snapshotStations(on: $0, calendar: calendar, completed: [])
        }
        return StudySnapshot(generatedAt: now, language: language.rawValue, dueToday: overview.counts.today,
                             dueTomorrow: overview.counts.tomorrow, reviewedToday: overview.reviewedToday,
                             streakDays: streak?.days ?? 0, streakCountsToday: streak?.countsToday ?? false,
                             lastStudyDate: overview.lastStudyDate, stations: stations, tomorrowStations: tomorrow,
                             reviewCompletedTimeZone: overview.reviewDoneToday || overview.dailyTargetReached ? calendar.timeZone.identifier : nil,
                             ownerKey: ownerKey, timeZoneIdentifier: calendar.timeZone.identifier)
    }

    /// Same content on the same learner day: nothing to write and no reason to wake the widget.
    static func isEquivalent(_ a: StudySnapshot, _ b: StudySnapshot, calendar: Calendar) -> Bool {
        var left = a
        left.generatedAt = b.generatedAt
        return left == b && calendar.isDate(a.generatedAt, inSameDayAs: b.generatedAt)
            && TodayBusinessDay.range(containing: b.generatedAt, calendar: calendar).contains(a.generatedAt)
    }
}

final class StudySnapshotRefresher {
    static let shared = StudySnapshotRefresher()
    static let debounceInterval: TimeInterval = 1.5

    private let store: StudySnapshotStoring
    private let overview: StudyOverviewProviding
    private let journeyStore: DayJourneyStoreInterface
    private let lessons: TodayLessonSlotProviding
    private let streak: TodayStreakLoading
    private let ownerKey: () -> String
    private let clock: DaypartProvider
    private let language: () -> AppLanguage
    private let isReady: () -> Bool
    private let reloadWidgets: () -> Void
    private let restoreReminder: () -> Void
    private let notificationCenter: NotificationCenter

    private var started = false
    private var pending: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []
    private let disposeBag = DisposeBag()

    init(store: StudySnapshotStoring = StudySnapshotStore(),
         overview: StudyOverviewProviding? = nil,
         journeyStore: DayJourneyStoreInterface = UserDefaultsDayJourneyStore.shared,
         lessons: TodayLessonSlotProviding? = nil,
         streak: TodayStreakLoading? = nil,
         ownerKey: @escaping () -> String = { AuthSession.shared.currentUser?.id ?? "" },
         clock: DaypartProvider = SystemDaypartProvider(),
         language: @escaping () -> AppLanguage = { .current },
         isReady: @escaping () -> Bool = { RealmService.shared.realm != nil },
         reloadWidgets: @escaping () -> Void = { WidgetCenter.shared.reloadAllTimelines() },
         restoreReminder: @escaping () -> Void = { DailyStudyReminder.shared.restoreIfNeeded() },
         notificationCenter: NotificationCenter = .default) {
        self.store = store
        self.overview = overview ?? TodayInteractor(calendar: clock.calendar)
        self.journeyStore = journeyStore
        self.lessons = lessons ?? TodayLessonSlotProvider()
        self.streak = streak ?? TodayStreakLoader(now: { clock.now() }, calendar: { clock.calendar })
        self.ownerKey = ownerKey
        self.clock = clock
        self.language = language
        self.isReady = isReady
        self.reloadWidgets = reloadWidgets
        self.restoreReminder = restoreReminder
        self.notificationCenter = notificationCenter
    }

    deinit {
        observers.forEach(notificationCenter.removeObserver)
    }

    /// Starts listening once the main scene has opened its study data.
    func start() {
        guard !started else { return }
        started = true
        streak.onChange = { [weak self] in self?.scheduleRefresh() }
        let names: [Notification.Name] = [RealmReviewHistoryStore.didSaveAttempt, SyncCoordinator.didSyncNotification,
                                          AccountStreakRecorder.didRecord, UIApplication.significantTimeChangeNotification]
        observers = names.map { name in
            notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.scheduleRefresh() }
        }
        // Write before the learner can leave Cards and see the old count on the Home Screen.
        observers.append(notificationCenter.addObserver(forName: DeskManagement.didDeleteDeck, object: nil, queue: .main) {
            [weak self] _ in self?.refresh()
        })
        AuthSession.shared.authStateChanges
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] in self?.refresh() })
            .disposed(by: disposeBag)
        refresh()
    }

    /// The scene came back to the foreground. Does nothing before the main screen has started the refresher (the database may not be open yet).
    func foreground() {
        guard started else { return }
        refresh()
    }

    /// Coalesces a burst of changes (every answer saves an attempt) into one refresh.
    func scheduleRefresh() {
        guard started else { return }
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refresh() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.debounceInterval, execute: work)
    }

    /// Main thread only (Realm). A failed read can keep the last snapshot for the same learner.
    func refresh() {
        guard isReady() else { return }
        streak.refresh()
        let date = clock.now()
        let calendar = clock.calendar
        let owner = ownerKey()
        do {
            let overview = try overview.studyOverview(ownerKey: owner, now: date)
            let completed = journeyStore.completedStations(ownerKey: owner, on: date, calendar: calendar)
                .union(lessons.completedToday(ownerKey: owner, now: date, calendar: calendar) ? [.workAM] : [])
            let snapshot = StudySnapshotBuilder.make(overview: overview, streak: streak.streak, completed: completed,
                                                     now: date, calendar: calendar, language: language(), ownerKey: owner)
            let previous = store.load()
            if previous.map({ StudySnapshotBuilder.isEquivalent($0, snapshot, calendar: calendar) }) != true {
                if store.save(snapshot) { reloadWidgets() }
                else { logger.error("Writing the widget snapshot to the App Group failed") }
            }
        } catch {
            logger.error("Writing the widget snapshot failed: \(error.localizedDescription)")
            if let previous = store.load(), previous.ownerKey != owner {
                do {
                    try store.discard()
                    reloadWidgets()
                } catch {
                    logger.error("Discarding the previous owner's widget snapshot failed: \(error.localizedDescription)")
                }
            }
        }
        restoreReminder()
    }
}
