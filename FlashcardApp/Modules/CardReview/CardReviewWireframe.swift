import UIKit

protocol CardReviewWireframeInterface: AnyObject {
    func leave()
    func returnToToday()
}

extension CardReviewWireframeInterface {
    func returnToToday() { leave() }
}

final class CardReviewWireframe: BaseWireframe<CardReviewViewController> {

    init(initialCards: [DueCard]?) {
        let controller = CardReviewViewController()
        super.init(viewController: controller)
        controller.hidesBottomBarWhenPushed = true
        let presenter = CardReviewPresenter(initialCards: initialCards, interactor: CardLibraryServerInteractor(), wireframe: self,
                                            widgetInvitation: StudyWidgetInvitation())
        presenter.view = controller
        controller.presenter = presenter
    }
}

extension CardReviewWireframe: CardReviewWireframeInterface {
    func returnToToday() { TodayWireframe.returnToToday(from: viewController) }

    func leave() {
        navigationController?.popViewController(animated: !UIAccessibility.isReduceMotionEnabled)
    }
}
