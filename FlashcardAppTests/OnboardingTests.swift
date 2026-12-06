import RxSwift
import UIKit
import UserNotifications
import XCTest
@testable import FlashcardApp

// MARK: - Test Doubles

private final class StubOnboardingPreferences: UserPreferencesInterface {
    var appearance = "system"
    var language = "system"
    var isNotificationEnabled = false
    var reminderHour = 19
    var notificationAuthorizationStatus: UNAuthorizationStatus = .notDetermined
    var isSoundEnabled = true
    var hasCompletedOnboarding = false
    var studyGoal: String?
    var studyLevel: String?
    var dailyGoalMinutes: Int?
}

private final class StubOnboardingStudyDataChecker: OnboardingStudyDataChecking {
    var hasExistingData = false
    var localDeck: OnboardingLocalDeckSummary?

    func hasExistingStudyData(ownerKey: String) -> Bool { hasExistingData }
    func firstNonEmptyLocalDeck() -> OnboardingLocalDeckSummary? { localDeck }
}

private final class StubOnboardingReminderService: OnboardingReminderServiceInterface {
    var status: UNAuthorizationStatus = .notDetermined
    var grantPermission = true
    var scheduleError: Error?

    private(set) var authorizationStatusCalls = 0
    private(set) var permissionRequestCalls = 0
    private(set) var scheduledHours: [Int] = []

    func authorizationStatus(completion: @escaping (UNAuthorizationStatus) -> Void) {
        authorizationStatusCalls += 1
        completion(status)
    }

    func requestAuthorization(completion: @escaping (Bool) -> Void) {
        permissionRequestCalls += 1
        completion(grantPermission)
    }

    func scheduleDailyReminder(hour: Int, soundEnabled: Bool, completion: @escaping (Error?) -> Void) {
        scheduledHours.append(hour)
        completion(scheduleError)
    }
}

private final class StubOnboardingLessonAPI: BJTLessonAPIInterface {
    var lessonsResult: Single<[BJTLessonSummaryDTO]> = .just([])
    private(set) var requestedLevelCodes: [String] = []

    func lessons(levelCode: String) -> Single<[BJTLessonSummaryDTO]> {
        requestedLevelCodes.append(levelCode)
        return lessonsResult
    }

    func lesson(slug: String) -> Single<BJTLessonDetailDTO> {
        .error(LearnerAPIError.offline)
    }

    func lessonPayload(slug: String) -> Single<BJTLessonPayload> {
        .error(LearnerAPIError.offline)
    }
}

private final class SpyOnboardingWireframe: OnboardingWireframeInterface {
    private(set) var finishedDestinations: [OnboardingStartDestination] = []

    func finishToMain(destination: OnboardingStartDestination, animated: Bool) {
        finishedDestinations.append(destination)
    }
}

private final class SpyOnboardingView: OnboardingViewInterface {
    private(set) var renderedStates: [OnboardingViewState] = []
    private(set) var directions: [OnboardingTransitionDirection] = []

    var lastState: OnboardingViewState? { renderedStates.last }

    func render(_ state: OnboardingViewState, direction: OnboardingTransitionDirection) {
        renderedStates.append(state)
        directions.append(direction)
    }
}

private final class StubStartUpOnboardingInteractor: StartUpInteractorInterface {
    var showsOnboarding = false

    func prepareDatabase(onComplete: @escaping () -> Void, onError: @escaping (AppError) -> Void) {
        onComplete()
    }

    func shouldShowOnboarding() -> Bool {
        showsOnboarding
    }
}

private final class SpyStartUpOnboardingWireframe: StartUpWireframeInterface {
    private(set) var mainCalls = 0
    private(set) var onboardingCalls = 0

    func navigateToMain(animated: Bool) { mainCalls += 1 }
    func navigateToOnboarding(animated: Bool) { onboardingCalls += 1 }
    func showAlert(with title: String?, message: String?) {}
    func back() {}
    func close() {}
}

// MARK: - Tests

final class OnboardingTests: XCTestCase {
    private var defaultsSuiteName: String!
    private var defaults: UserDefaults!
    private var preferences: StubOnboardingPreferences!
    private var todayPreferences: UserDefaultsTodayPreferences!
    private var dayJourneyStore: UserDefaultsDayJourneyStore!
    private var studyDataChecker: StubOnboardingStudyDataChecker!
    private var reminderService: StubOnboardingReminderService!
    private var lessonAPI: StubOnboardingLessonAPI!
    private var wireframe: SpyOnboardingWireframe!
    private var view: SpyOnboardingView!

    override func setUp() {
        super.setUp()
        defaultsSuiteName = "onboarding-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: defaultsSuiteName)
        preferences = StubOnboardingPreferences()
        todayPreferences = UserDefaultsTodayPreferences(defaults: defaults)
        dayJourneyStore = UserDefaultsDayJourneyStore(defaults: defaults)
        studyDataChecker = StubOnboardingStudyDataChecker()
        reminderService = StubOnboardingReminderService()
        lessonAPI = StubOnboardingLessonAPI()
        wireframe = SpyOnboardingWireframe()
        view = SpyOnboardingView()
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: defaultsSuiteName)
        super.tearDown()
    }

    private func makeInteractor(ownerKey: String = "") -> OnboardingInteractor {
        OnboardingInteractor(
            preferences: preferences,
            todayPreferences: todayPreferences,
            dayJourneyStore: dayJourneyStore,
            studyDataChecker: studyDataChecker,
            reminderService: reminderService,
            lessonAPI: lessonAPI,
            ownerKeyProvider: { ownerKey }
        )
    }

    private func makePresenter(interactor: OnboardingInteractor? = nil) -> OnboardingPresenter {
        let resolvedInteractor = interactor ?? makeInteractor()
        let presenter = OnboardingPresenter(
            interactor: resolvedInteractor,
            wireframe: wireframe,
            language: { .vietnamese }
        )
        presenter.view = view
        return presenter
    }

    // MARK: - First-Launch Gating

    func test_shouldShowOnboarding_trueOnFreshInstall() {
        let interactor = makeInteractor()
        XCTAssertTrue(interactor.shouldShowOnboarding())
    }

    func test_shouldShowOnboarding_falseAfterCompletionFlagSet() {
        let interactor = makeInteractor()
        interactor.markOnboardingCompleted()
        XCTAssertTrue(preferences.hasCompletedOnboarding)
        XCTAssertFalse(interactor.shouldShowOnboarding())
    }

    func test_shouldShowOnboarding_falseWhenExistingStudyDataPresent() {
        studyDataChecker.hasExistingData = true
        let interactor = makeInteractor()
        XCTAssertFalse(interactor.shouldShowOnboarding())
    }

    func test_startUpPresenter_routesToOnboardingOnlyWhenShouldShowIsTrue() {
        let startUpInteractor = StubStartUpOnboardingInteractor()
        let startUpWireframe = SpyStartUpOnboardingWireframe()

        startUpInteractor.showsOnboarding = true
        let onboardingPresenter = StartUpPresenter(interactor: startUpInteractor, wireframe: startUpWireframe)
        onboardingPresenter.viewWillAppear()
        XCTAssertEqual(startUpWireframe.onboardingCalls, 1)
        XCTAssertEqual(startUpWireframe.mainCalls, 0)

        startUpInteractor.showsOnboarding = false
        let mainPresenter = StartUpPresenter(interactor: startUpInteractor, wireframe: startUpWireframe)
        mainPresenter.viewWillAppear()
        XCTAssertEqual(startUpWireframe.onboardingCalls, 1)
        XCTAssertEqual(startUpWireframe.mainCalls, 1)
    }

    // MARK: - Persistence in Existing Settings

    func test_userDefaultsPreferences_persistsOnboardingFlagGoalLevelAndDailyMinutes() {
        let prefs = UserDefaultsPreferences(defaults: defaults)
        XCTAssertFalse(prefs.hasCompletedOnboarding)
        XCTAssertNil(prefs.studyGoal)
        XCTAssertNil(prefs.studyLevel)
        XCTAssertNil(prefs.dailyGoalMinutes)
        XCTAssertEqual(prefs.reminderHour, 19)

        prefs.hasCompletedOnboarding = true
        prefs.studyGoal = OnboardingGoal.lifeAndWork.rawValue
        prefs.studyLevel = OnboardingLevel.n4.rawValue
        prefs.dailyGoalMinutes = 20
        prefs.reminderHour = 21

        let reloaded = UserDefaultsPreferences(defaults: UserDefaults(suiteName: defaultsSuiteName)!)
        XCTAssertTrue(reloaded.hasCompletedOnboarding)
        XCTAssertEqual(reloaded.studyGoal, "life_work")
        XCTAssertEqual(reloaded.studyLevel, "N4")
        XCTAssertEqual(reloaded.dailyGoalMinutes, 20)
        XCTAssertEqual(reloaded.reminderHour, 21)

        reloaded.dailyGoalMinutes = 17
        XCTAssertNil(reloaded.dailyGoalMinutes, "Unsupported minute values must not be stored")
    }

    func test_interactor_savesSelectionsToPreferencesTodayAndDayJourney() {
        let interactor = makeInteractor(ownerKey: "learner-1")
        interactor.saveSelections(goal: .travel, level: .unknown, dailyMinutes: .twenty, reminderHour: 8)

        XCTAssertEqual(preferences.studyGoal, "travel")
        XCTAssertEqual(preferences.studyLevel, "unknown")
        XCTAssertEqual(preferences.dailyGoalMinutes, 20)
        XCTAssertEqual(preferences.reminderHour, 8)
        XCTAssertEqual(dayJourneyStore.selectedOnboardingLevel(ownerKey: "learner-1"), "N5")
        XCTAssertEqual(todayPreferences.budgetMinutes(ownerKey: "learner-1"), 10)
    }

    // MARK: - 4-Step Flow & Reminder Timing

    func test_presenter_fourStepHappyPath_requestsPermissionOnlyAfterHourSelectionAndStartsRealLesson() {
        let firstLesson = BJTLessonSummaryDTO(
            id: "lesson-1",
            slug: "j4-01-intro",
            titleVi: "Bài 1: Chào hỏi công sở",
            titleJa: "第1課：職場の挨拶",
            descriptionVi: "",
            descriptionJa: "",
            weekNumber: 1,
            sortOrder: 1,
            unitOrder: 1,
            unitType: "lesson",
            estimatedDurationMin: 10,
            vocabCount: 12,
            grammarCount: 3,
            kanjiCount: 4,
            activityCount: 5,
            isCompleted: false
        )
        lessonAPI.lessonsResult = .just([firstLesson])
        reminderService.status = .notDetermined
        reminderService.grantPermission = true

        let interactor = makeInteractor()
        let presenter = makePresenter(interactor: interactor)
        presenter.viewDidLoad()

        XCTAssertEqual(view.lastState?.step, .goal)
        XCTAssertFalse(view.lastState?.canContinue ?? true, "Must select a goal before continuing")
        XCTAssertEqual(reminderService.permissionRequestCalls, 0)

        // Step 1: Goal
        presenter.selectGoal(.lifeAndWork)
        XCTAssertTrue(view.lastState?.canContinue ?? false)
        presenter.continueFromCurrentStep()
        XCTAssertEqual(view.lastState?.step, .level)
        XCTAssertEqual(reminderService.permissionRequestCalls, 0)

        // Step 2: Level
        XCTAssertFalse(view.lastState?.canContinue ?? true)
        presenter.selectLevel(.n4)
        presenter.continueFromCurrentStep()
        XCTAssertEqual(view.lastState?.step, .schedule)
        XCTAssertEqual(view.lastState?.draft.reminderHour, 19, "Default reminder hour must be 19:00")
        XCTAssertEqual(reminderService.permissionRequestCalls, 0, "Permission must NOT be requested before Step 3 confirmation")

        // Step 3: Minutes + Reminder hour
        presenter.selectDailyMinutes(.twenty)
        presenter.selectReminderHour(21)
        presenter.continueFromCurrentStep()

        XCTAssertEqual(reminderService.permissionRequestCalls, 1, "Permission requested AFTER choosing hour")
        XCTAssertEqual(reminderService.scheduledHours, [21])
        XCTAssertTrue(preferences.isNotificationEnabled)
        XCTAssertEqual(preferences.notificationAuthorizationStatus, .authorized)
        XCTAssertEqual(preferences.reminderHour, 21)
        XCTAssertEqual(view.lastState?.step, .summary)
        XCTAssertEqual(view.lastState?.draft.reminderState, .enabled(hour: 21))

        // Wait a tick for Rx MainScheduler delivery of prefetched first lesson
        let loaded = expectation(description: "first lesson loaded")
        DispatchQueue.main.async { loaded.fulfill() }
        wait(for: [loaded], timeout: 2)

        XCTAssertEqual(
            view.lastState?.startDestination,
            .lessonReader(slug: "j4-01-intro", title: "Bài 1: Chào hỏi công sở", levelCode: "J4")
        )

        // Step 4: Start learning now
        presenter.startLearning()
        XCTAssertTrue(preferences.hasCompletedOnboarding)
        XCTAssertFalse(interactor.shouldShowOnboarding())
        XCTAssertEqual(
            wireframe.finishedDestinations,
            [.lessonReader(slug: "j4-01-intro", title: "Bài 1: Chào hỏi công sở", levelCode: "J4")]
        )
    }

    func test_presenter_step3DeniedPermission_stillAdvancesToStep4WithoutBlocking() {
        reminderService.status = .notDetermined
        reminderService.grantPermission = false
        lessonAPI.lessonsResult = .error(LearnerAPIError.offline)

        let presenter = makePresenter()
        presenter.viewDidLoad()
        presenter.selectGoal(.exam)
        presenter.continueFromCurrentStep()
        presenter.selectLevel(.n5)
        presenter.continueFromCurrentStep()
        presenter.selectDailyMinutes(.five)
        presenter.selectReminderHour(8)
        presenter.continueFromCurrentStep()

        XCTAssertEqual(reminderService.permissionRequestCalls, 1)
        XCTAssertTrue(reminderService.scheduledHours.isEmpty)
        XCTAssertFalse(preferences.isNotificationEnabled)
        XCTAssertEqual(preferences.notificationAuthorizationStatus, .denied)
        XCTAssertEqual(preferences.reminderHour, 8, "Chosen hour is still saved for later")
        XCTAssertEqual(view.lastState?.step, .summary, "Denied permission must still advance to Step 4")
        XCTAssertEqual(view.lastState?.draft.reminderState, .denied(hour: 8))
        XCTAssertEqual(view.lastState?.startDestination, .lessonList(levelCode: "J5"))
    }

    func test_presenter_step3AlreadyAuthorized_schedulesWithoutPromptingAgain() {
        reminderService.status = .authorized

        let presenter = makePresenter()
        presenter.viewDidLoad()
        presenter.selectGoal(.travel)
        presenter.continueFromCurrentStep()
        presenter.selectLevel(.n3)
        presenter.continueFromCurrentStep()
        presenter.selectReminderHour(12)
        presenter.continueFromCurrentStep()

        XCTAssertEqual(reminderService.permissionRequestCalls, 0)
        XCTAssertEqual(reminderService.scheduledHours, [12])
        XCTAssertTrue(preferences.isNotificationEnabled)
        XCTAssertEqual(view.lastState?.step, .summary)
    }

    func test_presenter_step4PrefersRealLocalDeckWhenAvailable() {
        studyDataChecker.localDeck = OnboardingLocalDeckSummary(id: "deck-1", name: "N5 Core", cardCount: 12)
        reminderService.status = .authorized

        let presenter = makePresenter()
        presenter.viewDidLoad()
        presenter.selectGoal(.exam)
        presenter.continueFromCurrentStep()
        presenter.selectLevel(.n5)
        presenter.continueFromCurrentStep()
        presenter.continueFromCurrentStep()

        XCTAssertEqual(
            view.lastState?.startDestination,
            .studyDeck(deckID: "deck-1", deckName: "N5 Core", cardCount: 12)
        )
        presenter.startLearning()
        XCTAssertEqual(
            wireframe.finishedDestinations,
            [.studyDeck(deckID: "deck-1", deckName: "N5 Core", cardCount: 12)]
        )
    }

    // MARK: - Skip At Every Step Never Shows Again

    func test_skip_atEveryStep_marksCompletedAndNeverShowsAgain() {
        for targetStep in OnboardingStep.allCases {
            preferences = StubOnboardingPreferences()
            reminderService = StubOnboardingReminderService()
            reminderService.status = .denied // avoids prompting when walking to step 4
            wireframe = SpyOnboardingWireframe()
            view = SpyOnboardingView()

            let interactor = makeInteractor()
            let presenter = makePresenter(interactor: interactor)
            presenter.viewDidLoad()

            if targetStep.rawValue >= OnboardingStep.level.rawValue {
                presenter.selectGoal(.exam)
                presenter.continueFromCurrentStep()
            }
            if targetStep.rawValue >= OnboardingStep.schedule.rawValue {
                presenter.selectLevel(.n5)
                presenter.continueFromCurrentStep()
            }
            if targetStep.rawValue >= OnboardingStep.summary.rawValue {
                presenter.continueFromCurrentStep()
            }

            XCTAssertEqual(view.lastState?.step, targetStep)
            presenter.skip()

            XCTAssertTrue(preferences.hasCompletedOnboarding, "Skip on \(targetStep) must persist completion flag")
            XCTAssertFalse(interactor.shouldShowOnboarding(), "Skip on \(targetStep) must never show onboarding again")
            XCTAssertEqual(wireframe.finishedDestinations, [.today], "Skip on \(targetStep) must open Today")
            if targetStep != .summary {
                XCTAssertEqual(reminderService.permissionRequestCalls, 0, "Skip on \(targetStep) must not ask for notification permission")
            }
        }
    }

    func test_goToToday_fromStep4_savesAndMarksCompleted() {
        reminderService.status = .denied
        let interactor = makeInteractor()
        let presenter = makePresenter(interactor: interactor)
        presenter.viewDidLoad()
        presenter.selectGoal(.travel)
        presenter.continueFromCurrentStep()
        presenter.selectLevel(.n2)
        presenter.continueFromCurrentStep()
        presenter.continueFromCurrentStep()

        presenter.goToToday()

        XCTAssertTrue(preferences.hasCompletedOnboarding)
        XCTAssertEqual(preferences.studyGoal, "travel")
        XCTAssertEqual(preferences.studyLevel, "N2")
        XCTAssertEqual(wireframe.finishedDestinations, [.today])
        XCTAssertFalse(interactor.shouldShowOnboarding())
    }

    // MARK: - Settings Integration

    func test_settingPresenter_displaysAndUpdatesSavedStudyPlan() {
        let userPrefs = UserDefaultsPreferences(defaults: defaults)
        userPrefs.studyGoal = OnboardingGoal.exam.rawValue
        userPrefs.studyLevel = OnboardingLevel.n4.rawValue
        userPrefs.dailyGoalMinutes = 10

        let settingInteractor = SettingInteractor(preferences: userPrefs)
        let settingWireframe = MockSettingWireframe()
        let settingPresenter = SettingPresenter(
            interactor: settingInteractor,
            wireframe: settingWireframe,
            analytics: AnalyticsService(api: BJTAnalyticsAPI(baseURL: { "https://invalid.test/api" }), consent: SettingsTestConsent())
        )

        settingPresenter.viewDidLoad()
        let choiceIDs = settingPresenter.sectionsRelay.value
            .flatMap(\.items)
            .compactMap { item -> ChoiceConfig? in
                if case .choice(let config) = item { return config }
                return nil
            }
        XCTAssertEqual(choiceIDs.first(where: { $0.id == "study_goal" })?.selectedID, "exam")
        XCTAssertEqual(choiceIDs.first(where: { $0.id == "study_level" })?.selectedID, "N4")
        XCTAssertEqual(choiceIDs.first(where: { $0.id == "daily_goal" })?.selectedID, "10")

        settingPresenter.selectChoice(id: "study_goal", optionID: "life_work")
        settingPresenter.selectChoice(id: "study_level", optionID: "N2")
        settingPresenter.selectChoice(id: "daily_goal", optionID: "20")

        XCTAssertEqual(userPrefs.studyGoal, "life_work")
        XCTAssertEqual(userPrefs.studyLevel, "N2")
        XCTAssertEqual(userPrefs.dailyGoalMinutes, 20)
    }

    // MARK: - ViewController Smoke

    func test_viewController_rendersAllFourStepsWithExpectedControls() throws {
        reminderService.status = .authorized
        let controller = OnboardingViewController()
        let presenter = OnboardingPresenter(interactor: makeInteractor(), wireframe: wireframe)
        presenter.view = controller
        controller.presenter = presenter

        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        controller.view.layoutIfNeeded()

        let scrollView = try XCTUnwrap(controller.view.findSubview(accessibilityIdentifier: "onboarding_scroll_view"))
        XCTAssertGreaterThan(scrollView.frame.height, 300, "Scroll content must never collapse behind the top bar")
        XCTAssertNotNil(controller.view.findSubview(accessibilityIdentifier: "onboarding_skip_button"))
        XCTAssertNotNil(controller.view.findSubview(accessibilityIdentifier: "onboarding_goal_exam"))

        presenter.selectGoal(.exam)
        presenter.continueFromCurrentStep()
        controller.view.layoutIfNeeded()
        XCTAssertNotNil(controller.view.findSubview(accessibilityIdentifier: "onboarding_level_n5"))

        presenter.selectLevel(.n5)
        presenter.continueFromCurrentStep()
        controller.view.layoutIfNeeded()
        XCTAssertNotNil(controller.view.findSubview(accessibilityIdentifier: "onboarding_minutes_10"))
        XCTAssertNotNil(controller.view.findSubview(accessibilityIdentifier: "onboarding_reminder_hour_button"))

        presenter.continueFromCurrentStep()
        controller.view.layoutIfNeeded()
        XCTAssertNotNil(controller.view.findSubview(accessibilityIdentifier: "onboarding_summary_card"))
        XCTAssertNotNil(controller.view.findSubview(accessibilityIdentifier: "onboarding_first_session_card"))
    }
}

private extension UIView {
    func findSubview(accessibilityIdentifier id: String) -> UIView? {
        if accessibilityIdentifier == id { return self }
        for subview in subviews {
            if let found = subview.findSubview(accessibilityIdentifier: id) { return found }
        }
        return nil
    }
}
