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
    private let dictionaryHistory: DictionaryHistoryStoreInterface
    private let isSignedIn: () -> Bool

    init(dayJourneyStore: DayJourneyStoreInterface = UserDefaultsDayJourneyStore.shared,
         dictionaryHistory: DictionaryHistoryStoreInterface = UserDefaultsDictionaryHistoryStore.shared,
         isSignedIn: @escaping () -> Bool = { AuthSession.shared.currentUser != nil }) {
        self.dayJourneyStore = dayJourneyStore
        self.dictionaryHistory = dictionaryHistory
        self.isSignedIn = isSignedIn
    }

    func hasExistingStudyData(ownerKey: String) -> Bool {
        if !ownerKey.isEmpty || isSignedIn() {
            return true
        }
        if dayJourneyStore.selectedOnboardingLevel(ownerKey: ownerKey) != nil {
            return true
        }
        if !dictionaryHistory.recentQueries.isEmpty || !dictionaryHistory.recentItems.isEmpty {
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
    func captureLegacyStateIfNeeded()
    func authorizationStatus(completion: @escaping (UNAuthorizationStatus) -> Void)
    func requestAuthorization(completion: @escaping (Bool) -> Void)
    func scheduleDailyReminder(hour: Int, soundEnabled: Bool, completion: @escaping (Error?) -> Void)
}

final class SystemOnboardingReminderService: OnboardingReminderServiceInterface {
    private let dailyReminder: DailyStudyReminder
    private let snapshotStore: StudySnapshotStoring
    private let fetchAuthorizationStatus: (@escaping (UNAuthorizationStatus) -> Void) -> Void
    private let requestSystemAuthorization: (@escaping (Bool) -> Void) -> Void

    init(dailyReminder: DailyStudyReminder = .shared,
         snapshotStore: StudySnapshotStoring = StudySnapshotStore(),
         fetchAuthorizationStatus: @escaping (@escaping (UNAuthorizationStatus) -> Void) -> Void = { completion in
             UNUserNotificationCenter.current().getNotificationSettings { settings in
                 DispatchQueue.main.async {
                     completion(settings.authorizationStatus)
                 }
             }
         },
         requestSystemAuthorization: @escaping (@escaping (Bool) -> Void) -> Void = { completion in
             DispatchQueue.main.async {
                 UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
                     DispatchQueue.main.async {
                         completion(granted)
                     }
                 }
             }
         }) {
        self.dailyReminder = dailyReminder
        self.snapshotStore = snapshotStore
        self.fetchAuthorizationStatus = fetchAuthorizationStatus
        self.requestSystemAuthorization = requestSystemAuthorization
    }

    func captureLegacyStateIfNeeded() {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                dailyReminder.captureLegacyStateIfNeeded()
            }
        } else {
            DispatchQueue.main.sync {
                MainActor.assumeIsolated {
                    dailyReminder.captureLegacyStateIfNeeded()
                }
            }
        }
    }

    func authorizationStatus(completion: @escaping (UNAuthorizationStatus) -> Void) {
        fetchAuthorizationStatus(completion)
    }

    func requestAuthorization(completion: @escaping (Bool) -> Void) {
        captureLegacyStateIfNeeded()
        requestSystemAuthorization(completion)
    }

    func scheduleDailyReminder(hour: Int, soundEnabled: Bool, completion: @escaping (Error?) -> Void) {
        dailyReminder.schedule(hour: hour, soundEnabled: soundEnabled, store: snapshotStore, completion: completion)
    }
}

protocol OnboardingInteractorInterface: AnyObject {
    func shouldShowOnboarding() -> Bool
    func saveSelections(goal: OnboardingGoal?, level: OnboardingLevel?, dailyMinutes: OnboardingDailyMinutes, reminderHour: Int)
    func configureReminderAfterHourSelection(hour: Int, completion: @escaping (OnboardingReminderState) -> Void)
    func markOnboardingCompleted()
    func firstLocalDeck() -> OnboardingLocalDeckSummary?
    func fetchStarterLesson(goal: OnboardingGoal?, levelCode: String, language: AppLanguage) -> Single<OnboardingStartDestination?>
    func prepareTravelStarter(language: AppLanguage) throws -> String
    func savedDraft() -> OnboardingDraft
}

final class OnboardingInteractor: OnboardingInteractorInterface {
    private let preferences: UserPreferencesInterface
    private let todayPreferences: TodayPreferencesInterface
    private let dayJourneyStore: DayJourneyStoreInterface
    private let studyDataChecker: OnboardingStudyDataChecking
    private let reminderService: OnboardingReminderServiceInterface
    private let lessonAPI: BJTLessonAPIInterface
    private let ownerKeyProvider: () -> String
    private let lessonReader: LessonReaderInteractorInterface
    private let canAccessLesson: (String) -> Bool
    private let decks: DeskRepositoryInterface

    init(preferences: UserPreferencesInterface = UserDefaultsPreferences.shared,
         todayPreferences: TodayPreferencesInterface = UserDefaultsTodayPreferences.shared,
         dayJourneyStore: DayJourneyStoreInterface = UserDefaultsDayJourneyStore.shared,
         studyDataChecker: OnboardingStudyDataChecking = RealmOnboardingStudyDataChecker(),
         reminderService: OnboardingReminderServiceInterface = SystemOnboardingReminderService(),
         lessonAPI: BJTLessonAPIInterface = BJTLessonAPI.shared,
         ownerKeyProvider: @escaping () -> String = { AuthSession.shared.currentUser?.id ?? "" },
         lessonReader: LessonReaderInteractorInterface? = nil,
         canAccessLesson: @escaping (String) -> Bool = { ProFeatureGate.shared.canAccessLesson(levelCode: $0) },
         decks: DeskRepositoryInterface = DeskManagement.shared) {
        self.preferences = preferences
        self.todayPreferences = todayPreferences
        self.dayJourneyStore = dayJourneyStore
        self.studyDataChecker = studyDataChecker
        self.reminderService = reminderService
        self.lessonAPI = lessonAPI
        self.ownerKeyProvider = ownerKeyProvider
        self.lessonReader = lessonReader ?? LessonReaderInteractor(api: lessonAPI)
        self.canAccessLesson = canAccessLesson
        self.decks = decks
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
            reminderService.captureLegacyStateIfNeeded()
            preferences.reminderHour = reminderHour
        }
    }

    func configureReminderAfterHourSelection(hour: Int, completion: @escaping (OnboardingReminderState) -> Void) {
        let validHour = (0..<24).contains(hour) ? hour : OnboardingDraft.defaultReminderHour
        reminderService.captureLegacyStateIfNeeded()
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

    func savedDraft() -> OnboardingDraft {
        var draft = OnboardingDraft()
        draft.goal = preferences.studyGoal.flatMap(OnboardingGoal.init(rawValue:))
        draft.level = preferences.studyLevel.flatMap(OnboardingLevel.init(rawValue:))
        draft.dailyMinutes = preferences.dailyGoalMinutes.flatMap(OnboardingDailyMinutes.init(rawValue:)) ?? .ten
        draft.reminderHour = preferences.reminderHour
        return draft
    }

    func fetchStarterLesson(goal: OnboardingGoal?, levelCode: String, language: AppLanguage) -> Single<OnboardingStartDestination?> {
        let level = canAccessLesson(levelCode) ? levelCode : "J5"
        if level == "J5" {
            let slug = goal == .lifeAndWork ? "j5-02-office-daily" : "j5-w02-l04"
            return lessonReader.lesson(slug: slug).map { result in
                let lesson = result.lesson
                guard lesson.slug == slug, lesson.levelCode == level, !lesson.lessonContent.activities.isEmpty else { return nil }
                return Self.destination(slug: lesson.slug, vi: lesson.titleVi, ja: lesson.titleJa, level: level, language: language)
            }
        }
        return lessonAPI.lessons(levelCode: level).map { lessons in
            guard let lesson = lessons.filter({ $0.activityCount > 0 }).min(by: { $0.sortOrder < $1.sortOrder }) else { return nil }
            return Self.destination(slug: lesson.slug, vi: lesson.titleVi, ja: lesson.titleJa, level: level, language: language)
        }
    }

    private static func destination(slug: String, vi: String, ja: String, level: String,
                                    language: AppLanguage) -> OnboardingStartDestination? {
        guard BJTLessonAPI.isValid(slug: slug) else { return nil }
        let candidates = language == .vietnamese ? [vi, ja] : [ja, vi]
        let name = candidates.first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? slug
        return .lessonReader(slug: slug, title: name, levelCode: level)
    }

    func prepareTravelStarter(language: AppLanguage) throws -> String {
        let deckID = "starter:travel:\(ownerKeyProvider())"
        if let existing = decks.desk(withId: deckID), !existing.cards.isEmpty { return existing.id }
        // Preserve an empty deck the learner edited and create a fresh UUID if its deterministic starter ID is occupied.
        let newID = decks.desk(withId: deckID) == nil ? deckID : UUID().uuidString
        let now = Date()
        let transit = DayJourneyPhraseBook.lesson(for: .commute, now: now).vocabulary
        let shopping = SampleLifeContent.lessons(now: now).first { $0.topic == .shopping }?.vocabulary ?? []
        let selected = transit + shopping.filter { ["sample:shopping:bag", "sample:shopping:taxin", "sample:shopping:checkout"].contains($0.id) }
        guard selected.count == 5 else { throw AppError.entityNotFound(NSLocalizedString("Travel starter cards", comment: "")) }
        let deck = DeskEntity()
        deck.id = newID
        deck.name = NSLocalizedString("Travel starter cards", comment: "")
        deck.sortingLanguage = .normal
        deck.date = now
        deck.cards = selected.map { word in
            let card = CardEntity()
            card.id = "\(newID):\(word.id)"
            card.frontText = word.japanese
            card.frontExtraText = word.reading
            card.backText = word.meaning.resolved(language)
            return card
        }
        try decks.add(deck)
        return newID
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
