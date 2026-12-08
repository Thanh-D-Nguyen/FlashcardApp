import RealmSwift
import UIKit
import XCTest
@testable import FlashcardApp

final class TodayDayJourneyTests: XCTestCase {
    private var calendar: Calendar!
    private var suiteName = ""
    private var defaults: UserDefaults!
    private var store: UserDefaultsDayJourneyStore!
    private var reviewProgress = DayJourneyReviewProgress()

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
        let journeyPlan = plan.map {
            reviewProgress.preservingCompletion(in: $0, ownerKey: "u", now: date, calendar: calendar)
        }
        return DayJourneyInput(now: date, calendar: calendar, language: .vietnamese, displayName: displayName,
                               plan: journeyPlan, deckChoices: decks, lessonSlot: lessonSlot, lessonCompletedToday: lessonDone,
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

    func test_logicalDayKeepsMidnightCompletionUntilFourAM() {
        store.markCompleted(.wake, ownerKey: "u", on: date(hour: 7, minute: 0), calendar: calendar)
        let afterMidnight = date(day: 4, hour: 0, minute: 30)
        XCTAssertEqual(store.completedStations(ownerKey: "u", on: afterMidnight, calendar: calendar), [.wake])
        let beforeMidnight = DayJourneyAssembler.assemble(makeInput(at: date(hour: 23, minute: 0)))
        XCTAssertEqual(DayJourneyAssembler.assemble(makeInput(at: afterMidnight)).dateLine, beforeMidnight.dateLine)
        store.markCompleted(.windDown, ownerKey: "u", on: afterMidnight, calendar: calendar)
        XCTAssertEqual(store.completedStations(ownerKey: "u", on: date(hour: 23, minute: 0), calendar: calendar), [.wake, .windDown])
        XCTAssertTrue(store.completedStations(ownerKey: "u", on: date(day: 4, hour: 4, minute: 0), calendar: calendar).isEmpty)
    }

    func test_wakeWindowRemainsAvailableUntilEightThirty() {
        for (hour, minute) in [(7, 30), (8, 29)] {
            let journey = DayJourneyAssembler.assemble(makeInput(at: date(hour: hour, minute: minute)))
            XCTAssertEqual(journey.currentStationID, .commute)
            XCTAssertNotEqual(journey.stations.first { $0.id == .wake }?.status, .missed)
        }
        let closed = DayJourneyAssembler.assemble(makeInput(at: date(hour: 8, minute: 30)))
        XCTAssertEqual(closed.stations.first { $0.id == .wake }?.status, .missed)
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
        XCTAssertEqual(commute?.localizedTitle, NSLocalizedString("Outing", comment: ""))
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

    func test_holidayNamesMatchCabinetOfficeCalendar() {
        let dates: [(Int, Int, Int, String?)] = [
            (2026, 1, 12, "成人の日"), (2026, 2, 11, "建国記念の日"), (2026, 2, 23, "天皇誕生日"),
            (2026, 3, 20, "春分の日"),
            (2026, 5, 3, "憲法記念日"), (2026, 5, 4, "みどりの日"), (2026, 5, 5, "こどもの日"),
            (2026, 5, 6, "振替休日"), (2026, 5, 7, nil), (2026, 7, 20, "海の日"),
            (2026, 8, 11, "山の日"), (2026, 9, 21, "敬老の日"), (2026, 9, 22, "国民の休日"),
            (2026, 9, 23, "秋分の日"), (2026, 10, 12, "スポーツの日"), (2026, 11, 3, "文化の日"),
            // The Cabinet Office lists the equinox on Sunday the 21st and its substitute on Monday the 22nd.
            (2027, 3, 20, nil), (2027, 3, 21, "春分の日"), (2027, 3, 22, "振替休日"), (2027, 9, 22, nil),
            (2021, 8, 8, "山の日"), (2021, 8, 9, "振替休日"), (2021, 8, 11, nil)
        ]
        for (year, month, day, name) in dates {
            let when = date(year: year, month: month, day: day, hour: 12, minute: 0)
            XCTAssertEqual(JapaneseCalendar.holidayName(on: when, calendar: calendar), name, "\(year)-\(month)-\(day)")
        }
    }

    func test_adversarial_officialHolidayCalendarHasNoMissingOrExtraDatesIn2026And2027() throws {
        // Cabinet Office annual calendar: https://www8.cao.go.jp/chosei/shukujitsu/gaiyou.html
        let expected: [Int: [Int: [Int]]] = [
            2026: [1: [1, 12], 2: [11, 23], 3: [20], 4: [29], 5: [3, 4, 5, 6],
                   7: [20], 8: [11], 9: [21, 22, 23], 10: [12], 11: [3, 23]],
            2027: [1: [1, 11], 2: [11, 23], 3: [21, 22], 4: [29], 5: [3, 4, 5],
                   7: [19], 8: [11], 9: [20, 23], 10: [11], 11: [3, 23]]
        ]
        for year in [2026, 2027] {
            for month in 1...12 {
                let first = date(year: year, month: month, day: 1, hour: 12, minute: 0)
                let days = try XCTUnwrap(calendar.range(of: .day, in: .month, for: first))
                let holidays = days.filter { day in
                    let when = date(year: year, month: month, day: day, hour: 12, minute: 0)
                    return JapaneseCalendar.holidayName(on: when, calendar: calendar) != nil
                }
                XCTAssertEqual(holidays, expected[year]?[month] ?? [], "\(year)-\(month)")
            }
        }
    }

    func test_adversarial_historicalOneOffHolidaysInCabinetOfficeCalendar() {
        // Cabinet Office CSV also includes statutory one-off holidays.
        let holidays = [(1959, 4, 10), (1989, 2, 24), (1990, 11, 12), (1993, 6, 9)]
        for (year, month, day) in holidays {
            let when = date(year: year, month: month, day: day, hour: 12, minute: 0)
            XCTAssertNotNil(JapaneseCalendar.holidayName(on: when, calendar: calendar), "\(year)-\(month)-\(day)")
        }
    }

    func test_adversarial_footerDoesNotPromiseTwoMinutesWhenOnlyLongerStationRemains() throws {
        let plan = TodayPlan(kind: .nothingDue, deckID: "d1", deckName: "N4", cardCount: 30, skill: .selfRecall)
        let completed = Set(DayStationID.allCases).subtracting([.workPM])
        let journey = DayJourneyAssembler.assemble(makeInput(at: date(hour: 22, minute: 0), plan: plan, completed: completed))
        let remaining = journey.stations.filter { $0.status != .done }
        XCTAssertEqual(remaining.map(\.id), [.workPM])
        XCTAssertGreaterThan(try XCTUnwrap(remaining.first?.estimatedMinutes), 2)
        XCTAssertNotEqual(journey.footerHint, NSLocalizedString("Complete a 2-minute station before sleep", comment: ""))
    }

    func test_adversarial_midnightKeepsSharedReviewStampUntilJourneyDayEnds() {
        var beforeMidnightPlan = TodayPlan(kind: .doneToday, deckID: "d1", deckName: "N4", cardCount: 2)
        beforeMidnightPlan.progress = TodayProgress(saved: 2)
        let before = DayJourneyAssembler.assemble(makeInput(at: date(hour: 23, minute: 55), plan: beforeMidnightPlan))

        // At civil midnight the daily plan resets, although the displayed journey is still yesterday.
        let afterMidnightPlan = TodayPlan(kind: .nothingDue, deckID: "d1", deckName: "N4", cardCount: 2)
        let after = DayJourneyAssembler.assemble(makeInput(at: date(day: 4, hour: 0, minute: 5), plan: afterMidnightPlan))
        XCTAssertEqual(after.dateLine, before.dateLine)
        XCTAssertEqual(before.stations.first { $0.id == .workPM }?.status, .done)
        XCTAssertEqual(after.stations.first { $0.id == .workPM }?.status, .done)
        XCTAssertEqual(after.dailyXP, before.dailyXP)
    }

    func test_roundTwoFooterUsesTheEstimateOfTheRemainingStation() throws {
        for (cards, minutes) in [(30, 10), (15, 5), (6, 2)] {
            let plan = TodayPlan(kind: .nothingDue, deckID: "d1", deckName: "N4", cardCount: cards, skill: .selfRecall)
            let completed = Set(DayStationID.allCases).subtracting([.workPM])
            let journey = DayJourneyAssembler.assemble(makeInput(at: date(hour: 22, minute: 0), plan: plan, completed: completed))
            let remaining = journey.stations.filter { $0.status != .done }
            XCTAssertEqual(remaining.map(\.id), [.workPM])
            XCTAssertEqual(try XCTUnwrap(remaining.first).estimatedMinutes, minutes)
            let hint = minutes == 2 ? "Complete a 2-minute station before sleep" : "Complete a station before sleep"
            XCTAssertEqual(journey.footerHint, NSLocalizedString(hint, comment: ""))
        }
    }

    func test_sundayHolidayKeepsWeekendPresentationAndSubstituteShowsIdentity() {
        let sunday = DayJourneyAssembler.assemble(makeInput(at: date(year: 2027, month: 3, day: 21, hour: 7, minute: 30)))
        let monday = DayJourneyAssembler.assemble(makeInput(at: date(year: 2027, month: 3, day: 22, hour: 7, minute: 30)))
        XCTAssertTrue(sunday.isWeekend)
        XCTAssertTrue(sunday.isHoliday)
        XCTAssertEqual(sunday.holidayName, "春分の日")
        XCTAssertFalse(sunday.showsHolidayIdentity)
        XCTAssertFalse(sunday.greetingJapanese.contains("春分の日"))
        XCTAssertFalse(monday.isWeekend)
        XCTAssertTrue(monday.showsHolidayIdentity)
        XCTAssertEqual(monday.holidayName, "振替休日")
        XCTAssertTrue(monday.greetingJapanese.contains("振替休日"))
        XCTAssertEqual(monday.stations.map(\.localizedTitle), sunday.stations.map(\.localizedTitle))
        XCTAssertEqual(monday.stations.map(\.timeRange), sunday.stations.map(\.timeRange))
        XCTAssertEqual(monday.focusedStation.action, .openLevels)
    }

    func test_holidayOutingLaunchesRealDueCardsAndStampsAfterSave() {
        let interactor = StubInteractor()
        interactor.result = TodayPlan(kind: .due, deckID: "deck", deckName: "N5", cardCount: 10, dueCount: 7,
                                      sessionCardIDs: ["a", "b", "c", "d", "e", "f"], weakCardIDs: ["weak"])
        let wireframe = StubWireframe()
        let view = StubView()
        let clock = FixedDaypartProvider(date: date(month: 11, day: 3, hour: 7, minute: 30), calendar: calendar)
        let presenter = TodayPresenter(interactor: interactor, wireframe: wireframe, ownerKey: { "u" },
                                       daypartProvider: clock, dayJourneyStore: store)
        presenter.view = view
        presenter.viewWillAppear()
        XCTAssertEqual(view.last?.dayJourney?.holidayName, "文化の日")
        presenter.startDayStation(.commute)
        XCTAssertEqual(wireframe.studiedCards, ["a", "b", "c", "d", "e"])
        presenter.refresh()
        XCTAssertEqual(view.last?.dayJourney?.completedCount, 0)
        wireframe.savedAttempt?()
        presenter.viewWillAppear()
        XCTAssertEqual(view.last?.dayJourney?.justCompletedStationID, .commute)

        interactor.result.kind = .nothingDue
        interactor.result.dueCount = 0
        interactor.result.sessionCardIDs = []
        presenter.refresh()
        presenter.startDayStation(.commute)
        XCTAssertEqual(wireframe.studiedCards, ["weak"])
    }

    func test_weakCardsUseLatestAttemptForCurrentVersionAndMode() {
        let now = date(hour: 9, minute: 45)
        let ids = ["weak", "recovered", "edited", "other-mode"]
        let deck = TodayDeck(id: "d1", name: "N5", cards: ids.map { TodayCard(id: $0, version: "v2") }, canQuiz: true)
        func attempt(_ id: String, _ result: ReviewResult, minute: Int, version: String = "v2") -> ReviewAttempt {
            ReviewAttempt(id: "\(id)-\(minute)", cardID: id, result: result, hints: [], contentVersion: version,
                          answeredAt: date(hour: 9, minute: minute))
        }
        let recent = [attempt("weak", .needsReview, minute: 33), attempt("recovered", .needsReview, minute: 30),
                      attempt("recovered", .remembered, minute: 32), attempt("edited", .needsReview, minute: 34, version: "v1"),
                      attempt("other-mode", .incorrect, minute: 35), attempt("weak", .remembered, minute: 50)]
        let plan = TodayPlanner.plan(decks: [deck], selectedDeckID: "d1", mode: .flip, schedules: [],
                                     attemptsToday: [], budget: TodayBudget(minutes: 3), now: now, recentAttempts: recent)
        XCTAssertEqual(plan.weakCardIDs, ["weak"])
    }

    func test_structuredLessonOnlyStampsOnceItsProgressShowsCompletion() {
        let interactor = StubInteractor()
        let wireframe = StubWireframe()
        let view = StubView()
        let lessons = JourneyLessons()
        let clock = FixedDaypartProvider(date: date(hour: 10, minute: 30), calendar: calendar)
        let presenter = TodayPresenter(interactor: interactor, wireframe: wireframe, ownerKey: { "u" },
                                       daypartProvider: clock, lessons: lessons, dayJourneyStore: store)
        presenter.view = view
        presenter.viewWillAppear()
        presenter.startDayStation(.workAM)
        XCTAssertEqual(wireframe.lessonSlug, "lesson")
        presenter.viewWillAppear()
        XCTAssertEqual(view.last?.dayJourney?.completedCount, 0)
        XCTAssertEqual(view.last?.quest?.items.first?.isDone, false)
        presenter.openResume()
        lessons.completed = true
        presenter.viewWillAppear()
        XCTAssertEqual(view.last?.dayJourney?.justCompletedStationID, .workAM)
        XCTAssertEqual(view.last?.quest?.items.first?.isDone, true)
    }

    func test_suggestedMorningPhraseLessonStampsAfterPracticeWithALessonSlot() throws {
        for slot: TodayLessonSlot in [.start, .finishedOpened(completed: 1)] {
            let wireframe = StubWireframe()
            let view = StubView()
            let clock = FixedDaypartProvider(date: date(hour: 10, minute: 30), calendar: calendar)
            let owner = UUID().uuidString
            let lessons = JourneyLessons(unfinishedSlot: slot)
            let presenter = TodayPresenter(interactor: StubInteractor(), wireframe: wireframe, ownerKey: { owner },
                                           daypartProvider: clock, lessons: lessons, dayJourneyStore: store)
            presenter.view = view
            presenter.viewWillAppear()
            presenter.startDayStation(.workAM)
            XCTAssertEqual(wireframe.lifeLessonsOpened.count, 1)
            presenter.viewWillAppear()
            XCTAssertEqual(view.last?.dayJourney?.focusedStation.status, .current)

            let complete = try XCTUnwrap(wireframe.practiceCompleted)
            complete()
            presenter.viewWillAppear()
            XCTAssertEqual(view.last?.dayJourney?.focusedStation.status, .done)
            XCTAssertEqual(view.last?.dayJourney?.justCompletedStationID, .workAM)
        }
    }

    func test_afternoonShowsBacklogAndOpensChooserWhenNeeded() {
        let interactor = StubInteractor()
        interactor.result = TodayPlan(kind: .chooseDeck)
        let wireframe = StubWireframe()
        let view = StubView()
        let clock = FixedDaypartProvider(date: date(hour: 15, minute: 0), calendar: calendar)
        store.markCompleted(.workPM, ownerKey: "u", on: clock.now(), calendar: calendar) // A legacy manual stamp.
        let presenter = TodayPresenter(interactor: interactor, wireframe: wireframe, ownerKey: { "u" },
                                       daypartProvider: clock, dayJourneyStore: store)
        presenter.view = view
        presenter.viewWillAppear()
        presenter.startDayStation(.workPM)
        XCTAssertTrue(wireframe.chooserOpened)
        XCTAssertNil(view.last?.dayJourney?.focusedStation.estimatedMinutes)

        interactor.result = TodayPlan(kind: .returning, deckID: "d1", deckName: "N5", cardCount: 40,
                                      dueCount: 40, sessionCardIDs: (1...9).map(String.init))
        presenter.refresh()
        let goal = view.last?.dayJourney?.focusedStation.microGoal
        XCTAssertTrue(goal?.contains("9") == true)
        XCTAssertTrue(goal?.contains("40") == true)
        presenter.startDayStation(.workPM)
        XCTAssertEqual(wireframe.studiedCards, interactor.result.sessionCardIDs)
        XCTAssertEqual(wireframe.reportsDueCount, true)
        XCTAssertNil(wireframe.savedAttempt)
        XCTAssertEqual(view.last?.quest?.items.first?.isDone, false)
        XCTAssertEqual(view.last?.dayJourney?.focusedStation.status, .current)

        interactor.result.kind = .doneToday
        interactor.result.progress.saved = 9
        interactor.result.dueCount = 0
        interactor.result.sessionCardIDs = []
        presenter.viewWillAppear()
        XCTAssertEqual(view.last?.quest?.items.first?.isDone, true)
        XCTAssertEqual(view.last?.dayJourney?.justCompletedStationID, .workPM)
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

    func test_presenterStampsOnlyAfterRealPracticeCompletion() {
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

        presenter.startDayStation(.commute)
        XCTAssertEqual(wireframe.lifeLessonsOpened.count, 1)
        presenter.viewWillAppear() // Open and back.
        XCTAssertEqual(view.last?.dayJourney?.completedCount, 0)
        XCTAssertNil(view.last?.dayJourney?.justCompletedStationID)

        presenter.startDayStation(.commute)
        presenter.refresh() // An intervening refresh cannot consume the completion callback.
        wireframe.practiceCompleted?()
        presenter.viewWillAppear()
        XCTAssertEqual(view.last?.dayJourney?.justCompletedStationID, .commute)
        XCTAssertEqual(view.last?.dayJourney?.completedCount, 1)
        presenter.refresh()
        XCTAssertNil(view.last?.dayJourney?.justCompletedStationID)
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

    // MARK: 5. Adversarial Review Tests (Carbon)

    func test_adversarial_midnight0030SelectsWindDownAndMarksEarlierStationsMissed() {
        let midnight = date(day: 4, hour: 0, minute: 30)
        let provider = FixedDaypartProvider(date: midnight, calendar: calendar)
        let state = DayJourneyAssembler.assemble(makeInput(
            at: provider.now(),
            completed: [.wake, .lunch]
        ))
        let byID = Dictionary(uniqueKeysWithValues: state.stations.map { ($0.id, $0) })

        XCTAssertEqual(state.daypart, .night)
        XCTAssertEqual(state.currentStationID, .windDown)
        XCTAssertEqual(state.focusedStationID, .windDown)
        XCTAssertTrue(state.isEndOfDaySummary)

        XCTAssertEqual(byID[.wake]?.status, .done)
        XCTAssertEqual(byID[.lunch]?.status, .done)
        for missedID in [DayStationID.commute, .workAM, .workPM, .shopping, .evening] {
            XCTAssertEqual(byID[missedID]?.status, .missed, "\(missedID) must be .missed at 00:30")
            let action = missedID == .workPM ? "Create a deck" : "Catch up now"
            XCTAssertEqual(byID[missedID]?.ctaTitle, NSLocalizedString(action, comment: ""))
        }
        XCTAssertEqual(byID[.windDown]?.status, .current)
    }

    private func makeTestWindow(root: UIViewController) -> UIWindow {
        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
        } else {
            window = UIWindow()
        }
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = root
        window.makeKeyAndVisible()
        return window
    }

    func test_adversarial_userWithNoDeckRendersValidJourneyWithoutCrashOrFakeNumbers() {
        let interactor = StubInteractor()
        let wireframe = StubWireframe()
        let vc = TodayViewController()
        let window = makeTestWindow(root: UINavigationController(rootViewController: vc))
        _ = window

        for (h, m) in [(0, 30), (7, 30), (12, 30), (18, 15), (21, 30)] {
            let clock = FixedDaypartProvider(date: date(hour: h, minute: m), calendar: calendar)
            let spy = SpyForwardingView(real: vc)
            let presenter = TodayPresenter(interactor: interactor, wireframe: wireframe, ownerKey: { "empty-user" },
                                           daypartProvider: clock, dayJourneyStore: store, displayName: { nil })
            vc.presenter = presenter
            presenter.view = spy
            presenter.viewWillAppear()
            vc.view.layoutIfNeeded()

            guard let rendered = spy.last, let journey = rendered.dayJourney else {
                return XCTFail("Expected valid DayJourneyState at \(h):\(m)")
            }
            XCTAssertEqual(rendered.phase, .loaded)
            XCTAssertNil(rendered.hero?.figure, "No deck means no due figure")
            XCTAssertNil(rendered.streak, "Guest with no streak must not fabricate a streak")
            XCTAssertEqual(journey.stations.count, 8)
            XCTAssertEqual(journey.completedCount, 0)
            XCTAssertEqual(journey.completionPercent, 0)
            XCTAssertEqual(journey.dailyXP, 0)
            XCTAssertNil(journey.streakDays)
            XCTAssertTrue(journey.showsLevelOnboarding)

            for station in journey.stations {
                XCTAssertFalse(station.japaneseTitle.isEmpty)
                XCTAssertFalse(station.localizedTitle.isEmpty)
                XCTAssertFalse(station.microGoal.isEmpty)
                XCTAssertFalse(station.subtitle.isEmpty)
                XCTAssertFalse(station.ctaTitle.isEmpty)
                if station.source == .onboarding {
                    XCTAssertNil(station.estimatedMinutes)
                } else if let estimate = station.estimatedMinutes {
                    XCTAssertGreaterThan(estimate, 0)
                }
                presenter.selectDayStation(station.id)
                presenter.startDayStation(station.id)
            }
        }
    }

    /// Adversarial check for P0-01: when the user owns a real 2-card deck with 0 due cards (all cards already studied,
    /// `plan.kind == .nothingDue`), Today must NEVER fabricate "5 cards" on the `.workPM` station.
    func test_adversarial_userWithZeroDueTwoCardDeckNeverShowsFabricatedFiveCardCount() {
        let now = date(hour: 14, minute: 0)
        let twoCardDeck = TodayDeck(
            id: "tiny-deck",
            name: "Mini N5",
            cards: [TodayCard(id: "c1", version: "v1"), TodayCard(id: "c2", version: "v1")],
            canQuiz: true
        )
        let futureSchedules = ["c1", "c2"].map { id in
            ReviewSchedule(cardID: id, skill: .selfRecall, state: ReviewState(
                contentVersion: "v1", algorithm: FSRSParameters.algorithm, stability: 4, difficulty: 5,
                due: now.addingTimeInterval(3 * 86_400), lastReview: now.addingTimeInterval(-86_400), reviews: 1, lapses: 0
            ))
        }
        let plan = TodayPlanner.plan(
            decks: [twoCardDeck], selectedDeckID: "tiny-deck", mode: .flip,
            schedules: futureSchedules, attemptsToday: [], budget: TodayBudget(minutes: 5), now: now
        )
        XCTAssertEqual(plan.kind, .nothingDue)
        XCTAssertEqual(plan.dueCount, 0)
        XCTAssertEqual(plan.cardCount, 2)

        let state = DayJourneyAssembler.assemble(makeInput(
            at: now,
            plan: plan,
            decks: [TodayDeckChoice(id: "tiny-deck", name: "Mini N5", cardCount: 2)]
        ))
        let workPM = state.stations.first { $0.id == .workPM }
        XCTAssertNotNil(workPM)
        XCTAssertFalse(
            workPM?.microGoal.contains("5") == true,
            "Deck only has 2 cards and 0 due, yet workPM fabricated a 5-card count: '\(workPM?.microGoal ?? "")'"
        )
    }

    /// Adversarial check for P0-02: when reading local study progress throws (`phase == .failed`), Today's contract states
    /// the learner is told and NEVER shown zeros (`0/8 済 · +0 XP`, `0%`, or onboarding prompts).
    func test_adversarial_failedProgressReadMustNotDisplayDayJourneyZeros() {
        struct UnreadableStoreError: Error {}
        final class ThrowingInteractor: TodayInteractorInterface {
            func plan(ownerKey: String, now: Date) throws -> TodayPlan { throw UnreadableStoreError() }
            func deckChoices() -> [TodayDeckChoice] { [] }
            func selectDeck(id: String, ownerKey: String) {}
            func budgetMinutes(ownerKey: String) -> Int { 5 }
            func setBudgetMinutes(_ minutes: Int, ownerKey: String) {}
        }

        let view = StubView()
        let clock = FixedDaypartProvider(date: date(hour: 9, minute: 0), calendar: calendar)
        let presenter = TodayPresenter(interactor: ThrowingInteractor(), wireframe: StubWireframe(),
                                       ownerKey: { "u1" }, daypartProvider: clock, dayJourneyStore: store, displayName: { nil })
        presenter.view = view
        presenter.viewWillAppear()

        XCTAssertEqual(view.last?.phase, .failed)
        XCTAssertNil(
            view.last?.dayJourney,
            "When progress cannot be read (.failed), Day Journey must be hidden instead of showing fake 0 XP / 0% zeros"
        )
    }

    func test_adversarial_changingSystemClockAcrossTwoDaypartsUpdatesHeroAndCurrentStation() throws {
        // Earlier suites (RealmServiceTests) set RealmService.shared.realm = nil on tearDown; ensure a temporary in-memory
        // Realm is present while broadcasting UIApplication.significantTimeChangeNotification to the host app process.
        let hadSharedRealm = RealmService.shared.realm != nil
        if !hadSharedRealm {
            var cfg = Realm.Configuration(inMemoryIdentifier: "clock-test-\(UUID().uuidString)")
            cfg.objectTypes = RealmService.storedTypes
            RealmService.shared.realm = try Realm(configuration: cfg)
        }
        defer {
            if !hadSharedRealm { RealmService.shared.realm = nil }
        }

        let interactor = StubInteractor()
        let wireframe = StubWireframe()
        let clock = MutableDaypartProvider(date: date(hour: 7, minute: 30), calendar: calendar)
        let vc = TodayViewController()
        let spy = SpyForwardingView(real: vc)
        let presenter = TodayPresenter(interactor: interactor, wireframe: wireframe, ownerKey: { "clock-user" },
                                       daypartProvider: clock, dayJourneyStore: store, displayName: { "An" })
        vc.presenter = presenter
        presenter.view = spy

        let window = makeTestWindow(root: UINavigationController(rootViewController: vc))
        _ = window
        vc.beginAppearanceTransition(true, animated: false)
        vc.endAppearanceTransition()
        vc.view.layoutIfNeeded()

        XCTAssertEqual(spy.last?.dayJourney?.daypart, .dawn)
        XCTAssertEqual(spy.last?.dayJourney?.currentStationID, .commute)
        XCTAssertEqual(spy.last?.dayJourney?.greetingJapanese, "おはようございます、Anさん")

        // User manually previews another station during dawn; advancing into a new station must still follow the real clock.
        presenter.selectDayStation(.wake)
        XCTAssertEqual(spy.last?.dayJourney?.focusedStationID, .wake)

        // Advance #1: Dawn (07:30) -> Day (12:30)
        clock.date = date(hour: 12, minute: 30)
        NotificationCenter.default.post(name: UIApplication.significantTimeChangeNotification, object: nil)
        XCTAssertEqual(spy.last?.dayJourney?.daypart, .day)
        XCTAssertEqual(spy.last?.dayJourney?.currentStationID, .lunch)
        XCTAssertEqual(spy.last?.dayJourney?.focusedStationID, .lunch)
        XCTAssertEqual(spy.last?.dayJourney?.greetingJapanese, "こんにちは、Anさん")

        // Advance #2: Day (12:30) -> Night (21:30)
        clock.date = date(hour: 21, minute: 30)
        NotificationCenter.default.post(name: UIApplication.significantTimeChangeNotification, object: nil)
        XCTAssertEqual(spy.last?.dayJourney?.daypart, .night)
        XCTAssertEqual(spy.last?.dayJourney?.currentStationID, .windDown)
        XCTAssertEqual(spy.last?.dayJourney?.focusedStationID, .windDown)
        XCTAssertEqual(spy.last?.dayJourney?.greetingJapanese, "こんばんは、Anさん")

        vc.beginAppearanceTransition(false, animated: false)
        vc.endAppearanceTransition()
    }

    func test_adversarial_japaneseLanguageAndCountedStreakAvoidRedundantCopy() {
        let jaInput = DayJourneyInput(
            now: date(hour: 21, minute: 30), calendar: calendar, language: .japanese, displayName: "Minh",
            plan: nil, deckChoices: [], lessonSlot: nil, lessonCompletedToday: false,
            radar: nil, radarCompletedToday: false, lifeSection: nil,
            streak: AccountStreak(days: 5, countsToday: true), onboardingLevel: "N4",
            weakSkill: nil, storedCompleted: [.wake], selectedStationID: nil, justCompletedStationID: nil
        )
        let state = DayJourneyAssembler.assemble(jaInput)
        XCTAssertEqual(state.greetingJapanese, "こんばんは、Minhさん")
        XCTAssertEqual(state.greetingLocalized, "", "Japanese UI must not repeat a second Japanese greeting line")
        let expectedNag = String.localizedStringWithFormat(NSLocalizedString("Keep your %lld-day streak alive tonight", comment: ""), 5)
        XCTAssertNotEqual(state.footerHint, expectedNag, "Streak already counted today must not nag about losing it tonight")
    }
}

private final class StubInteractor: TodayInteractorInterface {
    var result = TodayPlan(kind: .noDeck)
    func plan(ownerKey: String, now: Date) throws -> TodayPlan { result }
    func deckChoices() -> [TodayDeckChoice] { [] }
    func selectDeck(id: String, ownerKey: String) {}
    func budgetMinutes(ownerKey: String) -> Int { 5 }
    func setBudgetMinutes(_ minutes: Int, ownerKey: String) {}
}

private final class JourneyLessons: TodayLessonSlotProviding {
    var completed = false
    let unfinishedSlot: TodayLessonSlot

    init(unfinishedSlot: TodayLessonSlot = .continueLesson(slug: "lesson", title: "N5", levelCode: "J5", answered: 1, total: 2)) {
        self.unfinishedSlot = unfinishedSlot
    }

    func slot(ownerKey: String) -> TodayLessonSlot {
        completed ? .finishedOpened(completed: 1) : unfinishedSlot
    }
    func completedToday(ownerKey: String, now: Date, calendar: Calendar) -> Bool { completed }
}

private final class StubWireframe: TodayWireframeInterface {
    var lifeLessonsOpened: [LifeLesson] = []
    var practiceCompleted: (() -> Void)?
    var savedAttempt: (() -> Void)?
    var studiedCards: [String]?
    var reportsDueCount: Bool?
    var chooserOpened = false
    var lessonSlug: String?

    func showStudy(deckId: String, cardIDs: [String]?, onFirstSavedAttempt: (() -> Void)?) {
        studiedCards = cardIDs
        savedAttempt = onFirstSavedAttempt
    }

    func showPlannedStudy(deckID: String, cardIDs: [String]?, reportsDueCount: Bool) {
        studiedCards = cardIDs
        self.reportsDueCount = reportsDueCount
    }

    func showLifeLesson(cityID: String, lesson: LifeLesson, onPracticeCompleted: (() -> Void)?) {
        showLifeLesson(cityID: cityID, lesson: lesson)
        practiceCompleted = onPracticeCompleted
    }
    func showStudy(deckId: String, cardIDs: [String]?) {}
    func showCreateDeck(onFinish: @escaping () -> Void) {}
    func showDeckChooser(_ choices: [TodayDeckChoice], selectedID: String?, onSelect: @escaping (String) -> Void) { chooserOpened = true }
    func showBudgetChooser(current: Int, onSelect: @escaping (Int) -> Void) {}
    func showLevels() {}
    func showScenarios() {}
    func showLesson(slug: String, title: String) { lessonSlug = slug }
    func showRadarCard(_ item: DailyRadarItem) {}
    func showLifeLesson(cityID: String, lesson: LifeLesson) { lifeLessonsOpened.append(lesson) }
    func showCityChooser(selectedID: String, onSelect: @escaping (String) -> Void) {}
    func openAppSettings() {}
}

private final class StubView: TodayViewInterface {
    var last: TodayViewState?
    func render(_ state: TodayViewState) { last = state }
}

private final class MutableDaypartProvider: DaypartProvider {
    var date: Date
    let calendar: Calendar
    init(date: Date, calendar: Calendar) { self.date = date; self.calendar = calendar }
    func now() -> Date { date }
}

private final class SpyForwardingView: TodayViewInterface {
    weak var real: TodayViewInterface?
    var last: TodayViewState?
    init(real: TodayViewInterface) { self.real = real }
    func render(_ state: TodayViewState) {
        last = state
        real?.render(state)
    }
}
