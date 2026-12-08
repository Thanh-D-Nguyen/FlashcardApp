import UIKit

/// An understated navigation row under the rail. The review hero retains the filled button.
final class TodaySupplementRow: UIButton {
    private let heading = UILabel()
    private let contentTitle = UILabel()
    private let detailLabel = UILabel()
    private let picture = CardImageView()

    init(identifier: String, titleRole: Design.TextRole) {
        super.init(frame: .zero)
        accessibilityIdentifier = identifier
        isAccessibilityElement = true
        accessibilityTraits = .button
        applyCardSurface()

        heading.apply(.eyebrow)
        heading.textColor = Design.Color.accent
        heading.numberOfLines = 0
        contentTitle.apply(titleRole)
        contentTitle.numberOfLines = 2
        detailLabel.apply(.metadata)
        detailLabel.numberOfLines = 2

        let labels = UIStackView(arrangedSubviews: [heading, contentTitle, detailLabel])
        labels.axis = .vertical
        labels.spacing = 2
        picture.isCompact = true
        picture.isHidden = true
        picture.onStateChange = { [weak self] state in self?.picture.isHidden = state != .loaded }
        let pictureWidth = picture.widthAnchor.constraint(equalToConstant: 52)
        pictureWidth.priority = .defaultHigh
        pictureWidth.isActive = true
        picture.heightAnchor.constraint(equalToConstant: 52).isActive = true

        let chevron = UIImageView(image: UIImage(systemName: "chevron.forward"))
        chevron.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .caption1)
        chevron.tintColor = Design.Color.textSecondary
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        chevron.setContentCompressionResistancePriority(.required, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [labels, picture, chevron])
        row.spacing = Design.Spacing.m
        row.alignment = .center
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        let minimumHeight = heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum)
        let bottomInset = row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.s)
        // A hidden arranged view receives a required zero-height constraint from its parent stack.
        minimumHeight.priority = UILayoutPriority(999)
        bottomInset.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            minimumHeight,
            row.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.s),
            bottomInset,
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.m),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.m)
        ])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.75 : 1 }
    }

    func configure(heading: String, title: String, detail: String, imageReference: String = "") {
        self.heading.text = heading
        contentTitle.text = title
        detailLabel.text = detail
        picture.cancel()
        picture.isHidden = true
        if !imageReference.isEmpty { picture.setReference(imageReference) }
        accessibilityLabel = [heading, title, detail].joined(separator: ", ")
    }

    func clearPicture() {
        picture.cancel()
        picture.isHidden = true
    }
}

final class TodayWeekView: UIView {
    private let days = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        accessibilityIdentifier = "today_week"
        applyCardSurface()

        let contentTitle = UILabel()
        contentTitle.apply(.eyebrow)
        contentTitle.textColor = Design.Color.accent
        contentTitle.text = NSLocalizedString("This week", comment: "Heading for recorded study days on Today")
        contentTitle.accessibilityTraits = .header
        contentTitle.numberOfLines = 0
        days.alignment = .center
        days.distribution = .fillEqually

        let column = UIStackView(arrangedSubviews: [contentTitle, days])
        column.axis = .vertical
        column.spacing = Design.Spacing.xs
        column.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        let bottomInset = column.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.s)
        bottomInset.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.s),
            bottomInset,
            column.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.m),
            column.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.m)
        ])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ dots: [TodayWeekDayDot]) {
        days.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for dot in dots {
            let view = TodayStreakDotView(dot: dot)
            view.isAccessibilityElement = true
            view.accessibilityLabel = dot.accessibilityDayName
            if dot.isStudied {
                view.accessibilityValue = NSLocalizedString("Studied", comment: "A day with recorded study activity")
            } else if dot.isFuture {
                view.accessibilityValue = NSLocalizedString("Upcoming", comment: "A future day in the study week")
            } else {
                view.accessibilityValue = NSLocalizedString("No study recorded", comment: "A day without recorded study activity")
            }
            if dot.isToday { view.accessibilityTraits.insert(.selected) }
            days.addArrangedSubview(view)
        }
    }
}

/// Read-only display of the saved card, using its original sides and any stored picture.
final class TodayFeaturedCardViewController: UIViewController {
    private let featured: TodayFeaturedCard
    private let imageCredit: String?

    init(featured: TodayFeaturedCard, imageCredit: String?) {
        self.featured = featured
        self.imageCredit = imageCredit
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Design.Color.background
        title = NSLocalizedString("Word of the day", comment: "Title of the featured vocabulary card")
        navigationItem.largeTitleDisplayMode = .never

        let scroll = UIScrollView()
        scroll.accessibilityIdentifier = "today_featured_detail"
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)

        let column = UIStackView()
        column.axis = .vertical
        column.spacing = Design.Spacing.s
        column.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(column)

        func addText(_ text: String, role: Design.TextRole) {
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            let label = UILabel()
            label.apply(role)
            label.text = text
            label.numberOfLines = 0
            if role == .entryHeadword { label.accessibilityTraits = .header }
            column.addArrangedSubview(label)
        }

        addText(featured.deckName, role: .metadata)
        addText(featured.headword, role: .entryHeadword)
        addText(featured.headwordExtra, role: .reading)
        addText(featured.meaning, role: .meaning)
        addText(featured.meaningExtra, role: .explanation)

        if !featured.card.imageReference.isEmpty {
            let picture = CardImageView()
            picture.accessibilityLabel = String(format: NSLocalizedString("Picture for %@", comment: ""), featured.headword)
            column.addArrangedSubview(picture)
            picture.heightAnchor.constraint(equalToConstant: 180).isActive = true
            picture.setReference(featured.card.imageReference)
            if let imageCredit { addText(imageCredit, role: .metadata) }
        }

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            column.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: Design.Spacing.l),
            column.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -Design.Spacing.l),
            column.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: Design.Spacing.gutter),
            column.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -Design.Spacing.gutter)
        ])
    }
}
