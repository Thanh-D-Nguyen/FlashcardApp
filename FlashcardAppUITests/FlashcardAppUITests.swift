import XCTest

final class FlashcardAppUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    /// The assertions below read Vietnamese and English copy; pin the app language instead of trusting the simulator's.
    private func makeApp(language: String = "vi", locale: String = "vi_VN", pinCardStyle: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(\(language))", "-AppleLocale", locale, "-SkipOnboarding"]
        // Study preferences persist between runs; pin the ones the tests depend on. An empty style slug is the app's own card.
        // A pinned value also hides later writes, so the test that changes the card style leaves it unpinned.
        // The sentence panel's open/closed choice is not pinned for the same reason; its test restores it.
        app.launchArguments += ["-com.flashcardapp.study.mode", "flip", "-com.flashcardapp.study.shuffled", "NO",
                                "-com.flashcardapp.study.autoSpeak", "NO"]
        if pinCardStyle { app.launchArguments += ["-com.flashcardapp.study.cardStyle", ""] }
        return app
    }

    /// The first tab is Today; the JLPT levels live on Discover (`discover_levels`).
    private func openLevels(_ app: XCUIApplication) {
        let today = app.scrollViews["today_screen"]
        XCTAssertTrue(today.waitForExistence(timeout: 40), "Today is the first screen")
        let discover = app.tabBars.buttons["tab_discover"]
        XCTAssertTrue(discover.waitForExistence(timeout: 10), "Discover tab is reachable")
        discover.tap()
        let screen = app.scrollViews["discover_screen"]
        XCTAssertTrue(screen.waitForExistence(timeout: 10), "Discover screen opens")
        let levels = app.buttons["discover_levels"]
        XCTAssertTrue(levels.waitForExistence(timeout: 10), "Levels entry is on Discover")
        if !levels.isHittable { screen.swipeUp() }
        levels.tap()
    }

    /// Scrolls Today and the slim Day Journey rail until the requested station button is hittable.
    private func revealDayStation(_ app: XCUIApplication, id: String) -> XCUIElement {
        let today = app.scrollViews["today_screen"]
        let rail = app.otherElements["today_day_line"]
        XCTAssertTrue(rail.waitForExistence(timeout: 30), "Day Journey rail is on Today")
        var vertical = 0
        while !rail.isHittable && vertical < 4 {
            today.swipeUp()
            vertical += 1
        }
        let station = app.buttons[id]
        XCTAssertTrue(station.waitForExistence(timeout: 10), "Station \(id) exists on the Day Journey rail")
        let railScroll = rail.scrollViews.firstMatch
        var horizontal = 0
        while !station.isHittable && horizontal < 6 {
            if station.frame.minX < rail.frame.minX {
                railScroll.swipeRight()
            } else {
                railScroll.swipeLeft()
            }
            horizontal += 1
        }
        return station
    }

    func testPublishedIllustrationsAppearInLevelAndDictionaryDetails() {
        verifyPublishedIllustrations(appearance: "light", suffix: "")
    }

    func testUIProCaptureDarkAccessibilityDetails() {
        verifyPublishedIllustrations(appearance: "dark", suffix: "-dark-ax", accessibility: true)
    }

    private func verifyPublishedIllustrations(appearance: String, suffix: String, accessibility: Bool = false) {
        let app = makeApp()
        app.launchArguments += ["-com.flashcardapp.settings.appearance", appearance]
        if accessibility {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        }
        app.launchArguments += ["-disableAds", "-com.flashcardapp.level.recallEnabled", "NO"]
        app.launch()
        openLevels(app)
        let levels = app.tables["home_levels"]
        let layout = app.buttons["level_content_layout"]
        let content = app.tables["level_content"]

        for (name, kind, firstID, itemID) in [
            ("kanji", "kanji", "e40805a8-02cd-4fde-a535-8aafc5236067", "e40805a8-02cd-4fde-a535-8aafc5236067"),
            ("vocab", "vocabulary", "d5e13c40-fad5-4042-a364-b22e66b8b9b9", "abe36bfc-6fe0-4b5e-a517-00c6d655bd2d")
        ] {
            let kindButton = levels.buttons["home_kind_J4_\(kind)"]
            XCTAssertTrue(levels.waitForExistence(timeout: 15))
            if !kindButton.exists && !levels.cells["home_row_J4"].exists {
                XCTAssertTrue(levels.buttons["home_start"].waitForExistence(timeout: 20))
            }
            for _ in 0..<5 where !kindButton.isHittable { levels.swipeUp(velocity: .slow) }
            XCTAssertTrue(kindButton.isHittable)
            kindButton.tap()
            XCTAssertTrue(layout.waitForExistence(timeout: 15))
            if layout.label == "Danh sách" { layout.tap() }
            let id = "home_row_\(itemID)"
            XCTAssertTrue(content.cells["home_row_\(firstID)"].waitForExistence(timeout: 20))
            let row = content.cells[id]
            for _ in 0..<4 where !row.isHittable { content.swipeUp(velocity: .slow) }
            XCTAssertTrue(row.isHittable)
            attachScreenshot(app, name: "\(name)-list\(suffix)")
            for _ in 0..<4 where !layout.isHittable { content.swipeDown(velocity: .slow) }
            layout.tap()
            let tile = content.buttons[id]
            for _ in 0..<5 where !tile.isHittable { content.swipeUp(velocity: .slow) }
            XCTAssertTrue(tile.isHittable)
            attachScreenshot(app, name: "\(name)-grid\(suffix)")
            tile.tap()
            let detail = app.scrollViews["level_entry_detail"]
            XCTAssertTrue(detail.waitForExistence(timeout: 10))
            let listen = app.buttons["level_entry_listen"]
            XCTAssertTrue(listen.exists)
            XCTAssertGreaterThanOrEqual(listen.frame.height, 44)
            XCTAssertGreaterThanOrEqual(listen.frame.width, 44)
            let picture = app.images["level_entry_illustration"]
            XCTAssertTrue(picture.waitForExistence(timeout: 12))
            if accessibility {
                for _ in 0..<3 where !picture.isHittable { detail.swipeUp() }
            }
            attachScreenshot(app, name: "\(name)-detail\(suffix)")
            let dictionary = app.buttons["level_entry_open_dictionary"]
            for _ in 0..<3 where !dictionary.isHittable { detail.swipeUp() }
            dictionary.tap()
            XCTAssertTrue(app.staticTexts["entry_title"].waitForExistence(timeout: 15))
            let imageID = name == "vocab" ? "entry_vocabulary_illustration" : "entry_kanji_illustration"
            let dictionaryPicture = app.images[imageID]
            XCTAssertTrue(dictionaryPicture.waitForExistence(timeout: 12))
            if accessibility {
                for _ in 0..<3 where !dictionaryPicture.isHittable { app.swipeUp() }
            }
            attachScreenshot(app, name: "dictionary-\(name)-detail\(suffix)")
            app.navigationBars.buttons.element(boundBy: 0).tap()
            app.navigationBars.buttons.element(boundBy: 0).tap()
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
    }

    func testLiveLevelsAndContentCanBeBrowsedWithoutLogin() {
        let app = makeApp()
        app.launchArguments += ["-com.flashcardapp.level.recallEnabled", "NO"]
        app.launch()
        openLevels(app)
        let levels = app.tables["home_levels"]
        XCTAssertTrue(levels.waitForExistence(timeout: 40))
        let firstLevel = levels.cells["home_row_J5"]
        XCTAssertTrue(firstLevel.waitForExistence(timeout: 15))
        firstLevel.tap()
        let content = app.tables["level_content"]
        XCTAssertTrue(content.waitForExistence(timeout: 10))
        let firstContent = content.cells.matching(NSPredicate(format: "identifier BEGINSWITH %@", "home_row_")).firstMatch
        XCTAssertTrue(firstContent.waitForExistence(timeout: 15))
        firstContent.tap()
        XCTAssertTrue(app.scrollViews["level_entry_detail"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["level_entry_title"].exists)
        XCTAssertTrue(app.buttons["level_entry_listen"].exists)
        XCTAssertTrue(app.buttons["level_entry_open_dictionary"].exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    func testLevelEntriesPlayKanjiAndVocabularyPronunciation() {
        let app = makeApp()
        app.launchArguments += ["-com.flashcardapp.level.recallEnabled", "NO"]
        app.launch()
        openLevels(app)
        let levels = app.tables["home_levels"]
        let content = app.tables["level_content"]

        func open(_ kindID: String, itemID: String) {
            let kind = levels.buttons[kindID]
            XCTAssertTrue(levels.waitForExistence(timeout: 15))
            for _ in 0..<3 where !kind.isHittable {
                if kindID == "home_start" { levels.swipeDown() }
                else { levels.swipeUp() }
            }
            XCTAssertTrue(kind.isHittable)
            kind.tap()
            let item = content.descendants(matching: .any).matching(identifier: "home_row_\(itemID)").firstMatch
            XCTAssertTrue(content.waitForExistence(timeout: 15))
            for _ in 0..<7 where !item.isHittable { content.swipeUp() }
            XCTAssertTrue(item.isHittable)
            item.tap()
            let dictionary = app.buttons["level_entry_open_dictionary"]
            XCTAssertTrue(dictionary.waitForExistence(timeout: 10))
            app.buttons["level_entry_listen"].tap()
            dictionary.tap()
        }

        func play(_ button: XCUIElement) {
            XCTAssertTrue(button.waitForExistence(timeout: 10))
            for _ in 0..<6 where !button.isHittable { app.swipeUp() }
            button.tap()
        }

        open("home_kind_J4_kanji", itemID: "e40805a8-02cd-4fde-a535-8aafc5236067")
        play(app.buttons["entry_speak"])
        play(app.buttons["entry_on_カイ"])
        play(app.buttons["entry_kun_あ.う"])
        let kanjiWord = app.descendants(matching: .any).matching(identifier: "entry_word_3").firstMatch
        play(kanjiWord.buttons["Nghe “あう”"])

        for _ in 0..<3 { app.navigationBars.buttons.element(boundBy: 0).tap() }
        open("home_start", itemID: "82c9cb65-2b92-4c6a-a920-ddd435709876")
        play(app.buttons["entry_speak"])
        let sentence = app.descendants(matching: .any).matching(identifier: "entry_example_1").firstMatch
        play(sentence.buttons["Nghe"])
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testLevelLayoutsSwitchIndependentlyAndSurviveRelaunch() {
        let app = makeApp()
        app.launchArguments += ["-com.flashcardapp.level.recallEnabled", "NO"]
        let layout = app.buttons["level_content_layout"]
        let content = app.tables["level_content"]

        func openJ4Kanji() {
            openLevels(app)
            let levels = app.tables["home_levels"]
            let kanji = app.buttons["home_kind_J4_kanji"]
            XCTAssertTrue(kanji.waitForExistence(timeout: 20))
            for _ in 0..<3 where !kanji.isHittable { levels.swipeUp() }
            kanji.tap()
            XCTAssertTrue(layout.waitForExistence(timeout: 10))
        }

        app.launch()
        openJ4Kanji()
        if layout.label == "Lưới" { layout.tap() }
        let kanjiID = "home_row_e40805a8-02cd-4fde-a535-8aafc5236067"
        let firstTile = content.buttons[kanjiID]
        let secondTile = content.buttons["home_row_96fdfafd-206a-4da9-ab4f-f3bff49835b9"]
        XCTAssertTrue(firstTile.waitForExistence(timeout: 15))
        XCTAssertEqual(firstTile.frame.minY, secondTile.frame.minY, accuracy: 1)
        attachScreenshot(app, name: "grid-toggle-kanji-grid")

        layout.tap()
        let firstRow = content.cells[kanjiID]
        XCTAssertTrue(firstRow.waitForExistence(timeout: 5))
        XCTAssertTrue(firstRow.label.contains("HỘI"))
        XCTAssertTrue(firstRow.label.contains("カイ"))
        XCTAssertFalse(firstTile.exists)
        attachScreenshot(app, name: "grid-toggle-kanji-list")
        firstRow.tap()
        XCTAssertTrue(app.scrollViews["level_entry_detail"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let vocabulary = app.segmentedControls["level_content_kind"].buttons["Từ vựng"]
        vocabulary.tap()
        if layout.label == "Danh sách" { layout.tap() }
        let vocabularyID = "home_row_d5e13c40-fad5-4042-a364-b22e66b8b9b9"
        XCTAssertTrue(content.cells[vocabularyID].waitForExistence(timeout: 15))
        attachScreenshot(app, name: "grid-toggle-vocabulary-list")
        layout.tap()
        XCTAssertTrue(content.buttons[vocabularyID].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "grid-toggle-vocabulary-grid")
        XCTAssertFalse(content.cells[vocabularyID].exists)

        app.terminate()
        app.launch()
        openJ4Kanji()
        XCTAssertTrue(firstRow.waitForExistence(timeout: 15))
        vocabulary.tap()
        XCTAssertTrue(content.buttons[vocabularyID].waitForExistence(timeout: 15))
        layout.tap()
        app.segmentedControls["level_content_kind"].buttons["Kanji"].tap()
        layout.tap()
    }

    func testLevelRecallHidesAnswersAndRevealsBeforeOpeningDetail() {
        let app = makeApp()
        app.launch()
        openLevels(app)
        let levels = app.tables["home_levels"]
        let kanji = levels.buttons["home_kind_J4_kanji"]
        XCTAssertTrue(kanji.waitForExistence(timeout: 20))
        for _ in 0..<3 where !kanji.isHittable { levels.swipeUp() }
        kanji.tap()

        let content = app.tables["level_content"]
        let recall = app.buttons["level_content_recall"]
        let layout = app.buttons["level_content_layout"]
        XCTAssertTrue(layout.waitForExistence(timeout: 10))
        if layout.label == "Lưới" { layout.tap() }
        let first = content.buttons["home_row_e40805a8-02cd-4fde-a535-8aafc5236067"]
        let second = content.buttons["home_row_96fdfafd-206a-4da9-ab4f-f3bff49835b9"]
        let entry = app.scrollViews["level_entry_detail"]
        XCTAssertTrue(first.waitForExistence(timeout: 20))
        if first.label == "会" { recall.tap() }
        XCTAssertTrue(first.label.contains("HỘI"))
        XCTAssertTrue(first.label.contains("カイ"))
        attachScreenshot(app, name: "before")

        recall.tap()
        XCTAssertEqual(first.label, "会")
        XCTAssertEqual(second.label, "同")
        XCTAssertTrue(app.staticTexts["Tự nói nghĩa rồi chạm để xem"].exists)
        attachScreenshot(app, name: "after-che")

        first.tap()
        XCTAssertFalse(entry.exists)
        XCTAssertTrue(first.label.contains("HỘI"))
        XCTAssertTrue(first.label.contains("カイ"))
        XCTAssertEqual(second.label, "同")
        attachScreenshot(app, name: "after-lo")
        first.tap()
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        layout.tap()
        let kanjiRow = content.cells["home_row_e40805a8-02cd-4fde-a535-8aafc5236067"]
        XCTAssertEqual(kanjiRow.label, "会")
        kanjiRow.tap()
        XCTAssertFalse(entry.exists)
        XCTAssertTrue(kanjiRow.label.contains("カイ"))

        layout.tap()

        let vocabulary = app.segmentedControls["level_content_kind"].buttons["Từ vựng"]
        vocabulary.tap()
        if layout.label == "Danh sách" { layout.tap() }
        let vocabularyID = "home_row_d5e13c40-fad5-4042-a364-b22e66b8b9b9"
        let word = content.cells[vocabularyID]
        XCTAssertTrue(word.waitForExistence(timeout: 15))
        XCTAssertEqual(word.label, "あっ")
        word.tap()
        XCTAssertFalse(entry.exists)
        XCTAssertTrue(word.label.contains("アッ"))
        layout.tap()
        let wordTile = content.buttons[vocabularyID]
        XCTAssertEqual(wordTile.label, "あっ")
        wordTile.tap()
        XCTAssertFalse(entry.exists)
        XCTAssertTrue(wordTile.label.contains("アッ"))
        layout.tap()
    }

    func testJ4KanjiGridSearchWritingAndRecall() {
        let app = makeApp()
        app.launchArguments += ["-com.flashcardapp.level.recallEnabled", "NO"]
        app.launchArguments += ["-com.flashcardapp.level.kanjiLayout", "grid"]
        app.launch()
        openLevels(app)
        let levels = app.tables["home_levels"]
        let kanji = app.buttons["home_kind_J4_kanji"]
        XCTAssertTrue(kanji.waitForExistence(timeout: 20))
        for _ in 0..<3 where !kanji.isHittable { levels.swipeUp() }
        kanji.tap()

        let content = app.tables["level_content"]
        let field = content.descendants(matching: .any)["j4_kanji_search"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        let first = content.buttons["home_row_e40805a8-02cd-4fde-a535-8aafc5236067"]
        let second = content.buttons["home_row_96fdfafd-206a-4da9-ab4f-f3bff49835b9"]
        XCTAssertTrue(first.waitForExistence(timeout: 15))
        XCTAssertEqual(first.frame.minY, second.frame.minY, accuracy: 1)
        attachScreenshot(app, name: "j4-kanji-grid")

        field.tap()
        field.typeText("hoi\n")
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertFalse(second.exists)
        first.tap()
        let writing = app.buttons["level_entry_write_kanji"]
        XCTAssertTrue(writing.waitForExistence(timeout: 10))
        for _ in 0..<3 where !writing.isHittable { app.scrollViews["level_entry_detail"].swipeUp() }
        writing.tap()
        XCTAssertTrue(app.staticTexts["kanji_writing_word"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["kanji_writing_word"].label, "□")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()

        XCTAssertTrue(first.waitForExistence(timeout: 10))
        XCTAssertFalse(second.exists)
        app.buttons["j4_kanji_select"].tap()
        first.tap()
        app.buttons["j4_kanji_preview"].tap()
        XCTAssertTrue(app.buttons["j4_kanji_save"].waitForExistence(timeout: 10))
        app.buttons["j4_kanji_save"].tap()
        let result = app.alerts.firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        result.buttons["Học ngay"].tap()
        let card = app.buttons["study_card"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        XCTAssertTrue(card.label.contains("会"))
        XCTAssertFalse(card.label.contains("HỘI"))
        XCTAssertFalse(card.label.contains("カイ"))
        app.buttons["study_primary"].tap()
        XCTAssertTrue(card.label.contains("HỘI"))
        XCTAssertTrue(card.label.contains("カイ"))
        app.buttons["study_rate_remembered"].tap()
        XCTAssertTrue(app.staticTexts["study_save_status"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "nhuc\n")
        XCTAssertEqual(field.value as? String, "nhuc")
        let meat = content.buttons["home_row_f88a033b-75b5-41b1-a7de-51428b7b36a4"]
        let loadMore = content.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "home_status", "Tải thêm")).firstMatch
        for _ in 0..<5 {
            XCTAssertTrue(loadMore.waitForExistence(timeout: 10))
            loadMore.tap()
        }
        XCTAssertTrue(meat.waitForExistence(timeout: 10))
        XCTAssertTrue(meat.label.contains("肉"))
        XCTAssertFalse(loadMore.exists)
        attachScreenshot(app, name: "j4-kanji-last-page-art")
    }

    func testLiveDictionarySearchDisplaysJapaneseAndVietnamese() {
        let app = makeApp()
        app.launch()
        let dictionary = app.tabBars.buttons["tab_dictionary"]
        XCTAssertTrue(dictionary.waitForExistence(timeout: 40))
        dictionary.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("日本")
        let result = app.tables["dictionary_results"].cells["dictionary_row_1"]
        XCTAssertTrue(result.waitForExistence(timeout: 20))
        XCTAssertTrue(result.label.contains("日本"))
        result.tap()
        // A result opens its own detail screen (the entry), not a dialog; the full journeys are in DictionaryUITests.
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "entry_title").firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    func testOfflineCardsAndAccountEntryRemainReachable() {
        let app = makeApp()
        app.launch()
        let cards = app.tabBars.buttons["tab_cards"]
        XCTAssertTrue(cards.waitForExistence(timeout: 40))
        cards.tap()
        XCTAssertTrue(app.tables["deck_library"].waitForExistence(timeout: 10))
        app.tabBars.buttons["tab_settings"].tap()
        XCTAssertTrue(app.tables.firstMatch.waitForExistence(timeout: 5))
    }

    func testReminderTapStartsDueStudyOnColdStart() {
        let app = makeApp()
        app.launchArguments += ["-OpenStudyReminder", "-SeedCardsFixture", "-SeedDueReviewFixture", "-disableAds"]
        app.launch()

        XCTAssertTrue(app.buttons["study_card"].waitForExistence(timeout: 40))
    }

    func testDictionaryLinkOpensSearchOnColdStart() {
        let app = makeApp()
        app.launchArguments += ["-disableAds"]
        app.open(URL(string: "kiokoto://dictionary/search?q=%E6%B0%B4")!)

        XCTAssertTrue(app.tabBars.buttons["tab_dictionary"].waitForExistence(timeout: 40))
        XCTAssertTrue(app.tabBars.buttons["tab_dictionary"].isSelected)
        XCTAssertEqual(app.searchFields.firstMatch.value as? String, "水")
    }

    func testReviewURLStartsDueStudyOnColdStartAndFromBackground() {
        let app = makeApp()
        app.launchArguments += ["-SeedCardsFixture", "-SeedDueReviewFixture", "-disableAds"]
        let reviewURL = URL(string: "kiokoto://review/due")!
        app.open(reviewURL)
        XCTAssertTrue(app.buttons["study_card"].waitForExistence(timeout: 40))

        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        XCUIDevice.shared.system.open(URL(string: "kiokoto://dictionary/search?q=%E6%B0%B4")!)
        XCTAssertTrue(app.tabBars.buttons["tab_dictionary"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["tab_dictionary"].isSelected)
        XCTAssertEqual(app.searchFields.firstMatch.value as? String, "水")

        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        XCUIDevice.shared.system.open(reviewURL)
        XCTAssertTrue(app.buttons["study_card"].waitForExistence(timeout: 10))
    }

    /// K-08: the often-missed list opens from "My decks" and, with no answers recorded, says so instead of showing an empty table.
    func testOftenMissedOpensFromMyDecksAndExplainsWhenThereIsNothingYet() {
        let app = makeApp()
        app.launchArguments += ["-SeedCardsFixture", "-disableAds"]
        app.launch()
        let cards = app.tabBars.buttons["tab_cards"]
        XCTAssertTrue(cards.waitForExistence(timeout: 40))
        cards.tap()
        let button = app.buttons["often_missed_button"]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "The entry is in the Cards tab's bar while My decks is shown")
        button.tap()
        XCTAssertTrue(app.tables["often_missed_list"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Chưa có thẻ hay quên"].waitForExistence(timeout: 5), "No answers recorded yet: the empty state says so")
        XCTAssertEqual(app.cells.matching(NSPredicate(format: "identifier BEGINSWITH 'often_missed_row_'")).count, 0)
    }

    /// K-09: in the typing mode the learner types the reading in kana; the app marks it, shows the right one when wrong, and the next
    /// question starts empty.
    func testTypingTheReadingIsCheckedAndTheNextQuestionStartsEmpty() {
        let app = makeApp()
        app.launchArguments += ["-SeedCardsFixture", "-disableAds"]
        app.launch()
        openCards(app)
        let row = deckRow(app, named: "JLPT N5 · Everyday words")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.buttons["study_card"].waitForExistence(timeout: 5))
        app.buttons["study_options"].tap()
        app.buttons["Gõ cách đọc"].tap()

        let field = app.textFields["study_type_field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Every sample card has a kana reading, so typing is on")
        XCTAssertTrue(field.value as? String == "" || (field.value as? String) == "Gõ cách đọc bằng kana", "A new question starts empty")
        field.typeText("いぬ")
        app.buttons["study_primary"].tap()
        XCTAssertTrue(app.staticTexts["study_feedback"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["study_feedback"].label, "Chính xác")
        app.buttons["study_primary"].tap()

        // The second card is 猫 (ねこ): a wrong reading shows the right one.
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("いぬ")
        app.buttons["study_primary"].tap()
        XCTAssertTrue(app.staticTexts["study_feedback"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["study_feedback"].label.contains("ねこ"), "A wrong answer names the right reading: \(app.staticTexts["study_feedback"].label)")
        attachScreenshot(app, name: "typing-wrong")
    }

    func testCardEditorKeepsToolbarAboveKeyboardAndCanDiscard() {
        let app = makeApp()
        app.launch()
        let cards = app.tabBars.buttons["tab_cards"]
        XCTAssertTrue(cards.waitForExistence(timeout: 40))
        cards.tap()
        app.buttons["create_deck_button"].tap()
        app.buttons["new_deck_manual"].tap()
        let name = app.textViews["deck_name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Bộ kiểm tra bàn phím")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        let toolbar = app.otherElements["deck_keyboard_toolbar"]
        XCTAssertTrue(toolbar.exists)
        XCTAssertLessThanOrEqual(toolbar.frame.maxY, app.keyboards.firstMatch.frame.minY + 2)
        app.buttons["close_deck_editor"].tap()
        let discard = app.alerts.buttons["Bỏ thay đổi"]
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        discard.tap()
        XCTAssertTrue(app.tabBars.buttons["tab_cards"].waitForExistence(timeout: 5))
    }

    func testWebsiteLoginValidatesEmptyFormAndAllowsGuestReturn() {
        let app = makeApp()
        app.launch()
        let settings = app.tabBars.buttons["tab_settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 40))
        settings.tap()
        app.tables.cells.firstMatch.tap()
        let login = app.buttons["website_login_button"]
        XCTAssertTrue(login.waitForExistence(timeout: 5))
        login.tap()
        XCTAssertTrue(app.staticTexts["Nhập địa chỉ email hợp lệ."].waitForExistence(timeout: 5))
        app.buttons["continueWithoutLoginButton"].tap()
        XCTAssertTrue(app.tabBars.buttons["tab_levels"].waitForExistence(timeout: 5))
    }

    /// Levels and a level's content stay reachable at the largest accessibility text size.
    func testLevelsAndContentRemainUsableAtAccessibilityTextSize() {
        let app = makeApp()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        openLevels(app)
        let levels = app.tables["home_levels"]
        XCTAssertTrue(levels.waitForExistence(timeout: 40))
        let firstLevel = levels.cells["home_row_J5"]
        XCTAssertTrue(firstLevel.waitForExistence(timeout: 15))
        attachScreenshot(app, name: "levels-ax-xxxl")
        firstLevel.tap()
        let content = app.tables["level_content"]
        XCTAssertTrue(content.waitForExistence(timeout: 10))
        let firstContent = content.cells.matching(NSPredicate(format: "identifier BEGINSWITH %@", "home_row_")).firstMatch
        XCTAssertTrue(firstContent.waitForExistence(timeout: 15))
        XCTAssertTrue(firstContent.isHittable)
        attachScreenshot(app, name: "content-ax-xxxl")
    }

    /// The featured level's primary action opens its vocabulary.
    func testFeaturedStartOpensVocabulary() {
        let app = makeApp()
        app.launch()
        openLevels(app)
        let start = app.buttons["home_start"]
        XCTAssertTrue(start.waitForExistence(timeout: 40))
        start.tap()
        XCTAssertTrue(app.tables["level_content"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.segmentedControls["level_content_kind"].buttons["Từ vựng"].isSelected)
    }

    /// A level with structured lessons offers them from its screen, grouped by week.
    func testLevelScreenOpensItsLessonsGroupedByWeek() {
        let app = makeApp()
        app.launch()
        openLevels(app)
        let start = app.buttons["home_start"]
        XCTAssertTrue(start.waitForExistence(timeout: 40))
        start.tap()
        let lessons = app.buttons["level_lessons"]
        XCTAssertTrue(lessons.waitForExistence(timeout: 10))
        lessons.tap()
        XCTAssertTrue(app.tables["lesson_list"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Tuần 1"].waitForExistence(timeout: 20), "The first week header follows the loaded lessons")
        let row = app.descendants(matching: .any).matching(identifier: "lesson_row_j5-01-greetings-intro").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.tables["lesson_reader"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "lesson_reader_title").firstMatch.waitForExistence(timeout: 20), "The lesson loaded and shows its title")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Tình huống")).firstMatch.waitForExistence(timeout: 5), "The first section is the situation")
    }

    /// A guest answers every activity of a lesson, sees the reveal for each, and finishes with the lesson saved on the device.
    func testGuestCanPractiseALessonToTheEnd() {
        let app = makeApp()
        app.launch()
        openLevels(app)
        let start = app.buttons["home_start"]
        XCTAssertTrue(start.waitForExistence(timeout: 40))
        start.tap()
        let lessons = app.buttons["level_lessons"]
        XCTAssertTrue(lessons.waitForExistence(timeout: 10))
        lessons.tap()
        let row = app.descendants(matching: .any).matching(identifier: "lesson_row_j5-01-greetings-intro").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        let practice = app.descendants(matching: .any).matching(identifier: "lesson_practice").firstMatch
        XCTAssertTrue(practice.waitForExistence(timeout: 20), "The lesson loaded and offers its activities")
        practice.tap()
        // The device keeps progress between runs, so a lesson finished earlier opens straight on its summary.
        for _ in 0..<5 {
            let option = app.descendants(matching: .any).matching(identifier: "practice_option_0").firstMatch
            guard option.waitForExistence(timeout: 5) else { break }
            option.tap()
            let next = app.descendants(matching: .any).matching(identifier: "practice_next").firstMatch
            XCTAssertTrue(next.waitForExistence(timeout: 5), "Answering reveals the result and offers the next step")
            next.tap()
        }
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "practice_back").firstMatch.waitForExistence(timeout: 10), "The lesson ends on its summary")
    }

    /// The learner chooses a deck for a lesson's words; saving again is harmless and reports what was already there.
    func testLessonWordsCanBeSavedToADeckTheLearnerPicks() {
        let app = makeApp()
        app.launch()
        openLevels(app)
        let start = app.buttons["home_start"]
        XCTAssertTrue(start.waitForExistence(timeout: 40))
        start.tap()
        let lessons = app.buttons["level_lessons"]
        XCTAssertTrue(lessons.waitForExistence(timeout: 10))
        lessons.tap()
        let row = app.descendants(matching: .any).matching(identifier: "lesson_row_j5-03-email-writing").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        let table = app.tables["lesson_reader"]
        XCTAssertTrue(table.waitForExistence(timeout: 10))
        let saveAll = app.descendants(matching: .any).matching(identifier: "lesson_save_all_words").firstMatch
        for _ in 0..<6 where !(saveAll.exists && saveAll.isHittable) { table.swipeUp() }
        XCTAssertTrue(saveAll.waitForExistence(timeout: 10), "The vocabulary section offers to save every word")
        for attempt in 0..<2 {
            saveAll.tap()
            let sheet = app.sheets.firstMatch
            XCTAssertTrue(sheet.waitForExistence(timeout: 5), "The learner is asked which deck")
            let deck = sheet.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Từ các bài học' OR label BEGINSWITH 'Bộ mới'")).firstMatch
            XCTAssertTrue(deck.waitForExistence(timeout: 5))
            deck.tap()
            let alert = app.alerts.firstMatch
            XCTAssertTrue(alert.waitForExistence(timeout: 10), "The result is reported (attempt \(attempt))")
            if attempt == 1 {
                XCTAssertTrue(alert.staticTexts.matching(NSPredicate(format: "label CONTAINS 'đã có sẵn'")).firstMatch.exists, "The repeat reports the words already there")
            }
            alert.buttons.firstMatch.tap()
        }
    }

    /// Today → level → lesson → every activity → back on Today: the lesson slot now offers the learner's next step, and opens it.
    func testTodayOffersTheNextLessonAfterAPracticeAndOpensIt() {
        let app = makeApp()
        app.launch()
        openLevels(app)
        let start = app.buttons["home_start"]
        XCTAssertTrue(start.waitForExistence(timeout: 40))
        start.tap()
        let lessons = app.buttons["level_lessons"]
        XCTAssertTrue(lessons.waitForExistence(timeout: 10))
        lessons.tap()
        let row = app.descendants(matching: .any).matching(identifier: "lesson_row_j5-01-greetings-intro").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        let practice = app.descendants(matching: .any).matching(identifier: "lesson_practice").firstMatch
        XCTAssertTrue(practice.waitForExistence(timeout: 20))
        practice.tap()
        for _ in 0..<5 {
            let option = app.descendants(matching: .any).matching(identifier: "practice_option_0").firstMatch
            guard option.waitForExistence(timeout: 5) else { break }
            option.tap()
            let next = app.descendants(matching: .any).matching(identifier: "practice_next").firstMatch
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            next.tap()
        }
        let back = app.descendants(matching: .any).matching(identifier: "practice_back").firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        // Return to Today via the first tab: the Day Journey morning study station now reflects the completed lesson and opens the next one.
        let todayTab = app.tabBars.buttons["tab_levels"]
        XCTAssertTrue(todayTab.waitForExistence(timeout: 10))
        todayTab.tap()
        let today = app.scrollViews["today_screen"]
        XCTAssertTrue(today.waitForExistence(timeout: 20))
        let morningStation = revealDayStation(app, id: "today_station_workAM")
        XCTAssertTrue(morningStation.isHittable, "The morning study station is reachable on Today's Day Journey rail")
        XCTAssertEqual(morningStation.value as? String, "ĐÃ XONG · 済", "Completing a lesson today stamps the morning study station")
        morningStation.tap()
        XCTAssertTrue(app.tables["lesson_reader"].waitForExistence(timeout: 15), "Today opens the next structured lesson")
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "lesson_reader_title").firstMatch.waitForExistence(timeout: 15))
    }

    /// K-12: Daily Radar (from `GET /daily-radar/cards?limit=20`) opens from the evening station on Today's Day Journey rail.
    /// Needs the API (Local scheme: the localhost proxy); without a reachable server the station falls back to bundled evening phrases, so the test is skipped.
    func testTodayShowsADailyRadarCardThatOpensInTheApp() throws {
        let app = makeApp()
        app.launchArguments += ["-DayJourneyTime", "20:00"]
        app.launch()
        let today = app.scrollViews["today_screen"]
        XCTAssertTrue(today.waitForExistence(timeout: 40))
        XCTAssertTrue(app.otherElements["today_focus_hero"].exists, "The Today focus hero is present")
        // Give the asynchronous Daily Radar request a moment to arrive before tapping the evening station.
        let evening = revealDayStation(app, id: "today_station_evening")
        XCTAssertTrue(evening.isHittable)
        RunLoop.current.run(until: Date().addingTimeInterval(3))
        evening.tap()
        try XCTSkipUnless(app.scrollViews["radar_card_screen"].waitForExistence(timeout: 10), "No Daily Radar card: the API is not reachable from this run")
        attachScreenshot(app, name: "today-radar-card")
        XCTAssertTrue(app.staticTexts["radar_card_title"].exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "radar_expression_0").firstMatch.exists, "With its first expression")
        attachScreenshot(app, name: "radar-card-detail")
    }

    /// A level's count opens that kind directly, skipping the kind chooser.
    func testLevelCountOpensItsKindDirectly() {
        let app = makeApp()
        app.launch()
        openLevels(app)
        let levels = app.tables["home_levels"]
        XCTAssertTrue(levels.waitForExistence(timeout: 40))
        let grammar = app.buttons["home_kind_J4_grammar"]
        XCTAssertTrue(grammar.waitForExistence(timeout: 15))
        let navBottom = app.navigationBars.firstMatch.frame.maxY
        for _ in 0..<4 {
            if grammar.isHittable && grammar.frame.minY >= navBottom { break }
            let startY: CGFloat = grammar.frame.minY < navBottom ? 0.35 : 0.72
            let endY: CGFloat = grammar.frame.minY < navBottom ? 0.65 : 0.42
            levels.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY))
                .press(forDuration: 0.05, thenDragTo: levels.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: endY)))
        }
        XCTAssertTrue(grammar.isHittable, "J4 grammar count button is scrolled into the visible viewport")
        grammar.tap()
        XCTAssertTrue(app.tables["level_content"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.segmentedControls["level_content_kind"].buttons["Ngữ pháp"].isSelected)
    }

    /// Appearance is a pop-up menu on the row; the choice is shown immediately and restored afterwards.
    func testSettingsAppearanceMenuChangesSelection() {
        let app = makeApp()
        app.launch()
        let settings = app.tabBars.buttons["tab_settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 40))
        settings.tap()
        let menu = app.buttons["Giao diện"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        // The choice is persisted in the app's defaults; put it back even if an assertion below fails.
        addTeardownBlock {
            guard app.state == .runningForeground, app.buttons["Giao diện"].exists,
                  app.buttons["Giao diện"].value as? String != "Theo hệ thống" else { return }
            app.buttons["Giao diện"].tap()
            app.buttons["Theo hệ thống"].tap()
        }
        menu.tap()
        app.buttons["Tối"].tap()
        XCTAssertEqual(app.buttons["Giao diện"].value as? String, "Tối")
        app.buttons["Giao diện"].tap()
        app.buttons["Theo hệ thống"].tap()
        XCTAssertEqual(app.buttons["Giao diện"].value as? String, "Theo hệ thống")
    }

    /// A longer value replacing a shorter one ("Tối" → "Theo hệ thống") must stay on one line, flush with the trailing edge.
    func testSettingsAppearanceValueStaysOneLineWhenSelectionChanges() {
        let app = makeApp()
        app.launch()
        let settings = app.tabBars.buttons["tab_settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 40))
        settings.tap()
        let menu = app.buttons["Giao diện"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        addTeardownBlock {
            guard app.state == .runningForeground, app.buttons["Giao diện"].exists,
                  app.buttons["Giao diện"].value as? String != "Theo hệ thống" else { return }
            app.buttons["Giao diện"].tap()
            app.buttons["Theo hệ thống"].tap()
        }
        let before = menu.frame
        menu.tap()
        app.buttons["Tối"].tap()
        let short = app.buttons["Giao diện"].frame
        XCTAssertLessThan(short.width, before.width, "Precondition: the shorter value gives a narrower button")
        app.buttons["Giao diện"].tap()
        app.buttons["Theo hệ thống"].tap()
        let after = app.buttons["Giao diện"].frame
        XCTAssertEqual(after.height, before.height, accuracy: 1, "Value wrapped onto a second line")
        XCTAssertEqual(after.width, before.width, accuracy: 1)
        XCTAssertEqual(after.maxX, before.maxX, accuracy: 1, "Value drifted away from the trailing edge")
    }

    /// Flipping a switch reloads the list; the appearance value must keep its single-line size and position.
    func testSettingsAppearanceValueKeepsLayoutAfterTogglingSwitch() {
        let app = makeApp()
        app.launch()
        let settings = app.tabBars.buttons["tab_settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 40))
        settings.tap()
        let menu = app.buttons["Giao diện"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        let before = menu.frame
        let sound = app.switches["Âm thanh và rung"]
        XCTAssertTrue(sound.waitForExistence(timeout: 5))
        sound.tap()
        sound.tap()
        let after = app.buttons["Giao diện"].frame
        XCTAssertEqual(after.height, before.height, accuracy: 1, "Value wrapped onto a second line after the list reloaded")
        XCTAssertEqual(after.width, before.width, accuracy: 1)
        XCTAssertEqual(after.maxX, before.maxX, accuracy: 1, "Value drifted away from the trailing edge")
    }

    /// English and Japanese are required UI languages: tab titles, Settings copy and the level text from the backend follow the language.
    func testInterfaceFollowsTheAppLanguage() {
        let cases: [(language: String, locale: String, levelsTab: String, signIn: String, start: String)] = [
            ("en", "en_US", "Today", "Sign In", "Start studying vocabulary, J5"),
            ("ja", "ja_JP", "今日", "ログイン", "J5の単語の学習を始める")
        ]
        for item in cases {
            let app = makeApp(language: item.language, locale: item.locale)
            app.launch()
            let tab = app.tabBars.buttons["tab_levels"]
            XCTAssertTrue(tab.waitForExistence(timeout: 40), item.language)
            XCTAssertEqual(tab.label, item.levelsTab, "The first tab is Today")
            openLevels(app)
            XCTAssertEqual(app.buttons["home_start"].label, item.start)
            app.tabBars.buttons["tab_settings"].tap()
            let signIn = app.buttons["setting_sign_in"]
            XCTAssertTrue(signIn.waitForExistence(timeout: 10), item.language)
            XCTAssertEqual(signIn.label, item.signIn)
            app.terminate()
        }
    }

    /// Signed out, the account header carries the one primary action and it opens the login screen.
    func testSettingsSignInButtonOpensLogin() {
        let app = makeApp()
        app.launch()
        let settings = app.tabBars.buttons["tab_settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 40))
        settings.tap()
        let signIn = app.buttons["setting_sign_in"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 10))
        signIn.tap()
        XCTAssertTrue(app.buttons["website_login_button"].waitForExistence(timeout: 5))
    }

    // MARK: Website account against the local backend

    private func openLogin(_ app: XCUIApplication) {
        let settings = app.tabBars.buttons["tab_settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 40))
        settings.tap()
        let signIn = app.buttons["setting_sign_in"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 10))
        signIn.tap()
        XCTAssertTrue(app.buttons["website_login_button"].waitForExistence(timeout: 5))
    }

    private func submitLogin(_ app: XCUIApplication, email: String, password: String) {
        let emailField = app.textFields["website_email"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 5))
        emailField.tap()
        emailField.typeText(email)
        let passwordField = app.secureTextFields["website_password"]
        passwordField.tap()
        passwordField.typeText(password)
        // The software keyboard must leave the focused field and the primary action reachable.
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "Software keyboard is showing")
        XCTAssertLessThanOrEqual(passwordField.frame.maxY, keyboard.frame.minY, "Password field is not covered")
        XCTAssertTrue(app.buttons["website_login_button"].isHittable, "Sign In stays reachable above the keyboard")
        let signInFrame = app.buttons["website_login_button"].frame
        XCTAssertGreaterThanOrEqual(signInFrame.minX, 0, "Form is not scrolled sideways: \(signInFrame) in \(app.frame)")
        XCTAssertLessThanOrEqual(signInFrame.maxX, app.frame.width, "Form is not scrolled sideways: \(signInFrame) in \(app.frame)")
        attachScreenshot(app, name: "login-filled-keyboard")
        app.buttons["website_login_button"].tap()
    }

    /// Wrong credentials are refused by the real server and leave the user on the login screen, signed out.
    func testLiveLoginRejectsWrongPassword() {
        let app = makeApp()
        app.launch()
        openLogin(app)
        submitLogin(app, email: "nobody-\(UUID().uuidString.prefix(8))@example.com", password: UUID().uuidString)
        let message = app.staticTexts["Email hoặc mật khẩu không đúng."]
        XCTAssertTrue(message.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["website_login_button"].isEnabled, "The form is usable again after the failure")
        attachScreenshot(app, name: "login-wrong-password")
        XCTAssertFalse(app.tabBars.buttons["tab_levels"].exists)
    }

    /// Needs a disposable local account: TEST_RUNNER_FLASHCARD_E2E_EMAIL / TEST_RUNNER_FLASHCARD_E2E_PASSWORD.
    /// Login, session shown in Settings, restored after relaunch, then logout clears it.
    func testLiveLoginSurvivesRelaunchAndLogoutEndsTheSession() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let email = environment["FLASHCARD_E2E_EMAIL"], let password = environment["FLASHCARD_E2E_PASSWORD"] else {
            throw XCTSkip("No disposable local account supplied")
        }
        let app = makeApp()
        app.launch()
        openLogin(app)
        submitLogin(app, email: email, password: password)
        XCTAssertTrue(app.tabBars.buttons["tab_levels"].waitForExistence(timeout: 20), "Successful login lands on Main")

        let signedIn = NSPredicate(format: "label CONTAINS %@", email)
        func showSettingsAccount(_ app: XCUIApplication) {
            app.tabBars.buttons["tab_settings"].tap()
            XCTAssertTrue(app.cells["setting_account"].waitForExistence(timeout: 10))
            XCTAssertFalse(app.buttons["setting_sign_in"].exists)
        }
        showSettingsAccount(app)
        XCTAssertTrue(app.descendants(matching: .any).matching(signedIn).firstMatch.waitForExistence(timeout: 15))
        attachScreenshot(app, name: "settings-signed-in")

        // Restart: the Keychain session is restored and confirmed by the server.
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["tab_settings"].waitForExistence(timeout: 40))
        showSettingsAccount(app)
        XCTAssertTrue(app.descendants(matching: .any).matching(signedIn).firstMatch.waitForExistence(timeout: 15))
        let displayName = NSPredicate(format: "label CONTAINS %@", "iOS Auth Test")
        XCTAssertTrue(app.descendants(matching: .any).matching(displayName).firstMatch.waitForExistence(timeout: 15),
                      "Profile refreshed from /auth/me")
        attachScreenshot(app, name: "settings-restored-after-relaunch")

        // Logout: confirm, land on the login screen, and stay signed out after another relaunch.
        let logout = app.cells["setting_logout"]
        for _ in 0..<4 where !logout.isHittable { app.tables["settings_list"].swipeUp() }
        logout.tap()
        let confirm = app.alerts.buttons["Đăng xuất"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.buttons["website_login_button"].waitForExistence(timeout: 15))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["tab_settings"].waitForExistence(timeout: 40))
        app.tabBars.buttons["tab_settings"].tap()
        XCTAssertTrue(app.buttons["setting_sign_in"].waitForExistence(timeout: 10), "No session survives logout")
    }

    // MARK: Cards: the account's sections

    /// The four sections are always there; the learner's own decks (on the device) are the default and work without an account.
    func testCardsShowsFourSectionsAndOpensOnTheLibraryOnTheDevice() {
        let app = makeApp()
        app.launch()
        openCards(app)
        // The bar is a pinned table header: the accessibility tree lists its chips twice, so every query takes the first match.
        func section(_ id: String) -> XCUIElement { app.buttons.matching(identifier: id).firstMatch }
        let sections = ["cards_scope_review", "cards_scope_mine", "cards_scope_publicDecks", "cards_scope_recent"]
        for id in sections { XCTAssertTrue(section(id).waitForExistence(timeout: 10), id) }
        XCTAssertTrue(section("cards_scope_mine").isSelected, "The decks on the device are the default section")
        section("cards_scope_publicDecks").tap()
        XCTAssertTrue(section("cards_scope_publicDecks").isSelected)
        XCTAssertFalse(section("cards_scope_mine").isSelected)
        attachScreenshot(app, name: "cards-public-section")
        section("cards_scope_mine").tap()
        XCTAssertTrue(app.tables["deck_library"].exists, "Going back shows the library again")
    }

    /// Needs a disposable local account: TEST_RUNNER_FLASHCARD_E2E_EMAIL / TEST_RUNNER_FLASHCARD_E2E_PASSWORD, and a signed build
    /// (the session goes to the Keychain). The Simulator keeps the Keychain after the app is removed, so an existing session is used as it is.
    /// Reads the Review section, the Public section and a public deck against the real backend.
    func testLiveReviewPublicAndRecentSectionsReadTheAccount() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let email = environment["FLASHCARD_E2E_EMAIL"], let password = environment["FLASHCARD_E2E_PASSWORD"] else {
            throw XCTSkip("No disposable local account supplied")
        }
        let app = makeApp()
        app.launch()
        let settings = app.tabBars.buttons["tab_settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 40))
        settings.tap()
        if app.buttons["setting_sign_in"].waitForExistence(timeout: 10) {
            app.buttons["setting_sign_in"].tap()
            XCTAssertTrue(app.buttons["website_login_button"].waitForExistence(timeout: 5))
            submitLogin(app, email: email, password: password)
            XCTAssertTrue(app.tabBars.buttons["tab_levels"].waitForExistence(timeout: 20), "Successful login lands on Main")
        }
        openCards(app)
        func section(_ id: String) -> XCUIElement { app.buttons.matching(identifier: id).firstMatch }
        func deckRows() -> XCUIElement { app.cells.matching(NSPredicate(format: "identifier BEGINSWITH %@", "remote_deck_row_")).firstMatch }

        section("cards_scope_review").tap()
        let caughtUp = app.staticTexts["Bạn đã ôn xong"]
        XCTAssertTrue(app.buttons["review_start"].waitForExistence(timeout: 15) || caughtUp.waitForExistence(timeout: 5),
                      "Review shows what is due, or says nothing is")
        attachScreenshot(app, name: "cards-review-section")

        section("cards_scope_publicDecks").tap()
        XCTAssertTrue(deckRows().waitForExistence(timeout: 15), "The public decks of the website are listed")
        deckRows().tap()
        XCTAssertTrue(app.buttons["remote_deck_study"].waitForExistence(timeout: 15), "A deck opens with its cards and the Study action")
        XCTAssertTrue(app.tables["remote_deck_cards"].cells.firstMatch.exists)
        attachScreenshot(app, name: "cards-public-deck")
        app.navigationBars.buttons.firstMatch.tap()

        section("cards_scope_recent").tap()
        XCTAssertTrue(deckRows().waitForExistence(timeout: 15))
    }

    /// The signed-in journey against production through the local proxy (Local scheme → localhost:18081 → kiokoto.com), with a
    /// throw-away account in TEST_RUNNER_FLASHCARD_E2E_EMAIL / _PASSWORD that has account cards due. K-07: a review card is a question
    /// whose pick does not rate it; the learner's rating is sent. K-10: Today then shows the account streak. K-04: a lesson finished
    /// while signed in is saved to the account. K-17/K-11: Settings shows the data export screen and the usage switch (off).
    func testLiveSignedInJourneyOnProduction() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let email = environment["FLASHCARD_E2E_EMAIL"], let password = environment["FLASHCARD_E2E_PASSWORD"] else {
            throw XCTSkip("No disposable account supplied")
        }
        let app = makeApp()
        app.launch()
        let settings = app.tabBars.buttons["tab_settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 40))
        settings.tap()
        if app.buttons["setting_sign_in"].waitForExistence(timeout: 10) {
            app.buttons["setting_sign_in"].tap()
            XCTAssertTrue(app.buttons["website_login_button"].waitForExistence(timeout: 5))
            submitLogin(app, email: email, password: password)
            XCTAssertTrue(app.tabBars.buttons["tab_levels"].waitForExistence(timeout: 20), "Successful login lands on Main")
        }

        // K-07 + K-10: one account card as a question, then the learner's own rating.
        openCards(app)
        app.buttons.matching(identifier: "cards_scope_review").firstMatch.tap()
        let start = app.buttons["review_start"]
        XCTAssertTrue(start.waitForExistence(timeout: 20), "The account has cards due")
        start.tap()
        let choice = app.buttons["review_choice_0"]
        // A card with fewer than two wrong answers on the server is flipped as before: show it, rate it, go on.
        var flipped = 0
        while !choice.waitForExistence(timeout: 8), flipped < 4 {
            let show = app.buttons["review_show_answer"]
            XCTAssertTrue(show.waitForExistence(timeout: 10))
            if flipped == 0 { attachScreenshot(app, name: "signed-in-review-flip-fallback") }
            show.tap()
            XCTAssertTrue(app.buttons["review_rate_good"].waitForExistence(timeout: 10))
            app.buttons["review_rate_good"].tap()
            flipped += 1
        }
        XCTAssertTrue(choice.exists, "A card with enough wrong answers is asked as a question")
        attachScreenshot(app, name: "signed-in-review-question")
        XCTAssertFalse(app.buttons["review_rate_good"].exists, "No rating before the answer is shown")
        choice.tap()
        let good = app.buttons["review_rate_good"]
        XCTAssertTrue(good.waitForExistence(timeout: 10), "A pick reveals the card; the learner still rates")
        attachScreenshot(app, name: "signed-in-review-answered")
        good.tap()
        XCTAssertTrue(app.staticTexts["review_progress"].waitForExistence(timeout: 15) || app.otherElements["review_summary"].waitForExistence(timeout: 5))
        app.buttons["review_close"].firstMatch.tap()

        // K-10: the server's streak on Today.
        app.tabBars.buttons["tab_levels"].tap()   // the Today tab keeps its historical identifier
        let today = app.scrollViews["today_screen"]
        XCTAssertTrue(today.waitForExistence(timeout: 20))
        let streak = app.descendants(matching: .any).matching(identifier: "today_account_streak").firstMatch
        XCTAssertTrue(streak.waitForExistence(timeout: 20), "A confirmed review counts the day on the account")
        attachScreenshot(app, name: "signed-in-today-streak")

        // K-04: a lesson finished while signed in is saved to the account.
        openLevels(app)
        let startLevel = app.buttons["home_start"]
        XCTAssertTrue(startLevel.waitForExistence(timeout: 40))
        startLevel.tap()
        app.buttons["level_lessons"].tap()
        let row = app.descendants(matching: .any).matching(identifier: "lesson_row_j5-01-greetings-intro").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        let practice = app.descendants(matching: .any).matching(identifier: "lesson_practice").firstMatch
        XCTAssertTrue(practice.waitForExistence(timeout: 20))
        practice.tap()
        for _ in 0..<5 {
            let option = app.descendants(matching: .any).matching(identifier: "practice_option_0").firstMatch
            guard option.waitForExistence(timeout: 5) else { break }
            option.tap()
            let next = app.descendants(matching: .any).matching(identifier: "practice_next").firstMatch
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            next.tap()
        }
        let saved = app.staticTexts["Đã lưu vào tài khoản."]
        XCTAssertTrue(saved.waitForExistence(timeout: 20), "The server confirmed the lesson on the account")
        attachScreenshot(app, name: "signed-in-lesson-summary")
        app.descendants(matching: .any).matching(identifier: "practice_back").firstMatch.tap()

        // K-17 + K-11 in Settings.
        app.tabBars.buttons["tab_settings"].tap()
        let list = app.tables["settings_list"]
        let usage = app.cells["setting_analytics"]
        for _ in 0..<5 where !(usage.exists && usage.isHittable) { list.swipeUp() }
        XCTAssertTrue(usage.waitForExistence(timeout: 5))
        XCTAssertEqual(usage.switches.firstMatch.value as? String, "0", "Usage sharing is off by default")
        attachScreenshot(app, name: "signed-in-settings-usage-and-data")
        let export = app.cells["setting_data_export"]
        for _ in 0..<5 where !(export.exists && export.isHittable) { list.swipeUp() }
        export.tap()
        XCTAssertTrue(app.staticTexts["data_export_title"].waitForExistence(timeout: 20))
        attachScreenshot(app, name: "signed-in-data-export")
    }

    /// K-15: the study menu opens kanji writing for the deck; a drawn stroke is checked and the next kanji starts on an empty canvas.
    /// Whether real handwriting is recognised is NOT checked here (a straight drag is not a kanji): that needs a person and a device.
    func testKanjiWritingPracticeOpensFromStudyAndChecksADrawing() {
        let app = makeApp()
        app.launch()
        let name = "Kanji \(UUID().uuidString.prefix(6))"
        addTeardownBlock { self.deleteDeckIfPresent(named: name, orNamed: name) }
        openCards(app)
        openNewDeckEditor(app)
        let nameField = app.textViews["deck_name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText(name)
        fillCard(app, index: 0, front: "会議", back: "cuoc hop")
        fillCard(app, index: 1, front: "人", back: "nguoi")
        app.buttons["save_deck"].tap()
        let row = deckRow(app, named: name)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.buttons["study_card"].waitForExistence(timeout: 5))
        app.buttons["study_options"].tap()
        let write = app.buttons["study_write_kanji"]
        XCTAssertTrue(write.waitForExistence(timeout: 5))
        write.tap()
        let word = app.staticTexts["kanji_writing_word"]
        XCTAssertTrue(word.waitForExistence(timeout: 10))
        XCTAssertEqual(word.label, "□議", "The kanji to write is hidden; the rest of the word is the cue")
        let canvas = app.descendants(matching: .any)["kanji_writing_canvas"]
        XCTAssertTrue(canvas.exists)
        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
        attachScreenshot(app, name: "kanji-writing-drawn")
        XCTAssertTrue(app.buttons["kanji_writing_primary"].isEnabled, "A stroke was drawn: canvas \(canvas.frame) in \(app.frame)")
        app.buttons["kanji_writing_primary"].tap()
        let result = app.staticTexts["kanji_writing_result"]
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        XCTAssertTrue(word.label.contains("会"), "After checking, the word is shown whole: \(word.label)")
        attachScreenshot(app, name: "kanji-writing-checked")
        app.buttons["kanji_writing_primary"].tap()
        XCTAssertEqual(word.label, "会□")
    }

    /// K-14: a lesson with example sentences offers shadowing; the screen shows the server's sentence, can play it, and moves on.
    /// Recording needs the microphone (a permission prompt and real audio): NOT VERIFIED here.
    func testShadowingOpensFromALessonWithItsExampleSentences() {
        let app = makeApp()
        app.launch()
        openLevels(app)
        let start = app.buttons["home_start"]
        XCTAssertTrue(start.waitForExistence(timeout: 40))
        start.tap()
        app.buttons["level_lessons"].tap()
        let row = app.descendants(matching: .any).matching(identifier: "lesson_row_j5-01-greetings-intro").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        let shadowing = app.buttons["lesson_shadowing"]
        XCTAssertTrue(shadowing.waitForExistence(timeout: 20), "A lesson with examples offers shadowing")
        shadowing.tap()
        let sentence = app.staticTexts["shadowing_sentence"]
        XCTAssertTrue(sentence.waitForExistence(timeout: 10))
        let first = sentence.label
        XCTAssertFalse(first.isEmpty)
        app.buttons["shadowing_listen"].tap()
        XCTAssertFalse(app.buttons["shadowing_play"].exists, "Nothing recorded yet")
        attachScreenshot(app, name: "shadowing")
        app.buttons["shadowing_next"].tap()
        XCTAssertNotEqual(sentence.label, first, "The next example sentence")
    }

    // MARK: Cards: create, study, edit, persist, delete

    /// The whole learner journey on real UI and the real Realm store: make a deck, study it (flip, quiz, summary),
    /// add a card to it, relaunch the app and find the change, then delete it.
    func testDeckCanBeCreatedStudiedEditedPersistedAndDeleted() {
        let app = makeApp()
        app.launch()
        let name = "UI \(UUID().uuidString.prefix(6))"
        addTeardownBlock { self.deleteDeckIfPresent(named: name, orNamed: name) }
        openCards(app)

        // Create
        openNewDeckEditor(app)
        let nameField = app.textViews["deck_name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText(name)
        fillCard(app, index: 0, front: "dog", back: "cho")
        fillCard(app, index: 1, front: "cat", back: "meo")
        attachScreenshot(app, name: "editor-filled")
        app.buttons["save_deck"].tap()
        let row = deckRow(app, named: name)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "The saved deck appears in the library")

        // Study: flip and rate the first card (saved), flip and skip the second, summary
        row.tap()
        let card = app.buttons["study_card"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.label.contains("dog"))
        app.buttons["study_primary"].tap()
        XCTAssertTrue(waitForLabel(card, containing: "cho"), "The card flipped to its back")
        XCTAssertFalse(app.buttons["study_primary"].exists, "After the answer is shown the learner rates themselves")
        attachScreenshot(app, name: "study-rating")
        app.buttons["study_rate_remembered"].tap()
        XCTAssertTrue(app.staticTexts["study_save_status"].waitForExistence(timeout: 5), "A saved rating is confirmed")
        XCTAssertTrue(app.staticTexts["study_saved"].label.contains("1"), "One attempt is saved: \(app.staticTexts["study_saved"].label)")
        app.buttons["study_primary"].tap()
        XCTAssertTrue(waitForLabel(card, containing: "cat"))
        app.buttons["study_primary"].tap()
        app.buttons["study_skip_rating"].tap()
        XCTAssertTrue(app.otherElements["study_summary"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "study-summary")
        app.buttons["study_restart"].tap()
        XCTAssertTrue(app.buttons["study_card"].waitForExistence(timeout: 5))

        // Quiz: the right option is accepted, the primary button then moves on
        app.buttons["study_options"].tap()
        app.buttons["Trắc nghiệm"].tap()
        let correct = app.buttons["study_option_0"].label == "cho" ? app.buttons["study_option_0"] : app.buttons["study_option_1"]
        XCTAssertTrue(correct.waitForExistence(timeout: 5))
        correct.tap()
        XCTAssertTrue(app.staticTexts["study_feedback"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["study_feedback"].label, "Chính xác")
        attachScreenshot(app, name: "quiz-answered")

        // Edit from the study screen: the stored values are loaded, an added card is saved
        app.buttons["study_options"].tap()
        app.buttons["Sửa bộ thẻ"].tap()
        let editedName = app.textViews["deck_name"]
        XCTAssertTrue(editedName.waitForExistence(timeout: 5))
        XCTAssertEqual(editedName.value as? String, name)
        XCTAssertEqual(app.textViews.matching(identifier: "card_front").element(boundBy: 0).value as? String, "dog")
        app.cells["add_card"].tap()
        let newFront = app.textViews.matching(identifier: "card_front").element(boundBy: 2)
        XCTAssertTrue(newFront.waitForExistence(timeout: 5))
        newFront.typeText("bird")
        waitForDictionaryLookup(app)
        app.textViews.matching(identifier: "card_back").element(boundBy: 2).tap()
        app.textViews.matching(identifier: "card_back").element(boundBy: 2).typeText("chim")
        app.buttons["save_deck"].tap()
        XCTAssertTrue(app.buttons["study_card"].waitForExistence(timeout: 5), "Saving returns to the study screen")

        // The edit survives a relaunch of the app
        app.terminate()
        app.launch()
        openCards(app)
        let reloaded = deckRow(app, named: name)
        XCTAssertTrue(reloaded.waitForExistence(timeout: 10), "The deck is still there after relaunch")
        XCTAssertTrue(reloaded.label.contains("3 thẻ"), "The added card was saved: \(reloaded.label)")

        // Delete
        deleteDeckIfPresent(named: name, orNamed: name)
        app.terminate()
        app.launch()
        openCards(app)
        XCTAssertFalse(deckRow(app, named: name).waitForExistence(timeout: 3), "The deleted deck is gone after a relaunch")
    }

    /// With no matching deck the library says so instead of showing an empty table.
    func testSearchWithoutMatchesShowsAMessage() {
        let app = makeApp()
        app.launch()
        openCards(app)
        let name = "UI \(UUID().uuidString.prefix(6))"
        addTeardownBlock { self.deleteDeckIfPresent(named: name, orNamed: name) }
        openNewDeckEditor(app)
        let nameField = app.textViews["deck_name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText(name)
        fillCard(app, index: 0, front: "a", back: "b")
        fillCard(app, index: 1, front: "c", back: "d")
        app.buttons["save_deck"].tap()
        XCTAssertTrue(deckRow(app, named: name).waitForExistence(timeout: 10))
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("zzzz-no-such-deck")
        attachScreenshot(app, name: "search-no-results")
        XCTAssertTrue(app.staticTexts["Không có bộ thẻ phù hợp"].waitForExistence(timeout: 5), "A search without results says so")
        XCTAssertTrue(app.staticTexts["Không có gì khớp với “zzzz-no-such-deck”."].exists, "The message names the search that found nothing")
        // Clearing the search brings the deck back (and lets the cleanup in teardown reach its row).
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "zzzz-no-such-deck".count))
        XCTAssertTrue(deckRow(app, named: name).waitForExistence(timeout: 5), "Clearing the search lists the deck again")
    }

    /// Saving without a name or cards shows what is missing and keeps the editor open.
    func testSavingAnEmptyDeckShowsInlineProblems() {
        let app = makeApp()
        app.launch()
        openCards(app)
        openNewDeckEditor(app)
        XCTAssertTrue(app.buttons["save_deck"].waitForExistence(timeout: 5))
        app.buttons["save_deck"].tap()
        XCTAssertTrue(app.staticTexts["Hãy nhập tên bộ thẻ."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["save_deck"].exists, "The editor stays open")
        attachScreenshot(app, name: "editor-problems")
        app.buttons["close_deck_editor"].tap()
        XCTAssertTrue(app.tables["deck_library"].waitForExistence(timeout: 5), "A clean editor closes without a prompt")
    }

    /// Unsaved work from an earlier run is offered back; these tests want a blank editor.
    private func openNewDeckEditor(_ app: XCUIApplication) {
        app.buttons["create_deck_button"].tap()
        XCTAssertTrue(app.buttons["new_deck_manual"].waitForExistence(timeout: 5), "Creating a deck first offers typing it or generating it")
        app.buttons["new_deck_manual"].tap()
        let prompt = app.alerts["Tìm thấy bản nháp chưa lưu"]
        if prompt.waitForExistence(timeout: 4) { prompt.buttons["Bỏ bản nháp"].tap() }
    }

    /// Typing is autosaved as a draft; after the app is killed the editor offers it back and restores it.
    func testUnsavedDeckIsRecoveredAfterTheAppIsKilled() {
        let app = makeApp()
        app.launch()
        openCards(app)
        openNewDeckEditor(app)
        let name = "Draft \(UUID().uuidString.prefix(6))"
        let nameField = app.textViews["deck_name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText(name)
        fillCard(app, index: 0, front: "dog", back: "cho")
        sleep(2)   // the draft is written shortly after the last keystroke
        app.terminate()
        app.launch()
        openCards(app)
        app.buttons["create_deck_button"].tap()
        app.buttons["new_deck_manual"].tap()
        let prompt = app.alerts["Tìm thấy bản nháp chưa lưu"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5), "The unsaved draft is offered after a relaunch")
        attachScreenshot(app, name: "draft-offer")
        prompt.buttons["Khôi phục bản nháp"].tap()
        XCTAssertEqual(app.textViews["deck_name"].value as? String, name)
        XCTAssertEqual(app.textViews.matching(identifier: "card_front").element(boundBy: 0).value as? String, "dog")
        // Leave without saving and without leaving a draft behind for the next run.
        app.buttons["close_deck_editor"].tap()
        app.alerts.buttons["Bỏ thay đổi"].tap()
        XCTAssertTrue(app.tables["deck_library"].waitForExistence(timeout: 5))
    }

    // MARK: Deck creation: two methods, dictionary suggestions, picture search

    /// The two creation methods are offered side by side, and auto-generate opens its own screen with every choice.
    func testCreatingADeckOffersTypingOrGeneratingAndTheGeneratorShowsItsChoices() {
        let app = makeApp()
        app.launch()
        openCards(app)
        app.buttons["create_deck_button"].tap()
        XCTAssertTrue(app.buttons["new_deck_manual"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["new_deck_auto"].exists)
        attachScreenshot(app, name: "new-deck-options")
        app.buttons["new_deck_auto"].tap()
        XCTAssertTrue(app.segmentedControls["generator_level"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.segmentedControls["generator_level"].buttons.count, 5, "N5 to N1")
        for type in ["lexeme", "kanji", "grammar"] { XCTAssertTrue(app.buttons["generator_type_\(type)"].exists, type) }
        XCTAssertTrue(app.buttons["generator_direction"].exists)
        XCTAssertTrue(app.sliders["generator_count"].exists)
        XCTAssertTrue(app.buttons["generate_deck"].exists)
        // Signed out the primary action is disabled and the summary offers signing in; signed in it waits for the count.
        let summary = app.otherElements["generator_summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        attachScreenshot(app, name: "generator")
        app.buttons["close_generator"].tap()
        XCTAssertTrue(app.tables["deck_library"].waitForExistence(timeout: 5), "Closing the generator returns to the library")
    }

    func testContentTermsCanBeReadFromSettings() {
        let app = makeApp(language: "en", locale: "en_US")
        app.launchArguments += ["-InitialTab", "4", "-disableAds"]
        app.launch()
        XCTAssertTrue(app.tables["settings_list"].waitForExistence(timeout: 40))
        let terms = app.cells["setting_terms"]
        let list = app.tables["settings_list"]
        for _ in 0..<5 where !terms.isHittable { list.swipeUp() }
        XCTAssertTrue(terms.isHittable)
        terms.tap()
        let body = app.staticTexts["content_terms_text"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        XCTAssertTrue(body.label.contains("zero tolerance"))
        attachScreenshot(app, name: "terms-screen")
    }

    func testContactInformationIsReachableFromSettings() {
        let app = makeApp(language: "en", locale: "en_US")
        app.launchArguments += ["-InitialTab", "4", "-disableAds"]
        app.launch()

        let list = app.tables["settings_list"]
        XCTAssertTrue(list.waitForExistence(timeout: 40))
        let contact = list.cells["setting_support"]
        for _ in 0..<5 where !contact.isHittable { list.swipeUp() }
        XCTAssertTrue(contact.isHittable)
        contact.tap()

        let dialog = app.alerts["Contact"]
        XCTAssertTrue(dialog.waitForExistence(timeout: 5))
        XCTAssertTrue(dialog.staticTexts["support@kiokoto.com"].exists)
        XCTAssertTrue(dialog.buttons["Copy email address"].exists)
        XCTAssertTrue(dialog.buttons["Send website feedback"].exists)
    }

    /// Uses a disposable local account with one own deck and a public deck by another account.
    func testLiveDeckModerationAndSharingConsent() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let email = environment["FLASHCARD_UGC_EMAIL"], let password = environment["FLASHCARD_UGC_PASSWORD"],
              let publicID = environment["FLASHCARD_UGC_PUBLIC_DECK"], let ownID = environment["FLASHCARD_UGC_OWN_DECK"]
        else { throw XCTSkip("No disposable local moderation fixtures supplied") }

        let app = makeApp(language: "en", locale: "en_US")
        app.launchArguments += ["-InitialTab", "4", "-disableAds"]
        app.launch()
        XCTAssertTrue(app.tables["settings_list"].waitForExistence(timeout: 40))
        if app.buttons["setting_sign_in"].waitForExistence(timeout: 8) {
            app.buttons["setting_sign_in"].tap()
            submitLogin(app, email: email, password: password)
            XCTAssertTrue(app.tabBars.buttons["tab_cards"].waitForExistence(timeout: 20))
        }

        openCards(app)
        app.buttons.matching(identifier: "cards_scope_publicDecks").firstMatch.tap()
        let publicDeck = app.cells["remote_deck_row_" + publicID]
        XCTAssertTrue(publicDeck.waitForExistence(timeout: 15))
        publicDeck.tap()
        let menu = app.buttons["remote_deck_menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        menu.tap()
        app.buttons["Report deck"].tap()
        let report = app.alerts["Report this deck"]
        XCTAssertTrue(report.waitForExistence(timeout: 5))
        attachScreenshot(app, name: "report-sheet")
        report.buttons["Cancel"].tap()

        menu.tap()
        app.buttons["Block author"].tap()
        let block = app.alerts["Block this author?"]
        XCTAssertTrue(block.waitForExistence(timeout: 5))
        attachScreenshot(app, name: "block-confirmation")
        block.buttons["Cancel"].tap()
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons.matching(identifier: "cards_scope_recent").firstMatch.tap()
        let ownDeck = app.cells["remote_deck_row_" + ownID]
        XCTAssertTrue(ownDeck.waitForExistence(timeout: 15))
        ownDeck.tap()
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        menu.tap()
        app.buttons["Share link"].tap()
        let share = app.buttons["content_terms_share"]
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        XCTAssertFalse(share.isEnabled)
        app.buttons["content_terms_link"].tap()
        XCTAssertTrue(app.staticTexts["content_terms_text"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        let accept = app.buttons["content_terms_accept"]
        accept.tap()
        XCTAssertTrue(share.isEnabled)
        attachScreenshot(app, name: "sharing-consent")
        accept.tap()
        XCTAssertFalse(share.isEnabled)
        let sheetNavigation = app.navigationBars["Share link"]
        sheetNavigation.buttons["Cancel"].tap()
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
    }

    /// Needs a disposable local account (TEST_RUNNER_FLASHCARD_E2E_EMAIL / _PASSWORD) and a signed (ad-hoc) build for the Keychain.
    /// The real server creates the deck and the app imports its real cards: the editor opens with filled-in cards and the
    /// deck is in the library. Generation is not idempotent, so this runs once per tap and the deck is deleted afterwards.
    func testLiveAutoGenerateCreatesARealDeckWithServerCards() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let email = environment["FLASHCARD_E2E_EMAIL"], let password = environment["FLASHCARD_E2E_PASSWORD"] else {
            throw XCTSkip("No disposable local account supplied")
        }
        let app = makeApp()
        app.launch()
        openLogin(app)
        submitLogin(app, email: email, password: password)
        XCTAssertTrue(app.tabBars.buttons["tab_levels"].waitForExistence(timeout: 20), "Successful login lands on Main")
        openCards(app)

        let name = "UI gen \(UUID().uuidString.prefix(6))"
        addTeardownBlock { self.deleteDeckIfPresent(named: name, orNamed: name) }
        app.buttons["create_deck_button"].tap()
        XCTAssertTrue(app.buttons["new_deck_auto"].waitForExistence(timeout: 5))
        app.buttons["new_deck_auto"].tap()
        let nameField = app.textFields["generator_name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        // The field starts with a suggested name: delete it, then type ours.
        nameField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (nameField.value as? String ?? "").count))
        nameField.typeText(name)
        app.keyboards.buttons["Done"].tap()

        // The server counts the cards it can supply (N5 vocabulary is the seeded content) before anything is created.
        let generate = app.buttons["generate_deck"]
        let enabled = NSPredicate(format: "isEnabled == true")
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: enabled, object: generate)], timeout: 20), .completed,
                       "The server reports enough N5 cards to generate")
        attachScreenshot(app, name: "generator-ready")
        generate.tap()

        // The deck opens in the editor with the server's cards.
        let firstFront = app.textViews.matching(identifier: "card_front").element(boundBy: 0)
        XCTAssertTrue(firstFront.waitForExistence(timeout: 30), "The generated cards are opened for review")
        XCTAssertFalse((firstFront.value as? String ?? "").isEmpty, "The first card has real front text")
        attachScreenshot(app, name: "generated-deck-editor")
        app.buttons["close_deck_editor"].tap()
        XCTAssertTrue(app.tables["deck_library"].waitForExistence(timeout: 5))
        XCTAssertTrue(deckRow(app, named: name).waitForExistence(timeout: 10), "The generated deck is in the library")
    }

    /// After the flip the card shows example sentences from the dictionary API (hidden before it), which can be hidden,
    /// read aloud and copied; the card style is chosen from a sheet and remembered.
    func testStudyShowsExampleSentencesAfterTheFlipAndTheCardStyleCanBeChosen() {
        let app = makeApp(pinCardStyle: false)
        app.launch()
        openCards(app)
        let name = "UI \(UUID().uuidString.prefix(6))"
        addTeardownBlock { self.deleteDeckIfPresent(named: name, orNamed: name) }
        openNewDeckEditor(app)
        let nameField = app.textViews["deck_name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText(name)
        fillCard(app, index: 0, front: "犬", back: "chó")
        fillCard(app, index: 1, front: "猫", back: "mèo")
        app.buttons["save_deck"].tap()
        let row = deckRow(app, named: name)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        let card = app.buttons["study_card"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))

        XCTAssertFalse(app.buttons["study_example_speak_0"].exists, "The front must not show sentences")
        app.buttons["study_primary"].tap()
        let speak = app.buttons["study_example_speak_0"]
        XCTAssertTrue(speak.waitForExistence(timeout: 20), "Example sentences for 犬 come from the API")
        XCTAssertTrue(app.buttons["study_example_copy_0"].exists)
        attachScreenshot(app, name: "study-examples")

        app.buttons["study_example_copy_0"].tap()
        XCTAssertTrue(waitForLabel(app.buttons["study_example_copy_0"], containing: "Đã sao chép"), "Copying is confirmed")

        let toggle = app.buttons["study_examples_toggle"]
        if waitForLabel(toggle, containing: "Hiện", timeout: 1) { toggle.tap() }   // a run that stopped half way left it collapsed
        XCTAssertTrue(waitForLabel(toggle, containing: "Ẩn"), "The panel is open")
        toggle.tap()
        XCTAssertTrue(waitForLabel(toggle, containing: "Hiện"), "The panel collapsed")
        XCTAssertFalse(speak.exists)
        toggle.tap()
        XCTAssertTrue(app.buttons["study_example_speak_0"].waitForExistence(timeout: 5), "The panel expanded again")

        // Card style: the sheet marks the current style, a choice is remembered and the default can be restored.
        func tile(_ slug: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: "card_style_\(slug)").firstMatch }
        app.buttons["study_options"].tap()
        app.buttons["study_card_style"].tap()
        XCTAssertTrue(tile("minimal-ink").waitForExistence(timeout: 5))
        tile("default").tap()   // the style persists between runs: start from the app's own card
        XCTAssertTrue(tile("default").isSelected)
        tile("minimal-ink").tap()
        XCTAssertFalse(tile("default").isSelected, "Only one style is marked")
        XCTAssertTrue(tile("minimal-ink").isSelected)
        attachScreenshot(app, name: "card-style-sheet")
        app.buttons["card_style_done"].tap()
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        app.buttons["study_options"].tap()
        app.buttons["study_card_style"].tap()
        XCTAssertTrue(tile("minimal-ink").waitForExistence(timeout: 5))
        XCTAssertTrue(tile("minimal-ink").isSelected, "The choice is remembered")
        tile("default").tap()
        XCTAssertTrue(tile("default").isSelected)
        app.buttons["card_style_done"].tap()
    }

    func testOnboardingStartsRealSessionAndSavesAnswers() {
        let app = makeApp()
        app.launchArguments += ["-ResetOnboarding", "-disableAds"]
        app.launch()
        let primary = app.buttons["onboarding_primary_button"]
        let scroll = app.scrollViews["onboarding_scroll_view"]
        XCTAssertTrue(primary.waitForExistence(timeout: 15))
        let travel = app.buttons["onboarding_goal_travel"]
        if !travel.isHittable { scroll.swipeUp() }
        travel.tap()
        primary.tap()
        let level = app.buttons["onboarding_level_n4"]
        XCTAssertTrue(level.waitForExistence(timeout: 5))
        level.tap()
        primary.tap()

        let prompt = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        primary.tap()
        let deny = prompt.buttons.matching(NSPredicate(format: "label IN %@", ["Don’t Allow", "Don't Allow", "Không cho phép"])).firstMatch
        if deny.waitForExistence(timeout: 4) { deny.tap() }
        XCTAssertTrue(app.otherElements["onboarding_first_session_card"].waitForExistence(timeout: 8))
        let travelStarter = app.staticTexts["Thẻ nhập môn du lịch"].exists
        app.buttons["onboarding_primary_button"].tap()
        let card = app.buttons["study_card"]
        XCTAssertTrue(card.waitForExistence(timeout: 8))
        if travelStarter { XCTAssertTrue(card.label.contains("まもなく")) }
        let summary = app.otherElements["study_summary"]
        var answers = 0
        while !summary.exists && answers < 5 {
            app.buttons["study_primary"].tap()
            app.buttons["study_rate_remembered"].tap()
            XCTAssertTrue(app.staticTexts["study_save_status"].waitForExistence(timeout: 5))
            answers += 1
            app.buttons["study_primary"].tap()
        }
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(answers, 0)
        if travelStarter { XCTAssertEqual(answers, 5) }
        XCTAssertTrue(app.staticTexts["study_saved"].label.contains("\(answers)"))
        attachScreenshot(app, name: "onboarding-first-session-summary")
    }

    func testTodayOpensASavedWordAndShowsTheRecordedStudyDay() {
        let app = makeApp()
        app.launchArguments.append("-disableAds")
        app.launch()
        openCards(app)
        let name = "Nihongo \(UUID().uuidString.prefix(4))"
        addTeardownBlock { self.deleteDeckIfPresent(named: name, orNamed: name) }
        openNewDeckEditor(app)
        let nameField = app.textViews["deck_name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText(name)
        fillCard(app, index: 0, front: "会議", back: "cuộc họp")
        fillCard(app, index: 1, front: "資料", back: "tài liệu")
        app.buttons["save_deck"].tap()
        XCTAssertTrue(deckRow(app, named: name).waitForExistence(timeout: 10))

        app.tabBars.buttons["tab_levels"].tap()
        let primary = app.buttons["today_primary"]
        XCTAssertTrue(primary.waitForExistence(timeout: 10))
        let chooser = app.buttons["today_deck_row"]
        if !chooser.exists || !chooser.label.hasSuffix(name) {
            (chooser.exists ? chooser : primary).tap()
            let choice = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
            XCTAssertTrue(choice.waitForExistence(timeout: 5))
            choice.tap()
        }
        primary.tap()
        XCTAssertTrue(app.buttons["study_card"].waitForExistence(timeout: 5))
        app.buttons["study_primary"].tap()
        app.buttons["study_rate_remembered"].tap()
        XCTAssertTrue(app.staticTexts["study_save_status"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(primary.waitForExistence(timeout: 5))
        attachScreenshot(app, name: "today-after-real-review")

        let word = app.buttons["today_featured_word"]
        XCTAssertTrue(word.isHittable)
        let headword = word.label.contains("会議") ? "会議" : "資料"
        let meaning = headword == "会議" ? "cuộc họp" : "tài liệu"
        XCTAssertTrue(word.label.contains(headword) && word.label.contains(meaning))
        let week = app.otherElements["today_week"]
        XCTAssertTrue(week.isHittable)
        XCTAssertEqual(week.descendants(matching: .any).matching(NSPredicate(format: "value == %@", "Đã học")).count, 1)
        XCTAssertFalse(app.buttons["today_resume_card"].exists)

        word.tap()
        let detail = app.scrollViews["today_featured_detail"]
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        XCTAssertTrue(detail.staticTexts[headword].exists)
        XCTAssertTrue(detail.staticTexts[meaning].exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(primary.isHittable)
    }

    /// Today offers the deck the learner studies, starts a session on it, then shows what was saved; the session length can be
    /// changed and the levels are one tap away. Real UI, real Realm.
    func testTodayStartsASessionAndShowsWhatWasSavedAndTheSessionLengthCanBeChanged() {
        let app = makeApp()
        app.launch()
        openCards(app)
        let name = "UI \(UUID().uuidString.prefix(6))"
        addTeardownBlock { self.deleteDeckIfPresent(named: name, orNamed: name) }
        openNewDeckEditor(app)
        let nameField = app.textViews["deck_name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText(name)
        fillCard(app, index: 0, front: "dog", back: "cho")
        fillCard(app, index: 1, front: "cat", back: "meo")
        app.buttons["save_deck"].tap()
        XCTAssertTrue(deckRow(app, named: name).waitForExistence(timeout: 10))

        // Today: with several decks the learner chooses once; the choice is the deck planned.
        app.tabBars.buttons["tab_levels"].tap()
        let primary = app.buttons["today_primary"]
        XCTAssertTrue(primary.waitForExistence(timeout: 10))
        // A deck chosen in an earlier run may still be the one planned: choose this one through the row, or through the button
        // when nothing is chosen yet.
        let chooser = primary.label.contains("Chọn bộ thẻ") ? primary : app.buttons["today_deck_row"]
        chooser.tap()
        let choice = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
        // The deck's name is on the hero's deck chip, and the chip changes the deck.
        XCTAssertTrue(app.buttons["today_deck_row"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["today_deck_row"].label.hasSuffix(name), "The hero names the deck being studied")
        let headline = app.staticTexts["today_focus_headline"]
        XCTAssertTrue(headline.waitForExistence(timeout: 5))
        XCTAssertTrue(headline.label.contains("2") && headline.label.contains("cần luyện"),
                      "A new deck of two cards: practise it, nothing is 'due': \(headline.label)")
        attachScreenshot(app, name: "today-practice")

        // The session length is a choice and is kept.
        app.buttons["today_time_row"].tap()
        let ten = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "10 phút")).firstMatch
        XCTAssertTrue(ten.waitForExistence(timeout: 5))
        ten.tap()
        XCTAssertTrue(app.buttons["today_time_row"].label.contains("10"))
        let progress = app.otherElements["today_progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        let reviewedBefore = Int(progress.label.components(separatedBy: "/").first?.components(separatedBy: CharacterSet.decimalDigits.inverted).last(where: { !$0.isEmpty }) ?? "") ?? 0

        // A saved answer survives termination, and the run resumes on the next unanswered card.
        primary.tap()
        XCTAssertTrue(app.buttons["study_card"].waitForExistence(timeout: 5))
        app.buttons["study_primary"].tap()
        app.buttons["study_rate_remembered"].tap()
        XCTAssertTrue(app.staticTexts["study_save_status"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(primary.waitForExistence(timeout: 10))
        XCTAssertEqual(primary.label, "Tiếp tục ôn")
        XCTAssertTrue(progress.label.contains("\(reviewedBefore + 1)/30"), "Daily goal reflects the saved attempt: \(progress.label)")
        primary.tap()
        let resumed = app.buttons["study_card"]
        XCTAssertTrue(resumed.waitForExistence(timeout: 5))
        XCTAssertTrue(resumed.label.contains("cat"), "The next unreviewed card is shown")
        app.buttons["study_primary"].tap()
        app.buttons["study_rate_review"].tap()
        XCTAssertTrue(app.staticTexts["study_save_status"].waitForExistence(timeout: 5))
        app.buttons["study_primary"].tap()
        XCTAssertTrue(app.otherElements["study_summary"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "today-resumed-summary")
        let done = app.buttons["study_done"]
        for _ in 0..<3 where !done.isHittable { app.swipeUp() }
        done.tap()
        XCTAssertTrue(primary.waitForExistence(timeout: 5))
        XCTAssertNotEqual(primary.label, "Tiếp tục ôn", "A finished session is not offered again")
        XCTAssertTrue(progress.label.contains("\(reviewedBefore + 2)/30"), "Both saved answers appear in the daily total")
        let week = app.buttons["today_week_open"]
        for _ in 0..<3 where !week.isHittable { app.swipeUp() }
        XCTAssertTrue(week.isHittable)
        week.tap()
        XCTAssertTrue(app.staticTexts["Thẻ đã ôn"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Bài đã hoàn tất"].exists)
        XCTAssertTrue(app.staticTexts["today_exam_estimate"].exists)
        attachScreenshot(app, name: "today-weekly-progress")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Levels are reachable from Discover, and the Today tab returns to Today.
        openLevels(app)
        XCTAssertTrue(app.tables["home_levels"].waitForExistence(timeout: 20))
        app.tabBars.buttons["tab_levels"].tap()
        XCTAssertTrue(app.buttons["today_primary"].waitForExistence(timeout: 5))
    }

    /// An answer that cannot be saved is never shown as saved: the learner stays on the card, can try again, and the count only
    /// moves once the save worked. The first save is made to fail by a debug launch argument.
    func testAFailedSaveKeepsTheLearnerOnTheCardUntilItIsRetried() {
        let app = makeApp()
        app.launchArguments += ["-FailReviewSaves", "1"]
        app.launch()
        openCards(app)
        let name = "UI \(UUID().uuidString.prefix(6))"
        addTeardownBlock { self.deleteDeckIfPresent(named: name, orNamed: name) }
        openNewDeckEditor(app)
        let nameField = app.textViews["deck_name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText(name)
        fillCard(app, index: 0, front: "dog", back: "cho")
        fillCard(app, index: 1, front: "cat", back: "meo")
        app.buttons["save_deck"].tap()
        let row = deckRow(app, named: name)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()

        let card = app.buttons["study_card"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        app.buttons["study_primary"].tap()
        XCTAssertTrue(waitForLabel(card, containing: "cho"))
        app.buttons["study_rate_remembered"].tap()

        let retry = app.buttons["study_retry_save"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5), "A failed save offers a retry")
        attachScreenshot(app, name: "study-save-failed")
        XCTAssertTrue(app.staticTexts["study_save_status"].exists)
        XCTAssertTrue(app.staticTexts["study_saved"].label.contains("0"), "Nothing counts as saved: \(app.staticTexts["study_saved"].label)")
        XCTAssertFalse(app.buttons["study_primary"].exists, "The learner cannot move on with an unsaved answer")
        XCTAssertFalse(app.buttons["study_rate_remembered"].exists)
        XCTAssertTrue(card.label.contains("cho"), "The answer stays on screen")

        // Leaving with an unsaved answer asks first and staying changes nothing.
        app.buttons["study_leave_unsaved"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5), "Leaving with an unsaved answer asks first")
        app.alerts.buttons["Ở lại"].tap()
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["study_saved"].label.contains("0"))

        retry.tap()
        XCTAssertTrue(app.buttons["study_primary"].waitForExistence(timeout: 5), "After the retry worked the learner can move on")
        XCTAssertFalse(retry.exists)
        XCTAssertTrue(app.staticTexts["study_saved"].label.contains("1"), "Now it counts: \(app.staticTexts["study_saved"].label)")

        // Leaving with everything saved needs no question.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertFalse(app.alerts.firstMatch.waitForExistence(timeout: 1))
        XCTAssertTrue(deckRow(app, named: name).waitForExistence(timeout: 5))
    }

    /// The learner can add, edit and remove sentences on a card. Removing the server's sentence only hides it (and it can
    /// be restored); what the learner wrote is deleted; changes survive leaving the card. Needs the local backend.
    func testExampleSentencesCanBeAddedEditedRemovedAndRestored() {
        let app = makeApp()
        app.launch()
        openCards(app)
        let name = "UI \(UUID().uuidString.prefix(6))"
        addTeardownBlock { self.deleteDeckIfPresent(named: name, orNamed: name) }
        openNewDeckEditor(app)
        let nameField = app.textViews["deck_name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText(name)
        fillCard(app, index: 0, front: "犬", back: "chó")
        fillCard(app, index: 1, front: "猫", back: "mèo")
        app.buttons["save_deck"].tap()
        let row = deckRow(app, named: name)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.buttons["study_card"].waitForExistence(timeout: 5))
        app.buttons["study_primary"].tap()
        XCTAssertTrue(app.buttons["study_example_speak_0"].waitForExistence(timeout: 20), "The server's sentences are the default")

        func tags() -> [String] {
            app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@", "study_example_tag_")).allElementsBoundByIndex.map(\.label)
        }
        func rowCount() -> Int { app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "study_example_more_")).count }
        func fillEditor(_ sentence: String, meaning: String = "") {
            let field = app.textViews["example_editor_japanese"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            field.typeText(sentence)
            if !meaning.isEmpty {
                app.textViews["example_editor_translation"].tap()
                app.textViews["example_editor_translation"].typeText(meaning)
            }
        }
        let initialRows = rowCount()
        XCTAssertGreaterThan(initialRows, 0)
        XCTAssertTrue(tags().isEmpty)

        // Add: a sentence of the learner's own, listed after the server's.
        app.buttons["study_examples_add"].tap()
        fillEditor("私は犬を飼っています。", meaning: "Tôi nuôi chó.")
        attachScreenshot(app, name: "example-editor")
        app.buttons["example_editor_save"].tap()
        XCTAssertTrue(app.staticTexts["study_example_tag_\(initialRows)"].waitForExistence(timeout: 5))
        XCTAssertEqual(rowCount(), initialRows + 1)
        XCTAssertEqual(tags().count, 1)

        // The same sentence twice is refused and the form stays open with the reason.
        app.buttons["study_examples_add"].tap()
        fillEditor("私は犬を飼っています。")
        app.buttons["example_editor_save"].tap()
        XCTAssertTrue(app.staticTexts["example_editor_problem"].waitForExistence(timeout: 5))
        app.buttons["example_editor_cancel"].tap()
        app.alerts.buttons["Bỏ"].tap()   // typing is not thrown away without asking
        XCTAssertTrue(app.buttons["study_examples_add"].waitForExistence(timeout: 5))
        XCTAssertEqual(rowCount(), initialRows + 1)

        // Edit a server sentence: it becomes the learner's version, tagged.
        app.buttons["study_example_more_0"].tap()
        app.buttons["Sửa"].tap()
        let field = app.textViews["example_editor_japanese"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertFalse((field.value as? String ?? "").isEmpty, "The form starts from the sentence")
        app.textViews["example_editor_translation"].tap()
        app.textViews["example_editor_translation"].typeText(" (đã sửa)")
        app.buttons["example_editor_save"].tap()
        XCTAssertTrue(app.staticTexts["study_example_tag_0"].waitForExistence(timeout: 5))
        XCTAssertEqual(tags().count, 2)
        attachScreenshot(app, name: "examples-edited")

        // Remove a server sentence: asked first, then only hidden; it can be restored.
        app.buttons["study_example_more_1"].tap()
        app.buttons["Gỡ khỏi ví dụ của tôi"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        app.alerts.buttons["Huỷ"].tap()
        XCTAssertEqual(rowCount(), initialRows + 1, "Cancelling the question changes nothing")
        app.buttons["study_example_more_1"].tap()
        app.buttons["Gỡ khỏi ví dụ của tôi"].tap()
        app.alerts.buttons["Gỡ"].tap()
        XCTAssertTrue(app.buttons["study_examples_restore"].waitForExistence(timeout: 5))
        XCTAssertEqual(rowCount(), initialRows)

        // The changes stay when the learner leaves the card and comes back.
        app.buttons["study_skip_rating"].tap()   // next card
        app.buttons["study_previous"].tap()
        app.buttons["study_primary"].tap()   // flip again
        XCTAssertTrue(app.buttons["study_examples_restore"].waitForExistence(timeout: 20))
        XCTAssertEqual(tags().count, 2)

        // Restore the removed one; delete the learner's own sentence (final); bring back the original text.
        app.buttons["study_examples_restore"].tap()
        XCTAssertFalse(app.buttons["study_examples_restore"].exists)
        XCTAssertEqual(rowCount(), initialRows + 1)
        let mine = app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS[c] %@", "study_example_tag_", "BẠN")).allElementsBoundByIndex
        XCTAssertEqual(mine.count, 2)
        app.buttons["study_example_more_\(initialRows)"].tap()
        app.buttons["Xoá"].tap()
        app.alerts.buttons["Xoá"].tap()
        XCTAssertTrue(waitForCount(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "study_example_more_")), equals: initialRows))
        app.buttons["study_example_more_0"].tap()
        app.buttons["Khôi phục bản gốc"].tap()
        XCTAssertTrue(waitForCount(app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@", "study_example_tag_")), equals: 0), "Back to the server's sentences")
    }

    /// Typing a Japanese word offers dictionary entries; choosing one fills the card, and a field the learner already
    /// wrote is left alone.
    func testTypingAJapaneseWordOffersDictionaryEntriesThatFillTheCard() {
        let app = makeApp()
        app.launch()
        openCards(app)
        let name = "UI \(UUID().uuidString.prefix(6))"
        addTeardownBlock { self.deleteDeckIfPresent(named: name, orNamed: name) }
        openNewDeckEditor(app)
        let nameField = app.textViews["deck_name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText(name)
        let front = app.textViews.matching(identifier: "card_front").element(boundBy: 0)
        front.tap()
        front.typeText("犬")
        let suggestion = app.buttons["dictionary_suggestion_1"]
        XCTAssertTrue(suggestion.waitForExistence(timeout: 10), "The dictionary API answers")
        attachScreenshot(app, name: "dictionary-suggestions")
        suggestion.tap()
        let back = app.textViews.matching(identifier: "card_back").element(boundBy: 0)
        XCTAssertFalse((back.value as? String ?? "").isEmpty, "The meaning was filled in")
        XCTAssertTrue((front.value as? String ?? "").contains("犬"), "The Japanese word stays on the front")
        XCTAssertFalse(app.buttons["dictionary_suggestion_1"].exists, "The bar clears after choosing")
        attachScreenshot(app, name: "dictionary-applied")
        app.buttons["close_deck_editor"].tap()
        app.alerts.buttons["Bỏ thay đổi"].tap()
        XCTAssertTrue(app.tables["deck_library"].waitForExistence(timeout: 5))
    }

    /// Picture search is reachable from a card, says honestly when it cannot help, and never blocks the editor.
    func testPictureSearchOpensFromACardAndCanBeClosed() {
        let app = makeApp()
        app.launch()
        openCards(app)
        openNewDeckEditor(app)
        let front = app.textViews.matching(identifier: "card_front").element(boundBy: 0)
        XCTAssertTrue(front.waitForExistence(timeout: 5))
        front.tap()
        front.typeText("chó")
        app.buttons.matching(identifier: "card_picture").element(boundBy: 0).tap()
        let find = app.buttons["Tìm ảnh…"]
        XCTAssertTrue(find.waitForExistence(timeout: 5), "The picture menu offers a search next to Photos and a web address")
        find.tap()
        XCTAssertTrue(app.otherElements["picture_search_state"].waitForExistence(timeout: 10)
                      || app.collectionViews["picture_search_results"].waitForExistence(timeout: 1))
        attachScreenshot(app, name: "picture-search")
        app.buttons["picture_search_close"].tap()
        XCTAssertTrue(app.buttons["save_deck"].waitForExistence(timeout: 5), "Editing continues after the search is closed")
        app.buttons["close_deck_editor"].tap()
        app.alerts.buttons["Bỏ thay đổi"].tap()
    }

    private func openCards(_ app: XCUIApplication) {
        let cards = app.tabBars.buttons["tab_cards"]
        XCTAssertTrue(cards.waitForExistence(timeout: 40))
        cards.tap()
        XCTAssertTrue(app.tables["deck_library"].waitForExistence(timeout: 10))
    }

    private func waitForCount(_ query: XCUIElementQuery, equals count: Int, timeout: TimeInterval = 5) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while query.count != count, Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
        return query.count == count
    }

    private func waitForLabel(_ element: XCUIElement, containing text: String, timeout: TimeInterval = 5) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: timeout) == .completed
    }

    /// The dictionary bar above the keyboard asks the API after the learner stops typing and changes the layout when it
    /// answers; a test that taps the next field meanwhile can hit a chip. Wait until the lookup is no longer running.
    private func waitForDictionaryLookup(_ app: XCUIApplication, timeout: TimeInterval = 10) {
        let searching = app.staticTexts["Đang tra từ điển…"]
        let deadline = Date().addingTimeInterval(timeout)
        // The lookup starts after a 300 ms pause, so give it a moment to appear before waiting for it to finish.
        _ = searching.waitForExistence(timeout: 1)
        while searching.exists, Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
    }

    private func fillCard(_ app: XCUIApplication, index: Int, front: String, back: String) {
        let frontField = app.textViews.matching(identifier: "card_front").element(boundBy: index)
        if !frontField.isHittable { app.tables["deck_editor_table"].swipeUp() }
        frontField.tap()
        frontField.typeText(front)
        waitForDictionaryLookup(app)
        let backField = app.textViews.matching(identifier: "card_back").element(boundBy: index)
        backField.tap()
        backField.typeText(back)
    }

    private func deckRow(_ app: XCUIApplication, named name: String) -> XCUIElement {
        app.cells.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", "deck_row_", name)).firstMatch
    }

    /// Cleans up the deck a test made (whichever name it ended with) through the editor's "Delete deck", so runs do not
    /// accumulate decks. Best effort: it only acts when the library is on screen.
    private func deleteDeckIfPresent(named first: String, orNamed second: String) {
        let app = XCUIApplication()
        guard app.state == .runningForeground else { return }
        if !app.tables["deck_library"].exists, app.tabBars.buttons["tab_cards"].exists { app.tabBars.buttons["tab_cards"].tap() }
        guard app.tables["deck_library"].waitForExistence(timeout: 3) else { return }
        for name in first == second ? [first] : [first, second] {
            let row = deckRow(app, named: name)
            guard row.waitForExistence(timeout: 2) else { continue }
            // Bring the list to its top (the large title / search field overlap a scrolled list), then tap the row's centre.
            app.tables["deck_library"].swipeDown()
            row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            guard app.buttons["study_options"].waitForExistence(timeout: 5) else { continue }
            app.buttons["study_options"].tap()
            app.buttons["Sửa bộ thẻ"].tap()
            guard app.buttons["deck_more"].waitForExistence(timeout: 5) else { continue }
            app.buttons["deck_more"].tap()
            app.buttons["Xoá bộ thẻ"].tap()
            let confirm = app.alerts.buttons["Xoá"]
            if confirm.waitForExistence(timeout: 3) { confirm.tap() }
            _ = app.tables["deck_library"].waitForExistence(timeout: 5)
        }
    }

    private func attachScreenshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: Learn from Life (the hub on Today)

    /// Brings a hub card into view to be tapped: the card strip scrolls sideways, Today scrolls down. A ready card is opened by a tap on it.
    private func revealLifeCard(_ app: XCUIApplication, idPrefix: String, timeout: TimeInterval = 40) -> XCUIElement? {
        let card = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH %@", "life_card_\(idPrefix)")).firstMatch
        let strip = app.scrollViews["today_life_cards"]
        guard strip.waitForExistence(timeout: timeout) else { return nil }
        let today = app.scrollViews["today_screen"]
        var attempts = 0
        while !(card.exists && card.isHittable) && attempts < 14 {
            if strip.isHittable, !card.exists || card.frame.minX > app.frame.maxX || card.frame.maxX < 0 { strip.swipeLeft() }
            else { today.swipeUp() }
            attempts += 1
        }
        return card.exists && card.isHittable ? card : nil
    }

    /// Opens a lesson from Today and runs it to the save step, typing `answer` into the recall exercise and picking choice `pick`.
    /// Returns the feedback text of the recall exercise.
    @discardableResult
    private func playLifeLesson(_ app: XCUIApplication, idPrefix: String, answer: String, pick: Int = 0) throws -> String {
        guard let open = revealLifeCard(app, idPrefix: idPrefix) else {
            throw XCTSkip("The \(idPrefix) card is not on Today (the backend does not offer it, or the build points elsewhere).")
        }
        open.tap()
        XCTAssertTrue(app.staticTexts["life_story_title"].waitForExistence(timeout: 10), "The story opens")
        let story = app.scrollViews["life_screen"]
        let start = app.buttons["life_story_start"]
        var swipes = 0
        while !start.isHittable && swipes < 8 { story.swipeUp(); swipes += 1 }
        start.tap()

        let field = app.textFields["life_answer_field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "The recall exercise asks for a typed answer")
        field.tap()
        field.typeText(answer)
        app.buttons["life_primary"].tap()
        let feedback = app.otherElements["life_feedback"]
        XCTAssertTrue(feedback.waitForExistence(timeout: 5), "Feedback follows the answer")
        let text = feedback.label
        app.buttons["life_primary"].tap()                              // next

        let choice = app.buttons["life_choice_\(pick)"]
        XCTAssertTrue(choice.waitForExistence(timeout: 5), "The second exercise is a choice")
        choice.tap()
        app.buttons["life_primary"].tap()                              // check
        XCTAssertTrue(app.otherElements["life_feedback"].waitForExistence(timeout: 5))
        app.buttons["life_primary"].tap()                              // see results
        XCTAssertTrue(app.buttons["life_save_primary"].waitForExistence(timeout: 5), "The save step follows the exercises")
        return text
    }

    /// Saves the words, continues, and returns to Today.
    private func saveLifeWordsAndReturn(_ app: XCUIApplication) -> String {
        app.buttons["life_save_primary"].tap()
        let saved = app.otherElements["life_save_done"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5), "Saved is reported after the store accepted the words")
        let message = saved.label
        app.buttons["life_save_primary"].tap()                         // continue
        XCTAssertTrue(app.staticTexts["life_done_title"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.otherElements["life_done_save"].exists)
        app.buttons["life_done_back"].tap()
        return message
    }

    func testTheLifeHubShowsTheDateAndTheLabelledCardsOnToday() throws {
        let app = makeApp()
        app.launch()
        let hero = app.otherElements["today_focus_hero"]
        XCTAssertTrue(hero.waitForExistence(timeout: 40), "Today opens with the focused review hero")
        XCTAssertTrue(app.buttons["today_primary"].exists, "The primary review button is on Today")
        XCTAssertTrue(app.otherElements["today_daily_goal"].exists, "The unified daily goal card is on Today")
        XCTAssertFalse(app.otherElements["today_date_header"].exists, "The legacy date header is hidden on focused Today")
        XCTAssertFalse(app.otherElements["today_life_hub"].exists, "The legacy life hub strip is hidden on focused Today")
        // Life phrase lessons remain reachable directly through the slim Day Journey rail on Today.
        let commute = revealDayStation(app, id: "today_station_commute")
        XCTAssertTrue(commute.isHittable, "The commute life station is reachable on Today's slim Day Journey rail")
        commute.tap()
        XCTAssertTrue(app.staticTexts["life_story_title"].waitForExistence(timeout: 10), "Tapping the life station opens its story")
    }

    func testDayJourneyLeadsWithTheStationActionAndKeepsLifeAndDeckControlsReachable() {
        let app = makeApp()
        app.launchArguments += ["-SeedCardsFixture", "-DayJourneyTime", "14:30", "-DayJourneyDate", "2026-12-03"]
        app.launch()
        let hero = app.otherElements["today_focus_hero"]
        XCTAssertTrue(hero.waitForExistence(timeout: 30))
        let primary = app.buttons["today_primary"]
        XCTAssertTrue(primary.isHittable, "The focused review primary CTA leads on the first screen")
        XCTAssertFalse(app.buttons["today_station_cta"].exists, "No competing station CTA card on focused Today")
        XCTAssertFalse(app.buttons["today_station_mark_done"].exists)

        let goal = app.otherElements["today_daily_goal"]
        XCTAssertTrue(goal.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["today_time_row"].exists, "Session length control stays reachable")
        let rail = app.otherElements["today_day_line"]
        XCTAssertTrue(rail.waitForExistence(timeout: 10))
        XCTAssertLessThan(hero.frame.minY, goal.frame.minY, "Focus hero precedes the daily goal")
        XCTAssertLessThan(goal.frame.minY, rail.frame.minY, "Daily goal precedes the slim Day Journey rail")
        let workPM = revealDayStation(app, id: "today_station_workPM")
        XCTAssertTrue(workPM.isSelected, "14:30 focuses the afternoon FSRS station on the rail")
        attachScreenshot(app, name: "today-day-journey")
    }

    func testDayJourneyShowsWeekdayHolidayAndDoesNotStampForOpeningAPhraseLesson() {
        let app = makeApp()
        app.launchArguments += ["-DayJourneyTime", "12:30", "-DayJourneyDate", "2026-11-03"]
        app.launch()
        let badge = app.staticTexts["today_holiday_badge"]
        XCTAssertTrue(badge.waitForExistence(timeout: 30))
        XCTAssertEqual(badge.label, "文化の日")

        let lunch = revealDayStation(app, id: "today_station_lunch")
        XCTAssertTrue(lunch.isHittable, "Lunch station is directly tappable on the slim rail")
        let stateBefore = lunch.value as? String
        lunch.tap()
        XCTAssertTrue(app.staticTexts["life_story_title"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.otherElements["today_day_line"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["today_station_lunch"].value as? String, stateBefore)
        attachScreenshot(app, name: "today-holiday")
    }

    func testAnExampleLessonRunsFromTodayAndItsWordsAreSavedOnceOnly() throws {
        let app = makeApp()
        app.launch()
        // The trains example: 遅れて is the answer; choice 1 (ちえん) is the right reading.
        try playLifeLesson(app, idPrefix: "sample:transit", answer: "遅れて", pick: 1)
        XCTAssertTrue(app.buttons["life_save_primary"].exists)
        let first = saveLifeWordsAndReturn(app)
        XCTAssertFalse(first.isEmpty)
        // Again: the same words are reported as already there and nothing is added twice.
        let feedback = try playLifeLesson(app, idPrefix: "sample:transit", answer: "遅れて", pick: 1)
        XCTAssertTrue(feedback.contains("Chính xác"), "A correct answer is confirmed: \(feedback)")
        app.buttons["life_save_primary"].tap()
        let saved = app.otherElements["life_save_done"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        XCTAssertTrue(saved.label.contains("Đã có trong"), "The same words are reported as already there: \(saved.label)")
    }

    func testLifeLessonFromTheServerCanBeCompletedSavedAndFoundAgainWithoutDuplicates() throws {
        let app = makeApp()
        app.launch()

        // First pass: a wrong answer shows the right one; saving stores the words.
        let wrong = try playLifeLesson(app, idPrefix: "weather:", answer: "zzz")
        _ = saveLifeWordsAndReturn(app)

        // The words are in the learner's decks.
        app.tabBars.buttons["tab_cards"].tap()
        XCTAssertTrue(app.tables["deck_library"].waitForExistence(timeout: 10))
        // The deck keeps the name it was created with (another language may have created it on this simulator before).
        let names = ["Học từ cuộc sống", "Learn from Life", "暮らしから学ぶ"]
        func lifeDeckExists() -> Bool { names.contains { deckRow(app, named: $0).exists } }
        var scrolls = 0
        while !lifeDeckExists() && scrolls < 8 { app.tables["deck_library"].swipeUp(); scrolls += 1 }
        XCTAssertTrue(lifeDeckExists(), "The Learn from Life deck is in the library")
        app.tables["deck_library"].swipeDown()
        app.tabBars.buttons["tab_levels"].tap()

        // Second pass: the answer read from the first feedback ("… Đáp án: 雨 (あめ) — mưa.") is accepted, and nothing is added twice.
        var answer = "zzz"
        if let range = wrong.range(of: "Đáp án: "), let end = wrong[range.upperBound...].firstIndex(of: " ") { answer = String(wrong[range.upperBound..<end]) }
        let again = try playLifeLesson(app, idPrefix: "weather:", answer: answer)
        XCTAssertTrue(again.contains("Chính xác"), "A correct answer is confirmed: \(again)")
        app.buttons["life_save_primary"].tap()
        let saved = app.otherElements["life_save_done"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        XCTAssertTrue(saved.label.contains("Đã có trong"), "The same words are reported as already there: \(saved.label)")
    }
}
