//
//  MainTabbarController.swift
//  SnackOverflowApp
//
//  Created by タイン・グエン on 2023/01/14.
//

import UIKit

class MainTabbarController: UITabBarController, UITabBarControllerDelegate {
    override var childForStatusBarStyle: UIViewController? {
        self.viewControllers?[self.selectedIndex]
    }

    // The behavior is one property of the shared controller, so it follows the selected tab.
    override var selectedIndex: Int {
        didSet { applyMinimizeBehavior() }
    }

    override var selectedViewController: UIViewController? {
        didSet { applyMinimizeBehavior() }
    }

    private func applyMinimizeBehavior() {
        let behavior: UITabBarController.MinimizeBehavior
        switch MainTab(rawValue: selectedIndex) {
        case .dictionary, .cards, .discover: behavior = .onScrollDown
        case .today, .settings, .none: behavior = .never
        }
        if tabBarMinimizeBehavior != behavior { tabBarMinimizeBehavior = behavior }
    }

    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        applyMinimizeBehavior()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Design.Color.background
        delegate = self
        applyMinimizeBehavior()
    }
}
