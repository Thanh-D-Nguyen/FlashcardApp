//
//  MainViewController.swift
//  SnackOverflowApp
//
//  Created by タイン・グエン on 2023/01/14.
//  Copyright (c) 2023 ___ORGANIZATIONNAME___. All rights reserved.
//
//

import UIKit

final class MainViewController: BaseViewController {

    var presenter: MainPresenterInterface!
    
    @IBOutlet
    private weak var tabBarContainerView: UIView!

    // The tab controller is embedded as a child; let it decide the status bar style.
    override var childForStatusBarStyle: UIViewController? { children.first }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        subscribe()
        NotificationCenter.default.addObserver(self, selector: #selector(openPendingLink),
                                               name: DeepLinkRouter.didRequest, object: nil)
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-OpenStudyReminder") { DeepLinkRouter.shared.request(.reviewDue) }
        if let index = ProcessInfo.processInfo.arguments.firstIndex(of: "-OpenDeepLink"),
           ProcessInfo.processInfo.arguments.indices.contains(index + 1),
           let url = URL(string: ProcessInfo.processInfo.arguments[index + 1]) { DeepLinkRouter.shared.handle(url: url) }
        #endif
        presenter.viewDidLoad()
        // The database is open once the main screen exists: the widget snapshot and the reminder can read it now.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            StudySnapshotRefresher.shared.start()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        openPendingLink()
    }

    /// Acts on a link a widget, App Intent, URL or the daily reminder asked for (see `DeepLinkRouter`), once the screen can show it.
    @objc private func openPendingLink() {
        guard view.window != nil, presentedViewController == nil, DeepLinkRouter.shared.pending != nil,
              let tabs = children.compactMap({ $0 as? MainTabbarController }).first,
              let link = DeepLinkRouter.shared.consume() else { return }
        MainWireframe.open(link, in: tabs)
    }
    
    func setupUI() {
        tabBarContainerView.backgroundColor = Design.Color.background
        view.backgroundColor = Design.Color.background
    }
    
    func subscribe() {
        subscribe(presenter.createdTabbarControllerRelay) { [weak self] tabbarController in
            guard let self else { return }
            self.updateTabbarController(tabbarController)
        }
    }
    
    private func updateTabbarController(_ controller: MainTabbarController) {
        addChild(controller)
        tabBarContainerView.addSubview(controller.view)
        controller.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            tabBarContainerView.topAnchor.constraint(equalTo: controller.view.topAnchor),
            tabBarContainerView.bottomAnchor.constraint(equalTo: controller.view.bottomAnchor),
            tabBarContainerView.leadingAnchor.constraint(equalTo: controller.view.leadingAnchor),
            tabBarContainerView.trailingAnchor.constraint(equalTo: controller.view.trailingAnchor)
        ])
        controller.didMove(toParent: self)
    }
}
