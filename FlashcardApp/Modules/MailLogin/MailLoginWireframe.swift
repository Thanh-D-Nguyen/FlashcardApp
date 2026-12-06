//
//  MailLoginWireframe.swift
//  SnackOverflowApp
//
//  Created by タイン・グエン on 2023/01/14.
//  Copyright (c) 2023 ___ORGANIZATIONNAME___. All rights reserved.
//
//

import UIKit

protocol MailLoginWireframeInterface: AnyObject {
    /// The screen Google's account sheet is presented over.
    var presentingViewController: UIViewController { get }
    func showMain()
    func showGuestMergeConfirmation(deckCount: Int, accountLabel: String,
                                    onMerge: @escaping () -> Void, onKeepSeparate: @escaping () -> Void)
}

extension MailLoginWireframeInterface {
    func showGuestMergeConfirmation(deckCount: Int, accountLabel: String,
                                    onMerge: @escaping () -> Void, onKeepSeparate: @escaping () -> Void) {
        onKeepSeparate()
    }
}

final class MailLoginWireframe: BaseWireframe<MailLoginViewController> {
    /// Set when the screen is presented over another one (a feature that needs an account): leaving it then dismisses it
    /// and tells the caller, instead of replacing the app's root with the main tabs.
    private let onFinish: (() -> Void)?

    // MARK: - Module setup -
    init(onFinish: (() -> Void)? = nil) {
        self.onFinish = onFinish
        let moduleViewController = MailLoginViewController()
        super.init(viewController: moduleViewController)
        let interactor = MailLoginInteractor()
        let presenter = MailLoginPresenter(interactor: interactor, wireframe: self)
        moduleViewController.presenter = presenter
    }

    /// Presents the login screen full-screen over `presenter` and runs `onFinish` after it dismisses.
    static func present(from presenter: UIViewController, onFinish: @escaping () -> Void) {
        let login = MailLoginWireframe(onFinish: onFinish)
        // Read once: the wireframe hands out its only strong reference to the controller on first access.
        let loginController = login.viewController
        loginController.modalPresentationStyle = .fullScreen
        presenter.present(loginController, animated: true)
    }
}

// MARK: - Extensions -
extension MailLoginWireframe: MailLoginWireframeInterface {
    var presentingViewController: UIViewController { viewController }

    func showMain() {
        if let onFinish {
            viewController.dismiss(animated: true) { onFinish() }
            return
        }
        navigationController?.setRootWireframe(MainWireframe())
    }

    func showGuestMergeConfirmation(deckCount: Int, accountLabel: String,
                                    onMerge: @escaping () -> Void, onKeepSeparate: @escaping () -> Void) {
        let message: String
        if deckCount > 0 {
            message = String(
                format: NSLocalizedString("This device has %1$lld offline decks created while signed out. Merge them into %2$@ or keep them separate?",
                                          comment: "Guest merge prompt when switching accounts"),
                deckCount, accountLabel)
        } else {
            message = String(
                format: NSLocalizedString("This device has offline study progress created while signed out. Merge it into %@ or keep it separate?",
                                          comment: "Guest merge prompt when only progress exists"),
                accountLabel)
        }
        let mergeAction = UIAlertAction(title: NSLocalizedString("Merge", comment: "Guest merge prompt confirm"), style: .default) { _ in onMerge() }
        let keepAction = UIAlertAction(title: NSLocalizedString("Keep separate", comment: "Guest merge prompt decline"), style: .cancel) { _ in onKeepSeparate() }
        showAlert(with: NSLocalizedString("Merge offline decks?", comment: "Guest merge prompt title"),
                  message: message, actions: [mergeAction, keepAction])
    }
}
