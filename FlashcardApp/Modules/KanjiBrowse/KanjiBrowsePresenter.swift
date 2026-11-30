import Foundation
import RxRelay
import RxSwift

enum KanjiBrowseState: Equatable {
    case loading
    case loaded([KanjiThemeGroup])
    case empty
    case error(String)
}

protocol KanjiBrowsePresenterInterface: AnyObject {
    var state: BehaviorRelay<KanjiBrowseState> { get }
    func viewDidLoad()
    func retry()
    func select(_ card: KanjiCardItem)
}

final class KanjiBrowsePresenter: KanjiBrowsePresenterInterface {
    let state = BehaviorRelay<KanjiBrowseState>(value: .loading)

    private let interactor: KanjiBrowseInteractorInterface
    private let wireframe: KanjiBrowseWireframeInterface
    private var loadBag = DisposeBag()
    private var hasLoaded = false

    init(interactor: KanjiBrowseInteractorInterface, wireframe: KanjiBrowseWireframeInterface) {
        self.interactor = interactor
        self.wireframe = wireframe
    }

    func viewDidLoad() {
        guard !hasLoaded else { return }
        load()
    }

    func retry() { load() }

    func select(_ card: KanjiCardItem) {
        wireframe.showEntry(card.dictionaryItem)
    }

    private func load() {
        loadBag = DisposeBag()
        state.accept(.loading)
        interactor.groups()
            .observe(on: MainScheduler.instance)
            .subscribe(onSuccess: { [weak self] groups in
                guard let self else { return }
                self.hasLoaded = true
                self.state.accept(groups.isEmpty ? .empty : .loaded(groups))
            }, onFailure: { [weak self] error in
                self?.state.accept(.error(DictionaryPresenter.message(for: error)))
            })
            .disposed(by: loadBag)
    }
}
