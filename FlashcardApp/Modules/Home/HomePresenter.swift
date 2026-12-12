import Foundation
import RxSwift

enum HomeContentKind: Int, CaseIterable {
    case vocabulary, kanji, grammar
    var title: String {
        switch self {
        case .vocabulary: return NSLocalizedString("Vocabulary", comment: "")
        case .kanji: return NSLocalizedString("Kanji", comment: "")
        case .grammar: return NSLocalizedString("Grammar", comment: "")
        }
    }

    /// Unit written after a count: "574 words", "79 kanji", "194 grammar".
    var unit: String {
        switch self {
        case .vocabulary: return NSLocalizedString("vocabulary words", comment: "")
        case .kanji: return NSLocalizedString("kanji characters", comment: "")
        case .grammar: return NSLocalizedString("grammar points", comment: "")
        }
    }
}

/// How a level shows its kanji or vocabulary: picture tiles or compact text rows.
enum LevelContentLayout: String {
    case grid, list
}

/// The learner's level browsing preferences, kept on this device only.
struct LevelLayoutPreferences {
    private let defaults: UserDefaults
    private static let recallKey = "com.flashcardapp.level.recallEnabled"

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var isRecallEnabled: Bool {
        get { defaults.object(forKey: Self.recallKey) == nil || defaults.bool(forKey: Self.recallKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.recallKey) }
    }

    static func key(for kind: HomeContentKind) -> String {
        switch kind {
        case .vocabulary: return "com.flashcardapp.level.vocabularyLayout"
        case .kanji: return "com.flashcardapp.level.kanjiLayout"
        case .grammar: return "com.flashcardapp.level.grammarLayout"
        }
    }

    static func supportsGrid(_ kind: HomeContentKind) -> Bool { kind != .grammar }

    func layout(for kind: HomeContentKind) -> LevelContentLayout {
        guard Self.supportsGrid(kind) else { return .list }
        if let stored = defaults.string(forKey: Self.key(for: kind)).flatMap(LevelContentLayout.init(rawValue:)) {
            return stored
        }
        return kind == .kanji ? .grid : .list
    }

    func setLayout(_ layout: LevelContentLayout, for kind: HomeContentKind) {
        guard Self.supportsGrid(kind) else { return }
        defaults.set(layout.rawValue, forKey: Self.key(for: kind))
    }
}

struct HomeCount: Equatable {
    let value: Int
    let label: String
}

struct HomeRow {
    let id: String
    let title: String
    let subtitle: String
    let detail: String
    /// Level rows: short code shown as the row mark ("J5") and the name without that prefix.
    var mark: String?
    /// Kanji numeral of the JLPT level (五 for J5); nil when the code is not a known level.
    var numeral: String?
    var name: String?
    var summary: String?
    var counts: [HomeCount] = []
    /// Content rows: reading and Vietnamese meaning kept apart so each can use its own text role.
    var reading: String?
    var meaning: String?
    /// A single kanji: shown as a large glyph beside its meaning and readings.
    var isGlyph = false
    /// Structured fields preserved from the level DTO for the pushed entry detail screen.
    var onyomi: String? = nil
    var kunyomi: String? = nil
    var explanations: [String] = []
    var illustrationURL: URL?
    var audioURL: URL? = nil
    var exampleIllustrationURL: URL? = nil

    var studyMeaning: String? {
        guard let text = meaning?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }
}

protocol HomePresenterInterface: AnyObject {
    var rows: [HomeRow] { get }
    var isLoading: Bool { get }
    var errorMessage: String? { get }
    var canLoadMore: Bool { get }
    var isContent: Bool { get }
    var kind: HomeContentKind { get }
    /// Backend item count of the selected kind for the open level.
    var kindTotal: Int? { get }
    /// Level list only: index of the level shown as the primary entry point (first with content).
    var featuredIndex: Int? { get }
    var onChange: (() -> Void)? { get set }
    func viewDidLoad()
    func selectRow(at index: Int)
    /// Level list only: opens the level directly on vocabulary, kanji or grammar.
    func selectRow(at index: Int, kind: HomeContentKind)
    func selectKind(_ kind: HomeContentKind)
    func loadMore()
    func retry()
    func cancelLoading()
    /// Level screen only: whether the level has structured lessons to open.
    var canShowLessons: Bool { get }
    func showLessons()
    var hasKanjiGrid: Bool { get }
    /// J4 kanji: pages are kept as a searchable catalogue across tab switches.
    var usesKanjiGrid: Bool { get }
    /// Level screen, kanji or vocabulary: the grid/list switch is offered.
    var canToggleLayout: Bool { get }
    var layout: LevelContentLayout { get }
    /// Content is drawn as picture tiles.
    var usesGrid: Bool { get }
    /// J4 kanji grid: search and study-group selection are shown.
    var showsKanjiTools: Bool { get }
    func toggleLayout()
    var isRecallEnabled: Bool { get }
    func isAnswerHidden(for id: String) -> Bool
    func toggleRecall()
    var kanjiQuery: String { get }
    var isSelectingKanji: Bool { get }
    var selectedKanjiIDs: Set<String> { get }
    func searchKanji(_ query: String)
    func toggleKanjiSelection()
    func previewKanjiGroup()
}

final class HomePresenter: HomePresenterInterface {
    private let interactor: HomeInteractorInterface
    private let wireframe: HomeWireframeInterface
    private let level: BJTLevelDTO?
    private let request = SerialDisposable()
    private var levels: [BJTLevelDTO] = []
    private var offset = 0
    private var hasLoaded = false
    private var kanjiCatalog: [HomeRow] = []
    private var kanjiOffset = 0
    private var kanjiHasLoaded = false
    private var kanjiHasMore = false
    private let artworkRequest = SerialDisposable()
    private var artwork: [UUID: KanjiCardItem]?
    private var isLoadingArtwork = false
    private(set) var kanjiQuery = ""
    private(set) var selectedKanjiIDs = Set<String>()
    private(set) var isSelectingKanji = false
    var hasKanjiGrid: Bool { level?.code == "J4" }
    var usesKanjiGrid: Bool { hasKanjiGrid && kind == .kanji }
    private let layouts: LevelLayoutPreferences
    private var revealedIDs = Set<String>()
    var isRecallEnabled: Bool { canToggleLayout && layouts.isRecallEnabled }

    var canToggleLayout: Bool { isContent && LevelLayoutPreferences.supportsGrid(kind) }
    var layout: LevelContentLayout { isContent ? layouts.layout(for: kind) : .list }
    var usesGrid: Bool { canToggleLayout && layout == .grid }
    var showsKanjiTools: Bool { usesKanjiGrid && usesGrid }


    private(set) var rows: [HomeRow] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var canLoadMore = false
    private(set) var kind: HomeContentKind
    var featuredIndex: Int? {
        guard !isContent else { return nil }
        return rows.firstIndex { !$0.counts.isEmpty }
    }
    var isContent: Bool { level != nil }
    var kindTotal: Int? {
        guard let level else { return nil }
        switch kind {
        case .vocabulary: return level.vocabCount
        case .kanji: return level.kanjiCount
        case .grammar: return level.grammarCount
        }
    }
    var onChange: (() -> Void)?
    var canShowLessons: Bool {
        guard let level else { return false }
        return BJTLessonAPI.levelCodes.contains(level.code)
    }

    func showLessons() {
        guard canShowLessons, let level else { return }
        wireframe.showLessons(level: level)
    }

    init(interactor: HomeInteractorInterface, wireframe: HomeWireframeInterface, level: BJTLevelDTO? = nil,
         kind: HomeContentKind = .vocabulary, layouts: LevelLayoutPreferences = LevelLayoutPreferences()) {
        self.kind = kind
        self.layouts = layouts
        self.interactor = interactor
        self.wireframe = wireframe
        self.level = level
    }

    deinit {
        request.dispose()
        artworkRequest.dispose()
    }

    func viewDidLoad() {
        loadArtworkIfNeeded()
        guard !hasLoaded, !isLoading, errorMessage == nil else { return }
        load()
    }

    func selectRow(at index: Int) {
        selectRow(at: index, kind: .vocabulary)
    }

    func selectRow(at index: Int, kind: HomeContentKind) {
        guard rows.indices.contains(index) else { return }
        if level == nil {
            guard levels.indices.contains(index) else { return }
            wireframe.showLevel(levels[index], kind: kind)
        } else if let level {
            let row = rows[index]
            if usesKanjiGrid && isSelectingKanji {
                if selectedKanjiIDs.remove(row.id) == nil,
                   selectedKanjiIDs.count < J4KanjiStudyGroup.limit,
                   row.studyMeaning != nil, UUID(uuidString: row.id) != nil {
                    selectedKanjiIDs.insert(row.id)
                }
                onChange?()
                return
            }
            if isAnswerHidden(for: row.id) {
                revealedIDs.insert(row.id)
                onChange?()
                return
            }
            let fallbackExplanations: [String]
            if row.explanations.isEmpty, row.meaning == nil, !row.detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                fallbackExplanations = [row.detail]
            } else {
                fallbackExplanations = row.explanations
            }
            let entry = LevelEntry(
                id: row.id,
                kind: self.kind,
                levelCode: level.code,
                levelName: level.localizedName(for: .current),
                title: row.title,
                reading: row.reading,
                onyomi: row.onyomi,
                kunyomi: row.kunyomi,
                shortMeaning: row.meaning,
                explanations: fallbackExplanations,
                hasLessons: canShowLessons,
                audioURL: row.audioURL,
                illustrationURL: row.illustrationURL,
                exampleIllustrationURL: row.exampleIllustrationURL
            )
            wireframe.showEntry(entry, level: level)
        }
    }

    func selectKind(_ kind: HomeContentKind) {
        guard isContent, kind != self.kind else { return }
        cancelLoading()
        self.kind = kind
        revealedIDs.removeAll()
        errorMessage = nil
        rows = []
        offset = usesKanjiGrid ? kanjiOffset : 0
        hasLoaded = usesKanjiGrid && kanjiHasLoaded
        canLoadMore = usesKanjiGrid && kanjiHasMore
        if hasLoaded {
            applyKanjiQuery()
            onChange?()
        } else {
            load()
        }
        loadArtworkIfNeeded()
    }

    func isAnswerHidden(for id: String) -> Bool {
        isRecallEnabled && !revealedIDs.contains(id)
    }

    func toggleRecall() {
        guard canToggleLayout else { return }
        layouts.isRecallEnabled.toggle()
        revealedIDs.removeAll()
        onChange?()
    }

    func toggleLayout() {
        guard canToggleLayout else { return }
        layouts.setLayout(layout == .grid ? .list : .grid, for: kind)
        revealedIDs.removeAll()
        if usesKanjiGrid, !usesGrid {
            // Search and group selection live in the grid; the list always shows every loaded kanji.
            isSelectingKanji = false
            selectedKanjiIDs.removeAll()
            if !kanjiQuery.isEmpty {
                kanjiQuery = ""
                applyKanjiQuery()
            }
        }
        onChange?()
    }

    func loadMore() {
        guard canLoadMore, !isLoading, errorMessage == nil else { return }
        load()
    }

    func retry() {
        guard !isLoading else { return }
        load()
    }

    func cancelLoading() {
        request.disposable = Disposables.create()
        artworkRequest.disposable = Disposables.create()
        isLoadingArtwork = false
        isLoading = false
    }

    func searchKanji(_ query: String) {
        guard usesKanjiGrid, query != kanjiQuery else { return }
        kanjiQuery = query
        applyKanjiQuery()
        onChange?()
    }

    func toggleKanjiSelection() {
        guard usesKanjiGrid else { return }
        isSelectingKanji.toggle()
        selectedKanjiIDs.removeAll()
        onChange?()
    }

    func previewKanjiGroup() {
        guard usesKanjiGrid, isSelectingKanji, !selectedKanjiIDs.isEmpty else { return }
        let selection = kanjiCatalog.filter { selectedKanjiIDs.contains($0.id) }.map(withArtwork)
        wireframe.showKanjiPreview(selection, save: { [weak self] in
            let outcome = try J4KanjiStudyGroup.save(selection)
            self?.toggleKanjiSelection()
            return outcome
        })
    }

    private func loadArtworkIfNeeded() {
        guard usesKanjiGrid, artwork == nil, !isLoadingArtwork else { return }
        isLoadingArtwork = true
        artworkRequest.disposable = interactor.kanjiArt()
            .observe(on: MainScheduler.instance)
            .subscribe(onSuccess: { [weak self] cards in
                guard let self else { return }
                self.isLoadingArtwork = false
                var indexed: [UUID: KanjiCardItem] = [:]
                for card in cards {
                    if let id = UUID(uuidString: card.id), indexed[id] == nil { indexed[id] = card }
                }
                self.artwork = indexed
                guard self.usesKanjiGrid else { return }
                self.applyKanjiQuery()
                self.onChange?()
            }, onFailure: { [weak self] _ in
                self?.isLoadingArtwork = false
            })
    }

    private func withArtwork(_ row: HomeRow) -> HomeRow {
        guard row.illustrationURL == nil, let id = UUID(uuidString: row.id), let card = artwork?[id],
              card.character.unicodeScalars.elementsEqual(row.title.unicodeScalars) else { return row }
        var result = row
        result.illustrationURL = card.illustrationURL
        return result
    }

    private func applyKanjiQuery() {
        let query = kanjiQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]
        let locale = AppLanguage.vietnamese.locale
        // Foundation treats đ separately from d even with diacritic-insensitive matching.
        func searchable(_ text: String) -> String {
            text.folding(options: options, locale: locale).replacingOccurrences(of: "đ", with: "d")
        }
        let needle = searchable(query)
        rows = kanjiCatalog.filter { row in
            query.isEmpty || [row.title, row.meaning, row.reading].compactMap { $0 }.contains { searchable($0).contains(needle) }
        }.map(withArtwork)
    }

    private func load() {
        isLoading = true
        errorMessage = nil
        onChange?()
        if let level {
            request.disposable = interactor.content(code: level.code, kind: kind, offset: offset)
                .observe(on: MainScheduler.instance)
                .subscribe(onSuccess: { [weak self] items in
                    guard let self else { return }
                    self.offset += items.count
                    self.canLoadMore = items.count == 30
                    self.hasLoaded = true
                    if self.usesKanjiGrid {
                        var ids = Set(self.kanjiCatalog.map(\.id))
                        self.kanjiCatalog.append(contentsOf: items.filter { ids.insert($0.id).inserted })
                        self.kanjiOffset = self.offset
                        self.kanjiHasLoaded = true
                        self.kanjiHasMore = self.canLoadMore
                        self.applyKanjiQuery()
                    } else {
                        self.rows.append(contentsOf: items)
                    }
                    self.finishLoading()
                }, onFailure: { [weak self] _ in self?.failedLoading() })
        } else {
            request.disposable = interactor.listLevels()
                .observe(on: MainScheduler.instance)
                .subscribe(onSuccess: { [weak self] levels in
                    guard let self else { return }
                    self.levels = levels
                    self.rows = levels.map { Self.levelRow($0) }
                    self.hasLoaded = true
                    self.finishLoading()
                }, onFailure: { [weak self] _ in self?.failedLoading() })
        }
    }

    static func levelRow(_ level: BJTLevelDTO, language: AppLanguage = .current) -> HomeRow {
        let counts = [HomeCount(value: level.vocabCount, label: HomeContentKind.vocabulary.unit),
                      HomeCount(value: level.kanjiCount, label: HomeContentKind.kanji.unit),
                      HomeCount(value: level.grammarCount, label: HomeContentKind.grammar.unit)]
        // A level without any item (e.g. J1+ today) states that instead of printing three zeros.
        let hasContent = counts.contains { $0.value > 0 }
        let summary = level.localizedDescription(for: language)
        let countsLine = counts
            .map { "\($0.value.formatted(.number.locale(language.locale))) \($0.label)" }
            .joined(separator: " · ")
        return HomeRow(id: level.code, title: level.localizedName(for: language),
                       subtitle: "\(summary)\n\(countsLine)",
                       detail: summary,
                       mark: level.code, numeral: numerals[level.code], name: displayName(level, language: language),
                       summary: summary, counts: hasContent ? counts : [])
    }

    /// JLPT level → kanji numeral (N5 is 五). Unknown codes get none and keep the plain code mark.
    private static let numerals = ["J5": "五", "J4": "四", "J3": "三", "J2": "二", "J1": "一", "J1+": "一+"]

    /// The backend sends "J5 — Lower beginner"; the code is shown separately as the row mark.
    static func displayName(_ level: BJTLevelDTO, language: AppLanguage = .current) -> String {
        let full = level.localizedName(for: language)
        for separator in [" — ", " – ", " - "] where full.hasPrefix(level.code + separator) {
            return String(full.dropFirst(level.code.count + separator.count))
        }
        return full
    }

    private func failedLoading() {
        errorMessage = NSLocalizedString("Couldn't load data. Check your connection and try again.", comment: "")
        finishLoading()
    }

    private func finishLoading() {
        isLoading = false
        onChange?()
    }
}
