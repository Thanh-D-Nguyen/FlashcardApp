import RealmSwift
import RxSwift
import XCTest
@testable import FlashcardApp

final class HomePresenterTests: XCTestCase {
    private let level = BJTLevelDTO(code: "J5", nameVi: "J5 — Sơ cấp", descriptionVi: "Cơ bản", vocabCount: 60, kanjiCount: 10, grammarCount: 20)

    func testLevelRowsAndNavigationUseBackendValues() {
        let interactor = LevelHomeInteractorStub()
        interactor.levels = .just([level])
        let wireframe = LevelHomeWireframeSpy()
        let presenter = HomePresenter(interactor: interactor, wireframe: wireframe)
        presenter.viewDidLoad()
        XCTAssertEqual(presenter.rows.first?.title, "J5 — Sơ cấp")
        XCTAssertTrue(presenter.rows.first?.subtitle.contains("60") == true)
        presenter.selectRow(at: 0)
        XCTAssertEqual(wireframe.openedLevel?.code, "J5")
        presenter.viewDidLoad()
        XCTAssertEqual(interactor.listCalls, 1)
    }

    func testLevelRowSeparatesCodeFromNameAndKeepsBackendCounts() {
        let interactor = LevelHomeInteractorStub()
        interactor.levels = .just([level])
        let presenter = HomePresenter(interactor: interactor, wireframe: LevelHomeWireframeSpy())
        presenter.viewDidLoad()
        let row = presenter.rows.first
        XCTAssertEqual(row?.mark, "J5")
        XCTAssertEqual(row?.name, "Sơ cấp")
        XCTAssertEqual(row?.summary, "Cơ bản")
        XCTAssertEqual(row?.counts, [HomeCount(value: 60, label: HomeContentKind.vocabulary.unit),
                                     HomeCount(value: 10, label: HomeContentKind.kanji.unit),
                                     HomeCount(value: 20, label: HomeContentKind.grammar.unit)])
        XCTAssertEqual(row?.title, "J5 — Sơ cấp")
    }

    func testLevelNameWithoutCodePrefixIsKeptAndEmptyLevelHasNoCounts() {
        let plain = BJTLevelDTO(code: "J1+", nameVi: "Chuyên sâu", descriptionVi: "", vocabCount: 0, kanjiCount: 0, grammarCount: 0)
        let row = HomePresenter.levelRow(plain)
        XCTAssertEqual(row.name, "Chuyên sâu")
        XCTAssertTrue(row.counts.isEmpty, "A level with no items must not print three zero counts")
        let dashed = BJTLevelDTO(code: "J1+", nameVi: "J1+ — Cao cấp+", descriptionVi: "", vocabCount: 0, kanjiCount: 0, grammarCount: 3)
        XCTAssertEqual(HomePresenter.levelRow(dashed).name, "Cao cấp+")
        XCTAssertEqual(HomePresenter.levelRow(dashed).counts.map(\.value), [0, 0, 3])
    }

    func testLevelRowCarriesKanjiNumeralForEachJLPTLevel() {
        func numeral(_ code: String) -> String? {
            HomePresenter.levelRow(BJTLevelDTO(code: code, nameVi: code, descriptionVi: "", vocabCount: 1, kanjiCount: 0, grammarCount: 0)).numeral
        }
        XCTAssertEqual(["J5", "J4", "J3", "J2", "J1", "J1+"].map(numeral), ["五", "四", "三", "二", "一", "一+"])
        XCTAssertNil(numeral("X9"), "An unknown code must fall back to the code mark, never an invented numeral")
    }

    func testFeaturedLevelIsFirstLevelWithContent() {
        let empty = BJTLevelDTO(code: "J1+", nameVi: "J1+", descriptionVi: "", vocabCount: 0, kanjiCount: 0, grammarCount: 0)
        let interactor = LevelHomeInteractorStub()
        interactor.levels = .just([empty, level])
        let presenter = HomePresenter(interactor: interactor, wireframe: LevelHomeWireframeSpy())
        XCTAssertNil(presenter.featuredIndex)
        presenter.viewDidLoad()
        XCTAssertEqual(presenter.featuredIndex, 1)
        let contentPresenter = HomePresenter(interactor: LevelHomeInteractorStub(), wireframe: LevelHomeWireframeSpy(), level: level)
        XCTAssertNil(contentPresenter.featuredIndex)
    }

    func testSectionsFollowFeaturedLevelEvenWhenNotFirst() {
        let empty = BJTLevelDTO(code: "J1+", nameVi: "J1+", descriptionVi: "", vocabCount: 0, kanjiCount: 0, grammarCount: 0)
        let interactor = LevelHomeInteractorStub()
        interactor.levels = .just([empty, level, empty])
        let presenter = HomePresenter(interactor: interactor, wireframe: LevelHomeWireframeSpy())
        XCTAssertEqual(HomeViewController.makeSections(presenter: presenter, hasStatus: false), [])
        presenter.viewDidLoad()
        XCTAssertEqual(HomeViewController.makeSections(presenter: presenter, hasStatus: false),
                       [.featured(1), .levels([0, 2])])
        presenter.selectRow(at: 1, kind: .kanji)
        XCTAssertEqual(presenter.featuredIndex, 1, "The index handed to the presenter is the row index, not the table row")
    }

    func testSectionsWithoutAnyContentHaveNoFeaturedLevelAndContentModeIsOneSection() {
        let empty = BJTLevelDTO(code: "J1+", nameVi: "J1+", descriptionVi: "", vocabCount: 0, kanjiCount: 0, grammarCount: 0)
        let interactor = LevelHomeInteractorStub()
        interactor.levels = .just([empty])
        let presenter = HomePresenter(interactor: interactor, wireframe: LevelHomeWireframeSpy())
        presenter.viewDidLoad()
        XCTAssertEqual(HomeViewController.makeSections(presenter: presenter, hasStatus: true), [.levels([0]), .status])
        let content = HomePresenter(interactor: LevelHomeInteractorStub(), wireframe: LevelHomeWireframeSpy(), level: level)
        XCTAssertEqual(HomeViewController.makeSections(presenter: content, hasStatus: true), [.content, .status])
    }

    func testSelectingLevelWithKindOpensThatKind() {
        let interactor = LevelHomeInteractorStub()
        interactor.levels = .just([level])
        let wireframe = LevelHomeWireframeSpy()
        let presenter = HomePresenter(interactor: interactor, wireframe: wireframe)
        presenter.viewDidLoad()
        presenter.selectRow(at: 0, kind: .grammar)
        XCTAssertEqual(wireframe.openedLevel?.code, "J5")
        XCTAssertEqual(wireframe.openedKind, .grammar)
        presenter.selectRow(at: 0)
        XCTAssertEqual(wireframe.openedKind, .vocabulary, "Opening a level without a chosen kind starts at vocabulary")
    }

    func testOpenLevelStartsInRequestedKindAndLoadsIt() {
        let interactor = LevelHomeInteractorStub()
        let presenter = HomePresenter(interactor: interactor, wireframe: LevelHomeWireframeSpy(), level: level, kind: .kanji)
        XCTAssertEqual(presenter.kind, .kanji)
        XCTAssertEqual(presenter.kindTotal, 10)
        presenter.viewDidLoad()
        XCTAssertEqual(interactor.kinds, [.kanji])
    }

    func testLevelNameAndDescriptionFollowTheAppLanguageWithVietnameseFallback() {
        let multilingual = BJTLevelDTO(code: "J5", nameVi: "J5 — Sơ cấp", descriptionVi: "Giao tiếp cơ bản.",
                                       vocabCount: 1, kanjiCount: 1, grammarCount: 1,
                                       nameEn: "J5 — Lower beginner", nameJa: "J5 — 初級前半",
                                       descriptionEn: "Handle basic greetings.", descriptionJa: "基本的な挨拶。")
        let vi = HomePresenter.levelRow(multilingual, language: .vietnamese)
        let en = HomePresenter.levelRow(multilingual, language: .english)
        let ja = HomePresenter.levelRow(multilingual, language: .japanese)
        XCTAssertEqual([vi.name, en.name, ja.name], ["Sơ cấp", "Lower beginner", "初級前半"])
        XCTAssertEqual([vi.summary, en.summary, ja.summary], ["Giao tiếp cơ bản.", "Handle basic greetings.", "基本的な挨拶。"])
        XCTAssertEqual(en.title, "J5 — Lower beginner", "The full name keeps its code prefix for the navigation title")
        XCTAssertEqual(ja.mark, "J5")

        let viOnly = BJTLevelDTO(code: "J4", nameVi: "J4 — Sơ trung cấp", descriptionVi: "Hội thoại đơn giản.",
                                 vocabCount: 1, kanjiCount: 0, grammarCount: 0, nameEn: "", descriptionEn: "  ")
        XCTAssertEqual(HomePresenter.levelRow(viOnly, language: .english).name, "Sơ trung cấp", "Blank translations fall back to Vietnamese")
        XCTAssertEqual(HomePresenter.levelRow(viOnly, language: .japanese).summary, "Hội thoại đơn giản.")
    }

    func testCountsAreFormattedForTheAppLanguage() {
        let big = BJTLevelDTO(code: "J3", nameVi: "J3 — Trung cấp", descriptionVi: "", vocabCount: 1538, kanjiCount: 0, grammarCount: 0)
        XCTAssertTrue(HomePresenter.levelRow(big, language: .vietnamese).subtitle.contains("1.538"))
        XCTAssertTrue(HomePresenter.levelRow(big, language: .english).subtitle.contains("1,538"))
    }

    func testKindTotalFollowsSelectedKindOfOpenLevel() {
        let presenter = HomePresenter(interactor: LevelHomeInteractorStub(), wireframe: LevelHomeWireframeSpy(), level: level)
        XCTAssertEqual(presenter.kindTotal, 60)
        presenter.selectKind(.kanji)
        XCTAssertEqual(presenter.kindTotal, 10)
        presenter.selectKind(.grammar)
        XCTAssertEqual(presenter.kindTotal, 20)
        let levels = HomePresenter(interactor: LevelHomeInteractorStub(), wireframe: LevelHomeWireframeSpy())
        XCTAssertNil(levels.kindTotal)
    }

    func testPaginationDoesNotOverlapRetriesSameOffsetAndEndsOnShortPage() {
        let interactor = LevelHomeInteractorStub()
        let wireframe = LevelHomeWireframeSpy()
        let presenter = HomePresenter(interactor: interactor, wireframe: wireframe, level: level)
        presenter.viewDidLoad()
        presenter.loadMore()
        XCTAssertEqual(interactor.offsets, [0])
        interactor.pages[0].onNext(makeRows(30))
        interactor.pages[0].onCompleted()
        XCTAssertTrue(presenter.canLoadMore)
        presenter.loadMore()
        interactor.pages[1].onError(URLError(.notConnectedToInternet))
        XCTAssertEqual(presenter.rows.count, 30)
        XCTAssertNotNil(presenter.errorMessage)
        presenter.retry()
        XCTAssertEqual(interactor.offsets, [0, 30, 30])
        interactor.pages[2].onNext(makeRows(1))
        interactor.pages[2].onCompleted()
        XCTAssertEqual(presenter.rows.count, 31)
        XCTAssertFalse(presenter.canLoadMore)
        XCTAssertNil(presenter.errorMessage)
        presenter.loadMore()
        XCTAssertEqual(interactor.offsets.count, 3)
    }

    func testCategoryChangeCancelsOldPageAndResetsOffset() {
        let interactor = LevelHomeInteractorStub()
        let presenter = HomePresenter(interactor: interactor, wireframe: LevelHomeWireframeSpy(), level: level)
        presenter.viewDidLoad()
        presenter.selectKind(.kanji)
        XCTAssertEqual(interactor.cancelledPages, [0])
        XCTAssertEqual(interactor.offsets, [0, 0])
        XCTAssertEqual(interactor.kinds, [.vocabulary, .kanji])
        interactor.pages[0].onNext(makeRows(30))
        interactor.pages[0].onCompleted()
        XCTAssertTrue(presenter.rows.isEmpty)
        interactor.pages[1].onNext([])
        interactor.pages[1].onCompleted()
        XCTAssertTrue(presenter.rows.isEmpty)
        XCTAssertFalse(presenter.isLoading)
        XCTAssertFalse(presenter.canLoadMore)
    }

    func testLeavingCancelsAndCanResumeInitialLoad() {
        let interactor = LevelHomeInteractorStub()
        let presenter = HomePresenter(interactor: interactor, wireframe: LevelHomeWireframeSpy(), level: level)
        presenter.viewDidLoad()
        presenter.cancelLoading()
        XCTAssertEqual(interactor.cancelledPages, [0])
        XCTAssertFalse(presenter.isLoading)
        presenter.viewDidLoad()
        XCTAssertEqual(interactor.offsets, [0, 0])
    }

    func testContentSelectionRevealsBeforeRoutingToLevelEntryDetail() throws {
        let suite = "HomePresenterTests.recall.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let interactor = LevelHomeInteractorStub()
        let wireframe = LevelHomeWireframeSpy()
        let presenter = HomePresenter(interactor: interactor, wireframe: wireframe, level: level, kind: .vocabulary,
                                      layouts: LevelLayoutPreferences(defaults: defaults))
        presenter.viewDidLoad()
        interactor.pages[0].onNext([
            HomeRow(id: "d5e13c40-fad5-4042-a364-b22e66b8b9b9", title: "語", subtitle: "ご · Nghĩa", detail: "Nghĩa đầy đủ",
                    reading: "ご", meaning: "Nghĩa", explanations: ["Nghĩa đầy đủ"])
        ])
        interactor.pages[0].onCompleted()

        presenter.selectRow(at: 0)
        XCTAssertNil(wireframe.openedEntry)
        presenter.selectRow(at: 0)

        XCTAssertEqual(wireframe.openedEntry?.id, "d5e13c40-fad5-4042-a364-b22e66b8b9b9")
        XCTAssertEqual(wireframe.openedEntry?.kind, .vocabulary)
        XCTAssertEqual(wireframe.openedEntry?.levelCode, "J5")
        XCTAssertEqual(wireframe.openedEntry?.title, "語")
        XCTAssertEqual(wireframe.openedEntry?.reading, "ご")
        XCTAssertEqual(wireframe.openedEntry?.shortMeaning, "Nghĩa")
        XCTAssertEqual(wireframe.openedEntry?.explanations, ["Nghĩa đầy đủ"])
        XCTAssertEqual(wireframe.openedEntry?.hasLessons, true)
        XCTAssertEqual(wireframe.openedEntryLevel?.code, "J5")

        wireframe.openedEntry = nil
        presenter.selectKind(.kanji)
        interactor.pages[1].onNext([
            HomeRow(id: "e40805a8-02cd-4fde-a535-8aafc5236067", title: "会", subtitle: "hội", detail: "hội",
                    reading: "カイ · あう", meaning: "hội", isGlyph: true, onyomi: "カイ", kunyomi: "あう")
        ])
        interactor.pages[1].onCompleted()
        presenter.selectRow(at: 0)
        XCTAssertNil(wireframe.openedEntry)
        presenter.selectRow(at: 0)
        XCTAssertEqual(wireframe.openedEntry?.kind, .kanji)
        XCTAssertEqual(wireframe.openedEntry?.onyomi, "カイ")
        XCTAssertEqual(wireframe.openedEntry?.kunyomi, "あう")
    }

    func testRecallTracksIndividualCardsAndResetsAcrossModeLayoutKindAndLevel() throws {
        let suite = "HomePresenterTests.recall.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = LevelLayoutPreferences(defaults: defaults)
        let interactor = LevelHomeInteractorStub()
        let wireframe = LevelHomeWireframeSpy()
        let presenter = HomePresenter(interactor: interactor, wireframe: wireframe, level: j4, kind: .kanji,
                                      layouts: preferences)
        let rows = makeRows(2)
        let first = rows[0].id
        presenter.viewDidLoad()
        interactor.pages[0].onNext(rows)
        XCTAssertTrue(presenter.isRecallEnabled)
        XCTAssertTrue(presenter.isAnswerHidden(for: first))

        presenter.selectRow(at: 0)
        XCTAssertFalse(presenter.isAnswerHidden(for: first))
        XCTAssertTrue(presenter.isAnswerHidden(for: rows[1].id))

        let otherLevel = HomePresenter(interactor: LevelHomeInteractorStub(), wireframe: wireframe, level: level,
                                       layouts: preferences)
        XCTAssertTrue(otherLevel.isAnswerHidden(for: first))

        presenter.toggleLayout()
        XCTAssertEqual(presenter.layout, .list)
        XCTAssertTrue(presenter.isAnswerHidden(for: first))
        presenter.selectRow(at: 0)
        XCTAssertFalse(presenter.isAnswerHidden(for: first))
        XCTAssertNil(wireframe.openedEntry)

        presenter.toggleRecall()
        XCTAssertFalse(presenter.isAnswerHidden(for: rows[1].id))
        XCTAssertFalse(otherLevel.isRecallEnabled)
        presenter.selectRow(at: 1)
        XCTAssertEqual(wireframe.openedEntry?.id, rows[1].id)
        presenter.toggleRecall()
        XCTAssertTrue(presenter.isAnswerHidden(for: first))

        presenter.selectRow(at: 0)
        presenter.selectKind(.grammar)
        interactor.pages[1].onNext(rows)
        XCTAssertFalse(presenter.isRecallEnabled)
        XCTAssertFalse(presenter.isAnswerHidden(for: first))
        presenter.toggleRecall()
        presenter.selectRow(at: 0)
        XCTAssertEqual(wireframe.openedEntry?.kind, .grammar)

        presenter.selectKind(.vocabulary)
        interactor.pages[2].onNext(rows)
        XCTAssertTrue(presenter.isAnswerHidden(for: first))
        presenter.selectRow(at: 0)
        XCTAssertFalse(presenter.isAnswerHidden(for: first))
        presenter.selectKind(.kanji)
        XCTAssertTrue(presenter.isAnswerHidden(for: first))
    }

    func testLessonsAreOfferedOnlyOnALevelScreenWhoseLevelHasLessons() {
        let wireframe = LevelHomeWireframeSpy()
        let levelScreen = HomePresenter(interactor: LevelHomeInteractorStub(), wireframe: wireframe, level: level)
        XCTAssertTrue(levelScreen.canShowLessons)
        levelScreen.showLessons()
        XCTAssertEqual(wireframe.lessonsLevel?.code, "J5")

        let levelList = HomePresenter(interactor: LevelHomeInteractorStub(), wireframe: wireframe)
        XCTAssertFalse(levelList.canShowLessons, "The level list has no single level to open lessons for")
        let plus = BJTLevelDTO(code: "J1+", nameVi: "J1+", descriptionVi: "", vocabCount: 5, kanjiCount: 0, grammarCount: 0)
        let plusWireframe = LevelHomeWireframeSpy()
        let plusScreen = HomePresenter(interactor: LevelHomeInteractorStub(), wireframe: plusWireframe, level: plus)
        XCTAssertFalse(plusScreen.canShowLessons, "J1+ has no lessons on the server (404)")
        plusScreen.showLessons()
        XCTAssertNil(plusWireframe.lessonsLevel)
    }

    func testJ4RestoresLoadedKanjiAfterSwitchingTabs() {
        let interactor = LevelHomeInteractorStub()
        let level = BJTLevelDTO(code: "J4", nameVi: "J4", descriptionVi: "", vocabCount: 60, kanjiCount: 40, grammarCount: 20)
        let presenter = HomePresenter(interactor: interactor, wireframe: LevelHomeWireframeSpy(), level: level, kind: .kanji)
        presenter.viewDidLoad()
        interactor.pages[0].onNext(makeRows(30))
        presenter.selectKind(.grammar)
        presenter.selectKind(.kanji)
        XCTAssertEqual(presenter.rows.map(\.id), makeRows(30).map(\.id))
        XCTAssertTrue(presenter.canLoadMore)
        presenter.loadMore()
        XCTAssertEqual(interactor.offsets, [0, 0, 30])
    }

    func testJ4SearchMatchesVietnameseWithoutAccentsAndFindsLaterPages() {
        let interactor = LevelHomeInteractorStub()
        let presenter = HomePresenter(interactor: interactor, wireframe: LevelHomeWireframeSpy(), level: j4, kind: .kanji)
        presenter.viewDidLoad()
        interactor.pages[0].onNext(makeRows(30))
        presenter.searchKanji(" dong ")
        XCTAssertTrue(presenter.rows.isEmpty)
        XCTAssertTrue(presenter.canLoadMore)
        presenter.loadMore()
        interactor.pages[1].onNext([HomeRow(id: UUID().uuidString, title: "同", subtitle: "", detail: "",
                                           reading: "ドウ", meaning: "ĐỒNG")])
        XCTAssertEqual(presenter.rows.map(\.title), ["同"])
        XCTAssertFalse(presenter.canLoadMore)
        presenter.searchKanji("ドウ")
        XCTAssertEqual(presenter.rows.map(\.title), ["同"])
        presenter.searchKanji("")
        XCTAssertEqual(presenter.rows.count, 31)
    }

    func testJ4ArtAndGroupSelectionFollowSourceIdentity() {
        let interactor = LevelHomeInteractorStub()
        let wireframe = LevelHomeWireframeSpy()
        let source = (0..<12).map { index in
            HomeRow(id: UUID().uuidString, title: index == 0 ? "会" : "同", subtitle: "", detail: "", meaning: "Nghĩa")
        }
        interactor.art = ["会", "日"].enumerated().map { index, glyph in
            KanjiCardItem(.init(id: source[index].id.lowercased(), character: glyph, position: index,
                                illustrationUrl: "https://example.com/\(index).webp"))
        }
        let presenter = HomePresenter(interactor: interactor, wireframe: wireframe, level: j4, kind: .kanji)
        presenter.viewDidLoad()
        interactor.pages[0].onNext(source)
        XCTAssertEqual(presenter.rows.map(\.id), source.map(\.id))
        XCTAssertNotNil(presenter.rows[0].illustrationURL)
        XCTAssertNil(presenter.rows[1].illustrationURL, "A different glyph must never get this illustration")
        presenter.toggleKanjiSelection()
        for index in presenter.rows.indices { presenter.selectRow(at: index) }
        XCTAssertNil(wireframe.openedEntry)
        presenter.searchKanji("会")
        presenter.previewKanjiGroup()
        XCTAssertEqual(wireframe.previewed.map(\.id), source.prefix(10).map(\.id))
        presenter.selectRow(at: 0)
        XCTAssertEqual(presenter.selectedKanjiIDs.count, 9)
    }

    func testJ4GroupIsIdempotentAndSeparateForEachRealmOwner() throws {
        let previous = RealmService.shared.realm
        let realm = try Realm(configuration: Realm.Configuration(inMemoryIdentifier: UUID().uuidString, objectTypes: RealmService.storedTypes))
        RealmService.shared.realm = realm
        defer { RealmService.shared.realm = previous }
        var owner = ""
        let repository = DeskManagement(ownerKey: { owner })
        let cards = CardManagement(desks: repository)
        let id = UUID()
        let art = URL(string: "https://example.com/art.webp")
        let first = HomeRow(id: id.uuidString, title: "会", subtitle: "", detail: "", reading: "カイ", meaning: "HỘI", illustrationURL: art)
        let repeated = HomeRow(id: id.uuidString.lowercased(), title: "会", subtitle: "", detail: "", meaning: "HỘI")
        let missing = HomeRow(id: UUID().uuidString, title: "空", subtitle: "", detail: "")
        let result = try J4KanjiStudyGroup.save([first, repeated, missing], decks: repository, cards: cards)
        XCTAssertEqual(result.added, 1)
        XCTAssertEqual(result.alreadySaved, 0)
        XCTAssertTrue(try XCTUnwrap(result.cardIDs.first).hasSuffix(id.uuidString.lowercased()))
        let stored = try XCTUnwrap(repository.desk(withId: result.deckID)?.cards.first)
        XCTAssertEqual(stored.frontText, first.title)
        XCTAssertEqual(stored.backText, first.meaning)
        XCTAssertEqual(stored.imageUrl, art?.absoluteString)
        let again = try J4KanjiStudyGroup.save([repeated], decks: repository, cards: cards)
        XCTAssertEqual(again.added, 0)
        XCTAssertEqual(again.alreadySaved, 1)
        XCTAssertEqual(again.cardIDs, result.cardIDs)
        owner = UUID().uuidString
        let other = try J4KanjiStudyGroup.save([first], decks: repository, cards: cards)
        XCTAssertEqual(other.added, 1)
        XCTAssertNotEqual(other.deckID, result.deckID)
        XCTAssertNotEqual(other.cardIDs, result.cardIDs)
        let otherAgain = try J4KanjiStudyGroup.save([repeated], decks: repository, cards: cards)
        XCTAssertEqual(otherAgain.alreadySaved, 1)
        XCTAssertEqual(otherAgain.cardIDs, other.cardIDs)
        XCTAssertEqual(repository.getAll().count, 1)

        // Guest merge has the same logical deck/card keys despite distinct Realm primary keys.
        try SyncCoordinator(realmProvider: { realm }).mergeGuestData(into: owner)
        let afterMerge = try J4KanjiStudyGroup.save([repeated], decks: repository, cards: cards)
        XCTAssertEqual(afterMerge.alreadySaved, 1)
        XCTAssertEqual(afterMerge.cardIDs, other.cardIDs)
        XCTAssertEqual(repository.getAll().first?.cards.count, 1)
    }

    func testLayoutIsRememberedPerKindAndGrammarStaysList() throws {
        let suite = "HomePresenterTests.layout.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = LevelLayoutPreferences(defaults: defaults)
        XCTAssertEqual(preferences.layout(for: .kanji), .grid)
        XCTAssertEqual(preferences.layout(for: .vocabulary), .list)
        XCTAssertEqual(preferences.layout(for: .grammar), .list)

        let presenter = HomePresenter(interactor: LevelHomeInteractorStub(), wireframe: LevelHomeWireframeSpy(),
                                      level: level, kind: .kanji, layouts: preferences)
        XCTAssertTrue(presenter.canToggleLayout)
        XCTAssertTrue(presenter.usesGrid)
        presenter.toggleLayout()
        XCTAssertEqual(presenter.layout, .list)
        XCTAssertFalse(presenter.usesGrid)
        presenter.selectKind(.vocabulary)
        XCTAssertEqual(presenter.layout, .list, "Vocabulary keeps its own choice")
        presenter.toggleLayout()
        XCTAssertTrue(presenter.usesGrid)
        presenter.selectKind(.grammar)
        XCTAssertFalse(presenter.canToggleLayout)
        XCTAssertFalse(presenter.usesGrid)
        presenter.toggleLayout()
        XCTAssertEqual(defaults.string(forKey: LevelLayoutPreferences.key(for: .vocabulary)), "grid")

        let reopened = HomePresenter(interactor: LevelHomeInteractorStub(), wireframe: LevelHomeWireframeSpy(),
                                     level: level, kind: .kanji, layouts: LevelLayoutPreferences(defaults: defaults))
        XCTAssertEqual(reopened.layout, .list)
        reopened.selectKind(.vocabulary)
        XCTAssertEqual(reopened.layout, .grid)
        defaults.set("bogus", forKey: LevelLayoutPreferences.key(for: .kanji))
        XCTAssertEqual(preferences.layout(for: .kanji), .grid, "Unknown stored values fall back to the default")
    }

    func testJ4ListLayoutHidesKanjiToolsAndClearsSearchAndSelection() throws {
        let suite = "HomePresenterTests.j4layout.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let interactor = LevelHomeInteractorStub()
        let wireframe = LevelHomeWireframeSpy()
        let presenter = HomePresenter(interactor: interactor, wireframe: wireframe, level: j4, kind: .kanji,
                                      layouts: LevelLayoutPreferences(defaults: defaults))
        presenter.viewDidLoad()
        let rows = (0..<3).map { HomeRow(id: UUID().uuidString, title: "会", subtitle: "", detail: "", meaning: "HỘI \($0)") }
        interactor.pages[0].onNext(rows)
        XCTAssertTrue(presenter.showsKanjiTools)
        presenter.searchKanji("1")
        presenter.toggleKanjiSelection()
        presenter.selectRow(at: 0)
        XCTAssertEqual(presenter.selectedKanjiIDs.count, 1)

        presenter.toggleLayout()
        XCTAssertFalse(presenter.showsKanjiTools)
        XCTAssertFalse(presenter.isSelectingKanji)
        XCTAssertTrue(presenter.selectedKanjiIDs.isEmpty)
        XCTAssertEqual(presenter.kanjiQuery, "")
        XCTAssertEqual(presenter.rows.map(\.id), rows.map(\.id))
        presenter.selectRow(at: 2)
        XCTAssertNil(wireframe.openedEntry)
        presenter.selectRow(at: 2)
        XCTAssertEqual(wireframe.openedEntry?.id, rows[2].id, "A revealed list row opens the entry detail")
        XCTAssertEqual(interactor.offsets, [0], "Switching layout reuses loaded pages")
    }

    func testApiIllustrationWinsOverGroupArtwork() {
        let interactor = LevelHomeInteractorStub()
        let id = UUID().uuidString
        let api = URL(string: "https://example.com/api.webp")
        interactor.art = [KanjiCardItem(.init(id: id.lowercased(), character: "会", position: 0,
                                              illustrationUrl: "https://example.com/group.webp"))]
        let presenter = HomePresenter(interactor: interactor, wireframe: LevelHomeWireframeSpy(), level: j4, kind: .kanji)
        presenter.viewDidLoad()
        interactor.pages[0].onNext([HomeRow(id: id, title: "会", subtitle: "", detail: "", illustrationURL: api)])
        XCTAssertEqual(presenter.rows.first?.illustrationURL, api)
    }

    private var j4: BJTLevelDTO {
        BJTLevelDTO(code: "J4", nameVi: "J4", descriptionVi: "", vocabCount: 60, kanjiCount: 167, grammarCount: 20)
    }

    private func makeRows(_ count: Int) -> [HomeRow] {
        (0..<count).map { HomeRow(id: "id-\($0)", title: "語", subtitle: "Nghĩa", detail: "Nghĩa đầy đủ") }
    }
}

private final class LevelHomeInteractorStub: HomeInteractorInterface {
    var levels: Single<[BJTLevelDTO]> = .just([])
    var listCalls = 0
    var art: [KanjiCardItem] = []
    func kanjiArt() -> Single<[KanjiCardItem]> { .just(art) }
    var pages: [PublishSubject<[HomeRow]>] = []
    var offsets: [Int] = []
    var kinds: [HomeContentKind] = []
    var cancelledPages: [Int] = []

    func listLevels() -> Single<[BJTLevelDTO]> { listCalls += 1; return levels }
    func content(code: String, kind: HomeContentKind, offset: Int) -> Single<[HomeRow]> {
        let page = PublishSubject<[HomeRow]>()
        let index = pages.count
        pages.append(page)
        offsets.append(offset)
        kinds.append(kind)
        return page.take(1).asSingle().do(onDispose: { [weak self] in self?.cancelledPages.append(index) })
    }
}

private final class LevelHomeWireframeSpy: HomeWireframeInterface {
    var openedLevel: BJTLevelDTO?
    var openedEntry: LevelEntry?
    var openedEntryLevel: BJTLevelDTO?
    var openedKind: HomeContentKind?
    var lessonsLevel: BJTLevelDTO?
    func showLevel(_ level: BJTLevelDTO, kind: HomeContentKind) { openedLevel = level; openedKind = kind }
    func showEntry(_ entry: LevelEntry, level: BJTLevelDTO) { openedEntry = entry; openedEntryLevel = level }
    func showLessons(level: BJTLevelDTO) { lessonsLevel = level }
    var previewed: [HomeRow] = []
    func showKanjiPreview(_ rows: [HomeRow], save: @escaping () throws -> J4KanjiStudyGroup) { previewed = rows }
}
