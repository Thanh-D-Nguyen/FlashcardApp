import Foundation

/// A deck the learner can choose to study from Today.
struct TodayDeckChoice: Equatable {
    let id: String
    let name: String
    let cardCount: Int
}

/// A single consistent read of the local data Today needs on reload, avoiding repeated Realm scans.
struct TodayReloadSnapshot {
    let plan: TodayPlan
    let deckChoices: [TodayDeckChoice]
    let studiedDaysInCurrentWeek: Set<Date>
    let weakSkill: LearnerWeakSkill?
}

protocol TodayInteractorInterface: AnyObject {
    /// What Today offers this learner now. Throws when the saved progress cannot be read: the learner is told, never shown zeros.
    func plan(ownerKey: String, now: Date) throws -> TodayPlan
    func deckChoices() -> [TodayDeckChoice]
    func selectDeck(id: String, ownerKey: String)
    func budgetMinutes(ownerKey: String) -> Int
    func setBudgetMinutes(_ minutes: Int, ownerKey: String)
    /// Calendar day starts in the learner's current week (Monday–Sunday) that have real recorded study activity on this device.
    func studiedDaysInCurrentWeek(ownerKey: String, now: Date) -> Set<Date>
    /// Weakest skill inferred from recent real review attempts, or `nil` when not enough history exists.
    func weakSkill(ownerKey: String, now: Date) -> LearnerWeakSkill?
    /// Loads plan, deck choices, weekly activity and weak skill in one pass over the local store.
    func reloadSnapshot(ownerKey: String, now: Date) throws -> TodayReloadSnapshot
}

extension TodayInteractorInterface {
    func studiedDaysInCurrentWeek(ownerKey: String, now: Date) -> Set<Date> { [] }
    func weakSkill(ownerKey: String, now: Date) -> LearnerWeakSkill? { nil }
    func reloadSnapshot(ownerKey: String, now: Date) throws -> TodayReloadSnapshot {
        let studiedDays = studiedDaysInCurrentWeek(ownerKey: ownerKey, now: now)
        let choices = deckChoices()
        let weak = weakSkill(ownerKey: ownerKey, now: now)
        let latest = try plan(ownerKey: ownerKey, now: now)
        return TodayReloadSnapshot(plan: latest, deckChoices: choices, studiedDaysInCurrentWeek: studiedDays, weakSkill: weak)
    }
}

final class TodayInteractor: TodayInteractorInterface {
    private let decks: DeskRepositoryInterface
    private let schedules: ReviewScheduleStoreInterface
    private let lessonProgress: LessonProgressStoreInterface
    private let studyPreferences: StudyPreferencesInterface
    private let preferences: TodayPreferencesInterface
    private let calendar: Calendar

    init(decks: DeskRepositoryInterface = DeskManagement.shared,
         schedules: ReviewScheduleStoreInterface = RealmReviewHistoryStore(),
         lessonProgress: LessonProgressStoreInterface = RealmLessonProgressStore.shared,
         studyPreferences: StudyPreferencesInterface = UserDefaultsStudyPreferences.shared,
         preferences: TodayPreferencesInterface = UserDefaultsTodayPreferences.shared,
         calendar: Calendar = .autoupdatingCurrent) {
        self.decks = decks
        self.schedules = schedules
        self.lessonProgress = lessonProgress
        self.studyPreferences = studyPreferences
        self.preferences = preferences
        self.calendar = calendar
    }

    func reloadSnapshot(ownerKey: String, now: Date) throws -> TodayReloadSnapshot {
        let allDecks = decks.getAll()
        let choices = allDecks.map { TodayDeckChoice(id: $0.id, name: $0.name, cardCount: $0.cards.count) }
        let todayDecks = allDecks.map(Self.todayDeck(from:))

        try schedules.ensureSchedules(ownerKey: ownerKey)

        let day = TodayBusinessDay.range(containing: now, calendar: calendar)
        let recent = calendar.date(byAdding: .day, value: -30, to: now) ?? day.lowerBound
        let weekStart = TodayStreakStripBuilder.currentWeekStart(for: now, calendar: calendar)
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart.addingTimeInterval(7 * 86_400)
        let todayEnd = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? weekEnd
        let upperBound = min(weekEnd, todayEnd)

        let earliest = min(recent, weekStart)
        let allAttempts = schedules.attempts(ownerKey: ownerKey, answeredSince: earliest)
        let recentAttempts = allAttempts.filter { $0.answeredAt >= recent }
        let attemptsToday = recentAttempts.filter { day.contains($0.answeredAt) && $0.answeredAt <= now }

        var studiedDays: Set<Date> = []
        for attempt in allAttempts where attempt.answeredAt >= weekStart && attempt.answeredAt < upperBound {
            studiedDays.insert(calendar.startOfDay(for: attempt.answeredAt))
        }
        for lesson in lessonProgress.allProgress(ownerKey: ownerKey) {
            if let done = lesson.completedAt, done >= weekStart, done < upperBound {
                studiedDays.insert(calendar.startOfDay(for: done))
            }
        }

        let weak = LearnerWeakSkill.infer(from: recentAttempts.filter { $0.answeredAt <= now })
        let todayPlan = TodayPlanner.plan(decks: todayDecks,
                                          selectedDeckID: preferences.selectedDeckID(ownerKey: ownerKey),
                                          mode: studyPreferences.mode,
                                          schedules: schedules.schedules(ownerKey: ownerKey),
                                          attemptsToday: attemptsToday,
                                          budget: TodayBudget(minutes: preferences.budgetMinutes(ownerKey: ownerKey)),
                                          now: now, dueBefore: day.upperBound, recentAttempts: recentAttempts)
        return TodayReloadSnapshot(plan: todayPlan, deckChoices: choices, studiedDaysInCurrentWeek: studiedDays, weakSkill: weak)
    }

    func plan(ownerKey: String, now: Date) throws -> TodayPlan {
        let todayDecks = decks.getAll().map(Self.todayDeck(from:))
        // Schedules are derived from the saved attempts; make sure they exist before reading them (a store that came from a
        // version before schedules, or from another algorithm).
        try schedules.ensureSchedules(ownerKey: ownerKey)
        let day = TodayBusinessDay.range(containing: now, calendar: calendar)
        let recent = calendar.date(byAdding: .day, value: -30, to: now) ?? day.lowerBound
        let attempts = schedules.attempts(ownerKey: ownerKey, answeredSince: recent)
        return TodayPlanner.plan(decks: todayDecks,
                                 selectedDeckID: preferences.selectedDeckID(ownerKey: ownerKey),
                                 mode: studyPreferences.mode,
                                 schedules: schedules.schedules(ownerKey: ownerKey),
                                 attemptsToday: attempts.filter { day.contains($0.answeredAt) && $0.answeredAt <= now },
                                 budget: TodayBudget(minutes: preferences.budgetMinutes(ownerKey: ownerKey)),
                                 now: now, dueBefore: day.upperBound, recentAttempts: attempts)
    }

    func deckChoices() -> [TodayDeckChoice] {
        decks.getAll().map { TodayDeckChoice(id: $0.id, name: $0.name, cardCount: $0.cards.count) }
    }

    func selectDeck(id: String, ownerKey: String) {
        preferences.setSelectedDeckID(id, ownerKey: ownerKey)
    }

    func budgetMinutes(ownerKey: String) -> Int {
        preferences.budgetMinutes(ownerKey: ownerKey)
    }

    func setBudgetMinutes(_ minutes: Int, ownerKey: String) {
        preferences.setBudgetMinutes(minutes, ownerKey: ownerKey)
    }

    func studiedDaysInCurrentWeek(ownerKey: String, now: Date) -> Set<Date> {
        let weekStart = TodayStreakStripBuilder.currentWeekStart(for: now, calendar: calendar)
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart.addingTimeInterval(7 * 86_400)
        let todayEnd = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? weekEnd
        let upperBound = min(weekEnd, todayEnd)

        var days: Set<Date> = []
        for attempt in schedules.attempts(ownerKey: ownerKey, answeredSince: weekStart) where attempt.answeredAt < upperBound {
            days.insert(calendar.startOfDay(for: attempt.answeredAt))
        }
        for lesson in lessonProgress.allProgress(ownerKey: ownerKey) {
            if let done = lesson.completedAt, done >= weekStart, done < upperBound {
                days.insert(calendar.startOfDay(for: done))
            }
        }
        return days
    }

    func weakSkill(ownerKey: String, now: Date) -> LearnerWeakSkill? {
        let since = calendar.date(byAdding: .day, value: -30, to: now) ?? now.addingTimeInterval(-30 * 86_400)
        let recent = schedules.attempts(ownerKey: ownerKey, answeredSince: since).filter { $0.answeredAt <= now }
        return LearnerWeakSkill.infer(from: recent)
    }

    private static func todayDeck(from entity: DeskEntity) -> TodayDeck {
        let cards = entity.cards.map(StudyCard.init(entity:))
        return TodayDeck(id: entity.id, name: entity.name, cards: cards.map { TodayCard(id: $0.id, version: $0.contentVersion) },
                         canQuiz: StudySession.canQuiz(cards), canType: StudySession.canType(cards))
    }
}
