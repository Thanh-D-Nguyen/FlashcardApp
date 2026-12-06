//
//  SettingWireframe.swift
//  FlashcardApp
//
//  Created by タイン・グエン on 2023/02/19.
//

import UIKit
import RxSwift
import SafariServices

protocol SettingWireframeInterface: AnyObject {
    func showLogoutConfirmation(onConfirm: @escaping () -> Void)
    func showUnsyncedLogoutConfirmation(pendingCount: Int, onConfirm: @escaping () -> Void)
    func showDeleteAccountConfirmation(onConfirm: @escaping () -> Void)
    func requestAppleReauthentication() -> Single<AppleIDTokenProof>
    func showDeletionCancelledNotice(message: String)
    func navigateToWelcome()
    func showLogoutNotice(message: String, onDismiss: @escaping () -> Void)
    func showAccountDeletedNotice(message: String, onDismiss: @escaping () -> Void)
    func showError(message: String)
    func showNotificationDeniedAlert()
    func reloadInterfaceForLanguage()
    func openSystemSettings()
    func showPrivacyPolicy()
    func showTermsOfService()
    func showContactSupport()
    func showAbout()
    /// Asking for and downloading a copy of the account's data (signed in only).
    func showDataExport()
    /// View and unblock authors previously blocked by this account (signed in only).
    func showBlockedAuthors()
    /// Opens the Kiokoto Pro subscription paywall.
    func showPaywall()
}

extension SettingWireframeInterface {
    func showUnsyncedLogoutConfirmation(pendingCount: Int, onConfirm: @escaping () -> Void) {
        showLogoutConfirmation(onConfirm: onConfirm)
    }
    func requestAppleReauthentication() -> Single<AppleIDTokenProof> {
        .error(AppleSignInError.failed)
    }
    func showDeletionCancelledNotice(message: String) {
        showError(message: message)
    }
    func showBlockedAuthors() {}
    func showPaywall() {}
}

final class SettingWireframe: BaseWireframe<SettingViewController> {

    private let storyboard = UIStoryboard(name: "Setting", bundle: nil)
    private let appleTokens: AppleIDTokenProviding

    init(appleTokens: AppleIDTokenProviding = AppleIDTokenProvider()) {
        self.appleTokens = appleTokens
        let moduleViewController = storyboard.instantiateViewController(ofType: SettingViewController.self)
        super.init(viewController: moduleViewController)
        moduleViewController.title = MainTab.settings.title
        moduleViewController.tabBarItem = MainTab.settings.tabBarItem

        let interactor = SettingInteractor(
            preferences: UserDefaultsPreferences.shared
        )
        let presenter = SettingPresenter(interactor: interactor, wireframe: self)
        moduleViewController.presenter = presenter
    }
}

extension SettingWireframe: SettingWireframeInterface {

    func showError(message: String) {
        showAlert(
            with: NSLocalizedString("Error", comment: ""),
            message: message
        )
    }

    func showLogoutConfirmation(onConfirm: @escaping () -> Void) {
        let confirmAction = UIAlertAction(
            title: NSLocalizedString("Log Out", comment: ""),
            style: .destructive
        ) { _ in
            onConfirm()
        }
        let cancelAction = UIAlertAction(
            title: NSLocalizedString("Cancel", comment: ""),
            style: .cancel
        )
        showAlert(
            with: NSLocalizedString("Log Out", comment: ""),
            message: NSLocalizedString("Are you sure you want to log out?", comment: ""),
            actions: [confirmAction, cancelAction]
        )
    }

    func showUnsyncedLogoutConfirmation(pendingCount: Int, onConfirm: @escaping () -> Void) {
        let confirmAction = UIAlertAction(
            title: NSLocalizedString("Log Out", comment: ""),
            style: .destructive
        ) { _ in
            onConfirm()
        }
        let cancelAction = UIAlertAction(
            title: NSLocalizedString("Cancel", comment: ""),
            style: .cancel
        )
        let message = String(
            format: NSLocalizedString("You have %lld unsynced changes because you are offline. If you log out now, they will stay safely on this device and sync automatically when you sign in to this account again.",
                                      comment: "Logout warning when offline outbox has pending changes"),
            pendingCount
        )
        showAlert(
            with: NSLocalizedString("Unsynced changes", comment: "Logout warning title when offline changes are pending"),
            message: message,
            actions: [confirmAction, cancelAction]
        )
    }

    func showDeleteAccountConfirmation(onConfirm: @escaping () -> Void) {
        let confirm = UIAlertAction(title: NSLocalizedString("Delete Account", comment: ""), style: .destructive) { _ in
            onConfirm()
        }
        let cancel = UIAlertAction(title: NSLocalizedString("Cancel", comment: ""), style: .cancel)
        showAlert(
            with: NSLocalizedString("Delete Account", comment: ""),
            message: NSLocalizedString("Permanently delete your account? Decks and progress tied to this account will be removed from this device. This cannot be undone.", comment: "Account deletion warning"),
            actions: [confirm, cancel]
        )
    }

    func requestAppleReauthentication() -> Single<AppleIDTokenProof> {
        appleTokens.idToken(presenting: viewController)
    }

    func showDeletionCancelledNotice(message: String) {
        showAlert(
            with: NSLocalizedString("Account Not Deleted", comment: "Alert title when Apple re-authentication is cancelled during account deletion"),
            message: message
        )
    }

    func showLogoutNotice(message: String, onDismiss: @escaping () -> Void) {
        let okAction = UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .default) { _ in onDismiss() }
        showAlert(with: NSLocalizedString("Log Out", comment: ""), message: message, actions: [okAction])
    }

    func showAccountDeletedNotice(message: String, onDismiss: @escaping () -> Void) {
        let okAction = UIAlertAction(title: NSLocalizedString("OK", comment: ""), style: .default) { _ in onDismiss() }
        showAlert(with: NSLocalizedString("Account Deleted", comment: ""), message: message, actions: [okAction])
    }

    func showNotificationDeniedAlert() {
        let settingsAction = UIAlertAction(
            title: NSLocalizedString("Open Settings", comment: ""),
            style: .default
        ) { [weak self] _ in
            self?.openSystemSettings()
        }
        let cancelAction = UIAlertAction(
            title: NSLocalizedString("Cancel", comment: ""),
            style: .cancel
        )
        showAlert(
            with: NSLocalizedString("Notifications Are Off", comment: ""),
            message: NSLocalizedString("Turn on notifications in System Settings to receive study reminders.", comment: ""),
            actions: [settingsAction, cancelAction]
        )
    }

    func reloadInterfaceForLanguage() {
        // Screens keep the strings they were built with, so the tab interface is rebuilt in the new language.
        // The Settings tab stays selected, since the user is there. Deferred so the picker's menu can finish first.
        let appRoot = navigationController?.navigationController ?? navigationController
        DispatchQueue.main.async {
            appRoot?.setRootWireframe(MainWireframe(selectedTab: .settings), animated: false)
        }
    }

    func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    func showPrivacyPolicy() {
        openPublicPage("privacy")
    }

    func showTermsOfService() {
        let terms = ContentTermsViewController(onServiceTerms: { [weak self] in
            self?.openPublicPage("terms")
        })
        navigationController?.pushViewController(terms, animated: true)
    }

    func showContactSupport() {
        let address = "support@kiokoto.com"
        let copy = UIAlertAction(title: NSLocalizedString("Copy email address", comment: ""), style: .default) { _ in
            UIPasteboard.general.string = address
        }
        let feedback = UIAlertAction(title: NSLocalizedString("Send website feedback", comment: ""), style: .default) { [weak self] _ in
            self?.openPublicPage("feedback")
        }
        let cancel = UIAlertAction(title: NSLocalizedString("Cancel", comment: ""), style: .cancel)
        showAlert(with: NSLocalizedString("Contact", comment: ""), message: address, actions: [copy, feedback, cancel])
    }

    private func openPublicPage(_ page: String) {
        // Legal and support pages are public on the website, including when the app uses a local API.
        guard let site = URL(string: "https://kiokoto.com") else { return }
        let url = site.appendingPathComponent(AppLanguage.current.rawValue).appendingPathComponent(page)
        let safari = SFSafariViewController(url: url)
        (navigationController?.visibleViewController ?? viewController).present(safari, animated: true)
    }

    func showDataExport() {
        navigationController?.pushViewController(DataExportViewController.make(), animated: true)
    }

    func showBlockedAuthors() {
        navigationController?.pushViewController(BlockedAuthorsViewController.make(), animated: true)
    }

    func showPaywall() {
        PaywallWireframe.present(from: navigationController ?? viewController, context: .settings)
    }

    func showAbout() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        let message = String(format: NSLocalizedString("Version %1$@ (%2$@)", comment: ""), version, build)
        showAlert(
            with: NSLocalizedString("About Flashcard", comment: ""),
            message: message
        )
    }

    func navigateToWelcome() {
        // Settings sits in its own navigation controller inside the tab bar; the login screen replaces the
        // app-level root (which hosts the tab bar), exactly as before the tab got its own navigation stack.
        let appRoot = navigationController?.navigationController ?? navigationController
        appRoot?.setRootWireframe(MailLoginWireframe())
    }
}
