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
        var shownCards: [KanjiCardItem] = []
        func showEntry(_ item: DictionaryItem) { shown.append(item) }
        func showCard(_ card: KanjiCardItem) {
            shownCards.append(card)
            shown.append(card.dictionaryItem)
        }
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
        XCTAssertEqual(wireframe.shownCards, [card])
    }

    // MARK: KanjiThemeSummary & Kanji detail poster header

    func testKanjiThemeSummaryCountsRealThemesAndCardsAndReturnsNilWhenEmpty() throws {
        XCTAssertNil(KanjiThemeSummary(groups: []))
        let emptyGroup = KanjiThemeGroup(BJTKanjiGroupDTO(id: "empty", slug: "empty", titleVi: "Trống", dayIndex: 1, members: []))
        XCTAssertNil(KanjiThemeSummary(groups: [emptyGroup]))

        let g1 = KanjiThemeGroup(BJTKanjiGroupDTO(id: "g1", slug: "an-uong", titleVi: "Ăn uống", dayIndex: 1, members: [
            BJTKanjiCardDTO(id: "k1", character: "米", position: 1, cardReading: "こめ", glossVi: "gạo"),
            BJTKanjiCardDTO(id: "k2", character: "水", position: 2, cardReading: "みず", glossVi: "nước"),
            BJTKanjiCardDTO(id: "k3", character: "茶", position: 3, cardReading: "ちゃ", glossVi: "trà")
        ]))
        let g2 = KanjiThemeGroup(BJTKanjiGroupDTO(id: "g2", slug: "dong-vat", titleVi: "Động vật", dayIndex: 2, members: [
            BJTKanjiCardDTO(id: "k4", character: "猫", position: 1, cardReading: "ねこ", glossVi: "mèo"),
            BJTKanjiCardDTO(id: "k5", character: "犬", position: 2, cardReading: "いぬ", glossVi: "chó")
        ]))
        let summary = try XCTUnwrap(KanjiThemeSummary(groups: [g1, g2], maxSamples: 4))
        XCTAssertEqual(summary.themeCount, 2)
        XCTAssertEqual(summary.cardCount, 5)
        XCTAssertEqual(summary.featuredCard.character, "米")
        XCTAssertEqual(summary.sampleCharacters, ["猫", "水", "犬", "茶"])
    }

    func testKanjiDetailPosterHeaderShowsGlossHanVietReadingAndOptionalIllustration() throws {
        let cardWithURL = KanjiCardItem(BJTKanjiCardDTO(
            id: "k1", character: "卵", position: 6, cardReading: "たまご", glossVi: "trứng",
            meaningVi: "NOÃN", onyomi: "ラン", kunyomi: "たまご",
            illustrationUrl: "https://example.test/egg_3d.png", level: 2, radical: "丶"
        ))
        let kanji = KanjiDetail(
            id: "k1", character: "卵", meaning: "NOÃN", onyomi: ["ラン"], kunyomi: ["たまご"],
            strokeCount: 7, level: "N2", frequency: 1342, explanation: [], mnemonic: [],
            words: [], components: [], strokeHash: nil
        )

        func renderHeader(poster: KanjiPosterContext?) -> [UIView] {
            let state = DictionaryEntryState(
                item: cardWithURL.dictionaryItem,
                kanjiPoster: poster,
                detail: .loaded(.kanji(kanji)),
                favorite: .signedOut
            )
            let presenter = StaticKanjiEntryPresenter(state: state)
            let vc = DictionaryEntryViewController()
            vc.presenter = presenter
            vc.loadViewIfNeeded()
            vc.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
            vc.view.layoutIfNeeded()
            func flatten(_ v: UIView) -> [UIView] { [v] + v.subviews.flatMap(flatten) }
            return flatten(vc.view)
        }

        let withPoster = renderHeader(poster: KanjiPosterContext(cardWithURL))
        XCTAssertNotNil(withPoster.first { $0.accessibilityIdentifier == "entry_kanji_poster_header" })
        let title = try XCTUnwrap(withPoster.first { $0.accessibilityIdentifier == "entry_title" } as? UILabel)
        XCTAssertEqual(title.text, "卵")
        XCTAssertTrue(title.accessibilityLabel?.contains("NOÃN") == true)
        let reading = try XCTUnwrap(withPoster.first { $0.accessibilityIdentifier == "entry_kanji_reading" } as? UILabel)
        XCTAssertEqual(reading.text, "たまご")
        let gloss = try XCTUnwrap(withPoster.first { $0.accessibilityIdentifier == "entry_gloss_vi" } as? UILabel)
        XCTAssertEqual(gloss.text, "trứng")
        let hanViet = try XCTUnwrap(withPoster.first { $0.accessibilityIdentifier == "entry_meaning_1" } as? UILabel)
        XCTAssertTrue(hanViet.text?.contains("NOÃN") == true)
        XCTAssertNotNil(withPoster.first { $0.accessibilityIdentifier == "entry_kanji_illustration" },
                        "Illustration view should appear when a validated illustration URL is provided")

        // Without illustration URL (e.g., regular dictionary search or card without asset yet): no illustration box.
        let withoutPoster = renderHeader(poster: nil)
        XCTAssertNotNil(withoutPoster.first { $0.accessibilityIdentifier == "entry_kanji_poster_header" })
        XCTAssertNil(withoutPoster.first { $0.accessibilityIdentifier == "entry_kanji_illustration" })
        XCTAssertNil(withoutPoster.first { $0.accessibilityIdentifier == "entry_gloss_vi" })
        let fallbackMeaning = try XCTUnwrap(withoutPoster.first { $0.accessibilityIdentifier == "entry_meaning_1" } as? UILabel)
        XCTAssertEqual(fallbackMeaning.text, "NOÃN")
    }
}

extension KanjiBrowseTests {
    /// The speaker on a reading chip and on a word row plays the server recording when the API sent one, and hands the
    /// kana (not the kanji) to the device voice otherwise.
    func testKanjiReadingsAndWordsPronounceTheirRecordingOrKana() throws {
        let clip = try XCTUnwrap(URL(string: "https://kiokoto.com/api/media/tts-audio/\(String(repeating: "d", count: 64)).mp3"))
        let wordClip = try XCTUnwrap(URL(string: "https://kiokoto.com/api/media/tts-audio/\(String(repeating: "e", count: 64)).mp3"))
        let kanji = KanjiDetail(
            id: "k2", character: "生", meaning: "SINH", onyomi: ["セイ"], kunyomi: ["い.きる"],
            strokeCount: 5, level: "N5", frequency: 29, explanation: [], mnemonic: [],
            words: [KanjiDetail.Word(word: "生", reading: "なま", meaning: "sống", hanViet: nil, audioURL: wordClip),
                    KanjiDetail.Word(word: "生~", reading: "なま~", meaning: nil, hanViet: nil)],
            components: [], strokeHash: nil, readingAudio: ["セイ": clip])
        let state = DictionaryEntryState(item: DictionaryItem(kind: .kanji, id: "k2", title: "生"), detail: .loaded(.kanji(kanji)), favorite: .signedOut)
        let presenter = StaticKanjiEntryPresenter(state: state)
        let vc = DictionaryEntryViewController()
        vc.presenter = presenter
        vc.loadViewIfNeeded()
        vc.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        vc.view.layoutIfNeeded()
        func flatten(_ v: UIView) -> [UIView] { [v] + v.subviews.flatMap(flatten) }
        let views = flatten(vc.view)

        try XCTUnwrap(views.first { $0.accessibilityIdentifier == "entry_on_セイ" } as? UIButton).sendActions(for: .touchUpInside)
        try XCTUnwrap(views.first { $0.accessibilityIdentifier == "entry_kun_い.きる" } as? UIButton).sendActions(for: .touchUpInside)
        let speakers = views.compactMap { $0 as? UIButton }.filter { $0.accessibilityLabel?.hasPrefix("Listen to なま") == true || $0.accessibilityLabel?.hasPrefix(String(format: NSLocalizedString("Listen to %@", comment: ""), "なま")) == true }
        XCTAssertEqual(speakers.count, 2, "Every word row has its own speaker")
        speakers.forEach { $0.sendActions(for: .touchUpInside) }

        XCTAssertEqual(presenter.pronounced, [
            Pronunciation(text: "セイ", audioURL: clip),
            Pronunciation(text: "いきる", audioURL: nil),
            Pronunciation(text: "なま", audioURL: wordClip),
            Pronunciation(text: "なま", audioURL: nil)
        ])
    }

    func testGroupHeaderUsesFullAvailableWidthForTitle() {
        defer { AppLocalization.reset() }
        AppLocalization.activate(.vietnamese)

        let header = KanjiGroupHeaderView(frame: CGRect(x: 0, y: 0, width: 390, height: 44))
        let group = KanjiThemeGroup(BJTKanjiGroupDTO(
            id: "g1", slug: "an-uong", titleVi: "Ăn uống", titleJa: "食べ物・飲み物", dayIndex: 1,
            members: (1...10).map { BJTKanjiCardDTO(id: "k\($0)", character: "米", position: $0) }
        ))
        header.configure(group)
        header.setNeedsLayout()
        header.layoutIfNeeded()

        func labels(in root: UIView) -> [UILabel] {
            var out: [UILabel] = []
            if let label = root as? UILabel { out.append(label) }
            for child in root.subviews { out += labels(in: child) }
            return out
        }

        let titleLabel = labels(in: header).first { ($0.text ?? "").contains("Ăn uống") }
        XCTAssertNotNil(titleLabel)
        XCTAssertGreaterThan(titleLabel?.bounds.width ?? 0, 180,
                             "Group title should expand across available header width instead of wrapping prematurely")
    }
}

private final class StaticKanjiEntryPresenter: DictionaryEntryPresenterInterface {
    let state: BehaviorRelay<DictionaryEntryState>
    let notices = PublishRelay<EntryNotice>()
    init(state: DictionaryEntryState) { self.state = BehaviorRelay(value: state) }
    func viewDidLoad() {}
    func viewWillAppear() {}
    func retry() {}
    func retryExamples() {}
    func retryStroke() {}
    func toggleFavorite() {}
    var pronounced: [Pronunciation] = []
    func stopPronunciation() {}
    func speak(_ text: String) {}
    func pronounce(_ pronunciation: Pronunciation) { pronounced.append(pronunciation) }
    func copy(_ text: String, what: String) {}
    func share(_ text: String) {}
    func addToDeck() {}
    func openKanji(_ reference: KanjiReference) {}
    func openKanji(character: String) {}
    func openWord(_ word: String, reading: String?) {}
    func open(example: CardExample) {}
    func lookUp(_ text: String) {}
    func setShowReadings(_ on: Bool) {}
    func openVoiceSettings() {}
}
