import RxSwift
import XCTest
@testable import FlashcardApp

/// The Discover hub lists only the features enabled on iOS in learning-priority order, and opens the one the learner picks.
final class DiscoverPresenterTests: XCTestCase {
    private final class FakeWireframe: DiscoverWireframeInterface {
        var shown: [DiscoverFeature] = []
        var openedArticles: [(slug: String, day: MagazineDay?)] = []
        func show(_ feature: DiscoverFeature) { shown.append(feature) }
        func showMagazineArticle(slug: String, day: MagazineDay?) { openedArticles.append((slug, day)) }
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
        let presenter = DiscoverPresenter(wireframe: FakeWireframe())
        XCTAssertEqual(presenter.features, [.levels, .magazine, .scenarios])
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
        let presenter = DiscoverPresenter(wireframe: wireframe, flags: enabled, loto: loto, magazine: magazine,
                                          scheduler: CurrentThreadScheduler.instance)

        XCTAssertEqual(presenter.features, [.loto, .levels, .magazine, .scenarios])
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
        let presenter = DiscoverPresenter(wireframe: wireframe, flags: .defaultIOS, features: [.loto, .levels],
                                          loto: loto, magazine: magazine, scheduler: CurrentThreadScheduler.instance)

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
        let presenter = DiscoverPresenter(wireframe: wireframe)
        DiscoverFeature.available.forEach(presenter.select)
        XCTAssertEqual(wireframe.shown, [.levels, .magazine, .scenarios])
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

    private func mountDiscover(flags: FeatureFlags) -> DiscoverViewController {
        let wireframe = FakeWireframe()
        let loto = SpyLotoInteractor()
        let magazine = DiscoverMagazineStub(page: MagazinePage(items: [], page: 1, hasMore: false))
        let presenter = DiscoverPresenter(wireframe: wireframe, flags: flags, loto: loto, magazine: magazine,
                                          scheduler: CurrentThreadScheduler.instance)
        let vc = DiscoverViewController()
        vc.presenter = presenter
        presenter.view = vc
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = UINavigationController(rootViewController: vc)
        window.makeKeyAndVisible()
        vc.view.layoutIfNeeded()
        return vc
    }

    func test_viewHierarchyOmitsLotoAndHoroscopeWhenFlagIsOffAndShowsLearningOrder() {
        let vc = mountDiscover(flags: .defaultIOS)
        let views = allSubviews(in: vc.view)
        let cards = views.compactMap { $0 as? DiscoverFeatureCard }
        XCTAssertEqual(cards.map(\.accessibilityIdentifier), ["discover_levels", "discover_magazine", "discover_scenarios"])
        XCTAssertNil(views.first { $0.accessibilityIdentifier == "discover_loto" })

        let labels = views.compactMap { ($0 as? UILabel)?.text }
        XCTAssertFalse(labels.contains(DiscoverFeature.loto.title))
        XCTAssertFalse(labels.contains(MagazineKind.horoscope.title))

        // Verify top-to-bottom learning layout with no overlap or collapsed frames.
        let frames = cards.map { $0.convert($0.bounds, to: vc.view) }
        XCTAssertTrue(frames.allSatisfy { $0.height >= Design.HitTarget.minimum && $0.width > 200 })
        XCTAssertLessThan(frames[0].maxY, frames[1].minY)
        XCTAssertLessThan(frames[1].maxY, frames[2].minY)
    }

    func test_viewHierarchyRestoresLotoAndHoroscopeWhenFlagIsEnabled() {
        let vc = mountDiscover(flags: FeatureFlags(isLotoEnabled: true, isMagazineHoroscopeEnabled: true))
        let views = allSubviews(in: vc.view)
        let cards = views.compactMap { $0 as? DiscoverFeatureCard }
        XCTAssertEqual(cards.map(\.accessibilityIdentifier), ["discover_loto", "discover_levels", "discover_magazine", "discover_scenarios"])

        let labels = views.compactMap { ($0 as? UILabel)?.text }
        XCTAssertTrue(labels.contains(DiscoverFeature.loto.title))
        XCTAssertTrue(labels.contains(MagazineKind.horoscope.title))
    }

    // MARK: Today's find

    private func page(words: [[String]], kind: MagazineKind = .vocabulary) -> MagazinePage {
        let items = words.enumerated().map { index, words in
            MagazineSummary(id: "id\(index)", slug: "a\(index)", kind: kind, titleJapanese: "題\(index)", titleVietnamese: "Tiêu đề",
                            summary: nil, level: nil, day: nil, words: words)
        }
        return MagazinePage(items: items, page: 1, hasMore: false)
    }

    func test_theFindSkipsHoroscopeArticlesWhenFlagIsOffAndAllowsThemWhenEnabled() {
        let horoscopePage = page(words: [["運勢"]], kind: .horoscope)
        let date = Date(timeIntervalSince1970: 1_793_000_000)
        XCTAssertNil(DiscoverPresenter.find(in: horoscopePage, now: date, flags: .defaultIOS))
        XCTAssertEqual(DiscoverPresenter.find(in: horoscopePage, now: date, flags: FeatureFlags(isMagazineHoroscopeEnabled: true))?.word, "運勢")
    }

    func test_theFindIsAWordOfTheLatestArticlesAndStaysTheSameAllDay() throws {
        let page = page(words: [["梅雨", "傘"], [], ["残業"]])
        let morning = Date(timeIntervalSince1970: 1_793_000_000)   // same Japanese day
        let evening = morning.addingTimeInterval(3 * 3_600)
        let first = try XCTUnwrap(DiscoverPresenter.find(in: page, now: morning))
        XCTAssertEqual(DiscoverPresenter.find(in: page, now: evening), first)
        XCTAssertTrue(["梅雨", "傘", "残業"].contains(first.word))
        XCTAssertTrue(["題0", "題2"].contains(first.articleJapanese))
    }

    func test_theFindChangesAcrossDaysAndNeverInventsAWord() {
        let page = page(words: [["a", "b", "c", "d", "e", "f", "g", "h"]])
        let days = (0..<14).compactMap { DiscoverPresenter.find(in: page, now: Date(timeIntervalSince1970: 1_793_000_000 + Double($0) * 86_400))?.word }
        XCTAssertGreaterThan(Set(days).count, 1)
        XCTAssertNil(DiscoverPresenter.find(in: self.page(words: [[], [""]]), now: Date()))
        XCTAssertNil(DiscoverPresenter.find(in: self.page(words: []), now: Date()))
    }

    func test_noDrawMeansNoCountdown() {
        XCTAssertNil(DiscoverPresenter.nextDraw(in: LotoOverview(draws: []), now: Date()))
    }

    func test_openingRevealedFindRoutesToItsMagazineArticle() {
        let wireframe = FakeWireframe()
        let day = MagazineDay(key: "2026-11-26")
        let item = MagazineSummary(id: "id0", slug: "rainy-day", kind: .vocabulary, titleJapanese: "梅雨の言葉",
                                   titleVietnamese: "Từ vựng mùa mưa", summary: nil, level: "N3", day: day, words: ["梅雨"])
        let magazine = DiscoverMagazineStub(page: MagazinePage(items: [item], page: 1, hasMore: false))
        let presenter = DiscoverPresenter(wireframe: wireframe, features: [.magazine],
                                          magazine: magazine, scheduler: CurrentThreadScheduler.instance,
                                          now: { Date(timeIntervalSince1970: 1_793_000_000) })

        presenter.openFind()
        XCTAssertTrue(wireframe.openedArticles.isEmpty, "Opening before any find is loaded must be a no-op")

        presenter.viewDidLoad()
        presenter.openFind()

        XCTAssertEqual(wireframe.openedArticles.count, 1)
        XCTAssertEqual(wireframe.openedArticles.first?.slug, "rainy-day")
        XCTAssertEqual(wireframe.openedArticles.first?.day, day)
    }
}

private final class DiscoverMagazineStub: MagazineInteractorInterface {
    let page: MagazinePage
    init(page: MagazinePage) { self.page = page }
    func loadPage(kind: MagazineKind?, page: Int) -> Single<MagazinePage> { .just(self.page) }
    func loadArticle(slug: String) -> Single<MagazineArticle> { .error(URLError(.unknown)) }
    func deckChoices() -> [TodayDeckChoice] { [] }
    func magazineDeckExists() -> Bool { false }
    func saveVocabulary(_ words: [MagazineArticle.Vocabulary], target: MagazineSaveTarget) throws -> MagazineSaveOutcome {
        MagazineSaveOutcome(deckID: "", deckName: "", added: [], alreadyPresent: [], cardIDs: [])
    }
}
