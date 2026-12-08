import UIKit

/// The preview of a shared deck: save to account, report the deck or a sample card, or block its author.
final class SharedDeckViewController: BaseViewController, SharedDeckViewInterface {
    var sharedLink: DeckShareLink?
    var presenter: SharedDeckPresenterInterface!

    private let scrollView = UIScrollView()
    private let stateView = StateView()
    private let stack = UIStackView()
    private let titleLabel = UILabel()
    private let detailsLabel = UILabel()
    private let samplesCard = UIView()
    private let samplesStack = UIStackView()
    private let noticeLabel = UILabel()
    private let saveButton = UIButton(type: .system)

    private lazy var menuItem: UIBarButtonItem = {
        let item = UIBarButtonItem(image: UIImage(systemName: "ellipsis"), menu: makeMenu())
        item.accessibilityLabel = NSLocalizedString("Deck options", comment: "")
        item.accessibilityIdentifier = "shared_deck_menu"
        return item
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        presenter.viewDidLoad()
    }

    func subscribe() {}

    func setupUI() {
        view.backgroundColor = Design.Color.background
        navigationItem.largeTitleDisplayMode = .never
        title = NSLocalizedString("Shared deck", comment: "Title of the preview of a deck shared by link")

        titleLabel.apply(.headword)
        titleLabel.accessibilityIdentifier = "shared_deck_title"
        detailsLabel.apply(.metadata)

        samplesCard.applyCardSurface(radius: Design.Radius.card)
        samplesStack.axis = .vertical
        samplesStack.spacing = Design.Spacing.s
        samplesStack.accessibilityIdentifier = "shared_deck_samples"
        samplesStack.translatesAutoresizingMaskIntoConstraints = false
        samplesCard.addSubview(samplesStack)
        NSLayoutConstraint.activate([
            samplesStack.topAnchor.constraint(equalTo: samplesCard.topAnchor, constant: Design.Spacing.l),
            samplesStack.bottomAnchor.constraint(equalTo: samplesCard.bottomAnchor, constant: -Design.Spacing.l),
            samplesStack.leadingAnchor.constraint(equalTo: samplesCard.leadingAnchor, constant: Design.Spacing.l),
            samplesStack.trailingAnchor.constraint(equalTo: samplesCard.trailingAnchor, constant: -Design.Spacing.l)
        ])

        noticeLabel.apply(.metadata)
        noticeLabel.numberOfLines = 0
        noticeLabel.accessibilityIdentifier = "shared_deck_notice"

        saveButton.configuration = Design.Button.primary(title: "", traits: traitCollection)
        saveButton.enableAdaptiveCornerStyle()
        saveButton.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
        saveButton.accessibilityIdentifier = "shared_deck_save"
        saveButton.addAction(UIAction { [weak self] _ in self?.presenter.save() }, for: .touchUpInside)

        [titleLabel, detailsLabel, samplesCard, noticeLabel, saveButton].forEach(stack.addArrangedSubview)
        stack.axis = .vertical
        stack.spacing = Design.Spacing.m
        stack.setCustomSpacing(Design.Spacing.l, after: samplesCard)
        stack.translatesAutoresizingMaskIntoConstraints = false

        scrollView.alwaysBounceVertical = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        stateView.translatesAutoresizingMaskIntoConstraints = false
        stateView.isHidden = true
        view.addSubview(scrollView)
        view.addSubview(stateView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: Design.Spacing.l),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -Design.Spacing.xl),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: Design.Spacing.gutter),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -Design.Spacing.gutter),
            stateView.topAnchor.constraint(equalTo: view.topAnchor),
            stateView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stateView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stateView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
    }

    func render(_ state: SharedDeckState) {
        switch state.phase {
        case .loading:
            scrollView.isHidden = true
            stateView.isHidden = false
            stateView.configure(.loading(NSLocalizedString("Loading…", comment: "")))
        case .loaded:
            stateView.isHidden = true
            scrollView.isHidden = false
            titleLabel.text = state.title
            detailsLabel.text = state.details
            detailsLabel.isHidden = state.details.isEmpty
            renderSamples(state.sampleItems, busy: state.isSaving || state.isModerating)
            samplesCard.isHidden = state.sampleItems.isEmpty
        case .gone:
            scrollView.isHidden = true
            stateView.isHidden = false
            stateView.configure(.empty(title: NSLocalizedString("This link no longer works", comment: "Shared deck: revoked or unknown link"),
                                       message: NSLocalizedString("The owner may have stopped sharing the deck.", comment: "")))
        case .authorBlocked:
            scrollView.isHidden = true
            stateView.isHidden = false
            stateView.configure(.empty(title: NSLocalizedString("Author blocked", comment: "Shared deck: author has been blocked"),
                                       message: NSLocalizedString("You blocked this deck's author. Unblock them in Settings to view or save their decks.", comment: "Shared deck: author blocked explanation")))
        case .failed(let message):
            scrollView.isHidden = true
            stateView.isHidden = false
            stateView.configure(.error(message: message, retryTitle: NSLocalizedString("Try again", comment: ""))) { [weak self] in
                self?.presenter.retry()
            }
        }
        navigationItem.rightBarButtonItem = state.phase == .loaded ? menuItem : nil
        menuItem.isEnabled = !state.isSaving && !state.isModerating
        noticeLabel.text = state.notice
        noticeLabel.isHidden = state.notice == nil
        if let notice = state.notice {
            UIAccessibility.post(notification: .announcement, argument: notice)
        }
        var config = Design.Button.primary(title: state.saveTitle, traits: traitCollection)
        config.showsActivityIndicator = state.isSaving
        saveButton.configuration = config
        saveButton.isHidden = state.phase != .loaded
        saveButton.isEnabled = state.canSave
    }

    private func makeMenu() -> UIMenu {
        UIMenu(children: [
            UIAction(title: NSLocalizedString("Report deck", comment: ""), image: UIImage(systemName: "flag")) { [weak self] _ in
                self?.presenter.reportDeck()
            },
            UIAction(title: NSLocalizedString("Block author", comment: ""), image: UIImage(systemName: "person.crop.circle.badge.xmark"), attributes: .destructive) { [weak self] _ in
                self?.presenter.blockAuthor()
            }
        ])
    }

    private func renderSamples(_ items: [SharedDeckSample], busy: Bool) {
        for subview in samplesStack.arrangedSubviews {
            samplesStack.removeArrangedSubview(subview)
            subview.removeFromSuperview()
        }
        for (index, item) in items.enumerated() {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .center
            row.spacing = Design.Spacing.s

            let label = UILabel()
            label.apply(.meaning)
            label.numberOfLines = 0
            label.text = item.text
            label.setContentHuggingPriority(.defaultLow, for: .horizontal)
            row.addArrangedSubview(label)

            if let cardId = item.id {
                let reportButton = UIButton(type: .system)
                var config = UIButton.Configuration.plain()
                config.image = UIImage(systemName: "flag")
                config.baseForegroundColor = Design.Color.textSecondary
                reportButton.configuration = config
                reportButton.isEnabled = !busy
                reportButton.accessibilityLabel = NSLocalizedString("Report card", comment: "Report a sample card in shared deck preview")
                reportButton.accessibilityIdentifier = "shared_deck_report_card_\(index)"
                reportButton.widthAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
                reportButton.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
                reportButton.setContentHuggingPriority(.required, for: .horizontal)
                reportButton.setContentCompressionResistancePriority(.required, for: .horizontal)
                reportButton.addAction(UIAction { [weak self] _ in
                    self?.presenter.reportCard(id: cardId)
                }, for: .touchUpInside)
                row.addArrangedSubview(reportButton)
            }
            samplesStack.addArrangedSubview(row)
        }
    }
}
