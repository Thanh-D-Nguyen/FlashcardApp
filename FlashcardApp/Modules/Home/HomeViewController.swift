import Kingfisher
import UIKit

final class HomeViewController: BaseViewController {
    var presenter: HomePresenterInterface!
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let stateView = StateView()
    private let kindControl = UISegmentedControl(items: HomeContentKind.allCases.map(\.title))
    private let totalLabel = UILabel()
    private let layoutButton = UIButton(type: .system)
    private let recallButton = UIButton(type: .system)
    private let summaryRow = UIStackView()
    private let recallPrompt = UILabel()
    private let lessonsButton = LevelLessonsRowControl()
    private let headerView = UIView()
    private var sections: [Section] = []
    private var tableBottomConstraint: NSLayoutConstraint!
    private var adBanner: AdsBannerView?
    private let kanjiSearch = UISearchTextField()
    private let kanjiSearchScope = UILabel()
    private let kanjiSelection = UIButton(type: .system)
    private let kanjiPreview = UIButton(type: .system)
    private let kanjiTools = UIStackView()
    private var gridIDs: [String] = []
    private var gridColumns = 2
    private var gridIsVisible = false
    private var renderedKind: HomeContentKind?
    private var gridAnchors: [HomeContentKind: GridAnchor] = [:]
    private var unfilteredAnchor: GridAnchor?
    private var appliedQuery = ""
    private var prefetchers: [IndexPath: (id: UUID, task: ImagePrefetcher)] = [:]

    private struct GridAnchor {
        let id: String
        let offsetWithinRow: CGFloat
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        subscribe()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        presenter.viewDidLoad()
        render()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        presenter.cancelLoading()
        stopKanjiPrefetching()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if !presenter.isContent { AdsService.shared.prepare(from: self) }
        adBanner?.refresh()
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        updateTableBottom(forBannerHeight: adBanner?.bannerHeight ?? 0)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        sizeHeaderToFit()
    }

    func setupUI() {
        view.backgroundColor = Design.Color.background
        navigationItem.largeTitleDisplayMode = presenter.isContent ? .never : .always
        // Table runs edge to edge so content scrolls under the system bars (scroll-edge effect);
        // the table's automatic inset adjustment keeps rows clear of them.
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.prefetchDataSource = self
        tableView.keyboardDismissMode = .onDrag
        tableView.register(J4KanjiGridRowCell.self, forCellReuseIdentifier: J4KanjiGridRowCell.reuseIdentifier)
        tableView.register(J4KanjiGridRowCell.self, forCellReuseIdentifier: J4KanjiGridRowCell.catalogueReuseIdentifier)
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 160
        tableView.estimatedSectionHeaderHeight = 32
        tableView.separatorColor = Design.Color.separator
        tableView.separatorInset = UIEdgeInsets(top: 0, left: Design.Spacing.gutter, bottom: 0, right: 0)
        tableView.register(LevelCell.self, forCellReuseIdentifier: LevelCell.reuseIdentifier)
        tableView.register(FeaturedLevelCell.self, forCellReuseIdentifier: FeaturedLevelCell.reuseIdentifier)
        tableView.register(SectionHeaderView.self, forHeaderFooterViewReuseIdentifier: SectionHeaderView.reuseIdentifier)
        tableView.sectionHeaderTopPadding = 0
        tableView.register(ContentRowCell.self, forCellReuseIdentifier: ContentRowCell.reuseIdentifier)
        tableView.accessibilityIdentifier = presenter.isContent ? "level_content" : "home_levels"
        tableView.backgroundView = stateView
        view.addSubview(tableView)
        tableBottomConstraint = tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableBottomConstraint
        ])
        if !presenter.isContent {
            let banner = AdsBannerView(owner: self)
            adBanner = banner
            banner.onHeightChange = { [weak self] height in self?.updateTableBottom(forBannerHeight: height) }
            view.addSubview(banner)
            NSLayoutConstraint.activate([
                banner.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                banner.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                banner.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
            ])
        }
        if presenter.isContent { buildHeader() }
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: HomeViewController, _) in
            controller.render()
        }
    }

    private func updateTableBottom(forBannerHeight height: CGFloat) {
        guard tableBottomConstraint != nil else { return }
        let bottom = height > 0 ? -(height + view.safeAreaInsets.bottom) : 0
        if tableBottomConstraint.constant != bottom { tableBottomConstraint.constant = bottom }
    }

    func subscribe() {
        presenter.onChange = { [weak self] in self?.render() }
    }

    // MARK: Header

    /// Level content: the kind switch and its total. The level list has no header; its first
    /// section is the featured level.
    private func buildHeader() {
        headerView.directionalLayoutMargins = NSDirectionalEdgeInsets(
            top: Design.Spacing.s, leading: Design.Spacing.gutter, bottom: Design.Spacing.l, trailing: Design.Spacing.gutter)
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = Design.Spacing.m
        stack.translatesAutoresizingMaskIntoConstraints = false
        headerView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: headerView.layoutMarginsGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: headerView.layoutMarginsGuide.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: headerView.layoutMarginsGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: headerView.layoutMarginsGuide.trailingAnchor)
        ])
        kindControl.selectedSegmentIndex = presenter.kind.rawValue
        kindControl.accessibilityIdentifier = "level_content_kind"
        kindControl.addAction(UIAction { [weak self] _ in
            guard let self, let kind = HomeContentKind(rawValue: self.kindControl.selectedSegmentIndex) else { return }
            self.presenter.selectKind(kind)
        }, for: .valueChanged)
        totalLabel.apply(.metadata)
        if presenter.canShowLessons {
            lessonsButton.accessibilityIdentifier = "level_lessons"
            lessonsButton.addAction(UIAction { [weak self] _ in self?.presenter.showLessons() }, for: .touchUpInside)
            stack.addArrangedSubview(lessonsButton)
        }
        totalLabel.numberOfLines = 0
        layoutButton.accessibilityIdentifier = "level_content_layout"
        layoutButton.setContentHuggingPriority(.required, for: .horizontal)
        layoutButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        layoutButton.contentHorizontalAlignment = .trailing
        layoutButton.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
        layoutButton.addAction(UIAction { [weak self] _ in self?.presenter.toggleLayout() }, for: .primaryActionTriggered)
        recallButton.accessibilityIdentifier = "level_content_recall"
        recallButton.setContentHuggingPriority(.required, for: .horizontal)
        recallButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        recallButton.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
        recallButton.addAction(UIAction { [weak self] _ in self?.presenter.toggleRecall() }, for: .primaryActionTriggered)
        recallPrompt.apply(.metadata)
        recallPrompt.numberOfLines = 0
        recallPrompt.text = NSLocalizedString("Say the meaning, then tap to reveal", comment: "")
        summaryRow.spacing = Design.Spacing.s
        [totalLabel, recallButton, layoutButton].forEach(summaryRow.addArrangedSubview)
        [kindControl, summaryRow, recallPrompt].forEach(stack.addArrangedSubview)
        kanjiTools.axis = .vertical
        kanjiTools.spacing = Design.Spacing.s
        kanjiSearch.placeholder = NSLocalizedString("Search Kanji", comment: "Search loaded J4 kanji")
        kanjiSearch.accessibilityIdentifier = "j4_kanji_search"
        kanjiSearch.returnKeyType = .search
        kanjiSearch.addAction(UIAction { [weak self] _ in self?.kanjiSearch.resignFirstResponder() }, for: .editingDidEndOnExit)
        kanjiSearch.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.presenter.searchKanji(self.kanjiSearch.text ?? "")
        }, for: .editingChanged)
        kanjiSearch.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        kanjiSearchScope.apply(.metadata)
        kanjiSearchScope.numberOfLines = 0
        let selectionActions = UIStackView(arrangedSubviews: [kanjiSelection, kanjiPreview])
        selectionActions.axis = .vertical
        selectionActions.spacing = Design.Spacing.xs
        kanjiSelection.accessibilityIdentifier = "j4_kanji_select"
        kanjiSelection.addAction(UIAction { [weak self] _ in self?.presenter.toggleKanjiSelection() }, for: .primaryActionTriggered)
        kanjiPreview.accessibilityIdentifier = "j4_kanji_preview"
        kanjiPreview.addAction(UIAction { [weak self] _ in
            self?.kanjiSearch.resignFirstResponder()
            self?.presenter.previewKanjiGroup()
        }, for: .primaryActionTriggered)
        [kanjiSearch, kanjiSearchScope, selectionActions].forEach(kanjiTools.addArrangedSubview)
        stack.addArrangedSubview(kanjiTools)
        tableView.tableHeaderView = headerView
    }

    private func sizeHeaderToFit() {
        guard presenter.isContent else { return }
        let width = tableView.bounds.width
        guard width > 0 else { return }
        headerView.frame.size.width = width
        headerView.layoutIfNeeded()
        let height = headerView.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel).height
        stateView.topContentInset = height
        guard headerView.frame.size != CGSize(width: width, height: height) else { return }
        headerView.frame.size = CGSize(width: width, height: height)
        tableView.tableHeaderView = headerView
    }

    // MARK: Rendering

    private func render() {
        let showingGrid = presenter.usesGrid
        let searching = presenter.showsKanjiTools
        let kind = presenter.kind
        let changedKind = gridIsVisible != showingGrid || renderedKind != kind
        // Grid positions are remembered per kind by item id, so returning to a tab restores its place.
        if gridIsVisible, let renderedKind { gridAnchors[renderedKind] = currentGridAnchor() }
        var gridAnchor = showingGrid ? gridAnchors[kind] : nil
        if searching, appliedQuery != presenter.kanjiQuery {
            if appliedQuery.isEmpty { unfilteredAnchor = gridAnchor }
            gridAnchor = presenter.kanjiQuery.isEmpty ? unfilteredAnchor : nil
            gridAnchors[kind] = gridAnchor
            appliedQuery = presenter.kanjiQuery
        }
        if !searching { kanjiSearch.resignFirstResponder() }
        gridIsVisible = showingGrid
        renderedKind = kind
        gridColumns = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? 1 : 2
        gridIDs = showingGrid ? presenter.rows.map(\.id) : []
        stopKanjiPrefetching()
        renderKanjiTools()

        if presenter.isContent { renderKindChooser() } else { renderSubtitle() }
        sections = Self.makeSections(presenter: presenter, hasStatus: statusText != nil)
        stateView.configure(screenState ?? .empty(title: "", message: nil), onRetry: { [weak self] in self?.presenter.retry() })
        stateView.isHidden = screenState == nil
        stateView.accessibilityIdentifier = "home_status"
        tableView.reloadData()
        // The header's content (kind chooser, total) can change without a view layout pass.
        sizeHeaderToFit()
        if showingGrid, let gridAnchor, let index = gridIDs.firstIndex(of: gridAnchor.id),
           let section = sections.firstIndex(of: .content) {
            let path = IndexPath(row: index / gridColumns, section: section)
            tableView.layoutIfNeeded()
            tableView.scrollToRow(at: path, at: .top, animated: false)
            tableView.layoutIfNeeded()
            let bottom = max(-tableView.adjustedContentInset.top,
                             tableView.contentSize.height - tableView.bounds.height + tableView.adjustedContentInset.bottom)
            let y = tableView.rectForRow(at: path).minY + gridAnchor.offsetWithinRow - tableView.adjustedContentInset.top
            tableView.setContentOffset(CGPoint(x: 0, y: min(bottom, y)), animated: false)
        } else if changedKind || searching && !appliedQuery.isEmpty {
            tableView.setContentOffset(CGPoint(x: 0, y: -tableView.adjustedContentInset.top), animated: false)
        }
        view.setNeedsLayout()
    }

    private func currentGridAnchor() -> GridAnchor? {
        let top = tableView.contentOffset.y + tableView.adjustedContentInset.top
        guard let section = sections.firstIndex(of: .content),
              top >= headerView.frame.maxY,
              let first = tableView.indexPathsForVisibleRows?.first(where: { $0.section == section }),
              let id = gridIDs.dropFirst(first.row * gridColumns).first else { return nil }
        return GridAnchor(id: id, offsetWithinRow: top - tableView.rectForRow(at: first).minY)
    }

    private func renderKanjiTools() {
        kanjiTools.isHidden = !presenter.showsKanjiTools
        guard presenter.showsKanjiTools else { return }
        kanjiSearchScope.isHidden = !presenter.canLoadMore
        kanjiSearchScope.text = NSLocalizedString("Search covers loaded kanji. Load more to include the next page.", comment: "")
        let selecting = presenter.isSelectingKanji
        let count = presenter.selectedKanjiIDs.count.formatted(.number.locale(AppLanguage.current.locale))
        let selectTitle = selecting ? NSLocalizedString("Cancel", comment: "") : NSLocalizedString("Select Kanji to Study", comment: "")
        kanjiSelection.configuration = Design.Button.secondary(title: selectTitle, traits: traitCollection)
        kanjiSelection.isEnabled = selecting || !gridIDs.isEmpty
        kanjiPreview.isHidden = !selecting
        kanjiPreview.isEnabled = !presenter.selectedKanjiIDs.isEmpty
        kanjiPreview.configuration = Design.Button.primary(title: String(
            format: NSLocalizedString("Preview group (%@ of 10)", comment: "Count of kanji selected for study"), count), traits: traitCollection)
    }

    /// One line under the large title. Static text (never data-dependent) so the title keeps its height
    /// when rows arrive; dropped at accessibility sizes, where the system would truncate it.
    private func renderSubtitle() {
        let large = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        navigationItem.subtitle = large ? nil : NSLocalizedString("Pick a JLPT level to start studying", comment: "")
    }

    /// Segmented control at regular sizes; the system menu from the bar once text no longer fits three segments.
    private func renderKindChooser() {
        let large = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        kindControl.isHidden = large
        kindControl.selectedSegmentIndex = presenter.kind.rawValue
        if let total = presenter.kindTotal, total > 0 {
            totalLabel.text = "\(total.formatted(.number.locale(AppLanguage.current.locale))) \(presenter.kind.unit)"
        } else {
            totalLabel.text = nil
        }
        totalLabel.isHidden = totalLabel.text == nil
        let stacksControls = large && presenter.canToggleLayout
        summaryRow.axis = stacksControls ? .vertical : .horizontal
        summaryRow.alignment = stacksControls ? .leading : .center
        renderLayoutButton()
        recallButton.isHidden = !presenter.canToggleLayout
        summaryRow.isHidden = totalLabel.isHidden && !presenter.canToggleLayout
        let selectingGroup = presenter.showsKanjiTools && presenter.isSelectingKanji
        recallPrompt.isHidden = !presenter.isRecallEnabled || presenter.rows.isEmpty || selectingGroup
        if presenter.canToggleLayout {
            let enabled = presenter.isRecallEnabled
            recallButton.configuration = Design.Button.surfaceChip(
                title: NSLocalizedString("Recall", comment: "Hide answers in a level"),
                systemImage: enabled ? "checkmark.circle.fill" : "circle",
                selected: enabled, traits: traitCollection)
            recallButton.accessibilityTraits = enabled ? [.button, .selected] : .button
        }
        updateKindMenu(refresh: true)
    }

    /// Names the layout a tap switches to, with its symbol; hidden for grammar, which has no grid.
    private func renderLayoutButton() {
        layoutButton.isHidden = !presenter.canToggleLayout
        guard presenter.canToggleLayout else { return }
        let target: LevelContentLayout = presenter.layout == .grid ? .list : .grid
        let title = target == .grid ? NSLocalizedString("Grid", comment: "Switch level content to picture tiles")
            : NSLocalizedString("List", comment: "Switch level content to compact rows")
        var configuration = UIButton.Configuration.plain()
        configuration.title = title
        configuration.image = UIImage(systemName: target == .grid ? "square.grid.2x2" : "list.bullet")
        configuration.imagePadding = Design.Spacing.xs
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(textStyle: .subheadline)
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = UIFont.preferredFont(forTextStyle: .subheadline)
            return attributes
        }
        configuration.contentInsets = NSDirectionalEdgeInsets(top: Design.Spacing.s, leading: Design.Spacing.s,
                                                              bottom: Design.Spacing.s, trailing: 0)
        layoutButton.configuration = configuration
        layoutButton.accessibilityLabel = title
        layoutButton.accessibilityHint = NSLocalizedString("Changes how kanji and vocabulary are shown", comment: "")
    }

    private func updateKindMenu(refresh: Bool = false) {
        let top = tableView.contentOffset.y + tableView.adjustedContentInset.top
        let segment = kindControl.convert(kindControl.bounds, to: headerView)
        let needsMenu = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
            || presenter.hasKanjiGrid && segment.midY < top
        let hasMenu = navigationItem.rightBarButtonItem != nil
        guard refresh || hasMenu != needsMenu else { return }
        guard needsMenu else {
            navigationItem.rightBarButtonItem = nil
            return
        }
        let actions = HomeContentKind.allCases.map { kind in
            UIAction(title: kind.title, state: kind == presenter.kind ? .on : .off) { [weak self] _ in
                self?.presenter.selectKind(kind)
            }
        }
        var menuItems: [UIMenuElement] = actions
        if presenter.showsKanjiTools {
            let selecting = presenter.isSelectingKanji
            let selectionAction = UIAction(title: selecting
                ? NSLocalizedString("Cancel", comment: "")
                : NSLocalizedString("Select Kanji to Study", comment: "")) { [weak self] _ in
                    self?.presenter.toggleKanjiSelection()
                }
            var studyActions: [UIAction] = [selectionAction]
            if selecting, !presenter.selectedKanjiIDs.isEmpty {
                studyActions.append(UIAction(title: kanjiPreview.configuration?.title ?? "") { [weak self] _ in
                    self?.presenter.previewKanjiGroup()
                })
            }
            menuItems.append(UIMenu(options: .displayInline, children: studyActions))
        }
        let item = UIBarButtonItem(title: presenter.kind.title, menu: UIMenu(title: NSLocalizedString("Content", comment: ""), children: menuItems))
        item.accessibilityLabel = String(format: NSLocalizedString("Content type: %@", comment: ""), presenter.kind.title)
        item.accessibilityIdentifier = "level_content_kind"
        navigationItem.rightBarButtonItem = item
    }

    /// Full-area state while there is nothing to list yet.
    private var screenState: StateView.State? {
        guard presenter.rows.isEmpty else { return nil }
        if presenter.showsKanjiTools, !appliedQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return nil
        }
        if presenter.isLoading { return .loading(NSLocalizedString("Loading…", comment: "")) }
        if let message = presenter.errorMessage { return .error(message: message, retryTitle: NSLocalizedString("Retry", comment: "")) }
        return .empty(title: presenter.isContent ? NSLocalizedString("No content in this section yet.", comment: "") : NSLocalizedString("No levels yet.", comment: ""), message: nil)
    }

    /// Footer row once rows exist: loading more, failed page (tap to retry) or "load more".
    private var statusText: String? {
        let filteredEmpty = presenter.showsKanjiTools && presenter.rows.isEmpty && !appliedQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard !presenter.rows.isEmpty || filteredEmpty else { return nil }
        if presenter.isLoading { return NSLocalizedString("Loading…", comment: "") }
        if let message = presenter.errorMessage { return String(format: NSLocalizedString("%@\nTap to retry.", comment: ""), message) }
        if presenter.canLoadMore {
            if filteredEmpty { return NSLocalizedString("No matches in loaded kanji. Load more.", comment: "") }
            return NSLocalizedString("Load 30 more", comment: "")
        }
        return filteredEmpty ? NSLocalizedString("No matching kanji.", comment: "") : nil
    }
}

extension HomeViewController {
    /// What a table section shows. Level list: featured level, then the other levels; content: its rows.
    enum Section: Equatable {
        case featured(Int)
        case levels([Int])
        case content
        case status
    }

    static func makeSections(presenter: HomePresenterInterface, hasStatus: Bool) -> [Section] {
        var sections: [Section] = []
        if presenter.isContent {
            sections.append(.content)
        } else if !presenter.rows.isEmpty {
            let featured = presenter.featuredIndex
            if let featured { sections.append(.featured(featured)) }
            let others = presenter.rows.indices.filter { $0 != featured }
            if !others.isEmpty { sections.append(.levels(others)) }
        }
        if hasStatus { sections.append(.status) }
        return sections
    }

    /// The level's numeral inside the visible cell; the zoom transition grows out of it.
    func transitionSourceView(forLevelCode code: String) -> UIView? {
        let numerals: [UILabel] = tableView.visibleCells
            .filter { $0.accessibilityIdentifier == "home_row_\(code)" }
            .compactMap { ($0 as? LevelCell)?.numeralLabel ?? ($0 as? FeaturedLevelCell)?.numeralLabel }
        // A level without a numeral hides its label; zooming from a hidden view would look broken.
        return numerals.first { !$0.isHidden }
    }
}

extension HomeViewController: UITableViewDataSource, UITableViewDelegate {
    func numberOfSections(in tableView: UITableView) -> Int { sections.count }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard presenter != nil, presenter.hasKanjiGrid else { return }
        updateKindMenu()
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch sections[section] {
        case .featured: return 1
        case .levels(let indices): return indices.count
        case .content:
            return gridIsVisible ? (gridIDs.count + gridColumns - 1) / gridColumns : presenter.rows.count
        case .status: return 1
        }
    }

    /// Presenter row index behind a table position, nil for the status footer.
    private func rowIndex(at indexPath: IndexPath) -> Int? {
        switch sections[indexPath.section] {
        case .featured(let index): return index
        case .levels(let indices): return indices[indexPath.row]
        case .content: return indexPath.row
        case .status: return nil
        }
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if gridIsVisible, sections[indexPath.section] == .content {
            let reuseIdentifier = presenter.usesKanjiGrid
                ? J4KanjiGridRowCell.catalogueReuseIdentifier
                : J4KanjiGridRowCell.reuseIdentifier
            let cell = tableView.dequeueReusableCell(withIdentifier: reuseIdentifier, for: indexPath) as! J4KanjiGridRowCell
            let start = indexPath.row * gridColumns
            let selectingGroup = presenter.showsKanjiTools && presenter.isSelectingKanji
            cell.configure(rows: Array(presenter.rows.dropFirst(start).prefix(gridColumns)), columns: gridColumns,
                           selecting: selectingGroup, selection: selectingGroup ? presenter.selectedKanjiIDs : [],
                           isAnswerHidden: presenter.isAnswerHidden(for:)) { [weak self] id in
                guard let self, let index = self.presenter.rows.firstIndex(where: { $0.id == id }) else { return }
                self.presenter.selectRow(at: index)
            }
            return cell
        }
        guard let index = rowIndex(at: indexPath) else { return statusCell(for: tableView) }
        let row = presenter.rows[index]
        let cell: UITableViewCell
        switch sections[indexPath.section] {
        case .featured:
            let featured = tableView.dequeueReusableCell(withIdentifier: FeaturedLevelCell.reuseIdentifier) as! FeaturedLevelCell
            featured.configure(with: row)
            featured.onStart = { [weak self] in self?.presenter.selectRow(at: index, kind: .vocabulary) }
            cell = featured
        case .levels:
            let level = tableView.dequeueReusableCell(withIdentifier: LevelCell.reuseIdentifier) as! LevelCell
            level.configure(with: row)
            level.onSelectKind = { [weak self] kind in self?.presenter.selectRow(at: index, kind: kind) }
            level.setActivation { [weak self] in self?.presenter.selectRow(at: index) }
            cell = level
        default:
            let content = tableView.dequeueReusableCell(withIdentifier: ContentRowCell.reuseIdentifier) as! ContentRowCell
            content.configure(with: row, answerHidden: presenter.isAnswerHidden(for: row.id))
            cell = content
        }
        cell.accessibilityIdentifier = "home_row_\(row.id)"
        if case .content = sections[indexPath.section] { cell.accessibilityTraits = .button }
        return cell
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard case .levels = sections[section] else { return nil }
        let header = tableView.dequeueReusableHeaderFooterView(withIdentifier: SectionHeaderView.reuseIdentifier) as! SectionHeaderView
        header.configure(title: NSLocalizedString("More levels", comment: ""))
        return header
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        if case .levels = sections[section] { return UITableView.automaticDimension }
        return .leastNormalMagnitude
    }

    func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? { nil }

    func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat { .leastNormalMagnitude }

    private func statusCell(for tableView: UITableView) -> UITableViewCell {
        let reuseID = gridIsVisible ? "j4_kanji_status_cell" : "home_status_cell"
        let cell = tableView.dequeueReusableCell(withIdentifier: reuseID)
            ?? UITableViewCell(style: .default, reuseIdentifier: reuseID)
        var content = cell.defaultContentConfiguration()
        let isError = presenter.errorMessage != nil && !presenter.isLoading
        let actionable = !presenter.isLoading && (isError || presenter.canLoadMore)
        content.text = statusText
        content.textProperties.apply(.metadata)
        content.textProperties.alignment = .center
        cell.accessoryView = nil
        if isError {
            // Color is never the only signal: icon + text + retry hint.
            content.textProperties.color = Design.Color.error
            content.image = UIImage(systemName: "exclamationmark.triangle")
            content.imageProperties.tintColor = Design.Color.error
        } else if actionable {
            content.textProperties.color = Design.Color.accent
        }
        if presenter.isLoading {
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.startAnimating()
            cell.accessoryView = spinner
        }
        cell.backgroundColor = .clear
        cell.selectionStyle = actionable ? .default : .none
        cell.accessibilityIdentifier = "home_status"
        cell.accessibilityTraits = actionable ? .button : .staticText
        if gridIsVisible {
            cell.isAccessibilityElement = true
            cell.accessibilityLabel = content.text
        }
        cell.contentConfiguration = content
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: !UIAccessibility.isReduceMotionEnabled)
        if gridIsVisible, sections[indexPath.section] == .content { return }
        if let index = rowIndex(at: indexPath) {
            presenter.selectRow(at: index)
        } else if presenter.errorMessage != nil {
            presenter.retry()
        } else {
            presenter.loadMore()
        }
    }
}

extension HomeViewController: UITableViewDataSourcePrefetching {
    func tableView(_ tableView: UITableView, prefetchRowsAt indexPaths: [IndexPath]) {
        guard gridIsVisible else { return }
        for path in indexPaths.prefix(4) where prefetchers.count < 4 && prefetchers[path] == nil {
            guard sections.indices.contains(path.section), sections[path.section] == .content else { continue }
            let urls = presenter.rows.dropFirst(path.row * gridColumns).prefix(gridColumns).compactMap(\.illustrationURL)
            guard !urls.isEmpty else { continue }
            let id = UUID()
            let prefetcher = ImagePrefetcher(urls: urls, options: J4KanjiTile.imageOptions) { [weak self] _, _, _ in
                guard self?.prefetchers[path]?.id == id else { return }
                self?.prefetchers.removeValue(forKey: path)
            }
            prefetchers[path] = (id, prefetcher)
            prefetcher.start()
        }
    }

    func tableView(_ tableView: UITableView, cancelPrefetchingForRowsAt indexPaths: [IndexPath]) {
        for path in indexPaths { prefetchers.removeValue(forKey: path)?.task.stop() }
    }

    private func stopKanjiPrefetching() {
        let active = prefetchers.values
        prefetchers.removeAll()
        active.forEach { $0.task.stop() }
    }
}

private final class J4KanjiGridRowCell: UITableViewCell {
    static let reuseIdentifier = "level_grid_row"
    static let catalogueReuseIdentifier = "j4_kanji_grid_row"
    private let tiles: [J4KanjiTile]
    private let rowStack = UIStackView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        let catalogue = reuseIdentifier == Self.catalogueReuseIdentifier
        tiles = [J4KanjiTile(catalogue: catalogue), J4KanjiTile(catalogue: catalogue)]
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        separatorInset.left = .greatestFiniteMagnitude
        rowStack.spacing = catalogue ? Design.Spacing.m : Design.Spacing.s
        rowStack.distribution = .fillEqually
        rowStack.translatesAutoresizingMaskIntoConstraints = false
        tiles.forEach(rowStack.addArrangedSubview)
        contentView.addSubview(rowStack)
        NSLayoutConstraint.activate([
            rowStack.topAnchor.constraint(equalTo: contentView.topAnchor),
            rowStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -rowStack.spacing),
            rowStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: Design.Spacing.gutter),
            rowStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -Design.Spacing.gutter)
        ])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func prepareForReuse() {
        super.prepareForReuse()
        tiles.forEach { $0.clear() }
    }

    func configure(rows: [HomeRow], columns: Int, selecting: Bool, selection: Set<String>,
                   isAnswerHidden: (String) -> Bool, onTap: @escaping (String) -> Void) {
        accessibilityElements = Array(tiles.prefix(rows.count))
        for (index, tile) in tiles.enumerated() {
            tile.isHidden = index >= columns
            guard index < rows.count else {
                tile.clear()
                tile.alpha = 0
                continue
            }
            tile.alpha = 1
            let row = rows[index]
            tile.configure(row, selecting: selecting, selected: selection.contains(row.id),
                           canSelect: selection.count < J4KanjiStudyGroup.limit,
                           answerHidden: isAnswerHidden(row.id)) { onTap(row.id) }
        }
    }
}

private final class J4KanjiTile: UIButton {
    // Common cache key for the grid, prefetch, and the group preview.
    static let imageOptions: KingfisherOptionsInfo = [
        .processor(DownsamplingImageProcessor(size: CGSize(width: 360, height: 360))),
        .scaleFactor(1)
    ]

    private let art = UIImageView()
    private let glyph = UILabel()
    private let placeholder = UILabel()
    private let meaning = UILabel()
    private let reading = UILabel()
    private let check = UIImageView()
    private var onTap: (() -> Void)?
    private var imageURL: URL?

    init(catalogue: Bool = false) {
        super.init(frame: .zero)
        applyCardSurface(radius: Design.Radius.control)
        let picture = UIView()
        picture.backgroundColor = catalogue ? Design.Color.surfaceTint : Design.Color.highlight
        picture.layer.cornerRadius = catalogue ? Design.Radius.chip : Design.Radius.control
        if catalogue { picture.layer.cornerCurve = .continuous }
        picture.clipsToBounds = true
        art.contentMode = .scaleAspectFit
        art.translatesAutoresizingMaskIntoConstraints = false
        picture.addSubview(art)
        glyph.apply(.title)
        glyph.adjustsFontForContentSizeCategory = true
        glyph.adjustsFontSizeToFitWidth = true
        glyph.minimumScaleFactor = 0.5
        glyph.textAlignment = .center
        glyph.accessibilityLanguage = "ja-JP"
        glyph.font = UIFontMetrics(forTextStyle: .title3)
            .scaledFont(for: .systemFont(ofSize: catalogue ? 26 : 22, weight: .semibold))
        glyph.backgroundColor = Design.Color.surface
        glyph.layer.cornerRadius = Design.Spacing.xs
        glyph.clipsToBounds = true
        glyph.translatesAutoresizingMaskIntoConstraints = false
        picture.addSubview(glyph)
        placeholder.font = UIFontMetrics(forTextStyle: .title1)
            .scaledFont(for: .systemFont(ofSize: catalogue ? 44 : 38, weight: .semibold))
        placeholder.adjustsFontForContentSizeCategory = true
        placeholder.textAlignment = .center
        placeholder.adjustsFontSizeToFitWidth = true
        placeholder.minimumScaleFactor = 0.35
        placeholder.accessibilityLanguage = "ja-JP"
        placeholder.translatesAutoresizingMaskIntoConstraints = false
        picture.addSubview(placeholder)

        check.translatesAutoresizingMaskIntoConstraints = false
        check.tintColor = Design.Color.accent
        picture.addSubview(check)
        meaning.apply(.meaning)
        reading.apply(.reading)
        [meaning, reading].forEach { $0.numberOfLines = 0 }
        let stack: UIStackView
        if catalogue {
            let caption = UIStackView(arrangedSubviews: [meaning, reading])
            caption.axis = .vertical
            caption.spacing = 2
            meaning.font = Design.TextRole.weighted(.subheadline, weight: .semibold)
            reading.font = .preferredFont(forTextStyle: .footnote)
            reading.textColor = Design.Color.textPrimary.withAlphaComponent(0.72)
            caption.isLayoutMarginsRelativeArrangement = true
            caption.directionalLayoutMargins = NSDirectionalEdgeInsets(
                top: 0, leading: Design.Spacing.xs, bottom: 0, trailing: Design.Spacing.xs
            )

            // Keep the selection mark legible over both watercolor and missing art.
            check.backgroundColor = Design.Color.surface
            check.contentMode = .center
            check.layer.cornerRadius = 14
            check.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
            NSLayoutConstraint.activate([
                check.widthAnchor.constraint(equalToConstant: 28),
                check.heightAnchor.constraint(equalTo: check.widthAnchor),
                glyph.heightAnchor.constraint(greaterThanOrEqualToConstant: 36)
            ])
            stack = UIStackView(arrangedSubviews: [picture, caption])
        } else {
            stack = UIStackView(arrangedSubviews: [picture, meaning, reading])
        }
        stack.axis = .vertical
        stack.spacing = catalogue ? Design.Spacing.s : Design.Spacing.xs
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        let pictureHeight = picture.heightAnchor.constraint(equalToConstant: catalogue ? 108 : 104)
        pictureHeight.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.s),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -Design.Spacing.s),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.s),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.s),
            pictureHeight,
            glyph.leadingAnchor.constraint(equalTo: picture.leadingAnchor, constant: Design.Spacing.xs),
            glyph.bottomAnchor.constraint(equalTo: picture.bottomAnchor, constant: -Design.Spacing.xs),
            glyph.widthAnchor.constraint(greaterThanOrEqualToConstant: catalogue ? 40 : 36),
            glyph.trailingAnchor.constraint(lessThanOrEqualTo: picture.trailingAnchor, constant: -Design.Spacing.xs),
            placeholder.leadingAnchor.constraint(greaterThanOrEqualTo: picture.leadingAnchor, constant: Design.Spacing.s),
            placeholder.trailingAnchor.constraint(lessThanOrEqualTo: picture.trailingAnchor, constant: -Design.Spacing.s),
            art.leadingAnchor.constraint(equalTo: picture.leadingAnchor),
            art.trailingAnchor.constraint(equalTo: picture.trailingAnchor),
            art.topAnchor.constraint(equalTo: picture.topAnchor),
            art.bottomAnchor.constraint(equalTo: picture.bottomAnchor),
            placeholder.centerXAnchor.constraint(equalTo: picture.centerXAnchor),
            placeholder.centerYAnchor.constraint(equalTo: picture.centerYAnchor),
            check.topAnchor.constraint(equalTo: picture.topAnchor, constant: Design.Spacing.xs),
            check.trailingAnchor.constraint(equalTo: picture.trailingAnchor, constant: -Design.Spacing.xs)
        ])
        addAction(UIAction { [weak self] _ in self?.onTap?() }, for: .primaryActionTriggered)
        isAccessibilityElement = true
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func clear() {
        onTap = nil
        isEnabled = false
        meaning.text = nil
        reading.text = nil
        accessibilityLabel = nil
        accessibilityHint = nil
        loadArt(nil)
    }

    func configure(_ row: HomeRow, selecting: Bool = false, selected: Bool = false,
                   canSelect: Bool = true, answerHidden: Bool = false,
                   onTap: (() -> Void)? = nil, revealOnly: Bool = false) {
        self.onTap = onTap
        glyph.text = row.title
        placeholder.text = revealOnly ? nil : row.title
        meaning.text = answerHidden ? nil : row.meaning
        meaning.isHidden = answerHidden || row.studyMeaning == nil
        reading.text = answerHidden ? nil : row.reading
        reading.isHidden = reading.text == nil
        check.image = UIImage(systemName: selected ? "checkmark.circle.fill" : "circle")
        check.isHidden = !selecting
        isEnabled = onTap != nil && (!selecting || selected || (canSelect && row.studyMeaning != nil && UUID(uuidString: row.id) != nil))
        accessibilityIdentifier = "home_row_\(row.id)"
        accessibilityLabel = [revealOnly ? nil : row.title, meaning.text, reading.text].compactMap { $0 }.joined(separator: ", ")
        accessibilityHint = answerHidden && !selecting ? NSLocalizedString("Reveal answer", comment: "") : nil
        accessibilityTraits = onTap == nil ? .staticText : (selected ? [.button, .selected] : .button)
        loadArt(row.illustrationURL)
        glyph.isHidden = revealOnly || art.image == nil
        placeholder.isHidden = revealOnly || art.image != nil
        art.superview?.isHidden = revealOnly && row.illustrationURL == nil
    }

    private func loadArt(_ url: URL?) {
        guard imageURL != url else { return }
        imageURL = url
        art.kf.cancelDownloadTask()
        art.image = nil
        if let url {
            art.kf.setImage(with: url, options: Self.imageOptions) { [weak self] result in
                guard let self, self.imageURL == url, case .success = result else { return }
                self.glyph.isHidden = self.placeholder.text == nil
                self.placeholder.isHidden = true
            }
        }
    }
}

final class J4KanjiPreviewViewController: UIViewController {
    private let rows: [HomeRow]
    var cancel: (() -> Void)?
    var save: (() -> Void)?

    init(rows: [HomeRow]) {
        self.rows = rows
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = NSLocalizedString("Preview J4 Group", comment: "")
        view.backgroundColor = Design.Color.background
        navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in
            self?.cancel?()
        })
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: NSLocalizedString("Save group", comment: ""),
            primaryAction: UIAction { [weak self] _ in self?.save?() })
        navigationItem.rightBarButtonItem?.accessibilityIdentifier = "j4_kanji_save"

        let scroll = UIScrollView()
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = Design.Spacing.m
        stack.isLayoutMarginsRelativeArrangement = true
        stack.directionalLayoutMargins = NSDirectionalEdgeInsets(top: Design.Spacing.m, leading: Design.Spacing.gutter,
                                                                 bottom: Design.Spacing.l, trailing: Design.Spacing.gutter)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor)
        ])

        let instructions = UILabel()
        instructions.apply(.metadata)
        instructions.numberOfLines = 0
        instructions.text = NSLocalizedString("Recall the meaning before flipping the card.", comment: "")
        stack.addArrangedSubview(instructions)

        for row in rows {
            let front = UILabel()
            front.apply(.title)
            front.textAlignment = .center
            front.text = row.title
            front.accessibilityLanguage = "ja-JP"
            let back = J4KanjiTile()
            back.configure(row, revealOnly: true)
            let pair = UIStackView(arrangedSubviews: [
                face(NSLocalizedString("Front", comment: ""), content: front),
                face(NSLocalizedString("Back", comment: ""), content: back)
            ])
            pair.axis = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? .vertical : .horizontal
            pair.distribution = .fillEqually
            pair.alignment = .top
            pair.spacing = Design.Spacing.s
            stack.addArrangedSubview(pair)
        }
    }

    private func face(_ title: String, content: UIView) -> UIStackView {
        let label = UILabel()
        label.apply(.metadata)
        label.numberOfLines = 0
        label.text = title
        let stack = UIStackView(arrangedSubviews: [label, content])
        stack.axis = .vertical
        stack.spacing = Design.Spacing.xs
        return stack
    }
}

/// Raised surface button opening the structured lessons of a level. Uses Auto Layout labels so
/// Dynamic Type up to AX-XXL wraps cleanly without vertical clipping and guarantees ≥ 44 pt height.
private final class LevelLessonsRowControl: UIControl {
    private let iconView = UIImageView(image: UIImage(systemName: "list.bullet.rectangle"))
    private let titleLabel = UILabel()
    private let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))

    override init(frame: CGRect) {
        super.init(frame: frame)
        applyCardSurface(radius: Design.Radius.control)

        iconView.tintColor = Design.Color.accent
        iconView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .headline)
        iconView.setContentHuggingPriority(.required, for: .horizontal)
        iconView.setContentCompressionResistancePriority(.required, for: .horizontal)

        titleLabel.apply(.title)
        titleLabel.textColor = Design.Color.accent
        titleLabel.text = NSLocalizedString("Lessons", comment: "Opens the structured lessons of the level")

        chevron.tintColor = Design.Color.textSecondary
        chevron.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .footnote, scale: .small)
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        chevron.setContentCompressionResistancePriority(.required, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [iconView, titleLabel, chevron])
        row.alignment = .center
        row.spacing = Design.Spacing.m
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum),
            row.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.m),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.m),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.l),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.l)
        ])

        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = titleLabel.text
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isHighlighted: Bool {
        didSet { backgroundColor = isHighlighted ? Design.Color.highlight : Design.Color.surface }
    }
}
