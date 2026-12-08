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
    var onOpen: (() -> Void)?
    private let days = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        accessibilityIdentifier = "today_week"
        applyCardSurface()

        var config = UIButton.Configuration.plain()
        config.title = NSLocalizedString("This week", comment: "Heading for recorded study days on Today")
        config.image = UIImage(systemName: "chevron.forward")
        config.imagePlacement = .trailing
        config.imagePadding = Design.Spacing.xs
        config.contentInsets = .zero
        let contentTitle = UIButton(configuration: config)
        contentTitle.contentHorizontalAlignment = .leading
        contentTitle.accessibilityIdentifier = "today_week_open"
        contentTitle.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
        contentTitle.addAction(UIAction { [weak self] _ in self?.onOpen?() }, for: .primaryActionTriggered)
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
        days.isHidden = dots.isEmpty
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

final class TodayWeeklyProgressViewController: UIViewController {
    private let progress: TodayWeeklyProgress
    private let decks: [TodayDeckChoice]
    private let now: Date
    private let calendar: Calendar
    private let estimate: (TodayExamPlan) -> Int?
    private let save: (TodayExamPlan?) -> Void
    private var plan: TodayExamPlan?
    private var selectedDeckID: String?
    private let datePicker = UIDatePicker()
    private let deckButton = UIButton(configuration: .tinted())
    private let estimateLabel = UILabel()
    private let saveButton = UIButton(configuration: .filled())
    private let clearButton = UIButton(configuration: .plain())

    init(progress: TodayWeeklyProgress, decks: [TodayDeckChoice], plan: TodayExamPlan?, now: Date, calendar: Calendar,
         estimate: @escaping (TodayExamPlan) -> Int?, save: @escaping (TodayExamPlan?) -> Void) {
        self.progress = progress
        self.decks = decks
        self.plan = plan
        self.now = now
        self.calendar = calendar
        self.estimate = estimate
        self.save = save
        selectedDeckID = decks.first { $0.id == plan?.deckID }?.id ?? decks.first?.id
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = NSLocalizedString("This week", comment: "")
        view.backgroundColor = Design.Color.background
        navigationItem.largeTitleDisplayMode = .never
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        let content = UIStackView()
        content.axis = .vertical
        content.spacing = Design.Spacing.m
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: safe.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: Design.Spacing.l),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -Design.Spacing.l),
            content.centerXAnchor.constraint(equalTo: scroll.frameLayoutGuide.centerXAnchor),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -2 * Design.Spacing.l)
        ])

        let metrics = [
            (NSLocalizedString("Cards reviewed", comment: ""), progress.cardsReviewed),
            (NSLocalizedString("Lessons completed", comment: ""), progress.lessonsCompleted),
            (NSLocalizedString("Days studied", comment: ""), progress.daysStudied)
        ]
        for (title, count) in metrics {
            let row = label(title, role: .meaning)
            let value = label(count.formatted(.number.locale(AppLanguage.current.locale)), role: .figure)
            value.setContentHuggingPriority(.required, for: .horizontal)
            let line = UIStackView(arrangedSubviews: [row, value])
            line.spacing = Design.Spacing.m
            line.alignment = .firstBaseline
            content.addArrangedSubview(line)
        }
        if !progress.missedCards.isEmpty {
            content.addArrangedSubview(label(NSLocalizedString("Most missed cards", comment: ""), role: .sectionTitle))
            for word in progress.missedCards { content.addArrangedSubview(label(word, role: .meaning)) }
        }
        let examTitle = label(NSLocalizedString("Exam plan", comment: ""), role: .sectionTitle)
        examTitle.accessibilityTraits = .header
        content.addArrangedSubview(examTitle)
        content.addArrangedSubview(label(NSLocalizedString("Exam date", comment: ""), role: .title))
        datePicker.accessibilityLabel = NSLocalizedString("Exam date", comment: "")
        datePicker.accessibilityIdentifier = "today_exam_date"
        datePicker.preferredDatePickerStyle = .compact
        datePicker.datePickerMode = .date
        datePicker.calendar = calendar
        datePicker.timeZone = calendar.timeZone
        datePicker.locale = AppLanguage.current.locale
        let today = calendar.startOfDay(for: now)
        datePicker.minimumDate = min(today, plan?.date ?? today)
        datePicker.date = plan?.date ?? today
        datePicker.addAction(UIAction { [weak self] _ in self?.renderExam() }, for: .valueChanged)
        content.addArrangedSubview(datePicker)

        deckButton.showsMenuAsPrimaryAction = true
        deckButton.accessibilityIdentifier = "today_exam_deck"
        content.addArrangedSubview(deckButton)
        estimateLabel.apply(.explanation)
        estimateLabel.accessibilityIdentifier = "today_exam_estimate"
        content.addArrangedSubview(estimateLabel)
        saveButton.configuration?.title = NSLocalizedString("Save exam plan", comment: "")
        saveButton.accessibilityIdentifier = "today_exam_save"
        saveButton.addAction(UIAction { [weak self] _ in
            guard let self, let draft = self.draft else { return }
            self.save(draft)
            self.plan = draft
            self.datePicker.minimumDate = self.calendar.startOfDay(for: self.now)
            self.renderExam()
        }, for: .primaryActionTriggered)
        clearButton.configuration?.title = NSLocalizedString("Clear exam plan", comment: "")
        clearButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.save(nil)
            self.plan = nil
            self.datePicker.minimumDate = self.calendar.startOfDay(for: self.now)
            self.datePicker.date = self.now
            self.renderExam()
        }, for: .primaryActionTriggered)
        for button in [deckButton, saveButton, clearButton] {
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
        }
        content.addArrangedSubview(saveButton)
        content.addArrangedSubview(clearButton)
        renderExam()
    }

    private var draft: TodayExamPlan? {
        selectedDeckID.map { TodayExamPlan(date: calendar.startOfDay(for: datePicker.date), deckID: $0) }
    }

    private func renderExam() {
        let selectedDeck = decks.first { $0.id == selectedDeckID }
        deckButton.configuration?.title = selectedDeck?.name ?? NSLocalizedString("Study deck", comment: "")
        deckButton.accessibilityLabel = [NSLocalizedString("Study deck", comment: ""), selectedDeck?.name].compactMap { $0 }.joined(separator: ", ")
        deckButton.isEnabled = !decks.isEmpty
        deckButton.menu = UIMenu(children: decks.map { deck in
            UIAction(title: deck.name, state: deck.id == selectedDeckID ? .on : .off) { [weak self] _ in
                self?.selectedDeckID = deck.id
                self?.renderExam()
            }
        })
        let sessions = draft.flatMap(estimate)
        if let sessions {
            estimateLabel.text = String(format: NSLocalizedString("Suggested sessions per week: %lld", comment: ""),
                                        locale: AppLanguage.current.locale, sessions)
                + "\n" + NSLocalizedString("Based on new and currently due cards in this deck.", comment: "")
        } else if decks.isEmpty {
            estimateLabel.text = NSLocalizedString("Create a deck with cards to plan your exam study.", comment: "")
        } else if datePicker.date < calendar.startOfDay(for: now) {
            estimateLabel.text = NSLocalizedString("Choose a new exam date to update your plan.", comment: "")
        } else {
            estimateLabel.text = NSLocalizedString("Couldn't read your progress", comment: "")
        }
        saveButton.isEnabled = sessions != nil && draft != plan
        saveButton.configuration?.title = plan != nil && draft == plan
            ? NSLocalizedString("Saved", comment: "") : NSLocalizedString("Save exam plan", comment: "")
        clearButton.isHidden = plan == nil
    }

    private func label(_ text: String, role: Design.TextRole) -> UILabel {
        let label = UILabel()
        label.apply(role)
        label.text = text
        return label
    }
}
