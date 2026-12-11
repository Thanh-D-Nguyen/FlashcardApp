import Foundation
import RxSwift

/// The next Loto draw, for the hub's countdown.
struct DiscoverNextDraw: Equatable {
    let game: LotoGame
    let instant: Date
}

/// Today's reading on the hub: one article (or the travel situation) for the Japanese calendar day. Every text is the
/// server's; there is no picture because `/api/magazine` sends none.
struct DiscoverReading: Equatable {
    let title: String
    let summary: String
    let symbol: String
    let slug: String
    let day: MagazineDay?
    let isTravelScenario: Bool
}

protocol DiscoverViewInterface: AnyObject {
    func showNextDraw(_ draw: DiscoverNextDraw?)
    func showReading(_ reading: DiscoverReading?)
    func showKanjiSummary(_ summary: KanjiThemeSummary?)
}

protocol DiscoverPresenterInterface: AnyObject {
    var features: [DiscoverFeature] { get }
    func tags(for feature: DiscoverFeature) -> [String]
    func viewDidLoad()
    func select(_ feature: DiscoverFeature)
    func openReading()
}

extension DiscoverPresenterInterface {
    func tags(for feature: DiscoverFeature) -> [String] { feature.tags }
}

final class DiscoverPresenter: DiscoverPresenterInterface {
    private let wireframe: DiscoverWireframeInterface
    private let flags: FeatureFlags
    private let loto: LotoInteractorInterface
    private let magazine: MagazineInteractorInterface
    private let kanjiBrowse: KanjiBrowseInteractorInterface
    private let scheduler: ImmediateSchedulerType
    private let now: () -> Date
    private let preferences: UserPreferencesInterface
    private let disposeBag = DisposeBag()
    private var currentReading: DiscoverReading?
    private var travel: (scenario: ScenarioSummary, catalogue: [ScenarioSummary])?
    private let scenarios: ScenarioInteractorInterface
    let features: [DiscoverFeature]
    weak var view: DiscoverViewInterface?

    init(wireframe: DiscoverWireframeInterface, flags: FeatureFlags = .current, features: [DiscoverFeature]? = nil,
         loto: LotoInteractorInterface = LotoInteractor(), magazine: MagazineInteractorInterface? = nil,
         kanjiBrowse: KanjiBrowseInteractorInterface = KanjiBrowseInteractor(),
         scheduler: ImmediateSchedulerType = MainScheduler.instance, now: @escaping () -> Date = Date.init,
         preferences: UserPreferencesInterface = UserDefaultsPreferences.shared,
         scenarios: ScenarioInteractorInterface = ScenarioInteractor()) {
        self.scenarios = scenarios
        self.wireframe = wireframe
        self.flags = flags
        self.features = features ?? DiscoverFeature.available(flags: flags)
        self.loto = loto
        self.magazine = magazine ?? MagazineInteractor(flags: { flags })
        self.kanjiBrowse = kanjiBrowse
        self.scheduler = scheduler
        self.now = now
        self.preferences = preferences
    }

    func tags(for feature: DiscoverFeature) -> [String] {
        feature.tags(flags: flags)
    }

    /// Extras are best effort: when the server cannot be reached the hub keeps clean copy with no fabricated numbers.
    func viewDidLoad() {
        if features.contains(.kanjiThemes) {
            kanjiBrowse.groups().observe(on: scheduler).subscribe(onSuccess: { [weak self] groups in
                self?.view?.showKanjiSummary(KanjiThemeSummary(groups: groups))
            }).disposed(by: disposeBag)
        }
        if flags.isLotoEnabled, features.contains(.loto) {
            loto.load().observe(on: scheduler).subscribe(onSuccess: { [weak self] overview in
                guard let self else { return }
                self.view?.showNextDraw(Self.nextDraw(in: overview, now: self.now()))
            }).disposed(by: disposeBag)
        }
        let goal = preferences.studyGoal.flatMap(OnboardingGoal.init(rawValue:))
        if goal == .travel, scenarios.isSignedIn, features.contains(.scenarios) {
            scenarios.catalogue().observe(on: scheduler).subscribe(onSuccess: { [weak self] catalogue in
                guard let self else { return }
                let transport = catalogue.filter { $0.categoryKey == ScenarioCategory.transport.rawValue }
                guard self.scenarios.isSignedIn, let scenario = transport.first else { self.loadMagazineReading(goal: goal); return }
                self.travel = (scenario, transport)
                self.view?.showReading(DiscoverReading(title: scenario.title.primary, summary: ScenarioCategory.transport.title,
                                                       symbol: ScenarioCategory.transport.symbol, slug: scenario.id, day: nil,
                                                       isTravelScenario: true))
            }, onFailure: { [weak self] _ in self?.loadMagazineReading(goal: goal) }).disposed(by: disposeBag)
        } else {
            loadMagazineReading(goal: goal)
        }
    }

    func select(_ feature: DiscoverFeature) {
        guard features.contains(feature), feature.isAvailable(flags: flags) else { return }
        wireframe.show(feature)
    }

    func openReading() {
        if let travel {
            guard scenarios.isSignedIn else { select(.scenarios); return }
            wireframe.showTravelScenario(travel.scenario, in: travel.catalogue)
            return
        }
        guard let reading = currentReading, !reading.slug.isEmpty else { return }
        wireframe.showMagazineArticle(slug: reading.slug, day: reading.day)
    }

    /// The newest page can hold only Loto sets, which the Magazine list leaves out; then one kind is asked for instead.
    private func loadMagazineReading(goal: OnboardingGoal?) {
        guard features.contains(.magazine) else { return }
        let pick: (MagazinePage) -> DiscoverReading? = { [weak self] page in
            guard let self else { return nil }
            return Self.reading(in: page, now: self.now(), flags: self.flags, goal: goal, level: self.preferences.studyLevel)
        }
        let fallback: MagazineKind = goal == .lifeAndWork ? .businessPhrase : .vocabulary
        magazine.loadPage(kind: nil, page: 1)
            .flatMap { [magazine] page in pick(page) == nil ? magazine.loadPage(kind: fallback, page: 1) : .just(page) }
            .observe(on: scheduler)
            .subscribe(onSuccess: { [weak self] page in
                let reading = pick(page)
                self?.currentReading = reading
                self?.view?.showReading(reading)
            }).disposed(by: disposeBag)
    }

    /// The draw that comes first and has not happened yet.
    static func nextDraw(in overview: LotoOverview, now: Date) -> DiscoverNextDraw? {
        overview.draws.compactMap { draw in draw.drawInstant.map { DiscoverNextDraw(game: draw.game, instant: $0) } }
            .filter { $0.instant > now }
            .min { $0.instant < $1.instant }
    }

    /// One of the latest articles. The pick depends only on the Japanese calendar day, so it is the same all day and changes
    /// at midnight in Japan. Articles without a title are skipped; the summary falls back to the Vietnamese title.
    static func reading(in page: MagazinePage, now: Date, flags: FeatureFlags = .current,
                        goal: OnboardingGoal? = nil, level: String? = nil) -> DiscoverReading? {
        let available = page.items.filter { $0.kind.isAvailable(flags: flags) && !$0.titleJapanese.isEmpty }
        let preferred: [MagazineSummary]
        switch goal {
        case .exam:
            preferred = available.filter { $0.kind == .vocabulary && $0.level == level && level != nil }
        case .lifeAndWork:
            preferred = available.filter { $0.kind == .businessPhrase }
        case .travel, nil:
            preferred = []
        }
        let candidates = (preferred.isEmpty ? available : preferred).map { item in
            DiscoverReading(title: item.titleJapanese, summary: item.summary.flatMap { $0.isEmpty ? nil : $0 } ?? item.titleVietnamese,
                            symbol: item.kind.symbol, slug: item.slug, day: item.day, isTravelScenario: false)
        }
        guard !candidates.isEmpty else { return nil }
        let day = MagazineDay.today(now: now)
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in "\(day.year)-\(day.month)-\(day.day)".utf8 { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
        return candidates[Int(hash % UInt64(candidates.count))]
    }
}
