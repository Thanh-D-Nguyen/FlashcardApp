import Foundation

/// A deck the learner can choose to study from Today.
struct TodayDeckChoice: Equatable {
    let id: String
    let name: String
    let cardCount: Int
}

/// A Japanese card from a saved deck, with the original wording on each side.
struct TodayFeaturedCard: Equatable {
    let card: StudyCard
    let deckName: String
    let japaneseOnFront: Bool

    var headword: String { japaneseOnFront ? card.front : card.back }
    var meaning: String { japaneseOnFront ? card.back : card.front }
    var headwordExtra: String { japaneseOnFront ? card.reading : card.note }
    var meaningExtra: String { japaneseOnFront ? card.note : card.reading }
}

/// A single consistent read of the local data Today needs on reload, avoiding repeated Realm scans.
struct TodayReloadSnapshot {
    let plan: TodayPlan
    let deckChoices: [TodayDeckChoice]
    let studiedDaysInCurrentWeek: Set<Date>
    let weakSkill: LearnerWeakSkill?
    let featuredCard: TodayFeaturedCard?
}

protocol TodayInteractorInterface: AnyObject {
    /// What Today offers this learner now. Throws when the saved progress cannot be read: the learner is told, never shown zeros.
    func plan(ownerKey: String, now: Date) throws -> TodayPlan
    func deckChoices() -> [TodayDeckChoice]
    func imageCredit(for card: TodayFeaturedCard) -> String?
    func selectDeck(id: String, ownerKey: String)
    func budgetMinutes(ownerKey: String) -> Int
    func setBudgetMinutes(_ minutes: Int, ownerKey: String)
    /// Calendar day starts in the learner's current week (Monday–Sunday) that have real recorded study activity on this device.
    func studiedDaysInCurrentWeek(ownerKey: String, now: Date) -> Set<Date>
    /// Weakest skill inferred from recent real review attempts, or `nil` when not enough history exists.
    func weakSkill(ownerKey: String, now: Date) -> LearnerWeakSkill?
    /// Loads plan, deck choices, weekly activity and weak skill in one pass over the local store.
    func reloadSnapshot(ownerKey: String, now: Date) throws -> TodayReloadSnapshot
    func unfinishedSession(ownerKey: String, now: Date, preferredDeckID: String?) -> StudyCheckpoint?
    func weeklyProgress(ownerKey: String, now: Date) -> TodayWeeklyProgress?
    func examPlan(ownerKey: String) -> TodayExamPlan?
    func setExamPlan(_ plan: TodayExamPlan?, ownerKey: String)
    func examRemainingCards(deckID: String, ownerKey: String, now: Date) -> Int?
}

extension TodayInteractorInterface {
    func unfinishedSession(ownerKey: String, now: Date, preferredDeckID: String?) -> StudyCheckpoint? { nil }
    func weeklyProgress(ownerKey: String, now: Date) -> TodayWeeklyProgress? { nil }
    func examPlan(ownerKey: String) -> TodayExamPlan? { nil }
    func setExamPlan(_ plan: TodayExamPlan?, ownerKey: String) {}
    func examRemainingCards(deckID: String, ownerKey: String, now: Date) -> Int? { nil }
    func imageCredit(for card: TodayFeaturedCard) -> String? { nil }
    func studiedDaysInCurrentWeek(ownerKey: String, now: Date) -> Set<Date> { [] }
    func weakSkill(ownerKey: String, now: Date) -> LearnerWeakSkill? { nil }
    func reloadSnapshot(ownerKey: String, now: Date) throws -> TodayReloadSnapshot {
        let studiedDays = studiedDaysInCurrentWeek(ownerKey: ownerKey, now: now)
        let choices = deckChoices()
        let weak = weakSkill(ownerKey: ownerKey, now: now)
        let latest = try plan(ownerKey: ownerKey, now: now)
        return TodayReloadSnapshot(plan: latest, deckChoices: choices, studiedDaysInCurrentWeek: studiedDays,
                                   weakSkill: weak, featuredCard: nil)
    }
}

/// What the widget, the App Intents and the daily reminder state about the learner's study, from the same plan Today shows.
struct StudyOverview: Equatable {
    let counts: DueCounts
    /// Answers saved today.
    let reviewedToday: Int
    let lastStudyDate: Date?
    /// Today's plan says the due cards were studied (the Day Journey counts that as the review station done).
    let reviewDoneToday: Bool
    var dailyTargetReached = false
}

protocol StudyOverviewProviding: AnyObject {
    func studyOverview(ownerKey: String, now: Date) throws -> StudyOverview
}

final class TodayInteractor: TodayInteractorInterface, StudyOverviewProviding {
    private let decks: DeskRepositoryInterface
    private let schedules: ReviewScheduleStoreInterface
    private let lessonProgress: LessonProgressStoreInterface
    private let studyPreferences: StudyPreferencesInterface
    private let preferences: TodayPreferencesInterface
    private let calendar: Calendar
    private let checkpointStore: StudyCheckpointStore
    private let defaults: UserDefaults

    init(decks: DeskRepositoryInterface = DeskManagement.shared,
         schedules: ReviewScheduleStoreInterface = RealmReviewHistoryStore(),
         lessonProgress: LessonProgressStoreInterface = RealmLessonProgressStore.shared,
         studyPreferences: StudyPreferencesInterface = UserDefaultsStudyPreferences.shared,
         preferences: TodayPreferencesInterface = UserDefaultsTodayPreferences.shared,
         calendar: Calendar = .autoupdatingCurrent,
         checkpointStore: StudyCheckpointStore = .shared, defaults: UserDefaults = .standard) {
        self.decks = decks
        self.schedules = schedules
        self.lessonProgress = lessonProgress
        self.studyPreferences = studyPreferences
        self.preferences = preferences
        self.calendar = calendar
        self.checkpointStore = checkpointStore
        self.defaults = defaults
    }

    func reloadSnapshot(ownerKey: String, now: Date) throws -> TodayReloadSnapshot {
        let allDecks = decks.getAll()
        let choices = allDecks.map { TodayDeckChoice(id: $0.id, name: $0.name, cardCount: $0.cards.count) }
        let todayDecks = allDecks.map(Self.todayDeck(from:))

        try schedules.ensureSchedules(ownerKey: ownerKey)

        let day = TodayBusinessDay.range(containing: now, calendar: calendar)
        let recent = calendar.date(byAdding: .day, value: -30, to: now) ?? day.lowerBound
        let weekStart = weekStart(at: now)
        let earliest = min(recent, weekStart)
        let allAttempts = schedules.attempts(ownerKey: ownerKey, answeredSince: earliest)
        let recentAttempts = allAttempts.filter { $0.answeredAt >= recent }
        let attemptsToday = recentAttempts.filter { day.contains($0.answeredAt) && $0.answeredAt <= now }

        let studiedDays = studiedDaysInWeek(from: allAttempts, ownerKey: ownerKey, weekStart: weekStart, now: now)
        let selectedDeckID = preferences.selectedDeckID(ownerKey: ownerKey)
        let weak = LearnerWeakSkill.infer(from: recentAttempts.filter { $0.answeredAt <= now })
        let todayPlan = TodayPlanner.plan(decks: todayDecks,
                                          selectedDeckID: selectedDeckID,
                                          mode: studyPreferences.mode,
                                          schedules: schedules.schedules(ownerKey: ownerKey),
                                          attemptsToday: attemptsToday,
                                          budget: TodayBudget(minutes: preferences.budgetMinutes(ownerKey: ownerKey)),
                                          now: now, dueBefore: day.upperBound, recentAttempts: recentAttempts)
        return TodayReloadSnapshot(plan: todayPlan, deckChoices: choices, studiedDaysInCurrentWeek: studiedDays, weakSkill: weak,
                                   featuredCard: featuredCard(in: allDecks, preferredDeckID: selectedDeckID, now: now))
    }

    func plan(ownerKey: String, now: Date) throws -> TodayPlan {
        try plan(ownerKey: ownerKey, now: now, deckID: nil)
    }

    func plan(ownerKey: String, now: Date, deckID: String?) throws -> TodayPlan {
        let todayDecks = decks.getAll().map(Self.todayDeck(from:))
        // Schedules are derived from the saved attempts; make sure they exist before reading them (a store that came from a
        // version before schedules, or from another algorithm).
        try schedules.ensureSchedules(ownerKey: ownerKey)
        let day = TodayBusinessDay.range(containing: now, calendar: calendar)
        let recent = calendar.date(byAdding: .day, value: -30, to: now) ?? day.lowerBound
        let attempts = schedules.attempts(ownerKey: ownerKey, answeredSince: recent)
        return TodayPlanner.plan(decks: todayDecks,
                                 selectedDeckID: deckID ?? preferences.selectedDeckID(ownerKey: ownerKey),
                                 mode: studyPreferences.mode,
                                 schedules: schedules.schedules(ownerKey: ownerKey),
                                 attemptsToday: attempts.filter { day.contains($0.answeredAt) && $0.answeredAt <= now },
                                 budget: TodayBudget(minutes: preferences.budgetMinutes(ownerKey: ownerKey)),
                                 now: now, dueBefore: day.upperBound, recentAttempts: attempts)
    }

    /// Due counts for today and the end of tomorrow, by the planner's own rules. With several decks and none chosen (Today asks the learner
    /// to choose) every deck is counted, so a widget never shows zero while cards are due.
    func studyOverview(ownerKey: String, now: Date) throws -> StudyOverview {
        let todayDecks = decks.getAll().map(Self.todayDeck(from:))
        try schedules.ensureSchedules(ownerKey: ownerKey)
        let startOfDay = calendar.startOfDay(for: now)
        let endOfToday = calendar.date(byAdding: .day, value: 1, to: startOfDay) ?? startOfDay.addingTimeInterval(86_400)
        let endOfTomorrow = calendar.date(byAdding: .day, value: 2, to: startOfDay) ?? startOfDay.addingTimeInterval(2 * 86_400)
        let all = schedules.schedules(ownerKey: ownerKey)
        let studyDay = TodayBusinessDay.range(containing: now, calendar: calendar)
        let attempts = schedules.attempts(ownerKey: ownerKey, answeredSince: min(startOfDay, studyDay.lowerBound))
            .filter { $0.answeredAt <= now }
        let attemptsToday = attempts.filter { $0.answeredAt >= startOfDay }
        let studyDayAttempts = attempts.filter { studyDay.contains($0.answeredAt) }
        let selected = preferences.selectedDeckID(ownerKey: ownerKey)
        let studyable = todayDecks.filter { !$0.cards.isEmpty }
        let choices: [String?] = (studyable.contains { $0.id == selected } || studyable.count == 1) ? [selected] : studyable.map(\.id)
        func plans(before horizon: Date, attempts: [ReviewAttempt]) -> [TodayPlan] {
            choices.map { choice in
                TodayPlanner.plan(decks: todayDecks, selectedDeckID: choice, mode: studyPreferences.mode, schedules: all,
                                  attemptsToday: attempts, budget: TodayBudget(minutes: preferences.budgetMinutes(ownerKey: ownerKey)),
                                  now: now, dueBefore: horizon)
            }
        }
        let today = plans(before: endOfToday, attempts: attemptsToday)
        let tomorrow = plans(before: endOfTomorrow, attempts: attemptsToday)
        let studyDayPlans = plans(before: studyDay.upperBound, attempts: studyDayAttempts)
        return StudyOverview(
            counts: DueCounts(byEndOfToday: today.map(\.dueCount).reduce(0, +), byEndOfTomorrow: tomorrow.map(\.dueCount).reduce(0, +)),
            reviewedToday: today.map(\.progress.saved).reduce(0, +),
            lastStudyDate: all.map(\.state.lastReview).max(),
            reviewDoneToday: studyDayPlans.contains { $0.kind == .doneToday } && studyDayPlans.allSatisfy { $0.dueCount == 0 },
            dailyTargetReached: studyDayAttempts.count >= TodayBudget(minutes: preferences.budgetMinutes(ownerKey: ownerKey)).itemLimit)
    }

    func imageCredit(for card: TodayFeaturedCard) -> String? {
        CardImageStore.shared.attribution(for: card.card.imageReference)?.creditLine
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
        let weekStart = weekStart(at: now)
        let attempts = schedules.attempts(ownerKey: ownerKey, answeredSince: weekStart)
        return studiedDaysInWeek(from: attempts, ownerKey: ownerKey, weekStart: weekStart, now: now)
    }

    private func studiedDaysInWeek(from attempts: [ReviewAttempt], ownerKey: String, weekStart: Date, now: Date) -> Set<Date> {
        var days: Set<Date> = []
        for attempt in attempts where attempt.answeredAt >= weekStart && attempt.answeredAt <= now {
            days.insert(TodayBusinessDay.date(for: attempt.answeredAt, calendar: calendar))
        }
        for lesson in lessonProgress.allProgress(ownerKey: ownerKey) {
            // The first saved answer records startedAt; later answers have no individual timestamps.
            if !lesson.answers.isEmpty, lesson.startedAt >= weekStart, lesson.startedAt <= now {
                days.insert(TodayBusinessDay.date(for: lesson.startedAt, calendar: calendar))
            }
            if let done = lesson.completedAt, done >= weekStart, done <= now {
                days.insert(TodayBusinessDay.date(for: done, calendar: calendar))
            }
        }
        return days
    }

    private func weekStart(at now: Date) -> Date {
        let day = TodayBusinessDay.date(for: now, calendar: calendar)
        let monday = TodayStreakStripBuilder.currentWeekStart(for: day, calendar: calendar)
        return calendar.date(bySettingHour: TodayBusinessDay.startHour, minute: 0, second: 0, of: monday) ?? monday
    }

    func unfinishedSession(ownerKey: String, now: Date, preferredDeckID: String?) -> StudyCheckpoint? {
        let checkpoints = checkpointStore.active(owner: ownerKey, now: now, calendar: calendar)
        return checkpoints.first { checkpoint in
            guard preferredDeckID == nil || preferredDeckID == checkpoint.deckID,
                  let deck = decks.desk(withId: checkpoint.deckID) else { return false }
            let saved = checkpoint.savedAttempts(in: schedules.attempts(ownerKey: ownerKey, answeredSince: TodayBusinessDay.range(containing: now, calendar: calendar).lowerBound))
            let cards = deck.cards.map(StudyCard.init(entity:))
            return !checkpoint.pendingIDs(cards: cards, saved: saved).isEmpty
        }
    }

    func weeklyProgress(ownerKey: String, now: Date) -> TodayWeeklyProgress? {
        let start = weekStart(at: now)
        let attempts = schedules.attempts(ownerKey: ownerKey, answeredSince: start).filter { $0.answeredAt <= now }
        let completions = lessonProgress.allProgress(ownerKey: ownerKey).filter {
            $0.completedAt.map { $0 >= start && $0 <= now } ?? false
        }
        let missed = Dictionary(grouping: attempts.filter { $0.result.needsMorePractice }, by: \.cardID)
        let cards = decks.getAll().flatMap { deck in
            deck.cards.map { (StudyCard(entity: $0), deck.sortingLanguage != .opposite) }
        }
        let ranked = cards.compactMap { card, japaneseOnFront -> (id: String, word: String, misses: Int)? in
            let count = missed[card.id]?.filter { $0.contentVersion == card.contentVersion }.count ?? 0
            guard count > 0 else { return nil }
            return (card.id, japaneseOnFront ? card.front : card.back, count)
        }.sorted {
            if $0.misses != $1.misses { return $0.misses > $1.misses }
            return ($0.word, $0.id) < ($1.word, $1.id)
        }
        return TodayWeeklyProgress(cardsReviewed: Set(attempts.map(\.cardID)).count,
                                   lessonsCompleted: Set(completions.map(\.slug)).count,
                                   daysStudied: studiedDaysInWeek(from: attempts, ownerKey: ownerKey, weekStart: start, now: now).count,
                                   missedCards: ranked.prefix(5).map(\.word))
    }

    func examPlan(ownerKey: String) -> TodayExamPlan? {
        guard let data = defaults.data(forKey: examKey(ownerKey)) else { return nil }
        return try? JSONDecoder().decode(TodayExamPlan.self, from: data)
    }

    func setExamPlan(_ plan: TodayExamPlan?, ownerKey: String) {
        defaults.set(plan.flatMap { try? JSONEncoder().encode($0) }, forKey: examKey(ownerKey))
    }

    private func examKey(_ owner: String) -> String { "com.flashcardapp.today.exam.\(owner)" }

    func examRemainingCards(deckID: String, ownerKey: String, now: Date) -> Int? {
        guard let plan = try? plan(ownerKey: ownerKey, now: now, deckID: deckID), plan.deckID == deckID else { return nil }
        return plan.unseenCount + plan.dueCount
    }

    private func featuredCard(in decks: [DeskEntity], preferredDeckID: String?, now: Date) -> TodayFeaturedCard? {
        func candidates(from deck: DeskEntity) -> [TodayFeaturedCard] {
            deck.cards.compactMap { entity in
                let card = StudyCard(entity: entity)
                guard !card.front.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      !card.back.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      JapaneseText.containsJapanese(card.front) || JapaneseText.containsJapanese(card.back) else { return nil }
                let japaneseOnFront = JapaneseText.japaneseIsOnFront(
                    front: card.front, back: card.back, deckHasJapaneseOnFront: deck.sortingLanguage != .opposite
                )
                return TodayFeaturedCard(card: card, deckName: deck.name, japaneseOnFront: japaneseOnFront)
            }.sorted { $0.card.id < $1.card.id }
        }

        let preferred = decks.first { $0.id == preferredDeckID }.map(candidates) ?? []
        let available = preferred.isEmpty ? decks.sorted { $0.id < $1.id }.flatMap(candidates) : preferred
        guard !available.isEmpty else { return nil }

        // Stable across reloads and deck reordering; advances at the same 04:00 boundary as Today.
        let day = TodayBusinessDay.date(for: now, calendar: calendar)
        let ordinal = calendar.ordinality(of: .day, in: .era, for: day) ?? 1
        return available[ordinal % available.count]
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

struct TodayWeeklyProgress: Equatable {
    let cardsReviewed: Int
    let lessonsCompleted: Int
    let daysStudied: Int
    let missedCards: [String]
}

struct TodayExamPlan: Codable, Equatable {
    let date: Date
    let deckID: String

    func sessionsPerWeek(remainingCards: Int, cardsPerSession: Int, now: Date, calendar: Calendar) -> Int? {
        let start = calendar.startOfDay(for: now)
        let finish = calendar.startOfDay(for: date)
        guard finish >= start, cardsPerSession > 0 else { return nil }
        let days = max(1, calendar.dateComponents([.day], from: start, to: finish).day ?? 0)
        let sessions = (Double(remainingCards) / Double(cardsPerSession)).rounded(.up)
        return min(Int(sessions), Int((sessions * 7 / Double(days)).rounded(.up)))
    }
}
