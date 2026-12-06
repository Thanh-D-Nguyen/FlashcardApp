import PhotosUI
import UIKit

protocol DictionaryScanWireframeInterface: AnyObject {
    func showCamera()
    func showPhotoPicker()
    /// Closes the scanner and runs the search for `text`.
    func finish(lookingUp text: String)
    func close()
    func openSystemSettings()
    func showPaywall(context: PaywallContext)
}

extension DictionaryScanWireframeInterface {
    func showPaywall(context: PaywallContext) {}
}

final class DictionaryScanWireframe: BaseWireframe<DictionaryScanViewController> {
    private let onLookUp: (String) -> Void

    init(onLookUp: @escaping (String) -> Void, interactor: DictionaryScanInteractorInterface = DictionaryScanInteractor()) {
        self.onLookUp = onLookUp
        let controller = DictionaryScanViewController()
        super.init(viewController: controller)
        controller.presenter = DictionaryScanPresenter(interactor: interactor, wireframe: self)
    }
}

extension DictionaryScanWireframe: DictionaryScanWireframeInterface {
    func showCamera() {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = viewController
        picker.accessibilityViewIsModal = true
        viewController.present(picker, animated: true)
    }

    func showPhotoPicker() {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = 1
        // The picker runs out of process: the app sees only the one photo the learner chooses, and needs no library permission.
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = viewController
        viewController.present(picker, animated: true)
    }

    func finish(lookingUp text: String) {
        dismissAndFinish(with: text, completion: onLookUp)
    }

    func openSystemSettings() {
        presentSystemSettings()
    }

    func showPaywall(context: PaywallContext) {
        PaywallWireframe.present(from: navigationController ?? viewController, context: context)
    }
}
