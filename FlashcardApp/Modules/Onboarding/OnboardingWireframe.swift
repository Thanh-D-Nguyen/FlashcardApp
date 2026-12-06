import UIKit

final class OnboardingWireframe: BaseWireframe<OnboardingViewController>, OnboardingWireframeInterface {
    init(interactor: OnboardingInteractorInterface = OnboardingInteractor()) {
        let controller = OnboardingViewController()
        super.init(viewController: controller)
        let presenter = OnboardingPresenter(interactor: interactor, wireframe: self)
        presenter.view = controller
        controller.presenter = presenter
    }

    func finishToMain(destination: OnboardingStartDestination, animated: Bool) {
        guard let navigationController else { return }
        let main = MainWireframe(selectedTab: .today)
        let install = {
            navigationController.setRootWireframe(main, animated: false)
            Self.open(destination, in: main.viewController)
        }
        guard animated, !UIAccessibility.isReduceMotionEnabled else {
            install()
            return
        }
        UIView.transition(with: navigationController.view, duration: 0.3, options: .transitionCrossDissolve, animations: install)
    }

    private static func open(_ destination: OnboardingStartDestination, in mainViewController: MainViewController) {
        guard destination != .today else { return }
        mainViewController.loadViewIfNeeded()
        guard let tabs = mainViewController.children.compactMap({ $0 as? MainTabbarController }).first,
              let todayNav = tabs.viewControllers?[MainTab.today.rawValue] as? UINavigationController else { return }

        todayNav.setNavigationBarHidden(false, animated: false)
        switch destination {
        case .today:
            break
        case .studyDeck(let deckID, _, _):
            todayNav.pushWireframe(CardStudyWireframe(deckId: deckID), animated: false)
        case .lessonReader(let slug, let title, _):
            todayNav.pushWireframe(LessonReaderWireframe(slug: slug, title: title), animated: false)
        case .lessonList(let levelCode):
            let level = BJTLevelDTO(code: levelCode, nameVi: levelCode, descriptionVi: "",
                                    vocabCount: 0, kanjiCount: 0, grammarCount: 0)
            todayNav.pushWireframe(LessonListWireframe(level: level), animated: false)
        }
    }
}
