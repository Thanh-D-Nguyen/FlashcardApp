import RxRelay
import RxSwift
import UIKit
import XCTest
@testable import FlashcardApp

/// What the search screen draws for each presenter state: the paging footer (spinner, retry, cap note) must follow the results
/// it belongs to and never outlive them.
final class DictionaryViewControllerTests: XCTestCase {
    private var presenter: FakeSearchPresenter!
    private var controller: DictionaryViewController!
    private var table: UITableView!

    override func setUp() {
        super.setUp()
        presenter = FakeSearchPresenter()
        controller = DictionaryViewController()
        controller.presenter = presenter
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        controller.view.layoutIfNeeded()
        table = controller.view.subviews.compactMap { $0 as? UITableView }.first
    }

    private func items(_ count: Int) -> [DictionaryItem] {
        (0..<count).map { DictionaryItem(kind: .vocabulary, id: "id\($0)", title: "語\($0)", reading: nil, meaning: "nghĩa") }
    }

    private func results(_ count: Int, consumed: Int? = nil, hasMore: Bool = true, loading: Bool = false, failed: Bool = false) -> DictionaryState {
        .results(DictionaryResults(query: "語", items: items(count), consumed: consumed ?? count, hasMore: hasMore, isLoadingMore: loading, loadMoreFailed: failed))
    }

    func testTheNextPageSpinnerAndTheRetryButtonAppearEvenThoughTheRowsDidNotChange() {
        presenter.state.accept(results(30))
        XCTAssertNil(table.tableFooterView)
        presenter.state.accept(results(30, loading: true))
        XCTAssertTrue(table.tableFooterView is UIActivityIndicatorView, "Loading the next page shows a spinner")
        presenter.state.accept(results(30, failed: true))
        XCTAssertEqual((table.tableFooterView as? UIButton)?.accessibilityIdentifier, "dictionary_load_more_retry", "A failed page offers a retry, not silence")
        presenter.state.accept(results(60))
        XCTAssertNil(table.tableFooterView, "The page arrived")
    }

    func testTheCapNoteBelongsToItsResultsAndDisappearsWithThem() {
        presenter.state.accept(results(DictionaryPresenter.maximumResults, consumed: DictionaryPresenter.maximumResults, hasMore: false))
        XCTAssertNotNil(table.tableFooterView, "The learner is told the list was cut")
        presenter.state.accept(.idle)
        XCTAssertNil(table.tableFooterView, "…and the note must not follow them to the history")
        presenter.state.accept(results(DictionaryPresenter.maximumResults, consumed: DictionaryPresenter.maximumResults, hasMore: false))
        presenter.state.accept(.empty("zzzz"))
        XCTAssertNil(table.tableFooterView)
        presenter.state.accept(.error("x"))
        XCTAssertNil(table.tableFooterView)
    }

    func testStateViewInTableBackgroundRespectsTopAndBottomAdjustedContentInsetsAtAccessibilitySize() throws {
        let nav = UINavigationController(rootViewController: controller)
        let tabs = UITabBarController()
        tabs.viewControllers = [nav]
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraLarge
        window.rootViewController = tabs
        window.makeKeyAndVisible()

        presenter.state.accept(.error("Không thể kết nối máy chủ. Vui lòng kiểm tra mạng và thử lại."))
        tabs.view.layoutIfNeeded()
        nav.view.layoutIfNeeded()
        controller.view.layoutIfNeeded()
        table.layoutIfNeeded()
        let stateView = try XCTUnwrap(table.backgroundView as? StateView)
        stateView.layoutIfNeeded()

        let scroll = try XCTUnwrap(stateView.subviews.compactMap { $0 as? UIScrollView }.first)
        XCTAssertGreaterThanOrEqual(scroll.frame.minY, table.adjustedContentInset.top - 0.5,
                                    "StateView scroll viewport must start below navigation/search bar adjusted inset")
        XCTAssertLessThanOrEqual(scroll.frame.maxY, stateView.bounds.height - table.adjustedContentInset.bottom + 0.5,
                                 "StateView scroll viewport must stay above tab bar adjusted inset so CTA is never occluded")
    }

    func testIdleHomeShowsKanjiEntryCardWithVisibleLabelAndOpensKanjiGroupsOnTap() throws {
        presenter.state.accept(.idle)
        controller.view.layoutIfNeeded()
        table.layoutIfNeeded()

        let header = try XCTUnwrap(table.tableHeaderView)
        let banner = try XCTUnwrap(header.subviews.compactMap { $0 as? DictionaryKanjiEntryBannerView }.first,
                                   "Idle Dictionary home must show the Kanji by theme banner")
        XCTAssertEqual(banner.card.accessibilityIdentifier, "dictionary_kanji_entry_card")
        XCTAssertEqual(banner.card.accessibilityLabel, NSLocalizedString("Kanji by theme", comment: ""))
        XCTAssertGreaterThanOrEqual(banner.card.bounds.height, Design.HitTarget.minimum)

        let stateView = try XCTUnwrap(table.backgroundView as? StateView)
        XCTAssertEqual(stateView.topContentInset, header.frame.height, accuracy: 0.5,
                       "Empty home state must sit below the Kanji entry banner without overlapping")

        banner.card.sendActions(for: .touchUpInside)
        XCTAssertEqual(presenter.kanjiGroupsCalls, 1)

        // While searching or showing errors, the home banner hides and restores StateView inset to 0.
        presenter.state.accept(results(10))
        XCTAssertNil(table.tableHeaderView)
        XCTAssertEqual(stateView.topContentInset, 0)

        presenter.state.accept(.idle)
        XCTAssertNotNil(table.tableHeaderView)
    }

    func testKanjiEntryCardDisplaysRealSummaryOnlyWhenLoaded() throws {
        presenter.state.accept(.idle)
        let banner = try XCTUnwrap(table.tableHeaderView?.subviews.compactMap { $0 as? DictionaryKanjiEntryBannerView }.first)
        XCTAssertNil(banner.card.accessibilityValue, "No count or sample should be fabricated before API data loads")

        let group = KanjiThemeGroup(BJTKanjiGroupDTO(id: "g1", slug: "an-uong", titleVi: "Ăn uống", dayIndex: 1, members: [
            BJTKanjiCardDTO(id: "k1", character: "米", position: 1, cardReading: "こめ", glossVi: "gạo"),
            BJTKanjiCardDTO(id: "k2", character: "水", position: 2, cardReading: "みず", glossVi: "nước")
        ]))
        let summary = try XCTUnwrap(KanjiThemeSummary(groups: [group]))
        presenter.kanjiSummary.accept(summary)
        let expectedStats = String.localizedStringWithFormat(
            NSLocalizedString("%1$lld themes · %2$lld characters", comment: ""), 1, 2
        )
        XCTAssertTrue(banner.card.accessibilityValue?.contains(expectedStats) == true)
        XCTAssertTrue(banner.card.accessibilityValue?.contains("米") == true)
    }
}

private final class FakeSearchPresenter: DictionaryPresenterInterface {
    let state = BehaviorRelay<DictionaryState>(value: .idle)
    let home = BehaviorRelay<DictionaryHome>(value: DictionaryHome())
    let kanjiSummary = BehaviorRelay<KanjiThemeSummary?>(value: nil)
    let requestedQuery = PublishRelay<String>()
    var kanjiGroupsCalls = 0
    func searchText(_ text: String?, withType type: Int) {}
    func searchText(_ text: String?, scopeChangedTo type: Int) {}
    func commit(_ text: String?) {}
    func retry() {}
    func loadMore() {}
    func select(_ item: DictionaryItem) {}
    func beginSearch(_ text: String) {}
    func refreshHome() {}
    func deleteRecentQuery(_ query: String) {}
    func clearRecentQueries() {}
    func deleteViewedItem(_ item: DictionaryItem) {}
    func clearViewedItems() {}
    func showSaved() {}
    func showScanner(fromNavigationBar: Bool) {}
    func showVoice() {}
    func showHandwriting() {}
    func showKanjiGroups() { kanjiGroupsCalls += 1 }
}
