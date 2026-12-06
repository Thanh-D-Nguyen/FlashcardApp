import UIKit

final class BlockedAuthorsWireframe: BlockedAuthorsWireframeInterface {
    weak var viewController: UIViewController?

    func confirmUnblock(authorName: String, onConfirm: @escaping () -> Void) {
        guard let viewController else { return }
        let title = String(format: NSLocalizedString("Unblock %@?", comment: "Confirmation title when unblocking an author"), authorName)
        let message = NSLocalizedString("Public and shared decks from this author will be visible again.", comment: "Confirmation message when unblocking an author")
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: NSLocalizedString("Unblock", comment: "Action button to unblock an author"), style: .default) { _ in
            onConfirm()
        })
        alert.addAction(UIAlertAction(title: NSLocalizedString("Cancel", comment: ""), style: .cancel))
        viewController.present(alert, animated: true)
    }
}

final class BlockedAuthorsViewController: BaseViewController, BlockedAuthorsViewInterface {
    var presenter: BlockedAuthorsPresenterInterface!

    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let stateView = StateView()
    private let noticeContainer = UIView()
    private let noticeLabel = UILabel()
    private var authors: [BlockedAuthor] = []
    private var unblockingAuthorId: String?
    private var retainedWireframe: BlockedAuthorsWireframe?

    static func make() -> BlockedAuthorsViewController {
        let controller = BlockedAuthorsViewController()
        controller.hidesBottomBarWhenPushed = true
        let wireframe = BlockedAuthorsWireframe()
        wireframe.viewController = controller
        let presenter = BlockedAuthorsPresenter(wireframe: wireframe)
        presenter.view = controller
        controller.presenter = presenter
        controller.retainedWireframe = wireframe
        return controller
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        presenter.viewDidLoad()
    }

    func subscribe() {}

    func setupUI() {
        view.backgroundColor = Design.Color.background
        navigationItem.largeTitleDisplayMode = .never
        title = NSLocalizedString("Blocked authors", comment: "Settings row: manage blocked deck authors")

        noticeLabel.apply(.metadata)
        noticeLabel.numberOfLines = 0
        noticeLabel.textAlignment = .center
        noticeLabel.accessibilityIdentifier = "blocked_authors_notice"
        noticeLabel.translatesAutoresizingMaskIntoConstraints = false
        noticeContainer.addSubview(noticeLabel)
        NSLayoutConstraint.activate([
            noticeLabel.topAnchor.constraint(equalTo: noticeContainer.topAnchor, constant: Design.Spacing.s),
            noticeLabel.bottomAnchor.constraint(equalTo: noticeContainer.bottomAnchor, constant: -Design.Spacing.s),
            noticeLabel.leadingAnchor.constraint(equalTo: noticeContainer.leadingAnchor, constant: Design.Spacing.gutter),
            noticeLabel.trailingAnchor.constraint(equalTo: noticeContainer.trailingAnchor, constant: -Design.Spacing.gutter)
        ])

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.allowsSelection = false
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 64
        tableView.register(BlockedAuthorCell.self, forCellReuseIdentifier: BlockedAuthorCell.reuseIdentifier)
        tableView.accessibilityIdentifier = "blocked_authors_table"

        stateView.translatesAutoresizingMaskIntoConstraints = false
        stateView.isHidden = true
        stateView.accessibilityIdentifier = "blocked_authors_state"

        view.addSubview(tableView)
        view.addSubview(stateView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stateView.topAnchor.constraint(equalTo: view.topAnchor),
            stateView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stateView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stateView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
    }

    func render(_ state: BlockedAuthorsState) {
        unblockingAuthorId = state.unblockingAuthorId
        switch state.phase {
        case .loading:
            authors = []
            tableView.isHidden = true
            stateView.isHidden = false
            stateView.configure(.loading(NSLocalizedString("Loading…", comment: "")))
        case .loaded(let items):
            authors = items
            if items.isEmpty {
                tableView.isHidden = true
                stateView.isHidden = false
                let message = state.notice ?? NSLocalizedString("Authors you block from public or shared decks appear here.", comment: "Empty state description for blocked authors list")
                stateView.configure(.empty(
                    title: NSLocalizedString("No blocked authors", comment: "Empty state title for blocked authors list"),
                    message: message
                ))
            } else {
                stateView.isHidden = true
                tableView.isHidden = false
                updateNoticeHeader(state.notice)
                tableView.reloadData()
            }
        case .failed(let message):
            authors = []
            tableView.isHidden = true
            stateView.isHidden = false
            stateView.configure(.error(message: message, retryTitle: NSLocalizedString("Try again", comment: ""))) { [weak self] in
                self?.presenter.retry()
            }
        }
        if let notice = state.notice {
            UIAccessibility.post(notification: .announcement, argument: notice)
        }
    }

    private func updateNoticeHeader(_ notice: String?) {
        guard let notice, !notice.isEmpty else {
            tableView.tableHeaderView = nil
            return
        }
        noticeLabel.text = notice
        let width = max(view.bounds.width, 320)
        let size = noticeContainer.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        noticeContainer.frame = CGRect(origin: .zero, size: CGSize(width: width, height: size.height))
        tableView.tableHeaderView = noticeContainer
    }
}

extension BlockedAuthorsViewController: UITableViewDataSource {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        authors.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: BlockedAuthorCell.reuseIdentifier, for: indexPath)
        let author = authors[indexPath.row]
        (cell as? BlockedAuthorCell)?.configure(
            author: author,
            isUnblocking: unblockingAuthorId == author.id,
            isAnyUnblocking: unblockingAuthorId != nil
        ) { [weak self] in
            self?.presenter.requestUnblock(authorId: author.id)
        }
        return cell
    }
}

private final class BlockedAuthorCell: UITableViewCell {
    static let reuseIdentifier = "blocked_author_cell"

    private let nameLabel = UILabel()
    private let dateLabel = UILabel()
    private let unblockButton = UIButton(type: .system)
    private let row = UIStackView()
    private var onUnblock: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        nameLabel.apply(.meaning)
        nameLabel.numberOfLines = 0
        dateLabel.apply(.metadata)
        dateLabel.numberOfLines = 0

        let textStack = UIStackView(arrangedSubviews: [nameLabel, dateLabel])
        textStack.axis = .vertical
        textStack.spacing = Design.Spacing.xs
        textStack.setContentHuggingPriority(.defaultLow, for: .horizontal)

        var config = UIButton.Configuration.tinted()
        config.title = NSLocalizedString("Unblock", comment: "Action button to unblock an author")
        config.cornerStyle = .capsule
        unblockButton.configuration = config
        unblockButton.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
        unblockButton.setContentHuggingPriority(.required, for: .horizontal)
        unblockButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        unblockButton.addAction(UIAction { [weak self] _ in self?.onUnblock?() }, for: .touchUpInside)

        [textStack, unblockButton].forEach(row.addArrangedSubview)
        row.spacing = Design.Spacing.m
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: Design.Spacing.s),
            row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -Design.Spacing.s),
            row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: Design.Spacing.l),
            row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -Design.Spacing.l)
        ])
        updateAxis()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (cell: BlockedAuthorCell, _) in
            cell.updateAxis()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func updateAxis() {
        let isAX = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        row.axis = isAX ? .vertical : .horizontal
        row.alignment = isAX ? .leading : .center
    }

    func configure(author: BlockedAuthor, isUnblocking: Bool, isAnyUnblocking: Bool, onUnblock: @escaping () -> Void) {
        self.onUnblock = onUnblock
        nameLabel.text = author.displayName.isEmpty
            ? NSLocalizedString("Blocked author", comment: "Fallback name when a blocked author has no display name")
            : author.displayName
        if let date = author.blockedAt {
            let style = Date.FormatStyle(date: .abbreviated, time: .omitted).locale(AppLanguage.current.locale)
            dateLabel.text = date.formatted(style)
            dateLabel.isHidden = false
        } else {
            dateLabel.text = nil
            dateLabel.isHidden = true
        }
        var config = unblockButton.configuration ?? .tinted()
        config.title = NSLocalizedString("Unblock", comment: "Action button to unblock an author")
        config.showsActivityIndicator = isUnblocking
        unblockButton.configuration = config
        unblockButton.isEnabled = !isAnyUnblocking
        unblockButton.accessibilityIdentifier = "blocked_author_unblock_\(author.id)"
        accessibilityIdentifier = "blocked_author_row_\(author.id)"
    }
}
