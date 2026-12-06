import XCTest
@testable import FlashcardApp

@MainActor
final class MainTabbarControllerTests: XCTestCase {
    func testBehaviorFollowsSelectedTab() {
        let tabs = MainTabbarController()
        tabs.viewControllers = (0..<5).map { _ in UIViewController() }
        tabs.loadViewIfNeeded()
        XCTAssertEqual(tabs.tabBarMinimizeBehavior, .never)
        for tab in [MainTab.dictionary, .cards, .discover] {
            tabs.selectedIndex = tab.rawValue
            XCTAssertEqual(tabs.tabBarMinimizeBehavior, .onScrollDown)
        }
        tabs.selectedIndex = MainTab.settings.rawValue
        XCTAssertEqual(tabs.tabBarMinimizeBehavior, .never)
        tabs.selectedIndex = MainTab.today.rawValue
        XCTAssertEqual(tabs.tabBarMinimizeBehavior, .never)
        tabs.selectedViewController = tabs.viewControllers?[MainTab.discover.rawValue]
        XCTAssertEqual(tabs.tabBarMinimizeBehavior, .onScrollDown)
    }
}
