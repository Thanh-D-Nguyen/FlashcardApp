import UIKit

protocol DictionaryVoiceWireframeInterface: AnyObject {
    func showPaywall(context: PaywallContext)
    func finish(lookingUp text: String)
    func close()
    func openSystemSettings()
}

extension DictionaryVoiceWireframeInterface {
    func showPaywall(context: PaywallContext) {}
}

final class DictionaryVoiceWireframe: BaseWireframe<DictionaryVoiceViewController> {
    private let onLookUp: (String) -> Void

    init(onLookUp: @escaping (String) -> Void, interactor: DictionaryVoiceInteractorInterface = DictionaryVoiceInteractor()) {
        self.onLookUp = onLookUp
        let controller = DictionaryVoiceViewController()
        super.init(viewController: controller)
        controller.presenter = DictionaryVoicePresenter(interactor: interactor, wireframe: self)
    }
}

extension DictionaryVoiceWireframe: DictionaryVoiceWireframeInterface {
    func showPaywall(context: PaywallContext) {
        PaywallWireframe.present(from: viewController, context: context)
    }

    func finish(lookingUp text: String) {
        dismissAndFinish(with: text, completion: onLookUp)
    }

    func openSystemSettings() {
        presentSystemSettings()
    }
}
