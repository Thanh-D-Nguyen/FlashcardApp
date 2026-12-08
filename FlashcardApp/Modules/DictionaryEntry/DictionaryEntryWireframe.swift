import UIKit

protocol DictionaryEntryWireframeInterface: AnyObject {
    /// Opens another entry on top of this one; going back returns here, and then to the search.
    func showEntry(_ item: DictionaryItem)
    func showDeckChooser(_ choices: [TodayDeckChoice], dictionaryDeckExists: Bool, onSelect: @escaping (DictionaryDeckTarget) -> Void)
    func showSignIn(onFinish: @escaping () -> Void)
    func share(_ text: String)
    /// Back to the dictionary with `text` in its search field.
    func showSearch(for text: String)
    func openSystemSettings()
}

final class DictionaryEntryWireframe: BaseWireframe<DictionaryEntryViewController> {
    private let lookUp: (String) -> Void
    private let popsToRootOnLookUp: Bool

    /// `lookUp` runs the dictionary search for a text the learner selected inside an entry.
    init(item: DictionaryItem,
         kanjiPoster: KanjiPosterContext? = nil,
         lookUp: @escaping (String) -> Void,
         popsToRootOnLookUp: Bool = true,
         interactor: DictionaryEntryInteractorInterface = DictionaryEntryInteractor()) {
        self.lookUp = lookUp
        self.popsToRootOnLookUp = popsToRootOnLookUp
        let controller = DictionaryEntryViewController()
        super.init(viewController: controller)
        let presenter = DictionaryEntryPresenter(item: item, kanjiPoster: kanjiPoster, interactor: interactor, wireframe: self)
        controller.presenter = presenter
    }
}

extension DictionaryEntryWireframe: DictionaryEntryWireframeInterface {
    func showEntry(_ item: DictionaryItem) {
        navigationController?.pushWireframe(DictionaryEntryWireframe(item: item, lookUp: lookUp, popsToRootOnLookUp: popsToRootOnLookUp))
    }

    func showDeckChooser(_ choices: [TodayDeckChoice], dictionaryDeckExists: Bool, onSelect: @escaping (DictionaryDeckTarget) -> Void) {
        Self.chooseDeck(from: viewController, choices: choices, dictionaryDeckExists: dictionaryDeckExists, onSelect: onSelect)
    }

    static func chooseDeck(from host: UIViewController, choices: [TodayDeckChoice], dictionaryDeckExists: Bool,
                           onSelect: @escaping (DictionaryDeckTarget) -> Void) {
        let sheet = UIAlertController(title: NSLocalizedString("Add for review", comment: "Deck chooser title"),
                                      message: nil, preferredStyle: .actionSheet)
        for choice in choices {
            let cards = String.localizedStringWithFormat(NSLocalizedString("%lld cards", comment: ""), choice.cardCount)
            sheet.addAction(UIAlertAction(title: "\(choice.name) · \(cards)", style: .default) { _ in onSelect(.existing(deckID: choice.id)) })
        }
        if !dictionaryDeckExists {
            sheet.addAction(UIAlertAction(title: NSLocalizedString("New deck: Saved from dictionary", comment: ""), style: .default) { _ in onSelect(.newDictionaryDeck) })
        }
        sheet.addAction(UIAlertAction(title: NSLocalizedString("Cancel", comment: ""), style: .cancel))
        if host.traitCollection.userInterfaceIdiom == .pad {
            sheet.popoverPresentationController?.sourceView = host.view
            sheet.popoverPresentationController?.sourceRect = CGRect(x: host.view.bounds.midX, y: host.view.bounds.midY, width: 0, height: 0)
        }
        host.present(sheet, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    func showSignIn(onFinish: @escaping () -> Void) {
        MailLoginWireframe.present(from: viewController, onFinish: onFinish)
    }

    func share(_ text: String) {
        let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        let host = viewController
        sheet.popoverPresentationController?.barButtonItem = host.navigationItem.rightBarButtonItems?.last
        host.present(sheet, animated: true)
    }

    func showSearch(for text: String) {
        if popsToRootOnLookUp {
            navigationController?.popToRootViewController(animated: true)
        }
        lookUp(text)
    }

    func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
