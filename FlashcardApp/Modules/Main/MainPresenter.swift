//
//  MainPresenter.swift
//  SnackOverflowApp
//
//  Created by タイン・グエン on 2023/01/14.
//  Copyright (c) 2023 ___ORGANIZATIONNAME___. All rights reserved.
//
//

import UIKit
import RxRelay
import RxSwift

protocol MainPresenterInterface: AnyObject {
    
    var createdTabbarControllerRelay: PublishRelay<MainTabbarController> { get }
    func viewDidLoad()
}

/// Tabs in the order `createTabbar` adds them.
enum MainTab: Int {
    case today
    case dictionary
    case cards
    case discover
    case settings

    var title: String {
        switch self {
        case .today:
            return NSLocalizedString("Today", comment: "Tab and screen title")
        case .dictionary:
            return NSLocalizedString("Dictionary", comment: "")
        case .cards:
            return NSLocalizedString("Cards", comment: "")
        case .discover:
            return NSLocalizedString("Discover", comment: "Tab and screen title")
        case .settings:
            return NSLocalizedString("Settings", comment: "")
        }
    }

    var image: UIImage? {
        switch self {
        case .today:
            return UIImage(systemName: "sun.max")
        case .dictionary:
            return UIImage(systemName: "character.book.closed")
        case .cards:
            return UIImage(systemName: "rectangle.stack")
        case .discover:
            return UIImage(systemName: "safari")
        case .settings:
            return UIImage(systemName: "gearshape")
        }
    }

    /// Filled variant used for the selected tab.
    var selectedImage: UIImage? {
        switch self {
        case .today:
            return UIImage(systemName: "sun.max.fill")
        case .dictionary:
            return UIImage(systemName: "character.book.closed.fill")
        case .cards:
            return UIImage(systemName: "rectangle.stack.fill")
        case .discover:
            return UIImage(systemName: "safari.fill")
        case .settings:
            return UIImage(systemName: "gearshape.fill")
        }
    }

    /// Preserves the legacy `tab_levels` identifier on the Today tab for existing UI tests.
    var accessibilityIdentifier: String {
        switch self {
        case .today: return "tab_levels"
        case .dictionary: return "tab_dictionary"
        case .cards: return "tab_cards"
        case .discover: return "tab_discover"
        case .settings: return "tab_settings"
        }
    }

    var tabBarItem: UITabBarItem {
        let item = UITabBarItem(title: title, image: image, selectedImage: selectedImage)
        item.tag = rawValue
        item.accessibilityIdentifier = accessibilityIdentifier
        return item
    }
}

final class MainPresenter {

    private let selectedTab: MainTab

    let createdTabbarControllerRelay = PublishRelay<MainTabbarController>()

    init(selectedTab: MainTab = .today) {
        self.selectedTab = selectedTab
    }
}

extension MainPresenter: MainPresenterInterface {
    
    func viewDidLoad() {
        let tabbarController = createTabbar()
        createdTabbarControllerRelay.accept(tabbarController)
    }
    
    private func createTabbar() -> MainTabbarController {
        let tabbarController = MainTabbarController()
        // The first tab is Today; the levels are reached from it ("Study by level") and keep their own screen and identifiers.
        let today = TodayWireframe()
        let todayNav = BaseNavigationController(rootViewController: today.viewController)
        let card = CardWireframe()
        let cardNav = BaseNavigationController(rootViewController: card.viewController)
        let discover = DiscoverWireframe()
        let discoverNav = BaseNavigationController(rootViewController: discover.viewController)
        let dictionary = DictionaryWireframe()
        let dictionaryNav = BaseNavigationController(rootViewController: dictionary.viewController)
        let setting = SettingWireframe()
        let settingNav = BaseNavigationController(rootViewController: setting.viewController)
        let viewControllers = [todayNav, dictionaryNav, cardNav, discoverNav, settingNav]
        tabbarController.viewControllers = viewControllers
        tabbarController.selectedIndex = selectedTab.rawValue
        #if DEBUG
        // `-InitialTab <0…4>` opens a tab at launch, for screenshots and UI tests of a single screen.
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-InitialTab"), index + 1 < arguments.count, let tab = Int(arguments[index + 1]),
           viewControllers.indices.contains(tab) {
            tabbarController.selectedIndex = tab
        }
        #endif
        return tabbarController
    }
}
