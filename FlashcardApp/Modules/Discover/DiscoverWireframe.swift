import UIKit

protocol DiscoverWireframeInterface: AnyObject {
    func show(_ feature: DiscoverFeature)
    func showMagazineArticle(slug: String, day: MagazineDay?)
    func showTravelScenario(_ scenario: ScenarioSummary, in catalogue: [ScenarioSummary])
}

extension DiscoverWireframeInterface {
    func showTravelScenario(_ scenario: ScenarioSummary, in catalogue: [ScenarioSummary]) {}
}

final class DiscoverWireframe: BaseWireframe<DiscoverViewController> {
    private let flags: () -> FeatureFlags

    init(flags: @escaping () -> FeatureFlags = { FeatureFlags.current }) {
        self.flags = flags
        let controller = DiscoverViewController()
        super.init(viewController: controller)
        controller.title = MainTab.discover.title
        controller.tabBarItem = MainTab.discover.tabBarItem
        let presenter = DiscoverPresenter(wireframe: self, flags: flags())
        presenter.view = controller
        controller.presenter = presenter
    }
}

extension DiscoverWireframe: DiscoverWireframeInterface {
    func show(_ feature: DiscoverFeature) {
        let activeFlags = flags()
        switch feature {
        case .kanjiThemes:
            let browse = KanjiBrowseWireframe(lookUp: { [weak self] text in
                self?.routeToDictionarySearch(text)
            }, popsToRootOnLookUp: false)
            navigationController?.pushWireframe(browse)
        case .loto:
            guard activeFlags.isLotoEnabled else { return }
            navigationController?.pushWireframe(LotoWireframe())
        case .levels:
            navigationController?.pushWireframe(HomeWireframe())
        case .magazine:
            navigationController?.pushWireframe(MagazineWireframe(interactor: MagazineInteractor(flags: flags), flags: flags))
        case .scenarios:
            navigationController?.pushWireframe(ScenarioListWireframe())
        }
    }

    func showMagazineArticle(slug: String, day: MagazineDay?) {
        navigationController?.pushWireframe(MagazineArticleWireframe(slug: slug, day: day, interactor: MagazineInteractor(flags: flags)))
    }

    func showTravelScenario(_ scenario: ScenarioSummary, in catalogue: [ScenarioSummary]) {
        navigationController?.pushWireframe(ScenarioPlayWireframe(summary: scenario, ordered: catalogue, interactor: ScenarioInteractor()),
                                           animated: !UIAccessibility.isReduceMotionEnabled)
    }

    /// Switches to the Dictionary tab and searches for selected text without tearing down the Discover stack.
    private func routeToDictionarySearch(_ text: String) {
        guard let tabs = viewController.tabBarController,
              let controllers = tabs.viewControllers,
              controllers.indices.contains(MainTab.dictionary.rawValue) else { return }
        tabs.selectedIndex = MainTab.dictionary.rawValue
        let target = controllers[MainTab.dictionary.rawValue]
        let nav = target as? UINavigationController
        if nav?.presentedViewController != nil {
            nav?.dismiss(animated: false)
        }
        nav?.popToRootViewController(animated: false)
        let root = nav?.viewControllers.first ?? target
        if let dictionary = root as? DictionaryViewController {
            dictionary.loadViewIfNeeded()
            dictionary.presenter.beginSearch(text)
        }
    }
}
