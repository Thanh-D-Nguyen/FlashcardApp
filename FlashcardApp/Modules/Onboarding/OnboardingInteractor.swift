import Foundation
import RealmSwift
import RxSwift
import UserNotifications

struct OnboardingLocalDeckSummary: Equatable {
    let id: String
    let name: String
    let cardCount: Int
}

protocol OnboardingStudyDataChecking: AnyObject {
    func hasExistingStudyData(ownerKey: String) -> Bool
    func firstNonEmptyLocalDeck() -> OnboardingLocalDeckSummary?
}

final class RealmOnboardingStudyDataChecker: OnboardingStudyDataChecking {
    private let dayJourneyStore: DayJourneyStoreInterface

    init(dayJourneyStore: DayJourneyStoreInterface = UserDefaultsDayJourneyStore.shared) {
        self.dayJourneyStore = dayJourneyStore
    }

    func hasExistingStudyData(ownerKey: String) -> Bool {
        if dayJourneyStore.selectedOnboardingLevel(ownerKey: ownerKey) != nil {
            return true
        }
        guard let realm = RealmService.shared.realm else { return false }
        if !realm.objects(RDesk.self).isEmpty { return true }
        if !realm.objects(RReviewAttempt.self).isEmpty { return true }
        if !realm.objects(RReviewState.self).isEmpty { return true }
        if !realm.objects(RLessonProgress.self).isEmpty { return true }
        return false
    }

    func firstNonEmptyLocalDeck() -> OnboardingLocalDeckSummary? {
        guard RealmService.shared.realm != nil else { return nil }
        guard let deck = DeskManagement.shared.getAll().first(where: { !$0.cards.isEmpty }) else {
            return nil
        }
        return OnboardingLocalDeckSummary(id: deck.id, name: deck.name, cardCount: deck.cards.count)
    }
}

protocol OnboardingReminderServiceInterface: AnyObject {
    func authorizationStatus(completion: @escaping (UNAuthorizationStatus) -> Void)
    func requestAuthorization(completion: @escaping (Bool) -> Void)
    func scheduleDailyReminder(hour: Int, soundEnabled: Bool, completion: @escaping (Error?) -> Void)
}

final class SystemOnboardingReminderService: OnboardingReminderServiceInterface {
    func authorizationStatus(completion: @escaping (UNAuthorizationStatus) -> Void) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                completion(settings.authorizationStatus)
            }
        }
    }

    func requestAuthorization(completion: @escaping (Bool) -> Void) {
        DispatchQueue.main.async {
            DailyStudyReminder.shared.captureLegacyStateIfNeeded()
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
                DispatchQueue.main.async {
                    completion(granted)
                }
            }
        }
    }

    func scheduleDailyReminder(hour: Int, soundEnabled: Bool, completion: @escaping (Error?) -> Void) {
        DailyStudyReminder.shared.schedule(hour: hour, soundEnabled: soundEnabled, completion: completion)
    }
}

protocol OnboardingInteractorInterface: AnyObject {
    func shouldShowOnboarding() -> Bool
    func saveSelections(goal: OnboardingGoal?, level: OnboardingLevel?, dailyMinutes: OnboardingDailyMinutes, reminderHour: Int)
    func configureReminderAfterHourSelection(hour: Int, completion: @escaping (OnboardingReminderState) -> Void)
    func markOnboardingCompleted()
    func firstLocalDeck() -> OnboardingLocalDeckSummary?
    func fetchFirstLesson(levelCode: String) -> Single<BJTLessonSummaryDTO?>
}

final class OnboardingInteractor: OnboardingInteractorInterface {
    private let preferences: UserPreferencesInterface
    private let todayPreferences: TodayPreferencesInterface
    private let dayJourneyStore: DayJourneyStoreInterface
    private let studyDataChecker: OnboardingStudyDataChecking
    private let reminderService: OnboardingReminderServiceInterface
    private let lessonAPI: BJTLessonAPIInterface
    private let ownerKeyProvider: () -> String

    init(preferences: UserPreferencesInterface = UserDefaultsPreferences.shared,
         todayPreferences: TodayPreferencesInterface = UserDefaultsTodayPreferences.shared,
         dayJourneyStore: DayJourneyStoreInterface = UserDefaultsDayJourneyStore.shared,
         studyDataChecker: OnboardingStudyDataChecking = RealmOnboardingStudyDataChecker(),
         reminderService: OnboardingReminderServiceInterface = SystemOnboardingReminderService(),
         lessonAPI: BJTLessonAPIInterface = BJTLessonAPI.shared,
         ownerKeyProvider: @escaping () -> String = { AuthSession.shared.currentUser?.id ?? "" }) {
        self.preferences = preferences
        self.todayPreferences = todayPreferences
        self.dayJourneyStore = dayJourneyStore
        self.studyDataChecker = studyDataChecker
        self.reminderService = reminderService
        self.lessonAPI = lessonAPI
        self.ownerKeyProvider = ownerKeyProvider
    }

    func shouldShowOnboarding() -> Bool {
        if preferences.hasCompletedOnboarding {
            return false
        }
        if studyDataChecker.hasExistingStudyData(ownerKey: ownerKeyProvider()) {
            return false
        }
        return true
    }

    func saveSelections(goal: OnboardingGoal?, level: OnboardingLevel?, dailyMinutes: OnboardingDailyMinutes, reminderHour: Int) {
        let ownerKey = ownerKeyProvider()
        if let goal {
            preferences.studyGoal = goal.rawValue
        }
        if let level {
            preferences.studyLevel = level.rawValue
            dayJourneyStore.setSelectedOnboardingLevel(level.dayJourneyLevel, ownerKey: ownerKey)
        }
        preferences.dailyGoalMinutes = dailyMinutes.rawValue
        todayPreferences.setBudgetMinutes(dailyMinutes.todayBudgetMinutes, ownerKey: ownerKey)
        if (0..<24).contains(reminderHour) {
            preferences.reminderHour = reminderHour
        }
    }

    func configureReminderAfterHourSelection(hour: Int, completion: @escaping (OnboardingReminderState) -> Void) {
        let validHour = (0..<24).contains(hour) ? hour : OnboardingDraft.defaultReminderHour
        preferences.reminderHour = validHour
        let soundEnabled = preferences.isSoundEnabled

        reminderService.authorizationStatus { [weak self] status in
            guard let self else { return }
            switch status {
            case .authorized, .provisional, .ephemeral:
                self.preferences.notificationAuthorizationStatus = status
                self.scheduleAndFinish(hour: validHour, soundEnabled: soundEnabled, completion: completion)
            case .notDetermined:
                self.reminderService.requestAuthorization { [weak self] granted in
                    guard let self else { return }
                    guard granted else {
                        self.preferences.notificationAuthorizationStatus = .denied
                        self.preferences.isNotificationEnabled = false
                        completion(.denied(hour: validHour))
                        return
                    }
                    self.preferences.notificationAuthorizationStatus = .authorized
                    self.scheduleAndFinish(hour: validHour, soundEnabled: soundEnabled, completion: completion)
                }
            case .denied:
                self.preferences.notificationAuthorizationStatus = .denied
                self.preferences.isNotificationEnabled = false
                completion(.denied(hour: validHour))
            @unknown default:
                self.preferences.notificationAuthorizationStatus = status
                self.preferences.isNotificationEnabled = false
                completion(.denied(hour: validHour))
            }
        }
    }

    func markOnboardingCompleted() {
        preferences.hasCompletedOnboarding = true
    }

    func firstLocalDeck() -> OnboardingLocalDeckSummary? {
        studyDataChecker.firstNonEmptyLocalDeck()
    }

    func fetchFirstLesson(levelCode: String) -> Single<BJTLessonSummaryDTO?> {
        lessonAPI.lessons(levelCode: levelCode).map { lessons in
            lessons.sorted { $0.sortOrder < $1.sortOrder }.first
        }
    }

    private func scheduleAndFinish(hour: Int,
                                   soundEnabled: Bool,
                                   completion: @escaping (OnboardingReminderState) -> Void) {
        reminderService.scheduleDailyReminder(hour: hour, soundEnabled: soundEnabled) { [weak self] error in
            guard let self else { return }
            let enabled = error == nil
            self.preferences.isNotificationEnabled = enabled
            completion(enabled ? .enabled(hour: hour) : .denied(hour: hour))
        }
    }
}
