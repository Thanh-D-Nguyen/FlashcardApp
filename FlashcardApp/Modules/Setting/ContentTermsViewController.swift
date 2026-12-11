import UIKit

final class ContentTermsViewController: UIViewController {
    private let onAccept: (() -> Void)?
    private let onServiceTerms: (() -> Void)?
    private let acceptButton = UIButton(type: .system)
    private let shareButton = UIButton(type: .system)

    init(onAccept: (() -> Void)? = nil, onServiceTerms: (() -> Void)? = nil) {
        self.onAccept = onAccept
        self.onServiceTerms = onServiceTerms
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(onAccept:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = onAccept == nil ? NSLocalizedString("Terms of Use", comment: "") : NSLocalizedString("Share link", comment: "")
        view.backgroundColor = .systemBackground

        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = true
        let stack = UIStackView(arrangedSubviews: onAccept == nil ? termsViews() : consentViews())
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 20
        view.addSubview(scrollView)
        scrollView.addSubview(stack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 24),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -20),
            stack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -40)
        ])
    }

    private func termsViews() -> [UIView] {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .body)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.text = NSLocalizedString("Kiokoto has zero tolerance for objectionable content or abusive behavior. Share only study material you have permission to distribute. Do not share harassment, hateful or sexually explicit content, spam, threats, or someone else’s private information.\n\nKiokoto may remove content that violates these terms and suspend or terminate access for the people responsible. You can report a public deck from its menu or reach us through Contact in Settings.", comment: "Bundled terms for shared decks")
        label.accessibilityIdentifier = "content_terms_text"
        let screeningNote = UILabel()
        screeningNote.font = .preferredFont(forTextStyle: .footnote)
        screeningNote.adjustsFontForContentSizeCategory = true
        screeningNote.textColor = Design.Color.textSecondary
        screeningNote.numberOfLines = 0
        screeningNote.text = NSLocalizedString("Shared decks are automatically checked before a link is created. Decks with objectionable text, images, unsupported content, or overly long text cannot be shared. You can report decks or individual cards, and manage blocked authors in Settings.", comment: "Policy details matching backend publication screening and moderation")
        screeningNote.accessibilityIdentifier = "content_terms_screening_note"
        guard let onServiceTerms else { return [label, screeningNote] }
        let serviceTerms = UIButton(type: .system)
        serviceTerms.setTitle(NSLocalizedString("Terms of Service", comment: ""), for: .normal)
        serviceTerms.addAction(UIAction { _ in onServiceTerms() }, for: .touchUpInside)
        serviceTerms.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return [label, screeningNote, serviceTerms]
    }

    private func consentViews() -> [UIView] {
        navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in
            self?.dismiss(animated: true)
        })

        let termsLink = UIButton(type: .system)
        var link = UIButton.Configuration.plain()
        link.title = NSLocalizedString("Read the Terms of Use", comment: "")
        link.image = UIImage(systemName: "doc.text")
        link.imagePadding = 8
        termsLink.configuration = link
        termsLink.accessibilityIdentifier = "content_terms_link"
        termsLink.addAction(UIAction { [weak self] _ in
            self?.navigationController?.pushViewController(ContentTermsViewController(), animated: true)
        }, for: .touchUpInside)

        acceptButton.accessibilityIdentifier = "content_terms_accept"
        acceptButton.contentHorizontalAlignment = .leading
        acceptButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.acceptButton.isSelected.toggle()
            self.updateConsent()
        }, for: .touchUpInside)

        var share = UIButton.Configuration.filled()
        share.title = NSLocalizedString("Share link", comment: "")
        share.buttonSize = .large
        shareButton.configuration = share
        shareButton.accessibilityIdentifier = "content_terms_share"
        shareButton.addAction(UIAction { [weak self] _ in
            guard let self, self.acceptButton.isSelected else { return }
            self.shareButton.isEnabled = false
            self.dismiss(animated: true, completion: self.onAccept)
        }, for: .touchUpInside)

        let screeningSummary = UILabel()
        screeningSummary.font = .preferredFont(forTextStyle: .footnote)
        screeningSummary.adjustsFontForContentSizeCategory = true
        screeningSummary.textColor = Design.Color.textSecondary
        screeningSummary.numberOfLines = 0
        screeningSummary.text = NSLocalizedString("Shared decks are automatically checked before a link is created. Decks with objectionable text, images, unsupported content, or overly long text cannot be shared.", comment: "Consent sheet note explaining backend screening before sharing")
        screeningSummary.accessibilityIdentifier = "content_terms_screening_summary"

        updateConsent()
        NSLayoutConstraint.activate([termsLink, acceptButton, shareButton].map {
            $0.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        })
        return [termsLink, screeningSummary, acceptButton, shareButton]
    }

    private func updateConsent() {
        let isAccepted = acceptButton.isSelected
        var checkbox = UIButton.Configuration.plain()
        checkbox.title = NSLocalizedString("I accept the Terms of Use for shared decks", comment: "")
        checkbox.image = UIImage(systemName: isAccepted ? "checkmark.square.fill" : "square")
        checkbox.imagePadding = 10
        checkbox.titleLineBreakMode = .byWordWrapping
        acceptButton.configuration = checkbox
        acceptButton.accessibilityTraits = isAccepted ? [.button, .selected] : .button
        shareButton.isEnabled = isAccepted
    }
}
