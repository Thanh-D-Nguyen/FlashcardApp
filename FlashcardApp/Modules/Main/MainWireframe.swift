//
//  MainWireframe.swift
//  SnackOverflowApp
//
//  Created by タイン・グエン on 2023/01/14.
//  Copyright (c) 2023 ___ORGANIZATIONNAME___. All rights reserved.
//
//

import UIKit

protocol MainWireframeInterface: AnyObject {
    
}

final class MainWireframe: BaseWireframe<MainViewController> {

    private let storyboard = UIStoryboard(name: "Main", bundle: nil)

    init(selectedTab: MainTab = .today) {
        let moduleViewController = storyboard.instantiateViewController(ofType: MainViewController.self)
        super.init(viewController: moduleViewController)
        let interactor = MainInteractor()
        let presenter = MainPresenter(interactor: interactor, wireframe: self, selectedTab: selectedTab)
        moduleViewController.presenter = presenter
    }

    static func open(_ link: StudyDeepLink, in tabs: MainTabbarController) {
        let tab: MainTab
        switch link {
        case .reviewDue: tab = .today
        case .dictionarySearch: tab = .dictionary
        }
        guard let navigation = tabs.viewControllers?[tab.rawValue] as? UINavigationController,
              let root = navigation.viewControllers.first else { return }
        navigation.popToRootViewController(animated: false)
        tabs.selectedIndex = tab.rawValue
        root.loadViewIfNeeded()

        switch link {
        case .reviewDue:
            (root as? TodayViewController)?.presenter.startDueReview()
        case .dictionarySearch(let query):
            if let query { (root as? DictionaryViewController)?.presenter.beginSearch(query) }
        }
    }

}

extension MainWireframe: MainWireframeInterface {
}
