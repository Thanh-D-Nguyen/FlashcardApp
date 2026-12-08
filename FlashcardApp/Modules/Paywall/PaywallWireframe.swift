import SafariServices
import StoreKit
import UIKit

final class PaywallWireframe: BaseWireframe<PaywallViewController> {
    init(context: PaywallContext = .settings,
         interactor: PaywallInteractorInterface = PaywallInteractor(), onUnlock: (() -> Void)? = nil) {
        let controller = PaywallViewController()
        super.init(viewController: controller)
        let presenter = PaywallPresenter(interactor: interactor, wireframe: self, context: context, onUnlock: onUnlock.map { callback in
            { [weak controller] in
                guard let host = controller?.navigationController,
                      let presenting = host.presentingViewController, presenting.presentedViewController === host else {
                    callback()
                    return
                }
                presenting.dismiss(animated: !UIAccessibility.isReduceMotionEnabled, completion: callback)
            }
        })
        controller.presenter = presenter
    }

    /// Presents the Kiokoto Pro paywall modally inside a navigation controller from `presentingController`.
    static func present(from presentingController: UIViewController?, context: PaywallContext = .settings, onUnlock: (() -> Void)? = nil) {
        guard let presenterHost = presentingController else { return }
        let wireframe = PaywallWireframe(context: context, onUnlock: onUnlock)
        let container = BaseNavigationController(rootViewController: wireframe.viewController)
        container.isNavigationBarHidden = false
        container.navigationBar.prefersLargeTitles = false
        container.modalPresentationStyle = .pageSheet
        let animated = !UIAccessibility.isReduceMotionEnabled
        presenterHost.present(container, animated: animated)
    }
}

extension PaywallWireframe: PaywallWireframeInterface {
    func showTermsOfService() {
        openPublicPage("terms")
    }

    func showPrivacyPolicy() {
        openPublicPage("privacy")
    }

    func showManageSubscriptions() {
        guard let scene = viewController.view.window?.windowScene else {
            if let url = URL(string: "https://apps.apple.com/account/subscriptions") {
                UIApplication.shared.open(url)
            }
            return
        }
        Task { @MainActor [weak self] in
            do {
                try await AppStore.showManageSubscriptions(in: scene)
            } catch {
                self?.showAlert(
                    with: NSLocalizedString("Error", comment: ""),
                    message: error.localizedDescription
                )
            }
        }
    }

    private func openPublicPage(_ page: String) {
        // Matches SettingWireframe: legal pages live on kiokoto.com under the active UI language.
        guard let site = URL(string: "https://kiokoto.com") else { return }
        let url = site.appendingPathComponent(AppLanguage.current.rawValue).appendingPathComponent(page)
        let safari = SFSafariViewController(url: url)
        let animated = !UIAccessibility.isReduceMotionEnabled
        (navigationController?.visibleViewController ?? viewController).present(safari, animated: animated)
    }
}
