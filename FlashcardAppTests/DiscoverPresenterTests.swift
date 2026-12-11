import RxSwift
import XCTest
@testable import FlashcardApp

/// The Discover hub lists only the features enabled on iOS in learning-priority order, and opens the one the learner picks.
final class DiscoverPresenterTests: XCTestCase {
    private final class FakeWireframe: DiscoverWireframeInterface {
        var shown: [DiscoverFeature] = []
        var openedArticles: [(slug: String, day: MagazineDay?)] = []
        var openedScenario: ScenarioSummary?
        func show(_ feature: DiscoverFeature) { shown.append(feature) }
        func showMagazineArticle(slug: String, day: MagazineDay?) { openedArticles.append((slug, day)) }
        func showTravelScenario(_ scenario: ScenarioSummary, in ordered: [ScenarioSummary]) { openedScenario = scenario }
    }

    private final class SpyLotoInteractor: LotoInteractorInterface {
        var loadCalls = 0
        var overview = LotoOverview(draws: [])
        func load() -> Single<LotoOverview> {
            loadCalls += 1
            return .just(overview)
        }
    }

    override func tearDown() {
        FeatureFlags.reset()
        super.tearDown()
    }

    func test_defaultIOSFlagsHideLotoAndMagazineHoroscope() {
        XCTAssertFalse(FeatureFlags.defaultIOS.isLotoEnabled)
        XCTAssertFalse(FeatureFlags.defaultIOS.isMagazineHoroscopeEnabled)
        XCTAssertEqual(FeatureFlags.current, .defaultIOS)
    }

    func test_theHubOffersLearningFeaturesInPriorityOrderWhenFlagIsOff() {
        let presenter = DiscoverPresenter(wireframe: FakeWireframe(), kanjiBrowse: DiscoverKanjiBrowseStub(result: .just([])))
        XCTAssertEqual(presenter.features, [.kanjiThemes, .levels, .magazine, .scenarios])
        XCTAssertFalse(presenter.features.contains(.loto))
        XCTAssertFalse(presenter.tags(for: .magazine).contains(MagazineKind.horoscope.title))
        for feature in DiscoverFeature.available {
            XCTAssertFalse(feature.title.isEmpty)
            XCTAssertFalse(feature.subtitle.isEmpty)
            XCTAssertNotNil(UIImage(systemName: feature.symbol), "\(feature) names an SF Symbol that does not exist")
            XCTAssertFalse(feature.accessibilityIdentifier.isEmpty)
        }
    }

    func test_enablingFlagRestoresLotoAndHoroscopeTags() {
        let enabled = FeatureFlags(isLotoEnabled: true, isMagazineHoroscopeEnabled: true)
        let wireframe = FakeWireframe()
        let loto = SpyLotoInteractor()
        let magazine = DiscoverMagazineStub(page: MagazinePage(items: [], page: 1, hasMore: false))
        let kanji = DiscoverKanjiBrowseStub(result: .just([]))
        let presenter = DiscoverPresenter(wireframe: wireframe, flags: enabled, loto: loto, magazine: magazine,
                                          kanjiBrowse: kanji, scheduler: CurrentThreadScheduler.instance)

        XCTAssertEqual(presenter.features, [.kanjiThemes, .loto, .levels, .magazine, .scenarios])
        XCTAssertTrue(presenter.tags(for: .magazine).contains(MagazineKind.horoscope.title))

        presenter.viewDidLoad()
        XCTAssertEqual(loto.loadCalls, 1)

        presenter.select(.loto)
        XCTAssertEqual(wireframe.shown, [.loto])
    }

    func test_whenFlagIsOffLotoCannotBeLoadedOrOpened() {
        let wireframe = FakeWireframe()
        let loto = SpyLotoInteractor()
        let magazine = DiscoverMagazineStub(page: MagazinePage(items: [], page: 1, hasMore: false))
        let kanji = DiscoverKanjiBrowseStub(result: .just([]))
        let presenter = DiscoverPresenter(wireframe: wireframe, flags: .defaultIOS, features: [.loto, .levels],
                                          loto: loto, magazine: magazine, kanjiBrowse: kanji, scheduler: CurrentThreadScheduler.instance)

        presenter.viewDidLoad()
        XCTAssertEqual(loto.loadCalls, 0, "Loto network load must not run while Loto flag is off")

        presenter.select(.loto)
        XCTAssertTrue(wireframe.shown.isEmpty, "Loto cannot be selected while Loto flag is off")

        let nav = UINavigationController()
        let discoverWireframe = DiscoverWireframe(flags: { .defaultIOS })
        nav.setViewControllers([discoverWireframe.viewController], animated: false)
        discoverWireframe.show(.loto)
        XCTAssertEqual(nav.viewControllers.count, 1, "Wireframe must refuse to push Loto when flag is off")
    }

    func test_choosingAFeatureOpensIt() {
        let wireframe = FakeWireframe()
        let presenter = DiscoverPresenter(wireframe: wireframe, kanjiBrowse: DiscoverKanjiBrowseStub(result: .just([])))
        DiscoverFeature.available.forEach(presenter.select)
        XCTAssertEqual(wireframe.shown, [.kanjiThemes, .levels, .magazine, .scenarios])
    }

    func test_selectingKanjiThemesPushesKanjiBrowseFromWireframe() {
        let nav = UINavigationController()
        let discoverWireframe = DiscoverWireframe(flags: { .defaultIOS })
        nav.setViewControllers([discoverWireframe.viewController], animated: false)
        discoverWireframe.show(.kanjiThemes)
        XCTAssertEqual(nav.viewControllers.count, 2)
        XCTAssertTrue(nav.topViewController is KanjiBrowseViewController)
    }

    func test_everyFeatureBelongsToASectionAndHasUniqueIdentifier() {
        let allEnabled = FeatureFlags(isLotoEnabled: true, isMagazineHoroscopeEnabled: true)
        XCTAssertEqual(Set(DiscoverFeature.available(flags: allEnabled).map(\.section)), Set(DiscoverFeature.Section.allCases))
        XCTAssertEqual(Set(DiscoverFeature.allCases.map(\.accessibilityIdentifier)).count, DiscoverFeature.allCases.count)
    }

    func test_aFeatureThatIsNotOfferedCannotBeOpened() {
        let wireframe = FakeWireframe()
        DiscoverPresenter(wireframe: wireframe, features: []).select(.magazine)
        XCTAssertTrue(wireframe.shown.isEmpty)
    }

    func test_theTabIsTheFourthAndSettingsStaysLast() {
        XCTAssertEqual(MainTab.discover.rawValue, 3)
        XCTAssertEqual(MainTab.settings.rawValue, 4)
        XCTAssertEqual(MainTab.discover.title, NSLocalizedString("Discover", comment: ""))
    }

    // MARK: View hierarchy (flag off vs flag on)

    private func allSubviews(in root: UIView) -> [UIView] {
        [root] + root.subviews.flatMap { allSubviews(in: $0) }
    }

    private func mountDiscover(flags: FeatureFlags,
                               kanjiResult: Single<[KanjiThemeGroup]> = .just([]),
                               magazinePage: MagazinePage = MagazinePage(items: [], page: 1, hasMore: false)) -> DiscoverViewController {
        let wireframe = FakeWireframe()
        let loto = SpyLotoInteractor()
        let magazine = DiscoverMagazineStub(page: magazinePage)
        let kanji = DiscoverKanjiBrowseStub(result: kanjiResult)
        let presenter = DiscoverPresenter(wireframe: wireframe, flags: flags, loto: loto, magazine: magazine,
                                          kanjiBrowse: kanji, scheduler: CurrentThreadScheduler.instance)
        let vc = DiscoverViewController()
        vc.presenter = presenter
        presenter.view = vc
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = UINavigationController(rootViewController: vc)
        window.makeKeyAndVisible()
        vc.view.layoutIfNeeded()
        return vc
    }

    func test_viewHierarchyOmitsLotoAndHoroscopeWhenFlagIsOffAndShowsKanjiHeroFirst() throws {
        let vc = mountDiscover(flags: .defaultIOS)
        let views = allSubviews(in: vc.view)
        let kanjiCard = try XCTUnwrap(views.compactMap { $0 as? DiscoverKanjiPosterCard }.first)
        XCTAssertEqual(kanjiCard.accessibilityIdentifier, "discover_kanji_themes")
        let cards = views.compactMap { $0 as? DiscoverFeatureCard }
        XCTAssertEqual(cards.map(\.accessibilityIdentifier), ["discover_levels", "discover_magazine", "discover_scenarios"])
        XCTAssertNil(views.first { $0.accessibilityIdentifier == "discover_loto" })

        let labels = views.compactMap { ($0 as? UILabel)?.text }
        XCTAssertTrue(labels.contains(DiscoverFeature.kanjiThemes.title))
        XCTAssertFalse(labels.contains(DiscoverFeature.loto.title))
        XCTAssertFalse(labels.contains(MagazineKind.horoscope.title))

        // Without API data, no fabricated count may be shown.
        let statsLabel = views.first { $0.accessibilityIdentifier == "discover_kanji_stats" } as? UILabel
        XCTAssertTrue(statsLabel?.isHidden ?? true, "Count badge must stay hidden when no API data is loaded")

        // Verify top-to-bottom learning layout: Kanji poster hero first, then Levels -> Magazine -> Scenarios.
        let kanjiFrame = kanjiCard.convert(kanjiCard.bounds, to: vc.view)
        let frames = cards.map { $0.convert($0.bounds, to: vc.view) }
        XCTAssertGreaterThanOrEqual(kanjiFrame.height, Design.HitTarget.minimum)
        XCTAssertGreaterThan(kanjiFrame.width, 200)
        XCTAssertLessThan(kanjiFrame.maxY, frames[0].minY, "Kanji poster hero must sit prominently above Levels")
        XCTAssertTrue(frames.allSatisfy { $0.height >= Design.HitTarget.minimum && $0.width > 200 })
        XCTAssertLessThan(frames[0].maxY, frames[1].minY)
        XCTAssertLessThan(frames[1].maxY, frames[2].minY)
    }

    func test_kanjiHeroCardShowsRealCountsAndSamplesOnlyWhenAPIDataArrives() throws {
        let groups = [
            KanjiThemeGroup(BJTKanjiGroupDTO(id: "g1", slug: "an-uong", titleVi: "Ăn uống", dayIndex: 1, members: [
                BJTKanjiCardDTO(id: "k1", character: "米", position: 1, cardReading: "こめ", glossVi: "gạo"),
                BJTKanjiCardDTO(id: "k2", character: "水", position: 2, cardReading: "みず", glossVi: "nước")
            ])),
            KanjiThemeGroup(BJTKanjiGroupDTO(id: "g2", slug: "dong-vat", titleVi: "Động vật", dayIndex: 2, members: [
                BJTKanjiCardDTO(id: "k3", character: "猫", position: 1, cardReading: "ねこ", glossVi: "mèo")
            ]))
        ]
        let vc = mountDiscover(flags: .defaultIOS, kanjiResult: .just(groups))
        let views = allSubviews(in: vc.view)
        let statsLabel = try XCTUnwrap(views.first { $0.accessibilityIdentifier == "discover_kanji_stats" } as? UILabel)
        XCTAssertFalse(statsLabel.isHidden)
        XCTAssertEqual(statsLabel.text, String.localizedStringWithFormat(
            NSLocalizedString("%1$lld themes · %2$lld characters", comment: ""), 2, 3
        ))
        let texts = Set(views.compactMap { ($0 as? UILabel)?.text })
        XCTAssertTrue(texts.contains("米"))
        XCTAssertTrue(texts.contains("猫"))
        XCTAssertTrue(texts.contains("水"))

        let offlineVC = mountDiscover(flags: .defaultIOS, kanjiResult: .error(LearnerAPIError.offline))
        let offlineStats = offlineVC.view.subviews.flatMap { allSubviews(in: $0) }
            .first { $0.accessibilityIdentifier == "discover_kanji_stats" } as? UILabel
        XCTAssertTrue(offlineStats?.isHidden ?? true, "Offline error must leave count hidden rather than fabricating numbers")
    }

    func test_viewHierarchyRestoresLotoAndHoroscopeWhenFlagIsEnabled() {
        let vc = mountDiscover(flags: FeatureFlags(isLotoEnabled: true, isMagazineHoroscopeEnabled: true))
        let views = allSubviews(in: vc.view)
        XCTAssertNotNil(views.first { $0.accessibilityIdentifier == "discover_kanji_themes" })
        let cards = views.compactMap { $0 as? DiscoverFeatureCard }
        XCTAssertEqual(cards.map(\.accessibilityIdentifier), ["discover_loto", "discover_levels", "discover_magazine", "discover_scenarios"])

        let labels = views.compactMap { ($0 as? UILabel)?.text }
        XCTAssertTrue(labels.contains(DiscoverFeature.loto.title))
        XCTAssertTrue(labels.contains(MagazineKind.horoscope.title))
    }

    // MARK: Today's reading

    private func page(titles: [String], kind: MagazineKind = .vocabulary, summary: String? = "Tóm tắt") -> MagazinePage {
        let items = titles.enumerated().map { index, title in
            MagazineSummary(id: "id\(index)", slug: "a\(index)", kind: kind, titleJapanese: title, titleVietnamese: "Tiêu đề \(index)",
                            summary: summary, level: nil, day: nil, words: [])
        }
        return MagazinePage(items: items, page: 1, hasMore: false)
    }

    func test_theReadingSkipsHoroscopeArticlesWhenFlagIsOffAndAllowsThemWhenEnabled() {
        let horoscopePage = page(titles: ["今日の運勢"], kind: .horoscope)
        let date = Date(timeIntervalSince1970: 1_793_000_000)
        XCTAssertNil(DiscoverPresenter.reading(in: horoscopePage, now: date, flags: .defaultIOS))
        XCTAssertEqual(DiscoverPresenter.reading(in: horoscopePage, now: date, flags: FeatureFlags(isMagazineHoroscopeEnabled: true))?.title, "今日の運勢")
    }

    func test_theReadingIsOneOfTheLatestArticlesShownWithTheServersTextsAndStaysTheSameAllDay() throws {
        let page = page(titles: ["梅雨の言葉", "", "残業の言葉"])
        let morning = Date(timeIntervalSince1970: 1_793_000_000)   // same Japanese day
        let evening = morning.addingTimeInterval(3 * 3_600)
        let first = try XCTUnwrap(DiscoverPresenter.reading(in: page, now: morning))
        XCTAssertEqual(DiscoverPresenter.reading(in: page, now: evening), first)
        XCTAssertTrue(["梅雨の言葉", "残業の言葉"].contains(first.title), "An article without a title is never picked")
        XCTAssertEqual(first.summary, "Tóm tắt")
        XCTAssertEqual(first.symbol, MagazineKind.vocabulary.symbol)
        XCTAssertTrue(["a0", "a2"].contains(first.slug))
    }

    func test_withoutASummaryTheReadingFallsBackToTheVietnameseTitle() throws {
        let reading = try XCTUnwrap(DiscoverPresenter.reading(in: page(titles: ["梅雨の言葉"], summary: nil), now: Date()))
        XCTAssertEqual(reading.summary, "Tiêu đề 0")
    }

    func test_theReadingChangesAcrossDaysAndNeverInventsAnArticle() {
        let page = page(titles: ["一", "二", "三", "四", "五", "六", "七", "八"])
        let days = (0..<14).compactMap { DiscoverPresenter.reading(in: page, now: Date(timeIntervalSince1970: 1_793_000_000 + Double($0) * 86_400))?.title }
        XCTAssertGreaterThan(Set(days).count, 1)
        XCTAssertNil(DiscoverPresenter.reading(in: self.page(titles: ["", ""]), now: Date()))
        XCTAssertNil(DiscoverPresenter.reading(in: self.page(titles: []), now: Date()))
    }

    func test_noDrawMeansNoCountdown() {
        XCTAssertNil(DiscoverPresenter.nextDraw(in: LotoOverview(draws: []), now: Date()))
    }

    func test_openingTheReadingRoutesToItsMagazineArticle() {
        let wireframe = FakeWireframe()
        let day = MagazineDay(key: "2026-11-26")
        let item = MagazineSummary(id: "id0", slug: "rainy-day", kind: .vocabulary, titleJapanese: "梅雨の言葉",
                                   titleVietnamese: "Từ vựng mùa mưa", summary: nil, level: "N3", day: day, words: ["梅雨"])
        let magazine = DiscoverMagazineStub(page: MagazinePage(items: [item], page: 1, hasMore: false))
        let presenter = DiscoverPresenter(wireframe: wireframe, features: [.magazine],
                                          magazine: magazine, scheduler: CurrentThreadScheduler.instance,
                                          now: { Date(timeIntervalSince1970: 1_793_000_000) })

        presenter.openReading()
        XCTAssertTrue(wireframe.openedArticles.isEmpty, "Opening before any reading is loaded must be a no-op")

        presenter.viewDidLoad()
        presenter.openReading()

        XCTAssertEqual(wireframe.openedArticles.count, 1)
        XCTAssertEqual(wireframe.openedArticles.first?.slug, "rainy-day")
        XCTAssertEqual(wireframe.openedArticles.first?.day, day)
        XCTAssertEqual(magazine.requestedKinds, [nil], "A page with an article needs no second request")
    }

    /// Production's newest page can be all Loto sets, which the Magazine list drops: the card must not vanish then.
    func test_whenTheNewestPageHasNoArticleTheReadingComesFromTheVocabularyPage() {
        let wireframe = FakeWireframe()
        let magazine = DiscoverMagazineStub(pages: [nil: MagazinePage(items: [], page: 1, hasMore: true),
                                                    .vocabulary: page(titles: ["梅雨の言葉"])])
        let presenter = DiscoverPresenter(wireframe: wireframe, features: [.magazine], magazine: magazine,
                                          scheduler: CurrentThreadScheduler.instance)
        presenter.viewDidLoad()
        presenter.openReading()

        XCTAssertEqual(magazine.requestedKinds, [nil, .vocabulary])
        XCTAssertEqual(wireframe.openedArticles.map(\.slug), ["a0"])
    }

    func test_theReadingCardShowsTitleSummaryAndReadButtonAtOnceWithNoSeal() throws {
        let vc = mountDiscover(flags: .defaultIOS, magazinePage: page(titles: ["梅雨の言葉"]))
        let views = allSubviews(in: vc.view)
        let card = try XCTUnwrap(views.compactMap { $0 as? DiscoverReadingCard }.first)
        XCTAssertFalse(card.isHidden)
        XCTAssertEqual(card.accessibilityIdentifier, "discover_reading")
        let labels = allSubviews(in: card).compactMap { ($0 as? UILabel)?.text }
        XCTAssertTrue(labels.contains("梅雨の言葉"))
        XCTAssertTrue(labels.contains("Tóm tắt"))
        XCTAssertTrue(labels.contains(NSLocalizedString("Read article", comment: "")))
        XCTAssertTrue(labels.contains(NSLocalizedString("Today's reading", comment: "").uppercased()))
        XCTAssertFalse(allSubviews(in: vc.view).compactMap { ($0 as? UILabel)?.text }.contains("封"), "No sealed face remains")
    }

    func test_theTravelCardOffersPracticeAndOpensTheTransportScenario() throws {
        let suite = "DiscoverTravelTest-\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = UserDefaultsPreferences(defaults: defaults)
        preferences.studyGoal = OnboardingGoal.travel.rawValue
        let scenario = ScenarioSummary(id: "transport", categoryKey: ScenarioCategory.transport.rawValue,
                                       title: ScenarioText(vietnamese: "Mua vé", japanese: "切符を買う", language: .japanese))
        let scenarios = FakeScenarioInteractor()
        scenarios.catalogueResult = .just([scenario])
        let wireframe = FakeWireframe()
        let presenter = DiscoverPresenter(wireframe: wireframe, features: [.scenarios],
                                          scheduler: CurrentThreadScheduler.instance, preferences: preferences, scenarios: scenarios)
        let vc = DiscoverViewController()
        vc.presenter = presenter
        presenter.view = vc
        let card = try XCTUnwrap(allSubviews(in: vc.view).compactMap { $0 as? DiscoverReadingCard }.first)

        XCTAssertFalse(card.isHidden)
        XCTAssertTrue(allSubviews(in: card).compactMap { ($0 as? UILabel)?.text }.contains(NSLocalizedString("Practise situations", comment: "")))
        XCTAssertEqual(card.accessibilityHint, NSLocalizedString("Practise situations", comment: ""))
        card.sendActions(for: .touchUpInside)
        XCTAssertEqual(wireframe.openedScenario, scenario)
        XCTAssertTrue(wireframe.openedArticles.isEmpty)
    }
}

private final class DiscoverMagazineStub: MagazineInteractorInterface {
    let pages: [MagazineKind?: MagazinePage]
    private(set) var requestedKinds: [MagazineKind?] = []
    init(page: MagazinePage) { pages = [nil: page] }
    init(pages: [MagazineKind?: MagazinePage]) { self.pages = pages }
    func loadPage(kind: MagazineKind?, page: Int) -> Single<MagazinePage> {
        requestedKinds.append(kind)
        return .just(pages[kind] ?? MagazinePage(items: [], page: page, hasMore: false))
    }
    func loadArticle(slug: String) -> Single<MagazineArticle> { .error(URLError(.unknown)) }
    func deckChoices() -> [TodayDeckChoice] { [] }
    func magazineDeckExists() -> Bool { false }
    func saveVocabulary(_ words: [MagazineArticle.Vocabulary], target: MagazineSaveTarget) throws -> MagazineSaveOutcome {
        MagazineSaveOutcome(deckID: "", deckName: "", added: [], alreadyPresent: [], cardIDs: [])
    }
}

private final class DiscoverKanjiBrowseStub: KanjiBrowseInteractorInterface {
    let result: Single<[KanjiThemeGroup]>
    init(result: Single<[KanjiThemeGroup]>) { self.result = result }
    func groups() -> Single<[KanjiThemeGroup]> { result }
}
