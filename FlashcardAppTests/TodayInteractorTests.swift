import RealmSwift
import XCTest
@testable import FlashcardApp

/// Today's plan end to end against a real (in-memory) Realm: decks, saved attempts, schedules and the learner's choices.
final class TodayInteractorTests: XCTestCase {
    private var realm: Realm!
    private var decks: DeskManagement!
    private var store: RealmReviewHistoryStore!
    private var study: StubStudyPreferences!
    private var preferences: UserDefaultsTodayPreferences!
    private var suite = ""
    private var interactor: TodayInteractor!
    private var calendar: Calendar!
    private let owner = "11111111-1111-1111-1111-111111111111"
    private let other = "22222222-2222-2222-2222-222222222222"
    private let day: TimeInterval = 86_400
    /// 2027-01-15 12:00 in Tokyo.
    private let now = Date(timeIntervalSince1970: 1_799_982_000)

    override func setUpWithError() throws {
        realm = try Realm(configuration: Realm.Configuration(inMemoryIdentifier: "today-\(UUID().uuidString)", objectTypes: RealmService.storedTypes))
        RealmService.shared.realm = realm
        decks = DeskManagement()
        store = RealmReviewHistoryStore()
        study = StubStudyPreferences()
        suite = "today-interactor-\(UUID().uuidString)"
        preferences = UserDefaultsTodayPreferences(defaults: UserDefaults(suiteName: suite)!)
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        interactor = TodayInteractor(decks: decks, schedules: store, studyPreferences: study, preferences: preferences, calendar: calendar,
                                     defaults: UserDefaults(suiteName: suite)!)
    }

    override func tearDownWithError() throws {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        interactor = nil
        store = nil
        decks = nil
        realm = nil
        RealmService.shared.realm = nil
    }

    // MARK: Fixtures

    @discardableResult
    private func addDeck(_ id: String, name: String? = nil, cards count: Int = 3, age: TimeInterval = 0) throws -> DeskEntity {
        let desk = DeskEntity()
        desk.id = id
        desk.name = name ?? "Deck \(id)"
        desk.date = Date(timeIntervalSince1970: 1_700_000_000 - age)
        desk.cards = (1...count).map { index in
            let card = CardEntity()
            card.id = "\(id)-c\(index)"
            card.frontText = "F\(index)"
            card.backText = "B\(index)"
            return card
        }
        try decks.add(desk)
        return desk
    }

    private func version(_ deck: String, _ index: Int) throws -> String {
        let card = try XCTUnwrap(decks.desk(withId: deck)?.cards.first { $0.id == "\(deck)-c\(index)" })
        return StudyCard(entity: card).contentVersion
    }

    private func answer(_ deck: String, _ index: Int, _ result: ReviewResult = .remembered, at date: Date, owner: String? = nil) throws {
        let attempt = ReviewAttempt(id: "\(deck)-\(index)-\(date.timeIntervalSince1970)", cardID: "\(deck)-c\(index)", result: result, hints: [],
                                    contentVersion: try version(deck, index), answeredAt: date)
        try store.save(attempt, ownerKey: owner ?? self.owner)
    }

    private func plan(at date: Date? = nil, owner: String? = nil) throws -> TodayPlan {
        try interactor.plan(ownerKey: owner ?? self.owner, now: date ?? now)
    }

    func test_weekUsesTheFourAMBoundaryAndDeduplicatesCards() throws {
        try addDeck("week")
        let monday = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 1, day: 18, hour: 4)))
        let earlier = monday.addingTimeInterval(-1)
        try answer("week", 1, at: earlier)
        try answer("week", 1, .needsReview, at: monday)
        try answer("week", 1, .needsReview, at: monday.addingTimeInterval(60))
        try answer("week", 2, at: monday, owner: other)
        let following = monday.addingTimeInterval(120)
        let progress = try XCTUnwrap(interactor.weeklyProgress(ownerKey: owner, now: following))
        XCTAssertEqual(progress.cardsReviewed, 1)
        XCTAssertEqual(progress.daysStudied, 1)
        XCTAssertEqual(progress.missedCards, ["F1"])
        XCTAssertEqual(interactor.weeklyProgress(ownerKey: owner, now: earlier)?.cardsReviewed, 1)
    }

    func test_weekAndTodayUseTheSameLocalFourAMBoundaryWhenTravelling() throws {
        try addDeck("travel")
        let monday = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 1, day: 18, hour: 4)))
        let sundayAnswer = monday.addingTimeInterval(-60)
        let mondayAnswer = monday.addingTimeInterval(60)
        try answer("travel", 1, at: sundayAnswer)
        try answer("travel", 1, at: sundayAnswer)
        try answer("travel", 2, at: mondayAnswer)

        XCTAssertEqual(try plan(at: mondayAnswer).totalReviewedToday, 1)
        XCTAssertEqual(interactor.weeklyProgress(ownerKey: owner, now: mondayAnswer)?.cardsReviewed, 1)

        var hanoi = try XCTUnwrap(calendar)
        hanoi.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
        let travelling = TodayInteractor(decks: decks, schedules: store, studyPreferences: study,
                                          preferences: preferences, calendar: hanoi)
        XCTAssertEqual(try travelling.plan(ownerKey: owner, now: mondayAnswer).totalReviewedToday, 2)
        XCTAssertEqual(travelling.weeklyProgress(ownerKey: owner, now: mondayAnswer)?.cardsReviewed, 2)
        XCTAssertEqual(travelling.studiedDaysInCurrentWeek(ownerKey: owner, now: mondayAnswer).count, 1)
    }

    func test_examPlanScopesToTheChosenDeckAndAccount() throws {
        try addDeck("selected", cards: 19)
        try addDeck("other", cards: 3)
        interactor.selectDeck(id: "other", ownerKey: owner)
        let examDate = try XCTUnwrap(calendar.date(byAdding: .day, value: 14, to: now))
        let exam = TodayExamPlan(date: examDate, deckID: "selected")
        interactor.setExamPlan(exam, ownerKey: owner)
        XCTAssertEqual(interactor.examPlan(ownerKey: owner), exam)
        XCTAssertNil(interactor.examPlan(ownerKey: other))
        let count = try XCTUnwrap(interactor.examRemainingCards(deckID: exam.deckID, ownerKey: owner, now: now))
        XCTAssertEqual(count, 19)
        XCTAssertEqual(exam.sessionsPerWeek(remainingCards: count, cardsPerSession: 5, now: now, calendar: calendar), 2)
        XCTAssertNil(exam.sessionsPerWeek(remainingCards: count, cardsPerSession: 5,
                                         now: examDate.addingTimeInterval(day), calendar: calendar))
    }

    // MARK: States from real data

    func test_withNoDeckTheLearnerIsToldSoAndNothingIsInvented() throws {
        let plan = try plan()
        XCTAssertEqual(plan.kind, .noDeck)
        XCTAssertEqual([plan.dueCount, plan.cardCount, plan.progress.saved], [0, 0, 0])
        XCTAssertTrue(interactor.deckChoices().isEmpty)
    }

    func test_featuredCardStaysTheSameUntilTheStudyDayChangesAndUsesThePreferredDeck() throws {
        let deck = try addDeck("preferred", cards: 2)
        deck.cards[0].frontText = "会議"
        deck.cards[0].backText = "cuộc họp"
        deck.cards[1].frontText = "tàu điện"
        deck.cards[1].backText = "電車"
        try decks.update(deck)
        let otherDeck = try addDeck("other", cards: 1)
        otherDeck.cards[0].frontText = "学校"
        try decks.update(otherDeck)
        interactor.selectDeck(id: deck.id, ownerKey: owner)

        let nextDay = TodayBusinessDay.range(containing: now, calendar: calendar).upperBound
        func featured(at date: Date) throws -> TodayFeaturedCard {
            try XCTUnwrap(interactor.reloadSnapshot(ownerKey: owner, now: date).featuredCard)
        }
        let original = try featured(at: now)
        deck.cards.reverse()
        try decks.update(deck)
        XCTAssertEqual(try featured(at: nextDay.addingTimeInterval(-1)), original)
        let next = try featured(at: nextDay)
        XCTAssertEqual(Set([original.headword, next.headword]), ["会議", "電車"])
        XCTAssertEqual(Set([original.meaning, next.meaning]), ["cuộc họp", "tàu điện"])
        XCTAssertEqual(original.deckName, deck.name)
        XCTAssertEqual(next.deckName, deck.name)
    }

    func test_featuredCardHidesWithoutUsableJapaneseTextAndFallsBackToAnotherSavedDeck() throws {
        let deck = try addDeck("non-japanese")
        interactor.selectDeck(id: deck.id, ownerKey: owner)
        XCTAssertNil(try interactor.reloadSnapshot(ownerKey: owner, now: now).featuredCard)

        let japanese = try addDeck("japanese", cards: 2)
        japanese.cards[0].frontText = "予定"
        japanese.cards[0].backText = " "
        japanese.cards[1].frontText = "猫"
        japanese.cards[1].frontExtraText = "ねこ"
        japanese.cards[1].backText = "mèo"
        japanese.cards[1].imageUrl = "https://example.org/cat.jpg"
        try decks.update(japanese)

        let card = try XCTUnwrap(interactor.reloadSnapshot(ownerKey: owner, now: now).featuredCard)
        XCTAssertEqual(card.headword, "猫")
        XCTAssertEqual(card.headwordExtra, "ねこ")
        XCTAssertEqual(card.card.imageReference, "https://example.org/cat.jpg")
    }

    func test_aDeckThatWasNeverStudiedIsPractisedWithItsFirstCards() throws {
        try addDeck("d", cards: 3)
        let plan = try plan()
        XCTAssertEqual(plan.kind, .practice)
        XCTAssertEqual(plan.sessionCardIDs, ["d-c1", "d-c2", "d-c3"])
        XCTAssertEqual(plan.dueCount, 0)
    }

    func test_answersMakeCardsDueLaterAndTheCountMatchesTheStore() throws {
        try addDeck("d", cards: 3)
        let first = now.addingTimeInterval(-5 * day)   // less than a week ago: an ordinary due, not a return after a break
        try answer("d", 1, .remembered, at: first)
        try answer("d", 2, .needsReview, at: first.addingTimeInterval(60))
        let schedules = store.schedules(ownerKey: owner)
        XCTAssertEqual(schedules.count, 2)

        let plan = try plan()
        let dueNow = store.dueSchedules(ownerKey: owner, at: now, currentVersions: ["d-c1": try version("d", 1), "d-c2": try version("d", 2), "d-c3": try version("d", 3)])
        XCTAssertEqual(plan.dueCount, dueNow.filter { $0.skill == .selfRecall }.count)
        XCTAssertGreaterThan(plan.dueCount, 0)
        XCTAssertEqual(plan.kind, .due)
        XCTAssertEqual(plan.unseenCount, 1, "Card 3 was never answered")
        XCTAssertEqual(Set(plan.sessionCardIDs), Set(dueNow.filter { $0.skill == .selfRecall }.map(\.cardID)))
    }

    func test_whatIsDueDependsOnWhichKindOfAnswerIsStudied() throws {
        try addDeck("d", cards: 3)
        try answer("d", 1, .correct, at: now.addingTimeInterval(-30 * day))   // a quiz answer: the recognition schedule

        study.mode = .quiz
        XCTAssertEqual(try plan().skill, .recognition)
        XCTAssertEqual(try plan().dueCount, 1)
        study.mode = .flip
        XCTAssertEqual(try plan().skill, .selfRecall)
        XCTAssertEqual(try plan().dueCount, 0, "Nothing was ever rated by the learner themselves")
        XCTAssertEqual(try plan().kind, .practice)
    }

    func test_todaysProgressIsCountedFromFourAMNotTheLast24Hours() throws {
        try addDeck("d", cards: 3)
        let midnight = calendar.startOfDay(for: now)
        let boundary = try XCTUnwrap(calendar.date(bySettingHour: 4, minute: 0, second: 0, of: midnight))
        try answer("d", 1, .correct, at: midnight.addingTimeInterval(-60))
        try answer("d", 2, .correct, at: midnight)
        study.mode = .quiz
        for time in [midnight.addingTimeInterval(-1), boundary.addingTimeInterval(-1)] {
            let overnight = try self.plan(at: time)
            XCTAssertEqual(overnight.kind, .doneToday)
            XCTAssertEqual(overnight.progress.saved, time < midnight ? 1 : 2)
        }
        XCTAssertEqual(try self.plan(at: boundary).progress.saved, 0)

        try answer("d", 2, .correct, at: boundary)
        try answer("d", 3, .incorrect, at: now.addingTimeInterval(-3_600))
        let plan = try plan(at: now.addingTimeInterval(day * 400))                 // far later: nothing today at all
        XCTAssertEqual(plan.progress.saved, 0)

        let today = try self.plan()
        XCTAssertEqual(today.progress, TodayProgress(saved: 2, quizCorrect: 1, quizIncorrect: 1, selfRated: 0))
    }

    func test_journeyDoesNotRestoreReviewProgressForACardReplacedOvernight() throws {
        let midnight = calendar.startOfDay(for: now)
        let before = midnight.addingTimeInterval(-60)
        let after = midnight.addingTimeInterval(5 * 60)
        let deck = try addDeck("d", cards: 2)
        let startOfStudyDay = TodayBusinessDay.range(containing: before, calendar: calendar).lowerBound
        try answer("d", 1, at: before)
        try answer("d", 2, at: startOfStudyDay.addingTimeInterval(-60))

        var progress = DayJourneyReviewProgress()
        let original = try plan(at: before)
        XCTAssertEqual(original.kind, .doneToday)
        XCTAssertEqual(original.progress.saved, 1)
        _ = progress.preservingCompletion(in: original, ownerKey: owner, now: before, calendar: calendar)

        let replacement = CardEntity()
        replacement.id = "replacement"
        replacement.frontText = "new front"
        replacement.backText = "new back"
        deck.cards = [deck.cards[1], replacement]
        try decks.update(deck)

        let current = try plan(at: after)
        XCTAssertEqual(current.cardCount, original.cardCount)
        XCTAssertEqual(current.practiceCardIDs, [replacement.id])
        XCTAssertEqual(current.kind, .nothingDue)
        XCTAssertEqual(current.progress.saved, 0)
        let displayed = progress.preservingCompletion(in: current, ownerKey: owner, now: after, calendar: calendar)
        // TODAY2_REREVIEW4 P2: the carry-over context includes the deck's cards, so a same-count replacement is a new context.
        XCTAssertEqual(displayed.kind, .nothingDue)
        XCTAssertEqual(displayed.progress.saved, 0)
    }

    func test_aCardDueLaterTodayIsDueNowButOneDueTomorrowIsNot() throws {
        try addDeck("d", cards: 2)
        let yesterdayEvening = calendar.startOfDay(for: now).addingTimeInterval(-6 * 3_600)   // 18:00 yesterday, Tokyo
        try answer("d", 1, .needsReview, at: yesterdayEvening)                                // a day later: 18:00 today, after "now"
        try answer("d", 2, .remembered, at: yesterdayEvening.addingTimeInterval(60))          // two days later: 18:01 tomorrow
        let plan = try plan()
        XCTAssertEqual(plan.dueCount, 1, "Due by the learner's calendar day, not only at the very minute")
        XCTAssertEqual(plan.sessionCardIDs, ["d-c1"])
        XCTAssertEqual(plan.kind, .due)
    }

    func test_anAnswerStampedInTheFutureIsNotTodays() throws {
        try addDeck("d", cards: 2)
        try answer("d", 1, .correct, at: now.addingTimeInterval(3 * day))
        study.mode = .quiz
        XCTAssertEqual(try plan().progress.saved, 0, "A clock that was set forward must not pad today's count")
    }

    func test_whenNothingIsDueAfterAnsweringTodayItIsDone() throws {
        try addDeck("d", cards: 2)
        try answer("d", 1, .remembered, at: now.addingTimeInterval(-3_600))
        try answer("d", 2, .remembered, at: now.addingTimeInterval(-3_000))
        let plan = try plan()
        XCTAssertEqual(plan.kind, .doneToday)
        XCTAssertEqual(plan.progress.saved, 2)
        XCTAssertEqual(plan.progress.selfRated, 2)
    }

    func test_aCardWhoseWordingWasEditedIsNewAgain() throws {
        let desk = try addDeck("d", cards: 2)
        try answer("d", 1, .remembered, at: now.addingTimeInterval(-60 * day))
        XCTAssertEqual(try plan().dueCount, 1)

        let edited = try XCTUnwrap(decks.desk(withId: "d"))
        edited.cards[0].backText = "a new meaning"
        try decks.update(edited)

        let plan = try plan()
        XCTAssertEqual(plan.dueCount, 0, "The old schedule was about the old wording")
        XCTAssertEqual(plan.unseenCount, 2)
        XCTAssertEqual(desk.id, "d")
    }

    func test_aMissingScheduleTableIsRepairedFromTheSavedAttemptsBeforePlanning() throws {
        try addDeck("d", cards: 2)
        try answer("d", 1, .remembered, at: now.addingTimeInterval(-60 * day))
        try realm.write { realm.delete(realm.objects(RReviewState.self)) }   // as after an upgrade from before schedules existed
        XCTAssertEqual(try plan().dueCount, 1)
    }

    func test_anotherLearnersAnswersAreNotThisLearnersDue() throws {
        try addDeck("d", cards: 2)
        try answer("d", 1, .remembered, at: now.addingTimeInterval(-60 * day), owner: other)
        XCTAssertEqual(try plan().dueCount, 0)
        XCTAssertEqual(try plan(owner: other).dueCount, 1)
    }

    // MARK: Choices

    func test_severalDecksAskForAChoiceAndTheChoiceIsRememberedPerLearner() throws {
        try addDeck("a", name: "Alpha", cards: 2, age: 10)
        try addDeck("b", name: "Beta", cards: 5, age: 0)
        XCTAssertEqual(try plan().kind, .chooseDeck)
        XCTAssertEqual(interactor.deckChoices(), [TodayDeckChoice(id: "b", name: "Beta", cardCount: 5), TodayDeckChoice(id: "a", name: "Alpha", cardCount: 2)],
                       "Newest first, like the library")

        interactor.selectDeck(id: "a", ownerKey: owner)
        XCTAssertEqual(try plan().deckID, "a")
        XCTAssertEqual(try plan(owner: other).kind, .chooseDeck, "Another learner has not chosen")
    }

    func test_aDeckThatWasDeletedAfterItWasChosenIsNoLongerTheChoice() throws {
        try addDeck("a", cards: 2)
        try addDeck("b", cards: 2)
        interactor.selectDeck(id: "a", ownerKey: owner)
        try decks.delete(try XCTUnwrap(decks.desk(withId: "a")))
        XCTAssertEqual(try plan().deckID, "b", "One deck is left, so it is simply that deck")
    }

    func test_theTimeBudgetLimitsTheSessionAndIsRememberedPerLearner() throws {
        try addDeck("d", cards: 40)
        try (1...40).forEach { try answer("d", $0, .remembered, at: now.addingTimeInterval(-90 * day)) }
        XCTAssertEqual(try plan().sessionCardIDs.count, 15)
        interactor.setBudgetMinutes(3, ownerKey: owner)
        let small = try plan()
        XCTAssertEqual(small.sessionCardIDs.count, 9)
        XCTAssertEqual(small.dueCount, 40)
        XCTAssertEqual(small.backlog, 31)
        XCTAssertEqual(interactor.budgetMinutes(ownerKey: owner), 3)
        XCTAssertEqual(interactor.budgetMinutes(ownerKey: other), 5)
    }

    // MARK: Errors

    func test_whenTheSavedProgressCannotBeReadPlanningFailsInsteadOfShowingZeros() throws {
        try addDeck("d")
        struct Unreadable: Error {}
        let broken = BrokenScheduleStore(error: Unreadable())
        let failing = TodayInteractor(decks: decks, schedules: broken, studyPreferences: study, preferences: preferences, calendar: calendar)
        XCTAssertThrowsError(try failing.plan(ownerKey: owner, now: now)) { XCTAssertTrue($0 is Unreadable) }
    }

    func test_dailyGoalTotalSurvivesSecondDeckCreationAndDeckSwitchInSameBusinessDay() throws {
        // 1. Single deck: learner reviews 15 cards today and reaches the 15-card daily goal.
        try addDeck("a", name: "Deck A", cards: 15)
        for index in 1...15 {
            try answer("a", index, .remembered, at: now.addingTimeInterval(-Double(index * 60)))
        }
        // Another learner's review and a future-stamped review must never inflate this learner's daily goal.
        try answer("a", 1, .remembered, at: now.addingTimeInterval(-30), owner: other)
        try answer("a", 2, .remembered, at: now.addingTimeInterval(3_600))

        let initial = try interactor.reloadSnapshot(ownerKey: owner, now: now).plan
        XCTAssertEqual(initial.kind, .doneToday)
        XCTAssertEqual(initial.progress.saved, 15)
        XCTAssertEqual(initial.totalReviewedToday, 15)

        // 2. Learner saves a word and creates a second deck while selectedDeckID is still nil (.chooseDeck).
        try addDeck("b", name: "Saved from lessons", cards: 3)
        let afterSecondDeck = try interactor.reloadSnapshot(ownerKey: owner, now: now).plan
        XCTAssertEqual(afterSecondDeck.kind, .chooseDeck)
        XCTAssertEqual(afterSecondDeck.progress.saved, 0)
        XCTAssertEqual(afterSecondDeck.totalReviewedToday, 15, "P1-01 regression: daily goal must not drop to 0/15 in .chooseDeck")
        let goalInChooseDeck = TodayPresenter.makeDailyGoal(plan: afterSecondDeck, streak: nil)
        XCTAssertEqual(goalInChooseDeck.reviewedToday, 15)
        XCTAssertTrue(goalInChooseDeck.isReached)

        // 3. Learner selects Deck B (0 reviews in Deck B); daily goal must stay 15/15 and then grow to 16/15 after 1 review in Deck B.
        interactor.selectDeck(id: "b", ownerKey: owner)
        let afterSwitch = try interactor.reloadSnapshot(ownerKey: owner, now: now).plan
        XCTAssertEqual(afterSwitch.deckID, "b")
        XCTAssertEqual(afterSwitch.progress.saved, 0)
        XCTAssertEqual(afterSwitch.totalReviewedToday, 15, "P1-01 regression: switching decks must not reset daily goal to 0/15")
        XCTAssertTrue(TodayPresenter.makeDailyGoal(plan: afterSwitch, streak: nil).isReached)

        try answer("b", 1, .remembered, at: now.addingTimeInterval(-10))
        let afterDeckBReview = try interactor.reloadSnapshot(ownerKey: owner, now: now).plan
        XCTAssertEqual(afterDeckBReview.progress.saved, 1)
        XCTAssertEqual(afterDeckBReview.totalReviewedToday, 16)
        XCTAssertEqual(TodayPresenter.makeDailyGoal(plan: afterDeckBReview, streak: nil).reviewedToday, 16)

        // 4. After the next 4 AM business day boundary, totalReviewedToday resets to 0.
        let nextDayStart = TodayBusinessDay.range(containing: now, calendar: calendar).upperBound
        let nextBusinessDay = try interactor.reloadSnapshot(ownerKey: owner, now: nextDayStart).plan
        XCTAssertEqual(nextBusinessDay.totalReviewedToday, 0)
    }
}

private final class StubStudyPreferences: StudyPreferencesInterface {
    var isReadingVisible = true
    var areImagesVisible = true
    var autoSpeak = false
    var isShuffled = false
    var mode: StudyMode = .flip
    var cardStyleSlug: String?
    var areExamplesVisible = true
}

private final class BrokenScheduleStore: ReviewScheduleStoreInterface {
    let error: Error
    init(error: Error) { self.error = error }
    func schedules(ownerKey: String) -> [ReviewSchedule] { [] }
    func dueSchedules(ownerKey: String, at date: Date, currentVersions: [String: String]) -> [ReviewSchedule] { [] }
    func attempts(ownerKey: String, answeredSince date: Date) -> [ReviewAttempt] { [] }
    func rebuildSchedules(ownerKey: String) throws { throw error }
    func ensureSchedules(ownerKey: String) throws { throw error }
}
