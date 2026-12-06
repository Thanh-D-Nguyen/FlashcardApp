import UIKit

protocol DiscoverWireframeInterface: AnyObject {
    func show(_ feature: DiscoverFeature)
    func showMagazineArticle(slug: String, day: MagazineDay?)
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
}
