import Foundation
import RxSwift

protocol OnboardingViewInterface: AnyObject {
    func render(_ state: OnboardingViewState, direction: OnboardingTransitionDirection)
}

enum OnboardingTransitionDirection: Equatable {
    case none
    case forward
    case backward
}

protocol OnboardingPresenterInterface: AnyObject {
    var currentState: OnboardingViewState { get }
    func viewDidLoad()
    func selectGoal(_ goal: OnboardingGoal)
    func selectLevel(_ level: OnboardingLevel)
    func selectDailyMinutes(_ minutes: OnboardingDailyMinutes)
    func selectReminderHour(_ hour: Int)
    func goBack()
    func continueFromCurrentStep()
    func skip()
    func startLearning()
    func goToToday()
    func retryStarter()
}

protocol OnboardingWireframeInterface: AnyObject {
    func finishToMain(destination: OnboardingStartDestination, animated: Bool)
    func showStarterError()
}

extension OnboardingWireframeInterface {
    func showStarterError() {}
}

final class OnboardingPresenter: OnboardingPresenterInterface {
    private let interactor: OnboardingInteractorInterface
    private let wireframe: OnboardingWireframeInterface
    private let language: () -> AppLanguage
    private let lessonRequest = SerialDisposable()
    private let isTrial: Bool

    weak var view: OnboardingViewInterface?

    private var step: OnboardingStep = .goal
    private var draft = OnboardingDraft()
    private var isRequestingPermission = false
    private var isFinished = false
    private var resolvedFirstLesson: OnboardingStartDestination?
    private var isLoadingStarter = false
    private var cachedLocalDeck: OnboardingLocalDeckSummary?

    init(interactor: OnboardingInteractorInterface,
         wireframe: OnboardingWireframeInterface,
         language: @escaping () -> AppLanguage = { .current }, isTrial: Bool = false) {
        self.interactor = interactor
        self.wireframe = wireframe
        self.language = language
        self.isTrial = isTrial
    }

    deinit {
        lessonRequest.dispose()
    }

    var currentState: OnboardingViewState {
        let destination = computeStartDestination()
        let preview = previewCopy(for: destination)
        return OnboardingViewState(
            step: step,
            draft: draft,
            isRequestingPermission: isRequestingPermission,
            canContinue: canContinueCurrentStep(),
            startDestination: destination,
            startPreviewTitle: preview.title,
            startPreviewDetail: preview.detail,
            isLoadingStarter: isLoadingStarter
        )
    }

    func viewDidLoad() {
        if isTrial { draft = interactor.savedDraft() }
        cachedLocalDeck = interactor.firstLocalDeck()
        emit(direction: .none)
    }

    func selectGoal(_ goal: OnboardingGoal) {
        guard !isRequestingPermission, !isFinished else { return }
        if draft.goal != goal { invalidateLesson() }
        draft.goal = goal
        emit(direction: .none)
    }

    func selectLevel(_ level: OnboardingLevel) {
        guard !isRequestingPermission, !isFinished else { return }
        if draft.level != level {
            draft.level = level
            invalidateLesson()
        }
        emit(direction: .none)
    }

    func selectDailyMinutes(_ minutes: OnboardingDailyMinutes) {
        guard !isRequestingPermission, !isFinished else { return }
        draft.dailyMinutes = minutes
        emit(direction: .none)
    }

    func selectReminderHour(_ hour: Int) {
        guard !isRequestingPermission, !isFinished, (0..<24).contains(hour) else { return }
        draft.reminderHour = hour
        emit(direction: .none)
    }

    func goBack() {
        guard !isRequestingPermission, !isFinished, let previous = step.previous else { return }
        step = isTrial && step == .summary ? .level : previous
        emit(direction: .backward)
    }

    func continueFromCurrentStep() {
        guard !isRequestingPermission, !isFinished else { return }
        switch step {
        case .goal:
            guard draft.goal != nil else { return }
            step = .level
            emit(direction: .forward)
        case .level:
            guard draft.level != nil else { return }
            step = isTrial ? .summary : .schedule
            prefetchFirstLessonIfNeeded()
            emit(direction: .forward)
        case .schedule:
            interactor.saveSelections(
                goal: draft.goal,
                level: draft.level,
                dailyMinutes: draft.dailyMinutes,
                reminderHour: draft.reminderHour
            )
            isRequestingPermission = true
            emit(direction: .none)
            interactor.configureReminderAfterHourSelection(hour: draft.reminderHour) { [weak self] reminderState in
                guard let self, !self.isFinished else { return }
                self.isRequestingPermission = false
                self.draft.reminderState = reminderState
                self.step = .summary
                self.emit(direction: .forward)
            }
        case .summary:
            startLearning()
        }
    }

    func skip() {
        guard !isFinished else { return }
        isFinished = true
        lessonRequest.disposable = Disposables.create()
        interactor.markOnboardingCompleted()
        wireframe.finishToMain(destination: .today, animated: true)
    }

    func startLearning() {
        guard !isFinished, !isLoadingStarter else { return }
        var destination = computeStartDestination()
        if destination == .travelStarter {
            do {
                let deckID = try interactor.prepareTravelStarter(language: language())
                destination = .studyDeck(deckID: deckID, deckName: NSLocalizedString("Travel starter cards", comment: ""), cardCount: 5)
            } catch {
                wireframe.showStarterError()
                return
            }
        }
        isFinished = true
        lessonRequest.disposable = Disposables.create()
        interactor.saveSelections(
            goal: draft.goal,
            level: draft.level,
            dailyMinutes: draft.dailyMinutes,
            reminderHour: draft.reminderHour
        )
        interactor.markOnboardingCompleted()
        wireframe.finishToMain(destination: destination, animated: true)
    }

    func goToToday() {
        guard !isFinished else { return }
        isFinished = true
        lessonRequest.disposable = Disposables.create()
        interactor.saveSelections(
            goal: draft.goal,
            level: draft.level,
            dailyMinutes: draft.dailyMinutes,
            reminderHour: draft.reminderHour
        )
        interactor.markOnboardingCompleted()
        wireframe.finishToMain(destination: .today, animated: true)
    }

    // MARK: - Private

    private func canContinueCurrentStep() -> Bool {
        if isRequestingPermission { return false }
        switch step {
        case .goal: return draft.goal != nil
        case .level: return draft.level != nil
        case .schedule: return true
        case .summary: return !isLoadingStarter
        }
    }

    private func emit(direction: OnboardingTransitionDirection) {
        view?.render(currentState, direction: direction)
    }

    private func effectiveLevelCode() -> String {
        (draft.level ?? .n5).bjtLevelCode
    }

    private func computeStartDestination() -> OnboardingStartDestination {
        if let deck = cachedLocalDeck, deck.cardCount > 0 {
            return .studyDeck(deckID: deck.id, deckName: deck.name, cardCount: deck.cardCount)
        }
        if draft.goal == .travel { return .travelStarter }
        return resolvedFirstLesson ?? .createDeck
    }

    private func previewCopy(for destination: OnboardingStartDestination) -> (title: String, detail: String) {
        switch destination {
        case .studyDeck(_, let deckName, let cardCount):
            let detail = String.localizedStringWithFormat(
                NSLocalizedString("%lld cards ready to review", comment: "Onboarding step 4 preview detail when a local deck exists"),
                min(5, cardCount)
            )
            return (deckName, detail)
        case .lessonReader(_, let title, let levelCode):
            let detail = String(
                format: NSLocalizedString("First %@ lesson", comment: "Onboarding step 4 preview subtitle with level code"),
                levelCode
            )
            return (title, detail)
        case .travelStarter:
            return (NSLocalizedString("Travel starter cards", comment: ""),
                    NSLocalizedString("Practise five words for trains and shopping. Available offline.", comment: ""))
        case .createDeck:
            if isLoadingStarter {
                return (NSLocalizedString("Loading your first lesson…", comment: ""), "")
            }
            return (NSLocalizedString("First lesson unavailable", comment: ""),
                    NSLocalizedString("Try loading the lesson again, or create your own cards and study offline.", comment: ""))
        case .today:
            return (
                NSLocalizedString("Today", comment: "Tab and screen title"),
                NSLocalizedString("Review and build your daily habit", comment: "Onboarding today preview detail")
            )
        }
    }

    func retryStarter() {
        guard step == .summary, !isFinished, !isLoadingStarter else { return }
        prefetchFirstLessonIfNeeded()
        emit(direction: .none)
    }

    private func invalidateLesson() {
        lessonRequest.disposable = Disposables.create()
        resolvedFirstLesson = nil
        isLoadingStarter = false
    }

    private func prefetchFirstLessonIfNeeded() {
        guard cachedLocalDeck == nil, draft.goal != .travel, resolvedFirstLesson == nil, !isLoadingStarter else { return }
        isLoadingStarter = true
        lessonRequest.disposable = interactor.fetchStarterLesson(goal: draft.goal, levelCode: effectiveLevelCode(), language: language())
            .observe(on: MainScheduler.instance)
            .subscribe(onSuccess: { [weak self] destination in
                self?.finishLoading(destination)
            }, onFailure: { [weak self] _ in
                self?.finishLoading(nil)
            })
    }

    private func finishLoading(_ destination: OnboardingStartDestination?) {
        guard !isFinished else { return }
        isLoadingStarter = false
        resolvedFirstLesson = destination
        if step == .summary { emit(direction: .none) }
    }
}
