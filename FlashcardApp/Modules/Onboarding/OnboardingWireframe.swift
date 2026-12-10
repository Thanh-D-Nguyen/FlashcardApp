import UIKit

final class OnboardingWireframe: BaseWireframe<OnboardingViewController>, OnboardingWireframeInterface {
    private let isTrial: Bool

    init(interactor: OnboardingInteractorInterface = OnboardingInteractor(), isTrial: Bool = false) {
        self.isTrial = isTrial
        let controller = OnboardingViewController()
        controller.hidesBottomBarWhenPushed = true
        super.init(viewController: controller)
        let presenter = OnboardingPresenter(interactor: interactor, wireframe: self, isTrial: isTrial)
        presenter.view = controller
        controller.presenter = presenter
    }

    func finishToMain(destination: OnboardingStartDestination, animated: Bool) {
        guard let navigationController else { return }
        if isTrial {
            navigationController.popViewController(animated: false)
            Self.open(destination, in: navigationController)
            return
        }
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

    func showStarterError() {
        showAlert(with: nil, message: NSLocalizedString("Couldn't save your starter cards. Try again.", comment: ""))
    }

    private static func open(_ destination: OnboardingStartDestination, in mainViewController: MainViewController) {
        guard destination != .today else { return }
        mainViewController.loadViewIfNeeded()
        guard let tabs = mainViewController.children.compactMap({ $0 as? MainTabbarController }).first,
              let todayNav = tabs.viewControllers?[MainTab.today.rawValue] as? UINavigationController else { return }

        open(destination, in: todayNav)
    }

    private static func open(_ destination: OnboardingStartDestination, in todayNav: UINavigationController) {
        switch destination {
        case .today, .travelStarter:
            break
        case .studyDeck(let deckID, _, _):
            guard let cards = CardStudyInteractor().deck(withId: deckID)?.cards, !cards.isEmpty else { return }
            todayNav.setNavigationBarHidden(false, animated: false)
            todayNav.pushWireframe(CardStudyWireframe(deckId: deckID, cardIDs: cards.prefix(5).map(\.id), resumeEnabled: true), animated: false)
        case .lessonReader(let slug, let title, let level):
            guard ProFeatureGate.shared.canAccessLesson(levelCode: level) else { return }
            todayNav.setNavigationBarHidden(false, animated: false)
            todayNav.pushWireframe(LessonReaderWireframe(slug: slug, title: title), animated: false)
        case .createDeck:
            guard let host = todayNav.topViewController else { return }
            NewDeckFlow.presentEditor(from: host, deckId: nil) { [weak host] in
                (host as? TodayViewController)?.presenter.refresh()
            }
        }
    }
}
