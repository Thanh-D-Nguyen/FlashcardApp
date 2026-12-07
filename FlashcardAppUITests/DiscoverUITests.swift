import XCTest

/// The Discover hub: learning-first entries with Loto and Horoscope hidden by default on iOS,
/// and re-enabled when the debug feature flag launch argument is passed.
final class DiscoverUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func openDiscover(extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN", "-SkipOnboarding"] + extraArguments
        app.launch()
        let tab = app.tabBars.buttons["tab_discover"]
        XCTAssertTrue(tab.waitForExistence(timeout: 40), "The tab bar appears")
        tab.tap()
        XCTAssertTrue(app.scrollViews["discover_screen"].waitForExistence(timeout: 10))
        return app
    }

    func test_discoverShowsLearningFeaturesInPriorityOrderWithoutLoto() {
        let app = openDiscover()
        let kanji = app.buttons["discover_kanji_themes"]
        let levels = app.buttons["discover_levels"]
        let magazine = app.buttons["discover_magazine"]
        let scenarios = app.buttons["discover_scenarios"]

        XCTAssertTrue(kanji.waitForExistence(timeout: 10), "Kanji by theme poster hero must be visible at top of Discover")
        XCTAssertTrue(levels.waitForExistence(timeout: 10))
        XCTAssertTrue(magazine.waitForExistence(timeout: 10))
        XCTAssertTrue(scenarios.exists)
        XCTAssertFalse(app.buttons["discover_loto"].exists, "Loto must be hidden by default on iOS")

        XCTAssertLessThan(kanji.frame.minY, levels.frame.minY, "Kanji by theme hero must appear above Levels")
        XCTAssertLessThan(levels.frame.minY, magazine.frame.minY, "Levels/Lessons must appear above Magazine")
        XCTAssertLessThan(magazine.frame.minY, scenarios.frame.minY, "Magazine must appear above Daily-life situations")
    }

    func test_tappingKanjiThemesOpensKanjiBrowse() {
        let app = openDiscover()
        let kanji = app.buttons["discover_kanji_themes"]
        XCTAssertTrue(kanji.waitForExistence(timeout: 10))
        kanji.tap()
        XCTAssertTrue(app.collectionViews["kanji_browse_grid"].waitForExistence(timeout: 10), "Kanji by theme grid opens")
    }

    func test_tappingLevelsOpensTheLevels() {
        let app = openDiscover()
        app.buttons["discover_levels"].tap()
        XCTAssertTrue(app.scrollViews["discover_screen"].waitForNonExistence(timeout: 10), "The hub is left")
    }

    func test_tappingMagazineOpensTheMagazineWithoutHoroscopeFilter() {
        let app = openDiscover()
        app.buttons["discover_magazine"].tap()
        XCTAssertTrue(app.navigationBars["Tạp chí"].waitForExistence(timeout: 10), "The Magazine screen opens")
        XCTAssertTrue(app.buttons["magazine_filter_all"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["magazine_filter_horoscope"].exists, "Horoscope filter chip must be hidden by default")
    }

    func test_tappingScenariosOpensDailyLifeSituations() {
        let app = openDiscover()
        let scenarios = app.buttons["discover_scenarios"]
        if !scenarios.isHittable { app.scrollViews["discover_screen"].swipeUp() }
        scenarios.tap()
        XCTAssertTrue(app.scrollViews["discover_screen"].waitForNonExistence(timeout: 10), "The hub is left")
    }

    func test_enablingFlagShowsLotoAndHoroscopeAgain() {
        let app = openDiscover(extraArguments: ["-EnableLotoAndHoroscope"])
        let loto = app.buttons["discover_loto"]
        XCTAssertTrue(loto.waitForExistence(timeout: 10), "Loto card must reappear when flag is enabled")
        loto.tap()
        XCTAssertTrue(app.scrollViews["discover_screen"].waitForNonExistence(timeout: 10), "Loto screen opens when flag is enabled")
    }

    func test_enablingFlagShowsHoroscopeChipInMagazine() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(vi)", "-AppleLocale", "vi_VN", "-SkipOnboarding", "-InitialTab", "3", "-DiscoverOpenMagazine", "-EnableLotoAndHoroscope"]
        app.launch()
        XCTAssertTrue(app.navigationBars["Tạp chí"].waitForExistence(timeout: 40))
        XCTAssertTrue(app.buttons["magazine_filter_horoscope"].waitForExistence(timeout: 10),
                      "Horoscope filter chip must reappear when flag is enabled")
    }
}
