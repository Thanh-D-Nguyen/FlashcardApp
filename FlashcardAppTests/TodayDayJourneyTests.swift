import UIKit
import XCTest
@testable import FlashcardApp

final class TodayDayJourneyTests: XCTestCase {
    private var calendar: Calendar!
    private var suiteName = ""
    private var defaults: UserDefaults!
    private var store: UserDefaultsDayJourneyStore!

    override func setUp() {
        super.setUp()
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        suiteName = "day-journey-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        store = UserDefaultsDayJourneyStore(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    private func date(year: Int = 2026, month: Int = 12, day: Int = 3, hour: Int, minute: Int) -> Date {
        let comps = DateComponents(calendar: calendar, timeZone: calendar.timeZone, year: year, month: month, day: day, hour: hour, minute: minute)
        return calendar.date(from: comps)!
    }

    private func makeInput(at date: Date, displayName: String? = nil, plan: TodayPlan? = nil,
                           decks: [TodayDeckChoice] = [], lessonSlot: TodayLessonSlot? = nil,
                           lessonDone: Bool = false, radar: DailyRadarItem? = nil, radarDone: Bool = false,
                           life: TodayHubSection? = nil, streak: AccountStreak? = nil,
                           onboardingLevel: String? = nil, weakSkill: LearnerWeakSkill? = nil,
                           completed: Set<DayStationID> = [], selected: DayStationID? = nil) -> DayJourneyInput {
        DayJourneyInput(now: date, calendar: calendar, language: .vietnamese, displayName: displayName,
                        plan: plan, deckChoices: decks, lessonSlot: lessonSlot, lessonCompletedToday: lessonDone,
                        radar: radar, radarCompletedToday: radarDone, lifeSection: life, streak: streak,
                        onboardingLevel: onboardingLevel, weakSkill: weakSkill, storedCompleted: completed,
                        selectedStationID: selected, justCompletedStationID: nil)
    }

    // MARK: 1. Time -> Daypart & Station Mapping

    func test_clockMapsHoursToDaypartsAndAllEightStations() {
        let cases: [(Int, Int, Daypart, DayStationID)] = [
            (6, 30, .dawn, .wake),
            (7, 15, .dawn, .wake),
            (7, 30, .dawn, .commute),
            (10, 15, .day, .workAM),
            (12, 30, .day, .lunch),
            (15, 0, .day, .workPM),
            (18, 15, .dusk, .shopping),
            (20, 15, .night, .evening),
            (21, 30, .night, .windDown),
            (1, 0, .night, .windDown),
            (4, 30, .night, .wake)
        ]
        for (h, m, expectedPart, expectedStation) in cases {
            let provider = FixedDaypartProvider(date: date(hour: h, minute: m), calendar: calendar)
            XCTAssertEqual(Daypart.from(date: provider.now(), calendar: provider.calendar), expectedPart, "At \(h):\(m)")
            XCTAssertEqual(DayJourneyAssembler.currentStationID(at: provider.now(), calendar: provider.calendar), expectedStation, "At \(h):\(m)")
        }
    }

    func test_overlapWindowAdvancesFromWakeToCommuteOnceWakeIsCompleted() {
        let t = date(hour: 7, minute: 10)
        XCTAssertEqual(DayJourneyAssembler.currentStationID(at: t, calendar: calendar, completed: []), .wake)
        XCTAssertEqual(DayJourneyAssembler.currentStationID(at: t, calendar: calendar, completed: [.wake]), .commute)
    }

    // MARK: 2. Station States (done / current / upcoming / missed) & Weekend / Season

    func test_stationStatusesDistinguishDoneMissedCurrentAndUpcomingAtLunch() {
        let state = DayJourneyAssembler.assemble(makeInput(at: date(hour: 12, minute: 30), completed: [.wake]))
        let map = Dictionary(uniqueKeysWithValues: state.stations.map { ($0.id, $0) })

        XCTAssertEqual(map[.wake]?.status, .done)
        XCTAssertEqual(map[.commute]?.status, .missed)
        XCTAssertEqual(map[.workAM]?.status, .missed)
        XCTAssertEqual(map[.lunch]?.status, .current)
        XCTAssertEqual(map[.workPM]?.status, .upcoming)
        XCTAssertEqual(map[.shopping]?.status, .upcoming)
        XCTAssertEqual(map[.evening]?.status, .upcoming)
        XCTAssertEqual(map[.windDown]?.status, .upcoming)

        XCTAssertEqual(map[.commute]?.ctaTitle, NSLocalizedString("Catch up now", comment: ""))
        XCTAssertEqual(state.completedCount, 1)
        XCTAssertEqual(state.completionPercent, 13)
        XCTAssertEqual(state.dailyXP, 15)
        XCTAssertTrue(state.seasonBadge.contains("忘年会"))
        XCTAssertFalse(state.isWeekend)
    }

    func test_weekendChangesRhythmBadgeAndCommuteTitle() {
        // 2026-12-05 is Saturday
        let sat = DayJourneyAssembler.assemble(makeInput(at: date(day: 5, hour: 7, minute: 30)))
        XCTAssertTrue(sat.isWeekend)
        XCTAssertEqual(sat.rhythmBadge, NSLocalizedString("Weekend rhythm", comment: ""))
        let commute = sat.stations.first { $0.id == .commute }
        XCTAssertEqual(commute?.localizedTitle, NSLocalizedString("Weekend outing", comment: ""))
    }

    func test_completingAllEightStationsShowsFullDayCelebration() {
        var plan = TodayPlan(kind: .doneToday, deckID: "d1", deckName: "JLPT N4", cardCount: 10, skill: .selfRecall)
        plan.progress = TodayProgress(saved: 5)
        let state = DayJourneyAssembler.assemble(makeInput(at: date(hour: 21, minute: 30), plan: plan, completed: Set(DayStationID.allCases)))
        XCTAssertEqual(state.completedCount, 8)
        XCTAssertEqual(state.completionPercent, 100)
        XCTAssertEqual(state.dailyXP, 8 * 15 + 5 * 2)
        XCTAssertTrue(state.isEndOfDaySummary)
        XCTAssertEqual(state.footerHeadline, NSLocalizedString("Full day in Japan complete!", comment: ""))
    }

    // MARK: 3. Real Data Content Selection & Personalization

    func test_stationsUseRealFSRSPlanLessonProgressAndDailyRadarFixtures() {
        var plan = TodayPlan(kind: .due, deckID: "deck-n4", deckName: "JLPT N4 Core", cardCount: 20, skill: .selfRecall)
        plan.dueCount = 7
        plan.sessionCardIDs = (1...7).map { "c\($0)" }
        plan.estimatedMinutes = 3
        let radar = DailyRadarItem(id: "r1", slug: "sumimasen", moduleTitle: "Daily", title: "Cách xin lỗi nhẹ",
                                   summary: nil, expressions: [.init(japanese: "すみません", reading: "すみません")],
                                   usageNote: nil, reason: nil, minutes: 2, level: "N5")
        let state = DayJourneyAssembler.assemble(makeInput(
            at: date(hour: 14, minute: 0),
            displayName: "Minh",
            plan: plan,
            decks: [TodayDeckChoice(id: "deck-n4", name: "JLPT N4 Core", cardCount: 20)],
            lessonSlot: .continueLesson(slug: "j4-02", title: "Kính ngữ cơ bản", levelCode: "J4", answered: 2, total: 5),
            radar: radar,
            weakSkill: .listening
        ))

        XCTAssertEqual(state.greetingJapanese, "こんにちは、Minhさん")
        XCTAssertEqual(state.inferredLevel, "N4")
        XCTAssertFalse(state.showsLevelOnboarding)

        let byID = Dictionary(uniqueKeysWithValues: state.stations.map { ($0.id, $0) })
        XCTAssertEqual(byID[.wake]?.source, .realmFSRS)
        XCTAssertEqual(byID[.wake]?.action, .study(deckID: "deck-n4", cardIDs: ["c1", "c2", "c3"]))
        XCTAssertEqual(byID[.commute]?.recommendationTag, NSLocalizedString("Boost listening", comment: ""))
        XCTAssertEqual(byID[.workAM]?.source, .lessonProgress)
        XCTAssertEqual(byID[.workAM]?.action, .openLesson(slug: "j4-02", title: "Kính ngữ cơ bản"))
        XCTAssertEqual(byID[.workPM]?.source, .realmFSRS)
        XCTAssertEqual(byID[.workPM]?.action, .study(deckID: "deck-n4", cardIDs: plan.sessionCardIDs))
        XCTAssertEqual(byID[.evening]?.source, .dailyRadar)
        XCTAssertEqual(byID[.evening]?.action, .openRadar)
        XCTAssertEqual(byID[.windDown]?.source, .realmFSRS)
        XCTAssertEqual(byID[.windDown]?.action, .study(deckID: "deck-n4", cardIDs: ["c1", "c2", "c3", "c4", "c5"]))
    }

    func test_withoutUserDataShowsInlineOnboardingAndBundledMicroLessons() {
        let state = DayJourneyAssembler.assemble(makeInput(at: date(hour: 7, minute: 30)))
        XCTAssertTrue(state.showsLevelOnboarding)
        XCTAssertNil(state.inferredLevel)
        let wake = state.stations.first { $0.id == .wake }
        XCTAssertEqual(wake?.source, .bundledPhrases)
        XCTAssertEqual(wake?.action, .openBundledLesson(.wake))
        // Verify bundled phrase lessons are valid non-empty LifeLessons
        for station in DayStationID.allCases {
            let lesson = DayJourneyPhraseBook.lesson(for: station, now: date(hour: 7, minute: 30), calendar: calendar)
            XCTAssertFalse(lesson.sentences.isEmpty)
            XCTAssertFalse(lesson.vocabulary.isEmpty)
        }
    }

    func test_weakSkillInferenceRequiresRealAttemptsAndDetectsListeningReadingRecall() {
        func attempt(_ i: Int, result: ReviewResult, hints: Set<ReviewHint> = []) -> ReviewAttempt {
            ReviewAttempt(id: "a\(i)", cardID: "c\(i)", result: result, hints: hints, contentVersion: "v1", answeredAt: date(hour: 9, minute: i))
        }
        XCTAssertNil(LearnerWeakSkill.infer(from: [attempt(1, result: .incorrect), attempt(2, result: .incorrect)]))
        XCTAssertEqual(LearnerWeakSkill.infer(from: [
            attempt(1, result: .remembered, hints: [.audio]),
            attempt(2, result: .remembered, hints: [.audio]),
            attempt(3, result: .remembered)
        ]), .listening)
        XCTAssertEqual(LearnerWeakSkill.infer(from: [
            attempt(1, result: .typedIncorrect),
            attempt(2, result: .typedIncorrect),
            attempt(3, result: .typedCorrect)
        ]), .reading)
        XCTAssertEqual(LearnerWeakSkill.infer(from: [
            attempt(1, result: .needsReview),
            attempt(2, result: .incorrect),
            attempt(3, result: .remembered)
        ]), .recall)
    }

    // MARK: 4. Persistence & Presenter Flow

    func test_storeIsolatesCompletionsByOwnerAndDay() {
        let day1 = date(day: 3, hour: 8, minute: 0)
        let day2 = date(day: 4, hour: 8, minute: 0)
        store.markCompleted(.wake, ownerKey: "u1", on: day1, calendar: calendar)
        store.setSelectedOnboardingLevel("N3", ownerKey: "u1")

        XCTAssertEqual(store.completedStations(ownerKey: "u1", on: day1, calendar: calendar), [.wake])
        XCTAssertTrue(store.completedStations(ownerKey: "u1", on: day2, calendar: calendar).isEmpty)
        XCTAssertTrue(store.completedStations(ownerKey: "u2", on: day1, calendar: calendar).isEmpty)
        XCTAssertEqual(store.selectedOnboardingLevel(ownerKey: "u1"), "N3")
        XCTAssertNil(store.selectedOnboardingLevel(ownerKey: "u2"))
    }

    func test_presenterHandlesStationSelectCompleteOnboardingAndLaunch() {
        let interactor = StubInteractor()
        let wireframe = StubWireframe()
        let view = StubView()
        let clock = FixedDaypartProvider(date: date(hour: 7, minute: 30), calendar: calendar)
        let presenter = TodayPresenter(interactor: interactor, wireframe: wireframe, ownerKey: { "guest" },
                                       daypartProvider: clock, dayJourneyStore: store, displayName: { nil })
        presenter.view = view
        presenter.viewWillAppear()

        XCTAssertEqual(view.last?.dayJourney?.currentStationID, .commute)
        XCTAssertTrue(view.last?.dayJourney?.showsLevelOnboarding == true)

        presenter.selectOnboardingLevel("N5")
        XCTAssertEqual(view.last?.dayJourney?.inferredLevel, "N5")
        XCTAssertFalse(view.last?.dayJourney?.showsLevelOnboarding == true)

        presenter.selectDayStation(.lunch)
        XCTAssertEqual(view.last?.dayJourney?.focusedStationID, .lunch)

        presenter.completeDayStation(.commute)
        XCTAssertEqual(view.last?.dayJourney?.justCompletedStationID, .commute)
        XCTAssertEqual(view.last?.dayJourney?.completedCount, 1)

        presenter.startDayStation(.commute)
        XCTAssertEqual(wireframe.lifeLessonsOpened.count, 1)
    }

    func test_dayJourneyViewsRenderAllDaypartsWithoutError() {
        let hero = TodayDayHeroView()
        let line = TodayDayLineView()
        let card = TodayStationActionCardView()
        let footer = TodayDayFooterView()
        for hour in [7, 12, 18, 21] {
            let state = DayJourneyAssembler.assemble(makeInput(at: date(hour: hour, minute: 30), completed: [.wake]))
            hero.configure(state)
            line.configure(state)
            card.configure(state.focusedStation)
            footer.configure(state)
        }
    }
}

private final class StubInteractor: TodayInteractorInterface {
    func plan(ownerKey: String, now: Date) throws -> TodayPlan { TodayPlan(kind: .noDeck) }
    func deckChoices() -> [TodayDeckChoice] { [] }
    func selectDeck(id: String, ownerKey: String) {}
    func budgetMinutes(ownerKey: String) -> Int { 5 }
    func setBudgetMinutes(_ minutes: Int, ownerKey: String) {}
}

private final class StubWireframe: TodayWireframeInterface {
    var lifeLessonsOpened: [LifeLesson] = []
    func showStudy(deckId: String, cardIDs: [String]?) {}
    func showCreateDeck(onFinish: @escaping () -> Void) {}
    func showDeckChooser(_ choices: [TodayDeckChoice], selectedID: String?, onSelect: @escaping (String) -> Void) {}
    func showBudgetChooser(current: Int, onSelect: @escaping (Int) -> Void) {}
    func showLevels() {}
    func showScenarios() {}
    func showLesson(slug: String, title: String) {}
    func showRadarCard(_ item: DailyRadarItem) {}
    func showLifeLesson(cityID: String, lesson: LifeLesson) { lifeLessonsOpened.append(lesson) }
    func showCityChooser(selectedID: String, onSelect: @escaping (String) -> Void) {}
    func openAppSettings() {}
}

private final class StubView: TodayViewInterface {
    var last: TodayViewState?
    func render(_ state: TodayViewState) { last = state }
}
