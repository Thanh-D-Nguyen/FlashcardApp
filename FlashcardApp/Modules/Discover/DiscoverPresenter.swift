import Foundation
import RxSwift

/// The next Loto draw, for the hub's countdown.
struct DiscoverNextDraw: Equatable {
    let game: LotoGame
    let instant: Date
}

/// One word of today's Magazine, behind the sealed card. Both texts are the server's.
struct DiscoverFind: Equatable {
    let word: String
    let articleJapanese: String
    let slug: String
    let day: MagazineDay?
}

protocol DiscoverViewInterface: AnyObject {
    func showNextDraw(_ draw: DiscoverNextDraw?)
    func showFind(_ find: DiscoverFind?)
    func showKanjiSummary(_ summary: KanjiThemeSummary?)
}

protocol DiscoverPresenterInterface: AnyObject {
    var features: [DiscoverFeature] { get }
    func tags(for feature: DiscoverFeature) -> [String]
    func viewDidLoad()
    func select(_ feature: DiscoverFeature)
    func openFind()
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
    private var currentFind: DiscoverFind?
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
                guard self.scenarios.isSignedIn, let scenario = transport.first else { self.loadMagazineFind(goal: goal); return }
                self.travel = (scenario, transport)
                self.view?.showFind(DiscoverFind(word: scenario.title.primary, articleJapanese: ScenarioCategory.transport.title,
                                                 slug: scenario.id, day: nil))
            }, onFailure: { [weak self] _ in self?.loadMagazineFind(goal: goal) }).disposed(by: disposeBag)
        } else {
            loadMagazineFind(goal: goal)
        }
    }

    func select(_ feature: DiscoverFeature) {
        guard features.contains(feature), feature.isAvailable(flags: flags) else { return }
        wireframe.show(feature)
    }

    func openFind() {
        if let travel {
            guard scenarios.isSignedIn else { select(.scenarios); return }
            wireframe.showTravelScenario(travel.scenario, in: travel.catalogue)
            return
        }
        guard let find = currentFind, !find.slug.isEmpty else { return }
        wireframe.showMagazineArticle(slug: find.slug, day: find.day)
    }

    private func loadMagazineFind(goal: OnboardingGoal?) {
        guard features.contains(.magazine) else { return }
        magazine.loadPage(kind: nil, page: 1).observe(on: scheduler).subscribe(onSuccess: { [weak self] page in
            guard let self else { return }
            let find = Self.find(in: page, now: self.now(), flags: self.flags, goal: goal, level: self.preferences.studyLevel)
            self.currentFind = find
            self.view?.showFind(find)
        }).disposed(by: disposeBag)
    }

    /// The draw that comes first and has not happened yet.
    static func nextDraw(in overview: LotoOverview, now: Date) -> DiscoverNextDraw? {
        overview.draws.compactMap { draw in draw.drawInstant.map { DiscoverNextDraw(game: draw.game, instant: $0) } }
            .filter { $0.instant > now }
            .min { $0.instant < $1.instant }
    }

    /// One headword of the latest articles. The pick depends only on the Japanese calendar day, so it is the same all day
    /// and changes at midnight in Japan.
    static func find(in page: MagazinePage, now: Date, flags: FeatureFlags = .current,
                     goal: OnboardingGoal? = nil, level: String? = nil) -> DiscoverFind? {
        let available = page.items.filter { $0.kind.isAvailable(flags: flags) && $0.words.contains { !$0.isEmpty } }
        let preferred: [MagazineSummary]
        switch goal {
        case .exam:
            preferred = available.filter { $0.kind == .vocabulary && $0.level == level && level != nil }
        case .lifeAndWork:
            preferred = available.filter { $0.kind == .businessPhrase }
        case .travel, nil:
            preferred = []
        }
        let candidates = (preferred.isEmpty ? available : preferred)
            .flatMap { item in
                item.words.filter { !$0.isEmpty }.map {
                    DiscoverFind(word: $0, articleJapanese: item.titleJapanese, slug: item.slug, day: item.day)
                }
            }
        guard !candidates.isEmpty else { return nil }
        let day = MagazineDay.today(now: now)
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in "\(day.year)-\(day.month)-\(day.day)".utf8 { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
        return candidates[Int(hash % UInt64(candidates.count))]
    }
}
