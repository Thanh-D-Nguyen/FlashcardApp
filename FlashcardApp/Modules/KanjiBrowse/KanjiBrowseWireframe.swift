import UIKit

protocol KanjiBrowseWireframeInterface: AnyObject {
    func showEntry(_ item: DictionaryItem)
}

final class KanjiBrowseWireframe: BaseWireframe<KanjiBrowseViewController> {
    private let lookUp: (String) -> Void

    init(lookUp: @escaping (String) -> Void, interactor: KanjiBrowseInteractorInterface = KanjiBrowseInteractor()) {
        self.lookUp = lookUp
        let controller = KanjiBrowseViewController()
        super.init(viewController: controller)
        controller.title = NSLocalizedString("Kanji by theme", comment: "")
        controller.presenter = KanjiBrowsePresenter(interactor: interactor, wireframe: self)
    }
}

extension KanjiBrowseWireframe: KanjiBrowseWireframeInterface {
    func showEntry(_ item: DictionaryItem) {
        navigationController?.pushWireframe(DictionaryEntryWireframe(item: item, lookUp: lookUp))
    }
}
