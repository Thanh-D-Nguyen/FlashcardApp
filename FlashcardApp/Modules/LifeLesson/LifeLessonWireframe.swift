import UIKit

protocol LifeLessonWireframeInterface: AnyObject {
    /// Existing decks, plus the "Learn from Life" deck as a new one when it does not exist yet.
    func showDeckChooser(_ choices: [TodayDeckChoice], lifeDeckExists: Bool, selected: LifeSaveTarget, onSelect: @escaping (LifeSaveTarget) -> Void)
    func showStudy(deckId: String, cardIDs: [String])
    /// The data source's own page: the attribution link its licence asks for.
    func openSource(_ url: URL)
    /// Back to Today.
    func finish()
}

final class LifeLessonWireframe: BaseWireframe<LifeLessonViewController> {
    init(cityID: String, lesson: LifeLesson?, interactor: LifeLessonInteractorInterface = LifeLessonInteractor(),
         onPracticeCompleted: (() -> Void)? = nil) {
        let controller = LifeLessonViewController()
        controller.hidesBottomBarWhenPushed = true
        super.init(viewController: controller)
        let presenter = LifeLessonPresenter(cityID: cityID, lesson: lesson, interactor: interactor, wireframe: self,
                                            onPracticeCompleted: onPracticeCompleted)
        presenter.view = controller
        controller.presenter = presenter
    }
}

extension LifeLessonWireframe: LifeLessonWireframeInterface {
    func showDeckChooser(_ choices: [TodayDeckChoice], lifeDeckExists: Bool, selected: LifeSaveTarget, onSelect: @escaping (LifeSaveTarget) -> Void) {
        let selectedID: String? = {
            switch selected {
            case .existing(let id): return id
            case .newLifeDeck: return lifeDeckExists ? LifeLessonInteractor.lifeDeckID : nil
            }
        }()
        var actions: [UIAlertAction] = []
        if !lifeDeckExists {
            let mark = selected == .newLifeDeck ? "✓ " : ""
            actions.append(UIAlertAction(title: mark + NSLocalizedString("Learn from Life (new deck)", comment: ""), style: .default) { _ in onSelect(.newLifeDeck) })
        }
        for choice in choices {
            let cards = String.localizedStringWithFormat(NSLocalizedString("%lld cards", comment: ""), choice.cardCount)
            let mark = choice.id == selectedID ? "✓ " : ""
            actions.append(UIAlertAction(title: "\(mark)\(choice.name) · \(cards)", style: .default) { _ in onSelect(.existing(deckID: choice.id)) })
        }
        presentActionSheet(title: NSLocalizedString("Save words to", comment: "Deck chooser title"), actions: actions)
    }

    func showStudy(deckId: String, cardIDs: [String]) {
        navigationController?.pushWireframe(CardStudyWireframe(deckId: deckId, cardIDs: cardIDs))
    }

    func openSource(_ url: URL) {
        guard url.scheme == "https" else { return }
        UIApplication.shared.open(url)
    }

    func finish() {
        navigationController?.popToRootViewController(animated: true)
    }
}
