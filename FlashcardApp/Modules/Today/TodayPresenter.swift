import Foundation

/// What the primary button of Today does.
enum TodayAction: Equatable {
    case createDeck
    case chooseDeck
    /// Study these cards of the deck in this order; `nil` studies the whole deck.
    case study(deckID: String, cardIDs: [String]?)
}

/// The one raised block of Today: where the learner is and the one thing to do next.
struct TodayHero: Equatable {
    let eyebrow: String
    let title: String
    /// A real count (never a placeholder) with its caption; both nil when there is no number to show.
    let figure: String?
    let caption: String?
    let lines: [String]
    let ctaTitle: String
    let action: TodayAction
}

struct TodayRows: Equatable {
    let deckName: String
    let sessionLength: String
}

enum TodayLessonAction: Equatable {
    case chooseLevel
    case openLesson(slug: String, title: String)
}

/// The lesson slot under the review block. It never replaces the review CTA and says nothing about due cards.
struct TodayLessonCard: Equatable {
    let eyebrow: String
    let title: String
    let detail: String?
    let ctaTitle: String
    let action: TodayLessonAction
}

struct TodayProgressText: Equatable {
    let title: String
    let detail: String?
}

/// The Daily Radar card of Today: the server's texts, its mapped visual scene, and real interactive capabilities.
struct TodayRadarCard: Equatable {
    let eyebrow: String
    let title: String
    /// The first Japanese expression of the card, the thing to learn.
    let expression: String
    let detail: String?
    let scene: LifeScene
    let topic: LifeTopic
    let canSave: Bool
    let hasDeepLink: Bool

    init(eyebrow: String, title: String, expression: String, detail: String?,
         scene: LifeScene = .culture, topic: LifeTopic = .culture,
         canSave: Bool = true, hasDeepLink: Bool = false) {
        self.eyebrow = eyebrow
        self.title = title
        self.expression = expression
        self.detail = detail
        self.scene = scene
        self.topic = topic
        self.canSave = canSave
        self.hasDeepLink = hasDeepLink
    }
}

/// The account streak strip, from the server's own count and optional real per-day local history.
struct TodayStreakText: Equatable {
    let title: String
    let detail: String
    let days: Int
    let countsToday: Bool
    let todayStatusText: String
    /// Real 7-day dots for the current week when per-day history exists on this device; `nil` otherwise (no fake dots).
    let weekDots: [TodayWeekDayDot]?

    init(title: String, detail: String, days: Int = 0, countsToday: Bool = false,
         todayStatusText: String = "", weekDots: [TodayWeekDayDot]? = nil) {
        self.title = title
        self.detail = detail
        self.days = days
        self.countsToday = countsToday
        self.todayStatusText = todayStatusText
        self.weekDots = weekDots
    }
}

/// Estimated minutes for the Today focus hero: ~8 seconds per card, rounded up, minimum 1 minute when count > 0.
enum TodayFocusEstimate {
    static let secondsPerCard = 8

    static func minutes(forCards count: Int) -> Int {
        guard count > 0 else { return 0 }
        return max(1, Int((Double(count * secondsPerCard) / 60.0).rounded(.up)))
    }
}

/// Action triggered by the Today focus hero's primary or quiet secondary control.
enum TodayFocusAction: Equatable {
    case study(deckID: String, cardIDs: [String]?)
    case createDeck
    case chooseDeck
    case openLesson(slug: String, title: String)
    case openLevels
    case tryLearning
    case resumeReview(StudyCheckpoint)
}

/// The single primary hero at the top of Today: due count + time estimate + one large CTA, or "All done for today" + next lesson.
struct TodayFocusHero: Equatable {
    let eyebrow: String
    let headline: String
    let subtitle: String?
    let isDoneForToday: Bool
    let dueCount: Int
    let estimatedMinutes: Int?
    let deckName: String?
    let primaryCTATitle: String
    let primaryAction: TodayFocusAction
    let secondaryCTATitle: String?
    let secondaryAction: TodayFocusAction?
}

/// The single daily metric below the hero: daily card goal ring (reviewed/target) plus real account streak when signed in.
struct TodayDailyGoal: Equatable {
    let reviewedToday: Int
    let targetCards: Int
    let budgetMinutes: Int
    let fraction: Double
    let isReached: Bool
    let title: String
    let detail: String
    /// Real server streak days when signed in and loaded; `nil` for guests or unavailable (never fabricated).
    let streakDays: Int?
    let streakCountsToday: Bool
    let streakBadgeText: String?
    let streakStatusText: String?
}

struct TodayViewState: Equatable {
    enum Phase: Equatable {
        case loaded
        /// The saved progress could not be read. Never shown as zeros.
        case failed
    }

    var phase: Phase
    var subtitle: String
    var hero: TodayHero?
    var rows: TodayRows?
    var progress: TodayProgressText?
    var failureTitle: String?
    var failureMessage: String?
    /// "Learn from Life": independent of the review block above. `nil` hides it.
    var life: TodayHubSection?
    /// Where the learner is in the structured lessons, from their own progress. `nil` hides it.
    var lessonCard: TodayLessonCard?
    /// The signed-in account's current streak. `nil` hides it (guests, no current streak, not loaded, failed).
    var streak: TodayStreakText?
    /// One Daily Radar card. `nil` hides it (loading, failed with no recent copy, nothing usable).
    var radar: TodayRadarCard?
    /// "Today's quest": max 3 real checklist items assembled from review due state, lesson slot, and Daily Radar.
    var quest: TodayQuestState?
    /// Pinned "Học tiếp" card at the top of Today when a structured lesson is genuinely in progress. `nil` hides it (no placeholder).
    var resumeCard: TodayResumeCard?
    /// "Một ngày ở Nhật" Day Journey state driven by the injectable clock and real learner data.
    var dayJourney: DayJourneyState?
    /// Focused hero at the top of Today: real FSRS due count + estimate + single primary CTA. `nil` when `.failed`.
    var focusHero: TodayFocusHero?
    /// Single daily metric combining daily review ring (reviewed/target) and real account streak. `nil` when `.failed`.
    var dailyGoal: TodayDailyGoal?
    var featuredCard: TodayFeaturedCard?
    var weekDots: [TodayWeekDayDot]?
}

protocol TodayViewInterface: AnyObject {
    func render(_ state: TodayViewState)
    func showNotice(_ text: String)
}

extension TodayViewInterface {
    func showNotice(_ text: String) {}
}

protocol TodayPresenterInterface: AnyObject {
    func viewWillAppear()
    func viewWillDisappear()
    /// The screen is still open but the world moved on (the app came back to the foreground, the day changed).
    func refresh()
    func primaryAction()
    func changeDeck()
    func changeBudget()
    func openWeeklyProgress()
    func openLevels()
    /// The everyday-situation lessons, whatever Today is showing: they do not depend on the plan or on the life hub.
    func openScenarios()
    /// The lesson slot's button: continues or starts a lesson, or opens the levels.
    func openLessonSlot()
    /// Tapping the pinned Resume card opens the exact in-progress lesson where the learner left off.
    func openResume()
    func openFeaturedCard()
    /// The Daily Radar card was tapped.
    func openRadar()
    /// Speaks the Daily Radar card's Japanese expression aloud.
    func speakRadar()
    /// Opens the deck chooser to save the Daily Radar card's expression(s).
    func saveRadarToDeck()
    /// Opens the Daily Radar card's mapped in-app screen, or opens the full card when no deep link applies.
    func studyRadarNow()
    /// A checklist item in Today's Quest was tapped.
    func openQuestItem(_ action: TodayQuestAction)
    func retry()
    /// A card of the life hub was tapped (or its button): opens its lesson, asks for the location, or retries, by what the card is.
    func openLifeCard(id: String)
    /// Speaks a ready life card's Japanese headline aloud.
    func speakLifeCard(id: String)
    /// Opens the deck chooser to save a ready life card's vocabulary.
    func saveLifeCardToDeck(id: String)
    func changeLifeCity()
    func retryLife()
    func selectDayStation(_ id: DayStationID)
    func startDayStation(_ id: DayStationID)
    func selectOnboardingLevel(_ level: String)
    /// Tapping the single primary button in Today's focus hero.
    func focusPrimaryAction()
    /// Tapping the quiet secondary link in Today's focus hero (e.g. "Practise more" when done for today).
    func focusSecondaryAction()
    /// A widget, App Intent, link or the daily reminder asked to start today's due review.
    func startDueReview()
}

extension TodayPresenterInterface {
    func openWeeklyProgress() {}
    func startDueReview() {}
    func focusPrimaryAction() { primaryAction() }
    func focusSecondaryAction() {}
}

final class TodayPresenter {
    private let interactor: TodayInteractorInterface
    private let wireframe: TodayWireframeInterface
    private let ownerKey: () -> String
    private let now: () -> Date
    weak var view: TodayViewInterface?

    private let life: TodayLifeHubLoading?
    private let lessons: TodayLessonSlotProviding?
    private let streak: TodayStreakLoading?
    private let radar: TodayRadarLoading?
    private let questStore: TodayQuestCompletionStoreInterface
    private let dayJourneyStore: DayJourneyStoreInterface
    private var reviewProgress = DayJourneyReviewProgress()
    private let displayName: () -> String?
    private let speech: SpeechServiceInterface
    private let wordSaver: LessonWordSaverInterface
    private let lifeSaver: LifeLessonInteractorInterface
    private let language: () -> AppLanguage
    private let calendar: () -> Calendar

    private var isVisible = false
    private var plan: TodayPlan?
    private var shortReview: (owner: String, day: Date, deck: String)?
    private var unfinishedReview: StudyCheckpoint?
    private var state: TodayViewState?
    private var cachedLessonSlot: TodayLessonSlot?
    private var cachedLessonCompletedToday = false
    private var cachedStudiedDays: Set<Date> = []
    private var featuredCard: TodayFeaturedCard?
    private var cachedDeckChoices: [TodayDeckChoice] = []
    private var cachedWeakSkill: LearnerWeakSkill?
    private var selectedStationID: DayStationID?
    private var lastCurrentStationID: DayStationID?
    private var lastJourneyDay: Date?
    private var lastJourneyOwner: String?

    /// `life` is optional so that the review block can be exercised alone: without it Today shows no lesson offer.
    init(interactor: TodayInteractorInterface, wireframe: TodayWireframeInterface,
         ownerKey: @escaping () -> String = { AuthSession.shared.currentUser?.id ?? "" },
         now: @escaping () -> Date = Date.init,
         daypartProvider: DaypartProvider? = nil,
         life: TodayLifeHubLoading? = nil,
         lessons: TodayLessonSlotProviding? = nil,
         streak: TodayStreakLoading? = nil,
         radar: TodayRadarLoading? = nil,
         questStore: TodayQuestCompletionStoreInterface = UserDefaultsTodayQuestCompletionStore.shared,
         dayJourneyStore: DayJourneyStoreInterface = UserDefaultsDayJourneyStore.shared,
         displayName: @escaping () -> String? = { AuthSession.shared.currentUser?.displayName },
         speech: SpeechServiceInterface = SystemSpeechService.shared,
         wordSaver: LessonWordSaverInterface = LessonWordSaver(),
         lifeSaver: LifeLessonInteractorInterface = LifeLessonInteractor(),
         language: @escaping () -> AppLanguage = { .current },
         calendar: @escaping () -> Calendar = { .autoupdatingCurrent }) {
        self.lessons = lessons
        self.streak = streak
        self.radar = radar
        self.questStore = questStore
        self.dayJourneyStore = dayJourneyStore
        self.displayName = displayName
        self.speech = speech
        self.wordSaver = wordSaver
        self.lifeSaver = lifeSaver
        self.language = language
        self.calendar = daypartProvider.map { provider in { provider.calendar } } ?? calendar
        self.interactor = interactor
        self.wireframe = wireframe
        self.ownerKey = ownerKey
        self.now = daypartProvider.map { provider in { provider.now() } } ?? now
        self.life = life
        life?.onChange = { [weak self] in self?.lifeChanged() }
        streak?.onChange = { [weak self] in self?.lifeChanged() }
        radar?.onChange = { [weak self] in self?.lifeChanged() }
    }

    /// Side cards can publish independently while the loaded plan belongs to the current learner and study day.
    private func lifeChanged() {
        guard isVisible, let current = state else { return }
        if shouldReloadJourney(on: now(), calendar: calendar()) {
            reload()
        } else {
            publish(current)
        }
    }

    private func shouldReloadJourney(on date: Date, calendar: Calendar) -> Bool {
        state?.phase == .loaded && (lastJourneyOwner != ownerKey()
            || lastJourneyDay != TodayBusinessDay.date(for: date, calendar: calendar))
    }

    // MARK: State

    private func reload() {
        let owner = ownerKey()
        let date = now()
        let cal = calendar()
        cachedLessonSlot = lessons?.slot(ownerKey: owner)
        cachedLessonCompletedToday = lessons?.completedToday(ownerKey: owner, now: date, calendar: cal) ?? false
        do {
            let snapshot = try interactor.reloadSnapshot(ownerKey: owner, now: date)
            featuredCard = snapshot.featuredCard
            cachedStudiedDays = snapshot.studiedDaysInCurrentWeek
            cachedDeckChoices = snapshot.deckChoices
            cachedWeakSkill = snapshot.weakSkill
            let plan = reviewProgress.preservingCompletion(in: snapshot.plan, ownerKey: owner, now: date, calendar: cal)
            self.plan = plan
            unfinishedReview = interactor.unfinishedSession(ownerKey: owner, now: date, preferredDeckID: plan.deckID)
            if shortReview?.owner != owner || shortReview?.day != TodayBusinessDay.date(for: date, calendar: cal)
                || shortReview?.deck != plan.deckID || plan.dueCount == 0 { shortReview = nil }
            publish(Self.makeState(plan))
            life?.refresh()
            streak?.refresh()
            radar?.refresh()
        } catch {
            logger.error("Reading today's plan failed: \(error.localizedDescription)")
            cachedStudiedDays = interactor.studiedDaysInCurrentWeek(ownerKey: owner, now: date)
            cachedDeckChoices = interactor.deckChoices()
            cachedWeakSkill = interactor.weakSkill(ownerKey: owner, now: date)
            reviewProgress = DayJourneyReviewProgress()
            plan = nil
            unfinishedReview = nil
            featuredCard = nil
            publish(TodayViewState(phase: .failed, subtitle: "", hero: nil, rows: nil, progress: nil,
                                   failureTitle: NSLocalizedString("Couldn't read your progress", comment: ""),
                                   failureMessage: NSLocalizedString("The study data on this device couldn't be opened. Your data is not deleted.", comment: "")))
            life?.refresh()
            streak?.refresh()
            radar?.refresh()
        }
    }

    private func publish(_ state: TodayViewState) {
        var state = state
        let owner = ownerKey()
        let date = now()
        let cal = calendar()
        let lessonSlot = cachedLessonSlot
        let lessonCompletedToday = cachedLessonCompletedToday
        let radarItem = radar?.item
        let radarCompletedToday = radarItem.map {
            questStore.isRadarCompleted(slug: $0.slug, ownerKey: owner, on: date, calendar: cal)
        } ?? false
        let studiedDays = cachedStudiedDays
        state.life = life?.section
        state.lessonCard = lessonSlot.map(Self.lessonCard)
        state.resumeCard = nil
        state.featuredCard = nil
        state.weekDots = nil
        state.streak = streak?.streak.map { Self.streakText($0, studiedDaysInWeek: studiedDays, now: date, calendar: cal) }
        state.radar = radarItem.flatMap { Self.radarCard($0, on: date, calendar: cal) }
        state.quest = TodayQuestAssembler.make(
            plan: plan,
            lessonSlot: lessonSlot,
            lessonCompletedToday: lessonCompletedToday,
            radar: radarItem,
            radarCompletedToday: radarCompletedToday
        )
        if state.phase == .loaded {
            let journeyDay = TodayBusinessDay.date(for: date, calendar: cal)
            let sameJourney = lastJourneyDay == journeyDay && lastJourneyOwner == owner
            if !sameJourney { selectedStationID = nil }
            let storedCompleted = dayJourneyStore.completedStations(ownerKey: owner, on: date, calendar: cal)
            let currentStation = DayJourneyAssembler.currentStationID(at: date, calendar: cal, completed: storedCompleted)
            if lastCurrentStationID != currentStation { selectedStationID = nil }
            lastCurrentStationID = currentStation
            var journey = DayJourneyAssembler.assemble(DayJourneyInput(
                now: date, calendar: cal, language: language(), displayName: displayName(), plan: plan,
                deckChoices: cachedDeckChoices, lessonSlot: lessonSlot, lessonCompletedToday: lessonCompletedToday,
                radar: radarItem, radarCompletedToday: radarCompletedToday, lifeSection: life?.section,
                streak: streak?.streak, onboardingLevel: dayJourneyStore.selectedOnboardingLevel(ownerKey: owner),
                weakSkill: cachedWeakSkill, storedCompleted: storedCompleted, selectedStationID: selectedStationID,
                justCompletedStationID: nil
            ))
            if sameJourney, let previous = self.state?.dayJourney {
                let done = Set(previous.stations.filter { $0.status == .done }.map(\.id))
                journey.justCompletedStationID = journey.stations.first { $0.status == .done && !done.contains($0.id) }?.id
            }
            lastJourneyDay = journeyDay
            lastJourneyOwner = owner
            state.dayJourney = journey
            state.featuredCard = featuredCard
            state.weekDots = TodayStreakStripBuilder.weekDots(streak: nil, studiedDaysInWeek: studiedDays,
                                                              now: date, calendar: cal, locale: language().locale)
            state.resumeCard = lessonSlot.flatMap { Self.resumeCard(from: $0, locale: language().locale) }
            let resumeDeckName = cachedDeckChoices.first { $0.id == unfinishedReview?.deckID }?.name
            state.focusHero = plan.map {
                Self.makeFocusHero(plan: $0, lessonSlot: lessonSlot, locale: language().locale,
                                   shortReview: shortReview != nil, unfinishedReview: unfinishedReview, resumeDeckName: resumeDeckName)
            }
            state.dailyGoal = plan.map { Self.makeDailyGoal(plan: $0, streak: streak?.streak, locale: language().locale) }
        } else {
            state.dayJourney = nil
            state.focusHero = nil
            state.dailyGoal = nil
        }
        guard self.state != state else { return }
        self.state = state
        view?.render(state)
    }

    private static func text(_ key: String) -> String { NSLocalizedString(key, comment: "") }

    private static func minutesText(_ count: Int) -> String { String.localizedStringWithFormat(text("%lld minutes"), count) }

    private static func estimateText(_ plan: TodayPlan) -> String? {
        plan.estimatedMinutes.map { String.localizedStringWithFormat(text("About %lld minutes"), $0) }
    }

    /// Everything on screen is stated from the plan: real counts, or no number at all.
    static func makeState(_ plan: TodayPlan) -> TodayViewState {
        let deckID = plan.deckID ?? ""
        let deckName = plan.deckName ?? ""
        var state = TodayViewState(phase: .loaded, subtitle: "", hero: nil, rows: nil, progress: nil)

        switch plan.kind {
        case .noDeck:
            state.subtitle = text("No deck yet.")
            state.hero = TodayHero(eyebrow: text("GET STARTED"), title: text("Start with your own deck"), figure: nil, caption: nil,
                                   lines: [text("Make a deck from the words you are learning, or study by level.")],
                                   ctaTitle: text("Create a deck"), action: .createDeck)
            return state
        case .chooseDeck:
            state.subtitle = text("Choose the deck to study.")
            state.hero = TodayHero(eyebrow: text("DECKS"), title: text("Which deck today?"), figure: nil, caption: nil,
                                   lines: [text("You have several decks. Choose one to see what is due.")],
                                   ctaTitle: text("Choose a deck"), action: .chooseDeck)
            return state
        case .practice:
            // A deck answered before, but not in the way studied now, is not "never studied".
            state.subtitle = plan.studiedAnotherWay ? text("You haven't studied this deck this way yet.") : text("You haven't studied this deck yet.")
            state.hero = TodayHero(eyebrow: text("CURRENT DECK"), title: deckName, figure: "\(plan.sessionCardIDs.count)", caption: text("cards to practise"),
                                   lines: [plan.studiedAnotherWay ? text("No answers of this kind saved yet.") : text("No answers saved yet.")]
                                       + (estimateText(plan).map { [$0] } ?? []),
                                   ctaTitle: text("Practise this deck"), action: .study(deckID: deckID, cardIDs: plan.sessionCardIDs))
        case .due, .returning:
            state.subtitle = plan.kind == .due ? text("Short reviews, on what you need to remember.") : text("Welcome back. Let's start gently.")
            let caption = plan.backlog == 0 ? text("to review") : String.localizedStringWithFormat(text("of %lld to review"), plan.dueCount)
            var lines = estimateText(plan).map { [$0] } ?? []
            if plan.backlog > 0 { lines.append(String.localizedStringWithFormat(text("%lld more are waiting"), plan.backlog)) }
            state.hero = TodayHero(eyebrow: text("CURRENT DECK"), title: deckName, figure: "\(plan.sessionCardIDs.count)", caption: caption, lines: lines,
                                   ctaTitle: plan.kind == .due ? text("Start review") : text("Start a short session"),
                                   action: .study(deckID: deckID, cardIDs: plan.sessionCardIDs))
        case .nothingDue:
            state.subtitle = text("Nothing to review today.")
            state.hero = TodayHero(eyebrow: text("CURRENT DECK"), title: deckName, figure: nil, caption: nil,
                                   lines: [text("Nothing due"), text("You can practise more whenever you like.")],
                                   ctaTitle: text("Practise more"), action: .study(deckID: deckID, cardIDs: plan.practiceCardIDs.isEmpty ? nil : plan.practiceCardIDs))
        case .doneToday:
            state.subtitle = text("Today's review is done.")
            state.hero = TodayHero(eyebrow: text("CURRENT DECK"), title: deckName, figure: nil, caption: nil,
                                   lines: [String.localizedStringWithFormat(text("Saved %lld today"), plan.progress.saved)],
                                   ctaTitle: text("Practise more"), action: .study(deckID: deckID, cardIDs: plan.practiceCardIDs.isEmpty ? nil : plan.practiceCardIDs))
        }

        state.rows = TodayRows(deckName: deckName, sessionLength: minutesText(plan.budgetMinutes))
        state.progress = progressText(plan.progress)
        return state
    }

    static func radarCard(_ item: DailyRadarItem, on date: Date = Date(), calendar: Calendar = .autoupdatingCurrent) -> TodayRadarCard? {
        guard let expression = item.expressions.first?.japanese else { return nil }
        let detail = [item.level, item.minutes.map(minutesText)].compactMap { $0 }.joined(separator: " · ")
        let visual = item.visualScene(on: date, calendar: calendar)
        return TodayRadarCard(
            eyebrow: item.moduleTitle,
            title: item.title,
            expression: expression,
            detail: detail.isEmpty ? nil : detail,
            scene: visual.scene,
            topic: visual.topic,
            canSave: !item.expressions.isEmpty,
            hasDeepLink: item.deepLink != nil
        )
    }

    static func streakText(_ streak: AccountStreak, studiedDaysInWeek: Set<Date> = [],
                           now: Date = Date(), calendar: Calendar = .autoupdatingCurrent,
                           locale: Locale = AppLanguage.current.locale) -> TodayStreakText {
        let dots = TodayStreakStripBuilder.weekDots(
            streak: streak,
            studiedDaysInWeek: studiedDaysInWeek,
            now: now,
            calendar: calendar,
            locale: locale
        )
        return TodayStreakText(
            title: String.localizedStringWithFormat(text("%lld-day study streak"), streak.days),
            detail: streak.countsToday ? text("Today is counted on your account.") : text("Review an account card today to keep it going."),
            days: streak.days,
            countsToday: streak.countsToday,
            todayStatusText: streak.countsToday ? text("Studied today") : text("Not studied today"),
            weekDots: dots
        )
    }

    static func resumeCard(from slot: TodayLessonSlot, locale: Locale = AppLanguage.current.locale) -> TodayResumeCard? {
        guard case .continueLesson(let slug, let title, let levelCode, let answered, let total) = slot,
              total > 0, answered > 0 else { return nil }
        let clampedAnswered = min(answered, total)
        let fraction = Double(clampedAnswered) / Double(total)
        let percent = Int((fraction * 100.0).rounded())
        let formatter = NumberFormatter()
        formatter.numberStyle = .percent
        formatter.locale = locale
        formatter.maximumFractionDigits = 0
        let percentText = formatter.string(from: NSNumber(value: Double(percent) / 100.0)) ?? "\(percent)%"
        let resolvedTitle = title ?? String(format: text("%@ lesson"), levelCode)
        return TodayResumeCard(
            eyebrow: text("CONTINUE LESSON"),
            levelCode: levelCode,
            title: resolvedTitle,
            detail: String(format: text("%lld of %lld answered"), locale: locale, clampedAnswered, total),
            percent: percent,
            percentText: percentText,
            progressFraction: fraction,
            ctaTitle: text("Continue"),
            slug: slug,
            lessonTitle: title ?? slug
        )
    }

    static func lessonCard(_ slot: TodayLessonSlot) -> TodayLessonCard {
        switch slot {
        case .start:
            return TodayLessonCard(eyebrow: text("LESSONS"), title: text("Learn Japanese for work"), detail: text("Short structured lessons with practice."),
                                   ctaTitle: text("Choose a level"), action: .chooseLevel)
        case .continueLesson(let slug, let title, let levelCode, let answered, let total):
            let clampedAnswered = total > 0 ? min(answered, total) : answered
            return TodayLessonCard(eyebrow: text("CONTINUE LESSON"), title: title ?? String(format: text("%@ lesson"), levelCode),
                                   detail: String.localizedStringWithFormat(text("%lld of %lld answered"), clampedAnswered, total),
                                   ctaTitle: text("Continue"), action: .openLesson(slug: slug, title: title ?? slug))
        case .next(let slug, let title, let levelCode):
            return TodayLessonCard(eyebrow: text("NEXT LESSON"), title: title, detail: levelCode, ctaTitle: text("Start lesson"),
                                   action: .openLesson(slug: slug, title: title))
        case .finishedOpened(let completed):
            return TodayLessonCard(eyebrow: text("LESSONS"), title: text("Pick your next lesson"),
                                   detail: String.localizedStringWithFormat(text("Lessons finished: %lld"), completed), ctaTitle: text("Choose a lesson"), action: .chooseLevel)
        }
    }

    private static func progressText(_ progress: TodayProgress) -> TodayProgressText {
        guard progress.saved > 0 else { return TodayProgressText(title: text("Nothing saved yet today."), detail: nil) }
        var parts: [String] = []
        if progress.quizCorrect + progress.quizIncorrect > 0 {
            parts.append(text("Quiz") + " " + String(format: text("%1$lld correct · %2$lld incorrect"), progress.quizCorrect, progress.quizIncorrect))
        }
        if progress.selfRated > 0 {
            parts.append(text("Self-rating") + " " + String.localizedStringWithFormat(text("%lld attempts"), progress.selfRated))
        }
        return TodayProgressText(title: String.localizedStringWithFormat(text("Saved %lld attempts"), progress.saved),
                                 detail: parts.isEmpty ? nil : parts.joined(separator: " · "))
    }

    static func makeFocusHero(plan: TodayPlan, lessonSlot: TodayLessonSlot?, locale: Locale = AppLanguage.current.locale,
                              shortReview: Bool = false, unfinishedReview: StudyCheckpoint? = nil, resumeDeckName: String? = nil) -> TodayFocusHero {
        let eyebrow = text("TODAY")
        let deckID = plan.deckID ?? ""
        let deckName = plan.deckName

        if let unfinishedReview {
            return TodayFocusHero(eyebrow: eyebrow, headline: text("An unfinished study session"),
                                  subtitle: nil, isDoneForToday: false, dueCount: 0, estimatedMinutes: nil,
                                  deckName: resumeDeckName ?? (unfinishedReview.deckID == plan.deckID ? deckName : nil),
                                  primaryCTATitle: text("Resume review"), primaryAction: .resumeReview(unfinishedReview),
                                  secondaryCTATitle: nil, secondaryAction: nil)
        }

        switch plan.kind {
        case .due, .returning:
            let due = plan.dueCount
            let session = shortReview ? Array(plan.sessionCardIDs.prefix(5)) : plan.sessionCardIDs
            let waiting = max(0, due - session.count)
            let minutes = TodayFocusEstimate.minutes(forCards: due)
            let headline = String(format: text("Today: %1$lld due cards · ~%2$lld min"), locale: locale, due, minutes)
            let subtitle: String?
            if waiting > 0 {
                subtitle = String(format: text("Session of %1$lld cards · %2$lld more waiting"), locale: locale, session.count, waiting)
            } else if plan.kind == .returning {
                subtitle = text("Welcome back. Let's start gently.")
            } else {
                subtitle = text("Short reviews, on what you need to remember.")
            }
            return TodayFocusHero(
                eyebrow: eyebrow,
                headline: headline,
                subtitle: subtitle,
                isDoneForToday: false,
                dueCount: due,
                estimatedMinutes: minutes,
                deckName: deckName,
                primaryCTATitle: shortReview ? String(format: text("Review %lld cards"), locale: locale, session.count) : text("Start"),
                primaryAction: .study(deckID: deckID, cardIDs: session),
                secondaryCTATitle: nil,
                secondaryAction: nil
            )

        case .practice:
            let count = plan.sessionCardIDs.count
            let minutes = TodayFocusEstimate.minutes(forCards: count)
            let headline = String(format: text("Today: %1$lld cards to practise · ~%2$lld min"), locale: locale, count, minutes)
            let subtitle = plan.studiedAnotherWay ? text("No answers of this kind saved yet.") : text("No answers saved yet.")
            return TodayFocusHero(
                eyebrow: eyebrow,
                headline: headline,
                subtitle: subtitle,
                isDoneForToday: false,
                dueCount: 0,
                estimatedMinutes: minutes,
                deckName: deckName,
                primaryCTATitle: text("Start"),
                primaryAction: .study(deckID: deckID, cardIDs: plan.sessionCardIDs),
                secondaryCTATitle: nil,
                secondaryAction: nil
            )

        case .doneToday, .nothingDue:
            let (nextHint, nextCTA, nextAction) = nextLessonSuggestion(from: lessonSlot)
            let reviewedToday = max(0, max(plan.totalReviewedToday, plan.progress.saved))
            let statusLine = plan.kind == .doneToday && reviewedToday > 0
                ? String(format: text("Reviewed %lld cards today."), locale: locale, reviewedToday)
                : text("No cards due today.")
            let practiceIDs = plan.practiceCardIDs.isEmpty ? nil : plan.practiceCardIDs
            let practiceAction: TodayFocusAction = .study(deckID: deckID, cardIDs: practiceIDs)
            let hasResume = lessonSlot.flatMap { resumeCard(from: $0, locale: locale) } != nil
            return TodayFocusHero(
                eyebrow: eyebrow,
                headline: text("All done for today"),
                subtitle: hasResume ? statusLine : "\(statusLine)\n\(nextHint)",
                isDoneForToday: true,
                dueCount: 0,
                estimatedMinutes: nil,
                deckName: deckName,
                primaryCTATitle: hasResume ? text("Practise more") : nextCTA,
                primaryAction: hasResume ? practiceAction : nextAction,
                secondaryCTATitle: hasResume ? nil : text("Practise more"),
                secondaryAction: hasResume ? nil : practiceAction
            )

        case .chooseDeck:
            return TodayFocusHero(
                eyebrow: eyebrow,
                headline: text("Which deck today?"),
                subtitle: text("You have several decks. Choose one to see what is due."),
                isDoneForToday: false,
                dueCount: 0,
                estimatedMinutes: nil,
                deckName: nil,
                primaryCTATitle: text("Choose a deck"),
                primaryAction: .chooseDeck,
                secondaryCTATitle: nil,
                secondaryAction: nil
            )

        case .noDeck:
            return TodayFocusHero(
                eyebrow: eyebrow,
                headline: text("Start learning Japanese"),
                subtitle: text("No due cards yet. Create a deck or start a lesson to begin."),
                isDoneForToday: false,
                dueCount: 0,
                estimatedMinutes: nil,
                deckName: nil,
                primaryCTATitle: text("Try a session"),
                primaryAction: .tryLearning,
                secondaryCTATitle: text("Create a deck"),
                secondaryAction: .createDeck
            )
        }
    }

    private static func nextLessonSuggestion(from slot: TodayLessonSlot?) -> (hint: String, ctaTitle: String, action: TodayFocusAction) {
        switch slot {
        case .continueLesson(let slug, let title, let levelCode, _, _):
            let resolved = title ?? String(format: text("%@ lesson"), levelCode)
            return (String(format: text("Continue: %@"), resolved), text("Continue"), .openLesson(slug: slug, title: title ?? slug))
        case .next(let slug, let title, _):
            return (String(format: text("Next lesson: %@"), title), text("Start lesson"), .openLesson(slug: slug, title: title))
        case .start, .finishedOpened, nil:
            return (text("Next up: study a short lesson by level."), text("Start next lesson"), .openLevels)
        }
    }

    static func makeDailyGoal(plan: TodayPlan, streak: AccountStreak?, locale: Locale = AppLanguage.current.locale) -> TodayDailyGoal {
        let reviewed = max(0, max(plan.totalReviewedToday, plan.progress.saved))
        let target = TodayBudget(minutes: plan.budgetMinutes).itemLimit
        let fraction = target > 0 ? min(1.0, Double(reviewed) / Double(target)) : 0
        let reached = target > 0 && reviewed >= target
        let baseDetail = String(format: text("%1$lld/%2$lld cards reviewed"), locale: locale, reviewed, target)
        let detail = reached ? "\(baseDetail) · \(text("Daily goal reached"))" : baseDetail
        let activeStreak = streak.flatMap { $0.days > 0 ? $0 : nil }
        let badge = activeStreak.map { String(format: text("%lld-day streak"), locale: locale, $0.days) }
        let status = activeStreak.map { $0.countsToday ? text("Studied today") : text("Not studied today") }
        return TodayDailyGoal(
            reviewedToday: reviewed,
            targetCards: target,
            budgetMinutes: plan.budgetMinutes,
            fraction: fraction,
            isReached: reached,
            title: text("Daily goal"),
            detail: detail,
            streakDays: activeStreak?.days,
            streakCountsToday: activeStreak?.countsToday ?? false,
            streakBadgeText: badge,
            streakStatusText: status
        )
    }
}

extension TodayPresenter: TodayPresenterInterface {
    func viewWillAppear() {
        isVisible = true
        reload()
        StudySnapshotRefresher.shared.scheduleRefresh()
    }

    func viewWillDisappear() { isVisible = false }

    func refresh() { reload() }

    func primaryAction() {
        guard let action = state?.hero?.action else { return }
        switch action {
        case .createDeck:
            wireframe.showCreateDeck { [weak self] in self?.reload() }
        case .chooseDeck:
            changeDeck()
        case .study(let deckID, let cardIDs):
            wireframe.showStudy(deckId: deckID, cardIDs: cardIDs)
        }
    }

    func focusPrimaryAction() {
        reload()
        guard let action = state?.focusHero?.primaryAction else { return }
        performFocusAction(action)
    }

    func focusSecondaryAction() {
        guard let action = state?.focusHero?.secondaryAction else { return }
        performFocusAction(action)
    }

    private func performFocusAction(_ action: TodayFocusAction) {
        switch action {
        case .study(let deckID, let cardIDs):
            let due = plan?.kind == .due || plan?.kind == .returning
            shortReview = nil
            wireframe.showPlannedStudy(deckID: deckID, cardIDs: cardIDs, reportsDueCount: due)
        case .resumeReview(let checkpoint):
            wireframe.resumeReview(checkpoint)
        case .tryLearning:
            wireframe.showTrialOnboarding()
        case .createDeck:
            wireframe.showCreateDeck { [weak self] in self?.reload() }
        case .chooseDeck:
            changeDeck()
        case .openLesson(let slug, let title):
            wireframe.showLesson(slug: slug, title: title)
        case .openLevels:
            wireframe.showLevels()
        }
    }

    /// Reads the plan again (the app may have been away since Today last loaded), then starts the due session. With several decks and none
    /// chosen the learner is asked which deck; with nothing due Today simply stays on screen.
    func startDueReview() {
        reload()
        guard let plan else { return }
        if let unfinishedReview { return wireframe.resumeReview(unfinishedReview) }
        switch plan.kind {
        case .due, .returning:
            guard let action = state?.focusHero?.primaryAction else { return }
            performFocusAction(action)
        case .chooseDeck:
            chooseDeck(interactor.deckChoices().filter { $0.cardCount > 0 }) { [weak self] in self?.startDueReview() }
        case .noDeck, .practice, .nothingDue, .doneToday:
            break
        }
    }

    func changeDeck() { chooseDeck(interactor.deckChoices()) { [weak self] in self?.reload() } }

    private func chooseDeck(_ choices: [TodayDeckChoice], then selection: @escaping () -> Void) {
        wireframe.showDeckChooser(choices, selectedID: plan?.deckID) { [weak self] id in
            guard let self else { return }
            self.interactor.selectDeck(id: id, ownerKey: self.ownerKey())
            selection()
            StudySnapshotRefresher.shared.scheduleRefresh()
        }
    }

    func changeBudget() {
        let owner = ownerKey()
        let date = now()
        let day = TodayBusinessDay.date(for: date, calendar: calendar())
        let offerShort = unfinishedReview == nil && plan.map {
            $0.backlog > 0 || ($0.kind == .returning && $0.dueCount > 5)
        } == true
        let deck = plan?.deckID
        wireframe.showBudgetChooser(current: interactor.budgetMinutes(ownerKey: owner), offersShortReview: offerShort,
                                    onShortReview: { [weak self] in
            guard let self, self.ownerKey() == owner,
                  TodayBusinessDay.date(for: self.now(), calendar: self.calendar()) == day, let deck else { return }
            self.shortReview = (owner, day, deck)
            self.reload()
        }, onSelect: { [weak self] minutes in
            guard let self, self.ownerKey() == owner else { return }
            self.shortReview = nil
            self.interactor.setBudgetMinutes(minutes, ownerKey: owner)
            self.reload()
            StudySnapshotRefresher.shared.scheduleRefresh()
        })
    }

    func openWeeklyProgress() {
        let owner = ownerKey()
        let date = now()
        guard let progress = interactor.weeklyProgress(ownerKey: owner, now: date) else { return }
        wireframe.showWeeklyProgress(progress, decks: interactor.deckChoices().filter { $0.cardCount > 0 },
                                     plan: interactor.examPlan(ownerKey: owner), now: date, calendar: calendar(),
                                     estimate: { [weak self] exam in
            guard let self, self.ownerKey() == owner,
                  let remaining = self.interactor.examRemainingCards(deckID: exam.deckID, ownerKey: owner, now: self.now()) else { return nil }
            let budget = TodayBudget(minutes: self.interactor.budgetMinutes(ownerKey: owner))
            return exam.sessionsPerWeek(remainingCards: remaining, cardsPerSession: budget.itemLimit,
                                        now: self.now(), calendar: self.calendar())
        }, save: { [weak self] exam in
            guard let self, self.ownerKey() == owner else { return }
            self.interactor.setExamPlan(exam, ownerKey: owner)
        })
    }

    func openLevels() { wireframe.showLevels() }

    func openScenarios() { wireframe.showScenarios() }

    func openLessonSlot() {
        guard let action = state?.lessonCard?.action else { return }
        switch action {
        case .chooseLevel: wireframe.showLevels()
        case .openLesson(let slug, let title): wireframe.showLesson(slug: slug, title: title)
        }
    }

    func openResume() {
        guard let resume = state?.resumeCard else { return }
        wireframe.showLesson(slug: resume.slug, title: resume.lessonTitle)
    }

    func openFeaturedCard() {
        guard let card = state?.featuredCard else { return }
        wireframe.showFeaturedCard(card, imageCredit: interactor.imageCredit(for: card))
    }

    func openRadar() {
        guard state?.radar != nil, let item = readCurrentRadar() else { return }
        wireframe.showRadarCard(item)
    }

    func speakRadar() {
        guard let text = radar?.item?.expressions.first?.japanese else { return }
        speech.speak(text, languageCode: "ja-JP")
    }

    func saveRadarToDeck() {
        guard let item = radar?.item, !item.expressions.isEmpty else { return }
        let words = item.expressions.map { expr in
            LessonWord(japanese: expr.japanese, reading: expr.reading ?? "", meaning: expr.meaning ?? item.summary ?? item.title)
        }
        let choices = wordSaver.choices()
        let showNewDeck = !choices.contains { $0.id == LessonWordSaver.lessonDeckID }
        wireframe.showSaveDeckChooser(
            choices,
            newDeckTitle: showNewDeck ? Self.text("Saved from lessons") : nil
        ) { [weak self] target in
            guard let self else { return }
            do {
                let outcome = try self.wordSaver.save(words, fromLesson: "radar-\(item.slug)", to: target)
                if outcome.added > 0 {
                    self.reload()
                    self.view?.showNotice(String.localizedStringWithFormat(Self.text("Saved %lld new words to “%@”."), outcome.added, outcome.deckName))
                } else {
                    self.view?.showNotice(String(format: Self.text("Already in “%@”. Nothing was added twice."), outcome.deckName))
                }
            } catch {
                logger.error("Saving radar expressions failed: \(error.localizedDescription)")
                self.view?.showNotice(Self.text("Couldn't save the words"))
            }
        }
    }

    func studyRadarNow() {
        guard let item = readCurrentRadar() else { return }
        if let destination = item.deepLink {
            switch destination {
            case .scenarios: wireframe.showScenarios()
            case .levels: wireframe.showLevels()
            }
        } else {
            wireframe.showRadarCard(item)
        }
    }

    private func readCurrentRadar() -> DailyRadarItem? {
        guard let radar else { return nil }
        let date = now()
        let cal = calendar()
        // A tap at the day boundary may arrive before Today's refresh timer.
        if shouldReloadJourney(on: date, calendar: cal) {
            reload()
        } else {
            radar.refresh()
        }
        guard let item = radar.item else { return nil }
        questStore.markRadarCompleted(slug: item.slug, ownerKey: ownerKey(), on: date, calendar: cal)
        if let current = state { publish(current) }
        return item
    }

    func openQuestItem(_ action: TodayQuestAction) {
        switch action {
        case .review: primaryAction()
        case .lesson: openLessonSlot()
        case .radar: openRadar()
        }
    }

    func retry() { reload() }

    func openLifeCard(id: String) {
        openLifeCard(id: id, onPracticeCompleted: nil)
    }

    private func openLifeCard(id: String, onPracticeCompleted: (() -> Void)?) {
        guard let life, let card = state?.life?.cards.first(where: { $0.id == id }) else { return }
        switch card.status {
        case .ready:
            guard let lesson = life.lesson(forCard: id) else { return }
            wireframe.showLifeLesson(cityID: life.cityID, lesson: lesson, onPracticeCompleted: onPracticeCompleted)
        case .needsLocation: life.requestLocation()
        case .locationDenied: wireframe.openAppSettings()
        case .failed: life.retry()
        case .loading, .locating: break
        }
    }

    func speakLifeCard(id: String) {
        guard let card = state?.life?.cards.first(where: { $0.id == id }), card.status == .ready else { return }
        let japanese = card.headlineJapanese.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !japanese.isEmpty else { return }
        speech.speak(japanese, languageCode: "ja-JP")
    }

    func saveLifeCardToDeck(id: String) {
        guard let lesson = life?.lesson(forCard: id), !lesson.vocabulary.isEmpty else { return }
        let choices = lifeSaver.deckChoices()
        let showNewDeck = !lifeSaver.lifeDeckExists()
        wireframe.showSaveDeckChooser(
            choices,
            newDeckTitle: showNewDeck ? Self.text("Learn from Life (new deck)") : nil
        ) { [weak self] target in
            guard let self else { return }
            let lifeTarget: LifeSaveTarget
            switch target {
            case .existing(let deckID): lifeTarget = .existing(deckID: deckID)
            case .newDictionaryDeck: lifeTarget = .newLifeDeck
            }
            do {
                let outcome = try self.lifeSaver.saveVocabulary(lesson.vocabulary, target: lifeTarget, language: self.language())
                if outcome.added.isEmpty {
                    self.view?.showNotice(String(format: Self.text("Already in “%@”. Nothing was added twice."), outcome.deckName))
                } else {
                    self.reload()
                    self.view?.showNotice(String.localizedStringWithFormat(Self.text("Saved %lld new words to “%@”."), outcome.added.count, outcome.deckName))
                }
            } catch {
                logger.error("Saving life card words failed: \(error.localizedDescription)")
                self.view?.showNotice(Self.text("Couldn't save the words"))
            }
        }
    }

    func changeLifeCity() {
        guard let life else { return }
        wireframe.showCityChooser(selectedID: life.cityID) { id in life.selectCity(id) }
    }

    func retryLife() { life?.retry() }

    func selectDayStation(_ id: DayStationID) {
        selectedStationID = id
        if let current = state { publish(current) }
    }

    func startDayStation(_ id: DayStationID) {
        guard let station = state?.dayJourney?.stations.first(where: { $0.id == id }) else { return }
        let owner = ownerKey()
        let markCompleted = { [weak self] in
            guard let self, self.ownerKey() == owner else { return }
            self.dayJourneyStore.markCompleted(id, ownerKey: owner, on: self.now(), calendar: self.calendar())
            StudySnapshotRefresher.shared.scheduleRefresh()
        }
        switch station.action {
        case .study(let deckID, let cardIDs):
            if id == .workPM {
                if plan?.kind == .due || plan?.kind == .returning || unfinishedReview != nil {
                    focusPrimaryAction()
                } else {
                    wireframe.showPlannedStudy(deckID: deckID, cardIDs: cardIDs, reportsDueCount: false)
                }
            } else {
                wireframe.showStudy(deckId: deckID, cardIDs: cardIDs, onFirstSavedAttempt: markCompleted)
            }
        case .openLesson(let slug, let title):
            wireframe.showLesson(slug: slug, title: title)
        case .openLifeLesson(let cardID):
            openLifeCard(id: cardID, onPracticeCompleted: markCompleted)
        case .openBundledLesson(let stationID):
            let lesson = DayJourneyPhraseBook.lesson(for: stationID, now: now(), calendar: calendar())
            wireframe.showLifeLesson(cityID: life?.cityID ?? LifeCity.defaultID, lesson: lesson, onPracticeCompleted: markCompleted)
        case .openRadar:
            openRadar()
        case .openLevels:
            wireframe.showLevels()
        case .createDeck:
            wireframe.showCreateDeck { [weak self] in self?.reload() }
        case .chooseDeck:
            changeDeck()
        }
    }

    func selectOnboardingLevel(_ level: String) {
        dayJourneyStore.setSelectedOnboardingLevel(level, ownerKey: ownerKey())
        if let current = state { publish(current) }
        view?.showNotice(String(format: Self.text("Ready for %@ · First station unlocked"), level))
    }
}
