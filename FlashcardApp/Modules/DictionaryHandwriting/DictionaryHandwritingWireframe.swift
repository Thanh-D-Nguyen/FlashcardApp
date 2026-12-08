import UIKit

protocol DictionaryHandwritingWireframeInterface: AnyObject {
    func showPaywall(context: PaywallContext)
    /// Closes the sheet and runs the search for `text`.
    func finish(lookingUp text: String)
    func close()
}

extension DictionaryHandwritingWireframeInterface {
    func showPaywall(context: PaywallContext) {}
}

final class DictionaryHandwritingWireframe: BaseWireframe<DictionaryHandwritingViewController> {
    private let onLookUp: (String) -> Void

    init(onLookUp: @escaping (String) -> Void,
         interactor: DictionaryHandwritingInteractorInterface = DictionaryHandwritingInteractor()) {
        self.onLookUp = onLookUp
        let controller = DictionaryHandwritingViewController()
        super.init(viewController: controller)
        controller.presenter = DictionaryHandwritingPresenter(interactor: interactor, wireframe: self)
    }
}

extension DictionaryHandwritingWireframe: DictionaryHandwritingWireframeInterface {
    func showPaywall(context: PaywallContext) {
        PaywallWireframe.present(from: viewController, context: context)
    }

    func finish(lookingUp text: String) {
        dismissAndFinish(with: text, completion: onLookUp)
    }
}
