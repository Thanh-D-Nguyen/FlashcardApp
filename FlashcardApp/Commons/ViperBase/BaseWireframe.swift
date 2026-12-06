//
//  BaseWireframe.swift
//  SnackOverflowApp
//
//  Created by タイン・グエン on 2023/01/09.
//

import UIKit

protocol WireframeInterface: AnyObject {
    func showAlert(with title: String?, message: String?)
    func back()
    func close()
}

class BaseWireframe<ViewController> where ViewController: BaseVC {
    
    private unowned var _viewController: ViewController
    
    // We need it in order to retain the view controller reference upon first access
    private var temporaryStoredViewController: ViewController?
    
    init(viewController: ViewController) {
        temporaryStoredViewController = viewController
        _viewController = viewController
    }
    
}

extension BaseWireframe: WireframeInterface {
    func showAlert(with title: String?, message: String?) {
        let okAction = UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .default, handler: nil)
        showAlert(with: title, message: message, actions: [okAction])
    }
    
    func showAlert(with title: String?, message: String?, actions: [UIAlertAction]) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        actions.forEach { alert.addAction($0) }
        if navigationController != nil {
            navigationController?.present(alert, animated: true)
        } else {
            viewController.present(alert, animated: true, completion: nil)
        }
    }

    func presentActionSheet(title: String?, message: String? = nil, actions: [UIAlertAction]) {
        let sheet = UIAlertController(title: title, message: message, preferredStyle: .actionSheet)
        actions.forEach { sheet.addAction($0) }
        sheet.addAction(UIAlertAction(title: NSLocalizedString("Cancel", comment: ""), style: .cancel))
        if viewController.traitCollection.userInterfaceIdiom == .pad {
            sheet.popoverPresentationController?.sourceView = viewController.view
            sheet.popoverPresentationController?.sourceRect = CGRect(x: viewController.view.bounds.midX, y: viewController.view.bounds.midY, width: 0, height: 0)
        }
        viewController.present(sheet, animated: true)
    }
    
    func back() {
        navigationController?.popViewController(animated: true)
    }
    
    func close() {
        viewController.dismiss(animated: true)
    }

    /// Dismisses a presented module and passes its result to `completion` once the transition completes.
    func dismissAndFinish<Result>(with value: Result, completion: @escaping (Result) -> Void) {
        viewController.presentingViewController?.dismiss(animated: true) { completion(value) }
    }

    func presentSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

extension BaseWireframe {
    
    var viewController: ViewController {
        defer { temporaryStoredViewController = nil }
        return _viewController
    }
    
    var navigationController: UINavigationController? {
        return viewController.navigationController
    }
    
    var tabbarController: UITabBarController? {
        return viewController.tabBarController
    }
    
}

extension UINavigationController {
    
    func pushWireframe<ViewController>(_ wireframe: BaseWireframe<ViewController>, animated: Bool = true) {
        pushViewController(wireframe.viewController, animated: animated)
    }
    
    func setRootWireframe<ViewController>(_ wireframe: BaseWireframe<ViewController>, animated: Bool = true) {
        setViewControllers([wireframe.viewController], animated: animated)
    }
    
}
