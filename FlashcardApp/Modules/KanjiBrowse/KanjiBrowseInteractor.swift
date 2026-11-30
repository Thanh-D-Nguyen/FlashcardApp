import Foundation
import RxSwift

protocol KanjiBrowseInteractorInterface: AnyObject {
    /// All theme groups with their cards, in the backend's day order.
    func groups() -> Single<[KanjiThemeGroup]>
}

final class KanjiBrowseInteractor: KanjiBrowseInteractorInterface {
    private let api: BJTDictionaryAPIInterface

    init(api: BJTDictionaryAPIInterface = BJTDictionaryAPI.shared) {
        self.api = api
    }

    func groups() -> Single<[KanjiThemeGroup]> {
        api.kanjiGroups().map { $0.map(KanjiThemeGroup.init) }
    }
}
