import RxSwift
import UIKit

protocol DictionarySavedWireframeInterface: AnyObject {
    func showEntry(_ item: DictionaryItem)
    func showSignIn(onFinish: @escaping () -> Void)
    func showBatch(for items: [DictionaryItem])
}

extension DictionarySavedWireframeInterface {
    func showBatch(for items: [DictionaryItem]) {}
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

    func showBatch(for items: [DictionaryItem]) {
        guard let owner = AuthSession.shared.currentUser?.id else { return }
        let entries = DictionaryEntryInteractor()
        let request = Single.zip(items.map { entries.detail(for: $0).map(DictionaryCard.init) })
            .map { $0.compactMap { $0 } }
        let batch = DictionaryBatchPresenter(load: request, canContinue: { AuthSession.shared.currentUser?.id == owner })
        navigationController?.pushViewController(DictionaryBatchViewController(presenter: batch), animated: !UIAccessibility.isReduceMotionEnabled)
    }

    func showSignIn(onFinish: @escaping () -> Void) {
        MailLoginWireframe.present(from: viewController, onFinish: onFinish)
    }
}
