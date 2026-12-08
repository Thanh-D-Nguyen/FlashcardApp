//
//  DictionaryWireframe.swift
//  FlashcardApp
//
//  Created by タイン・グエン on 2023/02/19.
//
//

import UIKit

protocol DictionaryWireframeInterface: AnyObject {
    func showEntry(_ item: DictionaryItem)
    func showSaved()
    func showScanner(fromNavigationBar: Bool)
    func showVoice()
    func showHandwriting()
    func showKanjiGroups()
    func showPaywall(context: PaywallContext)
}

extension DictionaryWireframeInterface {
    func showPaywall(context: PaywallContext) {}
}

final class DictionaryWireframe: BaseWireframe<DictionaryViewController> {
    private weak var presenter: DictionaryPresenter?

    init() {
        let moduleViewController = DictionaryViewController()
        super.init(viewController: moduleViewController)
        moduleViewController.title = MainTab.dictionary.title
        moduleViewController.tabBarItem = MainTab.dictionary.tabBarItem
        let interactor = DictionaryInteractor()
        let presenter = DictionaryPresenter(interactor: interactor, wireframe: self)
        self.presenter = presenter
        moduleViewController.presenter = presenter
    }
}

extension DictionaryWireframe: DictionaryWireframeInterface {
    func showEntry(_ item: DictionaryItem) {
        navigationController?.pushWireframe(DictionaryEntryWireframe(item: item, lookUp: lookUpHandler))
    }

    func showSaved() {
        navigationController?.pushWireframe(DictionarySavedWireframe(lookUp: lookUpHandler))
    }

    func showScanner(fromNavigationBar: Bool) {
        let scanner = DictionaryScanWireframe(onLookUp: lookUpHandler)
        // Read once: the wireframe hands out its only strong reference to the controller on first access.
        let controller = scanner.viewController
        let container = BaseNavigationController(rootViewController: controller)
        container.isNavigationBarHidden = false
        container.navigationBar.prefersLargeTitles = false
        if !UIAccessibility.isReduceMotionEnabled, fromNavigationBar, let source = viewController.scanBarButtonItem {
            container.preferredTransition = .zoom { [weak source] _ in source }
        }
        viewController.present(container, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    func showVoice() {
        let voice = DictionaryVoiceWireframe(onLookUp: lookUpHandler)
        let controller = voice.viewController
        let container = BaseNavigationController(rootViewController: controller)
        container.isNavigationBarHidden = false
        container.navigationBar.prefersLargeTitles = false
        if let sheet = container.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        viewController.present(container, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    func showHandwriting() {
        let handwriting = DictionaryHandwritingWireframe(onLookUp: lookUpHandler)
        let controller = handwriting.viewController
        let container = BaseNavigationController(rootViewController: controller)
        container.isNavigationBarHidden = false
        container.navigationBar.prefersLargeTitles = false
        // Full screen, not a sheet: a downward stroke on the pad would otherwise be taken by the sheet's own drag gesture.
        container.modalPresentationStyle = .fullScreen
        viewController.present(container, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    func showKanjiGroups() {
        navigationController?.pushWireframe(KanjiBrowseWireframe(lookUp: lookUpHandler))
    }

    func showPaywall(context: PaywallContext) {
        PaywallWireframe.present(from: navigationController ?? viewController, context: context)
    }

    /// Runs a search for a text the learner picked inside an entry (the entry screens call it after popping back).
    private var lookUpHandler: (String) -> Void {
        { [weak self] text in self?.presenter?.beginSearch(text) }
    }
}
