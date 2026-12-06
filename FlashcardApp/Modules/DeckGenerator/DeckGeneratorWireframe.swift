import UIKit

final class DeckGeneratorWireframe: BaseWireframe<DeckGeneratorViewController> {
    private let onImported: (String) -> Void

    /// `onImported` runs with the local deck id after the generator has closed.
    init(interactor: DeckGeneratorInteractorInterface = DeckGeneratorInteractor(), onImported: @escaping (String) -> Void) {
        self.onImported = onImported
        let moduleViewController = DeckGeneratorViewController()
        super.init(viewController: moduleViewController)
        let presenter = DeckGeneratorPresenter(interactor: interactor, wireframe: self)
        presenter.view = moduleViewController
        moduleViewController.presenter = presenter
    }
}

extension DeckGeneratorWireframe: DeckGeneratorWireframeInterface {
    func showDeck(withId id: String) {
        let completion = onImported
        (navigationController ?? viewController).presentingViewController?.dismiss(animated: true) { completion(id) }
    }

    func showSignIn(onFinish: @escaping () -> Void) {
        MailLoginWireframe.present(from: viewController, onFinish: onFinish)
    }
}
