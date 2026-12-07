import Foundation

/// A part of the website the app offers from the Discover tab. The website has more features than the app; each one is
/// added here when it is built, and only then does it appear. To add one: a case here, its entry in
/// `DiscoverWireframe.show(_:)`, and its strings. Nothing else in Discover changes.
enum DiscoverFeature: CaseIterable, Equatable {
    case kanjiThemes
    case loto
    case levels
    case magazine
    case scenarios

    /// The groups of the hub, in the order they are shown. Empty sections are omitted by the view.
    enum Section: CaseIterable {
        case featured, study

        /// nil for a section without a heading.
        var title: String? {
            switch self {
            case .featured: return nil
            case .study: return NSLocalizedString("Read and study", comment: "Discover: section of reading and levels")
            }
        }
    }

    var section: Section {
        switch self {
        case .kanjiThemes, .loto: return .featured
        case .levels, .magazine, .scenarios: return .study
        }
    }

    /// Features enabled on iOS under the active feature flags, in learning-priority order.
    static var available: [DiscoverFeature] { available(flags: .current) }

    static func available(flags: FeatureFlags) -> [DiscoverFeature] {
        allCases.filter { $0.isAvailable(flags: flags) }
    }

    var isAvailable: Bool { isAvailable(flags: .current) }

    func isAvailable(flags: FeatureFlags) -> Bool {
        switch self {
        case .loto: return flags.isLotoEnabled
        case .kanjiThemes, .levels, .magazine, .scenarios: return true
        }
    }

    var title: String {
        switch self {
        case .kanjiThemes: return NSLocalizedString("Kanji by theme", comment: "")
        case .loto: return NSLocalizedString("Loto picks", comment: "Discover: Loto number sets")
        case .levels: return NSLocalizedString("BJT levels", comment: "Discover: the BJT levels")
        case .magazine: return NSLocalizedString("Magazine", comment: "Name of the daily reading feed")
        case .scenarios: return NSLocalizedString("Daily-life situations", comment: "Name of the situation lessons")
        }
    }

    var subtitle: String {
        switch self {
        case .kanjiThemes: return NSLocalizedString("Learn kanji with poster-style cards grouped by everyday themes.", comment: "Discover: Kanji by theme poster card description")
        case .loto: return NSLocalizedString("Numbers for the next Loto 6 and Loto 7 draws, with a countdown and the reasons behind them.", comment: "Discover: Loto description")
        case .levels: return NSLocalizedString("Content to study by BJT level, J1 to J5", comment: "Discover: BJT levels description")
        case .magazine: return NSLocalizedString("A short daily read: vocabulary, weather, workplace phrases and a quick quiz.", comment: "Discover: Magazine description")
        case .scenarios: return NSLocalizedString("A haircut, a clinic visit, the ward office, the bank… Choose what you would say and hear whether it sounds natural.", comment: "Description of the situation lessons card on Today")
        }
    }

    /// What is inside the feature, as short labels under its description.
    var tags: [String] { tags(flags: .current) }

    func tags(flags: FeatureFlags) -> [String] {
        switch self {
        case .kanjiThemes: return []
        case .loto: return [LotoGame.loto6.title, LotoGame.loto7.title]
        case .levels:
            return [
                NSLocalizedString("Lessons", comment: "Opens the structured lessons of the level"),
                NSLocalizedString("Vocabulary", comment: "Content kind / segmented control title"),
                NSLocalizedString("Kanji", comment: "Content kind / segmented control title"),
                NSLocalizedString("Grammar", comment: "Content kind / segmented control title")
            ]
        case .magazine: return MagazineKind.available(flags: flags).map(\.title)
        case .scenarios: return [ScenarioCategory.admin, .health, .work, .dining].map(\.title)
        }
    }

    /// SF Symbol that stands for the feature.
    var symbol: String {
        switch self {
        case .kanjiThemes: return "square.grid.2x2.fill"
        case .loto: return "circle.hexagongrid.fill"
        case .levels: return "graduationcap.fill"
        case .magazine: return "newspaper.fill"
        case .scenarios: return "text.bubble.fill"
        }
    }

    /// The one entry drawn as a dark hero card instead of a paper card.
    var isFeatured: Bool { self == .loto }

    var accessibilityIdentifier: String {
        switch self {
        case .kanjiThemes: return "discover_kanji_themes"
        case .loto: return "discover_loto"
        case .levels: return "discover_levels"
        case .magazine: return "discover_magazine"
        case .scenarios: return "discover_scenarios"
        }
    }
}
