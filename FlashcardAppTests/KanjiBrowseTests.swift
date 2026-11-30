import RxRelay
import RxSwift
import XCTest
@testable import FlashcardApp

/// The Phase 2 kanji illustration contract on iOS: the groups DTO decodes
/// the backend payload (including the resolved `illustrationUrl`), cards
/// map to face values with the web's reading fallback, and the presenter
/// loads, reports errors and opens the existing kanji entry on selection.
final class KanjiBrowseTests: XCTestCase {
    private var bag = DisposeBag()

    override func setUp() {
        super.setUp()
        bag = DisposeBag()
    }

    // MARK: DTO contract

    func testGroupsDTODecodesTheBackendPayload() throws {
        let json = """
        [{
          "id": "group-1",
          "slug": "an-uong",
          "titleVi": "Ăn uống",
          "titleJa": "食べ物・飲み物",
          "dayIndex": 1,
          "members": [{
            "id": "kanji-tamago",
            "character": "卵",
            "position": 6,
            "cardReading": "たまご",
            "glossVi": "trứng",
            "meaningVi": "NOÃN",
            "onyomi": "ラン",
            "kunyomi": "たまご",
            "illustrationAssetId": "test/fluent-emoji-3d/egg",
            "illustrationUrl": "https://raw.githubusercontent.com/microsoft/fluentui-emoji/e8a613a0baedbca8f144fa70950714f2583318a8/assets/Egg/3D/egg_3d.png",
            "level": 5,
            "radical": "卩"
          }, {
            "id": "kanji-neko",
            "character": "猫",
            "position": 1,
            "cardReading": "ねこ",
            "glossVi": "mèo",
            "meaningVi": "MIÊU",
            "onyomi": "ビョウ",
            "kunyomi": "ねこ",
            "level": 3,
            "radical": "犭"
          }]
        }]
        """
        let groups = try JSONDecoder().decode([BJTKanjiGroupDTO].self, from: Data(json.utf8))
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].slug, "an-uong")
        XCTAssertEqual(groups[0].dayIndex, 1)
        let egg = try XCTUnwrap(groups[0].members.first { $0.character == "卵" })
        XCTAssertEqual(egg.illustrationAssetId, "test/fluent-emoji-3d/egg")
        XCTAssertEqual(egg.illustrationUrl, "https://raw.githubusercontent.com/microsoft/fluentui-emoji/e8a613a0baedbca8f144fa70950714f2583318a8/assets/Egg/3D/egg_3d.png")
        let cat = try XCTUnwrap(groups[0].members.first { $0.character == "猫" })
        XCTAssertNil(cat.illustrationAssetId)
        XCTAssertNil(cat.illustrationUrl)
    }

    // MARK: Card mapping

    func testCardMappingSortsByPositionAndResolvesTheIllustration() {
        let dto = BJTKanjiGroupDTO(id: "g", slug: "an-uong", titleVi: "Ăn uống", dayIndex: 1, members: [
            BJTKanjiCardDTO(id: "k2", character: "魚", position: 7, cardReading: "さかな", glossVi: "cá"),
            BJTKanjiCardDTO(id: "k1", character: "卵", position: 6, cardReading: "たまご", glossVi: "trứng",
                            meaningVi: "NOÃN", kunyomi: "たまご",
                            illustrationAssetId: "test/fluent-emoji-3d/egg",
                            illustrationUrl: "https://example.test/egg_3d.png", radical: "卩")
        ])
        let group = KanjiThemeGroup(dto)
        XCTAssertEqual(group.cards.map(\.character), ["卵", "魚"])
        let egg = group.cards[0]
        XCTAssertEqual(egg.reading, "たまご")
        XCTAssertEqual(egg.glossVi, "trứng")
        XCTAssertEqual(egg.illustrationURL, URL(string: "https://example.test/egg_3d.png"))
        XCTAssertEqual(egg.radical, "卩")
        XCTAssertNil(group.cards[1].illustrationURL)
        XCTAssertEqual(egg.dictionaryItem, DictionaryItem(kind: .kanji, id: "k1", title: "卵", reading: "たまご", meaning: "trứng"))
    }

    func testCardFaceReadingFallsBackToKunyomiThenOnyomi() {
        XCTAssertEqual(KanjiCardItem.cardFaceReading(cardReading: "たまご", kunyomi: "そのた", onyomi: "ラン"), "たまご")
        XCTAssertEqual(KanjiCardItem.cardFaceReading(cardReading: nil, kunyomi: "たまご たまご.する", onyomi: "ラン"), "たまご")
        XCTAssertEqual(KanjiCardItem.cardFaceReading(cardReading: nil, kunyomi: nil, onyomi: "ラン ランする"), "ラン")
        XCTAssertEqual(KanjiCardItem.cardFaceReading(cardReading: nil, kunyomi: nil, onyomi: nil), "")
        XCTAssertEqual(KanjiCardItem.cardFaceReading(cardReading: "  ", kunyomi: "ねこ", onyomi: nil), "ねこ")
    }

    func testIllustrationURLValidationRejectsUnusableValues() {
        XCTAssertNil(KanjiCardItem.validatedIllustrationURL(nil))
        XCTAssertNil(KanjiCardItem.validatedIllustrationURL(""))
        XCTAssertNil(KanjiCardItem.validatedIllustrationURL("not a url"))
        XCTAssertNil(KanjiCardItem.validatedIllustrationURL("/relative/egg.png"))
        XCTAssertNil(KanjiCardItem.validatedIllustrationURL("ftp://example.test/egg.png"))
        XCTAssertEqual(KanjiCardItem.validatedIllustrationURL("https://example.test/egg.png"), URL(string: "https://example.test/egg.png"))
    }

    // MARK: Presenter

    private final class FakeInteractor: KanjiBrowseInteractorInterface {
        var result: Single<[KanjiThemeGroup]> = .just([])
        func groups() -> Single<[KanjiThemeGroup]> { result }
    }

    private final class FakeWireframe: KanjiBrowseWireframeInterface {
        var shown: [DictionaryItem] = []
        func showEntry(_ item: DictionaryItem) { shown.append(item) }
    }

    private func makePresenter(_ interactor: FakeInteractor, _ wireframe: FakeWireframe) -> KanjiBrowsePresenter {
        KanjiBrowsePresenter(interactor: interactor, wireframe: wireframe)
    }

    /// The presenter observes on the main scheduler; let its delivery land.
    private func pump() { RunLoop.current.run(until: Date().addingTimeInterval(0.3)) }

    private func sampleGroup() -> KanjiThemeGroup {
        KanjiThemeGroup(BJTKanjiGroupDTO(id: "g", slug: "an-uong", titleVi: "Ăn uống", dayIndex: 1, members: [
            BJTKanjiCardDTO(id: "k1", character: "卵", position: 6, cardReading: "たまご", glossVi: "trứng",
                            illustrationUrl: "https://example.test/egg_3d.png")
        ]))
    }

    func testPresenterLoadsGroups() {
        let interactor = FakeInteractor()
        interactor.result = .just([sampleGroup()])
        let presenter = makePresenter(interactor, FakeWireframe())
        presenter.viewDidLoad()
        pump()
        guard case .loaded(let groups) = presenter.state.value else {
            return XCTFail("expected loaded, got \(presenter.state.value)")
        }
        XCTAssertEqual(groups.first?.cards.first?.character, "卵")
        XCTAssertEqual(groups.first?.cards.first?.illustrationURL, URL(string: "https://example.test/egg_3d.png"))
    }

    func testPresenterReportsEmptyAndError() {
        let interactor = FakeInteractor()
        let presenter = makePresenter(interactor, FakeWireframe())
        presenter.viewDidLoad()
        pump()
        XCTAssertEqual(presenter.state.value, .empty)

        interactor.result = .error(LearnerAPIError.invalidResponse)
        presenter.retry()
        pump()
        guard case .error = presenter.state.value else {
            return XCTFail("expected error, got \(presenter.state.value)")
        }
    }

    func testPresenterOpensTheKanjiEntryOnSelect() {
        let wireframe = FakeWireframe()
        let presenter = makePresenter(FakeInteractor(), wireframe)
        let card = sampleGroup().cards[0]
        presenter.select(card)
        XCTAssertEqual(wireframe.shown, [DictionaryItem(kind: .kanji, id: "k1", title: "卵", reading: "たまご", meaning: "trứng")])
    }
}
