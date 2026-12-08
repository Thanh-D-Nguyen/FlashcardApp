import RxSwift
import UIKit

/// The account's saved words, kanji and grammar points (the same list as on the website), one category at a time.
final class DictionarySavedViewController: BaseVC, UITableViewDataSource, UITableViewDelegate {
    var presenter: DictionarySavedPresenterInterface!

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let stateView = StateView()
    private let kinds = UISegmentedControl(items: [])
    private let toast = NoticeToastView()
    private var selected: [DictionaryItem]?
    private var list = SavedList(items: [], pendingIDs: [], missing: 0)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Design.Color.background
        title = NSLocalizedString("Saved entries", comment: "")
        navigationItem.largeTitleDisplayMode = .never
        for (index, kind) in DictionarySavedPresenter.kinds.enumerated() {
            kinds.insertSegment(withTitle: kind.searchType.title, at: index, animated: false)
        }
        kinds.selectedSegmentIndex = 0
        kinds.accessibilityIdentifier = "saved_kinds"
        kinds.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.finishSelection()
            self.presenter.selectKind(self.kinds.selectedSegmentIndex)
            self.updateKindChooser()
        }, for: .valueChanged)
        updateKindChooser()
        updateSelectionItems()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: DictionarySavedViewController, _) in
            controller.updateKindChooser()
        }

        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.estimatedRowHeight = 88
        tableView.rowHeight = UITableView.automaticDimension
        tableView.separatorInset = UIEdgeInsets(top: 0, left: Design.Spacing.gutter, bottom: 0, right: Design.Spacing.gutter)
        tableView.register(DictionaryResultCell.self, forCellReuseIdentifier: DictionaryResultCell.identifier)
        tableView.accessibilityIdentifier = "saved_list"
        tableView.backgroundView = stateView
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        presenter.state.observe(on: MainScheduler.instance).subscribe(onNext: { [weak self] in self?.render($0) }).disposed(by: disposeBag)
        presenter.notices.observe(on: MainScheduler.instance).subscribe(onNext: { [weak self] in
            guard let self else { return }
            self.toast.show($0, in: self.view, duration: 3.6)
        }).disposed(by: disposeBag)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        finishSelection()
        presenter.viewWillAppear()
    }

    private func render(_ state: SavedState) {
        switch state {
        case .signedOut:
            list = SavedList(items: [], pendingIDs: [], missing: 0)
            tableView.tableFooterView = nil
            tableView.reloadData()
            stateView.isHidden = false
            stateView.configure(.call(symbol: "bookmark", title: NSLocalizedString("Sign in to see your saved entries", comment: ""),
                                      message: NSLocalizedString("Saved entries belong to your account, so they are the same here and on the website.", comment: ""),
                                      actionTitle: NSLocalizedString("Sign in", comment: ""))) { [weak self] in self?.presenter.signIn() }
        case .loading:
            list = SavedList(items: [], pendingIDs: [], missing: 0)
            tableView.tableFooterView = nil
            tableView.reloadData()
            stateView.isHidden = false
            stateView.configure(.loading(NSLocalizedString("Loading…", comment: "")))
        case .empty:
            list = SavedList(items: [], pendingIDs: [], missing: 0)
            tableView.tableFooterView = nil
            tableView.reloadData()
            stateView.isHidden = false
            stateView.configure(.empty(title: NSLocalizedString("Nothing saved yet", comment: ""),
                                       message: NSLocalizedString("Use Save for lookup to keep entries here. Add entries to a deck to review them.", comment: "")))
        case .error(let message):
            list = SavedList(items: [], pendingIDs: [], missing: 0)
            tableView.tableFooterView = nil
            tableView.reloadData()
            stateView.isHidden = false
            stateView.configure(.error(message: message, retryTitle: NSLocalizedString("Try again", comment: ""))) { [weak self] in self?.presenter.retry() }
        case .loaded(let loaded):
            stateView.isHidden = true
            let previous = list
            list = loaded
            if !previous.items.isEmpty, loaded.items == previous.items, loaded.pendingIDs == previous.pendingIDs {
                // Only pagination footer state changed: keep existing rows untouched.
            } else if loaded.items.count > previous.items.count, Array(loaded.items.prefix(previous.items.count)) == previous.items, !previous.items.isEmpty {
                let added = (previous.items.count..<loaded.items.count).map { IndexPath(row: $0, section: 0) }
                tableView.performBatchUpdates { tableView.insertRows(at: added, with: .none) }
            } else {
                tableView.reloadData()
            }
            tableView.tableFooterView = footer(for: loaded)
        }
        if let selected, !selected.allSatisfy(list.items.contains) { finishSelection() }
        updateSelectionItems()
    }

    private func finishSelection() {
        guard selected != nil else { return }
        selected = nil
        tableView.reloadData()
        updateSelectionItems()
    }

    private func updateSelectionItems() {
        if let selected {
            let add = UIBarButtonItem(title: NSLocalizedString("Add for review", comment: ""), primaryAction: UIAction { [weak self] _ in
                self?.presenter.addForReview(selected)
            })
            add.isEnabled = !selected.isEmpty
            navigationItem.leftBarButtonItems = [
                UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in self?.finishSelection() }),
                add
            ]
        } else {
            navigationItem.leftBarButtonItems = nil
        }
        updateKindChooser()
    }

    private func updateKindChooser() {
        let select = UIBarButtonItem(title: NSLocalizedString("Select", comment: ""), primaryAction: UIAction { [weak self] _ in
            self?.selected = []
            self?.updateSelectionItems()
        })
        select.isEnabled = !list.items.isEmpty && selected == nil
        let isAX = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        if isAX {
            navigationItem.titleView = nil
            let selected = max(0, min(kinds.selectedSegmentIndex, DictionarySavedPresenter.kinds.count - 1))
            let actions = DictionarySavedPresenter.kinds.enumerated().map { index, kind in
                UIAction(title: kind.searchType.title, state: index == selected ? .on : .off) { [weak self] _ in
                    guard let self else { return }
                    self.kinds.selectedSegmentIndex = index
                    self.finishSelection()
                    self.presenter.selectKind(index)
                    self.updateKindChooser()
                }
            }
            let currentTitle = DictionarySavedPresenter.kinds[selected].searchType.title
            let item = UIBarButtonItem(title: currentTitle, menu: UIMenu(children: actions))
            item.accessibilityIdentifier = "saved_kinds"
            navigationItem.rightBarButtonItems = [item, select]
        } else {
            navigationItem.titleView = kinds
            navigationItem.rightBarButtonItems = [select]
        }
    }

    private func footer(for list: SavedList) -> UIView? {
        let width = max(tableView.bounds.width, view.bounds.width)
        if list.isLoadingMore {
            return TablePaginationFooter.makeView(for: .loading, width: width)
        }
        if list.loadMoreFailed {
            return TablePaginationFooter.makeView(for: .failed(retryIdentifier: "saved_load_more_retry") { [weak self] in
                self?.presenter.loadMore()
            }, width: width)
        }
        guard list.missing > 0 else { return nil }
        let message = String.localizedStringWithFormat(NSLocalizedString("%lld saved entries are no longer in the dictionary.", comment: ""), list.missing)
        return TablePaginationFooter.makeView(for: .note(message), width: width)
    }

    // MARK: Table

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { list.items.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: DictionaryResultCell.identifier, for: indexPath) as! DictionaryResultCell
        cell.configure(list.items[indexPath.row], terms: [], showReading: UserDefaultsDictionaryPreferences.shared.showReadings)
        let checked = selected?.contains(list.items[indexPath.row]) == true
        cell.accessoryType = checked ? .checkmark : .none
        if checked { cell.accessibilityTraits.insert(.selected) } else { cell.accessibilityTraits.remove(.selected) }
        cell.accessibilityIdentifier = "saved_row_\(indexPath.row + 1)"
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let item = list.items[indexPath.row]
        guard var selected else { presenter.select(item); return }
        if let index = selected.firstIndex(of: item) {
            selected.remove(at: index)
        } else if selected.count < DictionaryBatchPresenter.limit {
            selected.append(item)
        }
        self.selected = selected
        tableView.reloadRows(at: [indexPath], with: .none)
        updateSelectionItems()
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        if indexPath.row >= list.items.count - 3 { presenter.loadMore() }
    }

    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard selected == nil else { return nil }
        let item = list.items[indexPath.row]
        let remove = UIContextualAction(style: .destructive, title: NSLocalizedString("Remove", comment: "")) { [weak self] _, _, done in
            self?.presenter.remove(item)
            done(true)
        }
        remove.image = UIImage(systemName: "bookmark.slash")
        return UISwipeActionsConfiguration(actions: [remove])
    }
}


final class DictionaryBatchViewController: UITableViewController {
    private let presenter: DictionaryBatchPresenter
    private let bag = DisposeBag()
    private let status = StateView()
    private var saved = false

    init(presenter: DictionaryBatchPresenter) {
        self.presenter = presenter
        super.init(style: .insetGrouped)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = NSLocalizedString("Add for review", comment: "")
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: NSLocalizedString("Choose deck", comment: ""),
                                                            primaryAction: UIAction { [weak self] _ in self?.chooseDeck() })
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 72
        tableView.backgroundView = status
        presenter.state.subscribe(onNext: { [weak self] cards in
            guard let self else { return }
            if let cards {
                self.status.isHidden = !cards.isEmpty
                self.status.configure(.empty(title: NSLocalizedString("No entries with meanings", comment: ""),
                                             message: self.presenter.error ?? NSLocalizedString("Try looking up individual words.", comment: "")))
            } else {
                self.status.isHidden = false
                self.status.configure(.loading(NSLocalizedString("Loading…", comment: "")))
            }
            self.tableView.reloadData()
            self.updateAction()
        }).disposed(by: bag)
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        presenter.state.value?.count ?? 0
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        guard let card = presenter.state.value?[indexPath.row] else { return cell }
        var content = cell.defaultContentConfiguration()
        content.text = card.front
        content.secondaryText = [card.frontExtra, card.back].filter { !$0.isEmpty }.joined(separator: "\n")
        content.textProperties.apply(.headword)
        content.secondaryTextProperties.apply(.metadata)
        content.secondaryTextProperties.numberOfLines = 0
        cell.contentConfiguration = content
        let selected = presenter.selected.contains(indexPath.row)
        cell.accessoryType = selected ? .checkmark : .none
        if selected { cell.accessibilityTraits.insert(.selected) }
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard !saved else { return }
        presenter.toggle(index: indexPath.row)
        tableView.reloadRows(at: [indexPath], with: .none)
        updateAction()
    }

    private func updateAction() {
        navigationItem.rightBarButtonItem?.isEnabled = !saved && !presenter.selected.isEmpty
    }

    private func chooseDeck() {
        DictionaryEntryWireframe.chooseDeck(from: self, choices: presenter.deckChoices,
                                            dictionaryDeckExists: presenter.dictionaryDeckExists) { [weak self] target in
            guard let self else { return }
            do {
                let outcome = try self.presenter.save(to: target)
                self.saved = true
                self.updateAction()
                let count = outcome.added.formatted(.number.locale(AppLanguage.current.locale))
                let message = outcome.added == 0
                    ? String(format: NSLocalizedString("These entries are already in “%@”.", comment: ""), outcome.deckName)
                    : String(format: NSLocalizedString("Added %@ to “%@” for review.", comment: ""), count, outcome.deckName)
                self.showResult(message)
            } catch {
                self.showResult(DictionaryPresenter.message(for: error))
            }
        }
    }

    private func showResult(_ message: String) {
        tableView.tableFooterView = TablePaginationFooter.makeView(for: .note(message), width: tableView.bounds.width)
        UIAccessibility.post(notification: .announcement, argument: message)
    }
}
