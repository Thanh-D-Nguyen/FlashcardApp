import UIKit

protocol KanjiBrowseWireframeInterface: AnyObject {
    func showEntry(_ item: DictionaryItem)
    func showCard(_ card: KanjiCardItem)
}

extension KanjiBrowseWireframeInterface {
    func showCard(_ card: KanjiCardItem) { showEntry(card.dictionaryItem) }
}

final class KanjiBrowseWireframe: BaseWireframe<KanjiBrowseViewController> {
    private let lookUp: (String) -> Void
    private let popsToRootOnLookUp: Bool

    init(lookUp: @escaping (String) -> Void,
         popsToRootOnLookUp: Bool = true,
         interactor: KanjiBrowseInteractorInterface = KanjiBrowseInteractor()) {
        self.lookUp = lookUp
        self.popsToRootOnLookUp = popsToRootOnLookUp
        let controller = KanjiBrowseViewController()
        super.init(viewController: controller)
        controller.title = NSLocalizedString("Kanji by theme", comment: "")
        controller.presenter = KanjiBrowsePresenter(interactor: interactor, wireframe: self)
    }
}

extension KanjiBrowseWireframe: KanjiBrowseWireframeInterface {
    func showEntry(_ item: DictionaryItem) {
        navigationController?.pushWireframe(DictionaryEntryWireframe(item: item, lookUp: lookUp, popsToRootOnLookUp: popsToRootOnLookUp))
    }

    func showCard(_ card: KanjiCardItem) {
        navigationController?.pushWireframe(
            DictionaryEntryWireframe(item: card.dictionaryItem, kanjiPoster: KanjiPosterContext(card),
                                     lookUp: lookUp, popsToRootOnLookUp: popsToRootOnLookUp)
        )
    }
}
