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
}

protocol OnboardingWireframeInterface: AnyObject {
    func finishToMain(destination: OnboardingStartDestination, animated: Bool)
}

final class OnboardingPresenter: OnboardingPresenterInterface {
    private let interactor: OnboardingInteractorInterface
    private let wireframe: OnboardingWireframeInterface
    private let language: () -> AppLanguage
    private let lessonRequest = SerialDisposable()

    weak var view: OnboardingViewInterface?

    private var step: OnboardingStep = .goal
    private var draft = OnboardingDraft()
    private var isRequestingPermission = false
    private var isFinished = false
    private var resolvedFirstLesson: (levelCode: String, slug: String, title: String)?
    private var cachedLocalDeck: OnboardingLocalDeckSummary?

    init(interactor: OnboardingInteractorInterface,
         wireframe: OnboardingWireframeInterface,
         language: @escaping () -> AppLanguage = { .current }) {
        self.interactor = interactor
        self.wireframe = wireframe
        self.language = language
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
            startPreviewDetail: preview.detail
        )
    }

    func viewDidLoad() {
        cachedLocalDeck = interactor.firstLocalDeck()
        emit(direction: .none)
    }

    func selectGoal(_ goal: OnboardingGoal) {
        guard !isRequestingPermission, !isFinished else { return }
        draft.goal = goal
        emit(direction: .none)
    }

    func selectLevel(_ level: OnboardingLevel) {
        guard !isRequestingPermission, !isFinished else { return }
        if draft.level != level {
            draft.level = level
            if resolvedFirstLesson?.levelCode != level.bjtLevelCode {
                resolvedFirstLesson = nil
            }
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
        step = previous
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
            step = .schedule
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
                self.prefetchFirstLessonIfNeeded()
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
        wireframe.finishToMain(destination: computeStartDestination(), animated: true)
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
        case .schedule, .summary: return true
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
        let levelCode = effectiveLevelCode()
        if let lesson = resolvedFirstLesson, lesson.levelCode == levelCode {
            return .lessonReader(slug: lesson.slug, title: lesson.title, levelCode: levelCode)
        }
        return .lessonList(levelCode: levelCode)
    }

    private func previewCopy(for destination: OnboardingStartDestination) -> (title: String, detail: String) {
        switch destination {
        case .studyDeck(_, let deckName, let cardCount):
            let detail = String.localizedStringWithFormat(
                NSLocalizedString("%lld cards ready to review", comment: "Onboarding step 4 preview detail when a local deck exists"),
                cardCount
            )
            return (deckName, detail)
        case .lessonReader(_, let title, let levelCode):
            let detail = String(
                format: NSLocalizedString("First %@ lesson", comment: "Onboarding step 4 preview subtitle with level code"),
                levelCode
            )
            return (title, detail)
        case .lessonList(let levelCode):
            let title = String(
                format: NSLocalizedString("%@ lessons", comment: "Title of the lesson list; the level code, e.g. J5"),
                levelCode
            )
            let detail = NSLocalizedString("Start with the first structured lesson for your level", comment: "Onboarding step 4 preview fallback subtitle")
            return (title, detail)
        case .today:
            return (
                NSLocalizedString("Today", comment: "Tab and screen title"),
                NSLocalizedString("Review and build your daily habit", comment: "Onboarding today preview detail")
            )
        }
    }

    private func prefetchFirstLessonIfNeeded() {
        guard cachedLocalDeck == nil else { return }
        let levelCode = effectiveLevelCode()
        if resolvedFirstLesson?.levelCode == levelCode { return }
        lessonRequest.disposable = interactor.fetchFirstLesson(levelCode: levelCode)
            .observe(on: MainScheduler.instance)
            .subscribe(onSuccess: { [weak self] lesson in
                guard let self, !self.isFinished, let lesson else { return }
                let title = self.localizedLessonTitle(lesson)
                self.resolvedFirstLesson = (levelCode: levelCode, slug: lesson.slug, title: title)
                if self.step == .summary {
                    self.emit(direction: .none)
                }
            }, onFailure: { _ in
                // Offline or unreachable backend: Step 4 keeps the real lesson list fallback without errors.
            })
    }

    private func localizedLessonTitle(_ lesson: BJTLessonSummaryDTO) -> String {
        let preferred = language() == .japanese ? lesson.titleJa : lesson.titleVi
        return [preferred, lesson.titleVi, lesson.titleJa]
            .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? lesson.slug
    }
}
