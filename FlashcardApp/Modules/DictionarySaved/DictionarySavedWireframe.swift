import UIKit

protocol DictionarySavedWireframeInterface: AnyObject {
    func showEntry(_ item: DictionaryItem)
    func showSignIn(onFinish: @escaping () -> Void)
}

final class DictionarySavedWireframe: BaseWireframe<DictionarySavedViewController> {
    private let lookUp: (String) -> Void

    init(lookUp: @escaping (String) -> Void, interactor: DictionarySavedInteractorInterface = DictionarySavedInteractor()) {
        self.lookUp = lookUp
        let controller = DictionarySavedViewController()
        super.init(viewController: controller)
        controller.presenter = DictionarySavedPresenter(interactor: interactor, wireframe: self)
    }
}

extension DictionarySavedWireframe: DictionarySavedWireframeInterface {
    func showEntry(_ item: DictionaryItem) {
        navigationController?.pushWireframe(DictionaryEntryWireframe(item: item, lookUp: lookUp))
    }

    func showSignIn(onFinish: @escaping () -> Void) {
        MailLoginWireframe.present(from: viewController, onFinish: onFinish)
    }
}
