import UIKit

protocol MagazineWireframeInterface: AnyObject {
    func showArticle(slug: String, day: MagazineDay?)
}

/// The article list. It is pushed from Discover, so it has no tab bar item of its own.
final class MagazineWireframe: BaseWireframe<MagazineViewController> {
    private let flags: () -> FeatureFlags

    init(interactor: MagazineInteractorInterface? = nil, flags: @escaping () -> FeatureFlags = { FeatureFlags.current }) {
        self.flags = flags
        let controller = MagazineViewController()
        super.init(viewController: controller)
        controller.title = NSLocalizedString("Magazine", comment: "Name of the daily reading feed")
        let resolvedInteractor = interactor ?? MagazineInteractor(flags: flags)
        let presenter = MagazinePresenter(interactor: resolvedInteractor, wireframe: self, flags: flags)
        presenter.view = controller
        controller.presenter = presenter
    }
}

extension MagazineWireframe: MagazineWireframeInterface {
    func showArticle(slug: String, day: MagazineDay?) {
        navigationController?.pushWireframe(MagazineArticleWireframe(slug: slug, day: day, interactor: MagazineInteractor(flags: flags)))
    }
}
