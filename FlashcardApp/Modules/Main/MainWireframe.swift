//
//  MainWireframe.swift
//  SnackOverflowApp
//
//  Created by タイン・グエン on 2023/01/14.
//  Copyright (c) 2023 ___ORGANIZATIONNAME___. All rights reserved.
//
//

import UIKit

final class MainWireframe: BaseWireframe<MainViewController> {

    private let storyboard = UIStoryboard(name: "Main", bundle: nil)

    init(selectedTab: MainTab = .today) {
        let moduleViewController = storyboard.instantiateViewController(ofType: MainViewController.self)
        super.init(viewController: moduleViewController)
        let presenter = MainPresenter(selectedTab: selectedTab)
        moduleViewController.presenter = presenter
    }

}
