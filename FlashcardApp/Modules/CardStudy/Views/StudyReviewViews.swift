import UIKit

/// How a learner rates themselves once the answer of a flipped card is shown. The two choices have the same visual weight
/// on purpose: neither is the "good" button, so the rating is not nudged. "Skip" moves on without recording anything.
final class StudyRatingView: UIStackView {
    var onRate: ((SelfRating) -> Void)?
    var onSkip: (() -> Void)?

    private let prompt = UILabel()
    private let buttons = UIStackView()
    private let caption = UILabel()
    private let skipButton = UIButton(configuration: .plain())

    override init(frame: CGRect) {
        super.init(frame: frame)
        axis = .vertical
        spacing = Design.Spacing.m
        prompt.apply(.title)
        prompt.textAlignment = .center
        prompt.text = NSLocalizedString("Do you remember this word?", comment: "Prompt above the self-rating buttons")
        let needsReview = Self.makeButton(title: NSLocalizedString("Needs review", comment: ""), symbol: "arrow.counterclockwise",
                                          identifier: "study_rate_review")
        let remembered = Self.makeButton(title: NSLocalizedString("I remembered", comment: ""), symbol: "checkmark",
                                         identifier: "study_rate_remembered")
        needsReview.addAction(UIAction { [weak self] _ in self?.onRate?(.needsReview) }, for: .primaryActionTriggered)
        remembered.addAction(UIAction { [weak self] _ in self?.onRate?(.remembered) }, for: .primaryActionTriggered)
        buttons.spacing = Design.Spacing.m
        buttons.distribution = .fillEqually
        [needsReview, remembered].forEach(buttons.addArrangedSubview)

        caption.apply(.metadata)
        caption.text = NSLocalizedString("You rate yourself", comment: "")
        skipButton.configuration?.title = NSLocalizedString("Skip", comment: "")
        skipButton.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
        skipButton.accessibilityIdentifier = "study_skip_rating"
        skipButton.setContentHuggingPriority(.required, for: .horizontal)
        skipButton.addAction(UIAction { [weak self] _ in self?.onSkip?() }, for: .primaryActionTriggered)
        let footer = UIStackView(arrangedSubviews: [caption, skipButton])
        footer.alignment = .center
        footer.spacing = Design.Spacing.m
        [prompt, buttons, footer].forEach(addArrangedSubview)

        updateAxis()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: StudyRatingView, _) in view.updateAxis() }
    }

    @available(*, unavailable) required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Side by side normally; stacked at accessibility sizes so each label keeps its full width.
    private func updateAxis() {
        buttons.axis = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? .vertical : .horizontal
    }

    private static func makeButton(title: String, symbol: String, identifier: String) -> UIButton {
        let button = UIButton(configuration: Design.Button.rating(title: title, symbol: symbol))
        button.enableAdaptiveCornerStyle()
        button.accessibilityIdentifier = identifier
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.Button.largeActionHeight).isActive = true
        return button
    }
}

/// An answer that could not be saved. The session waits here: the learner can try again or leave, knowing it will not count.
final class StudySaveFailureView: UIStackView {
    var onRetry: (() -> Void)? {
        get { panel.onPrimary }
        set { panel.onPrimary = newValue }
    }
    var onLeave: (() -> Void)? {
        get { panel.onSecondary }
        set { panel.onSecondary = newValue }
    }

    private let panel = InlineErrorPanel(configuration: .init(
        symbol: nil,
        symbolTint: Design.Color.error,
        primaryTitle: NSLocalizedString("Try again", comment: ""),
        primaryIdentifier: "study_retry_save",
        primaryHeight: Design.Button.largeActionHeight,
        secondaryTitle: NSLocalizedString("Leave session", comment: ""),
        secondaryTint: Design.Color.error,
        secondaryIdentifier: "study_leave_unsaved",
        messageIdentifier: nil,
        messageColor: Design.Color.error,
        detailText: nil,
        cardSurface: false
    ))

    override init(frame: CGRect) {
        super.init(frame: frame)
        axis = .vertical
        alignment = .fill
        addArrangedSubview(panel)
    }

    @available(*, unavailable) required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

/// End of a session: what was saved (quiz answers and self-ratings kept apart), what was skipped, the cards to look at
/// again, and the two sensible next steps. Only attempts confirmed saved are counted.
final class StudySummaryView: UIView {
    var onRestart: (() -> Void)?
    var onDone: (() -> Void)?
    var onReviewMissed: (() -> Void)?

    private let icon = UIImageView(image: UIImage(systemName: "checkmark.circle"))
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let totalsCard = UIView()
    private let totals = UIStackView()
    private let footnote = UILabel()
    private let reviewHeader = UILabel()
    private let reviewCard = UIView()
    private let reviewList = UIStackView()
    private let doneButton = UIButton(configuration: Design.Button.primary(title: NSLocalizedString("Go to Today", comment: "")))
    private let restartButton = UIButton(configuration: .plain())
    private let missedButton = UIButton(configuration: .plain())
    private let widgetInvitation = StudyWidgetInvitationView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        icon.tintColor = Design.Color.success
        icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .largeTitle)
        icon.isAccessibilityElement = false
        icon.contentMode = .scaleAspectFit   // the stack fills the width; the symbol must keep its shape
        titleLabel.apply(.display)
        titleLabel.textAlignment = .center
        titleLabel.accessibilityTraits = .header
        detailLabel.apply(.meaning)
        detailLabel.textColor = Design.Color.textSecondary
        detailLabel.textAlignment = .center
        footnote.apply(.metadata)
        reviewHeader.apply(.metadata)
        reviewHeader.font = Design.TextRole.metadata.font.withWeight(.semibold)
        reviewHeader.text = NSLocalizedString("Needs review", comment: "")
        reviewHeader.accessibilityTraits = .header
        doneButton.accessibilityIdentifier = "study_done"
        doneButton.enableAdaptiveCornerStyle()
        doneButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 56).isActive = true
        restartButton.configuration?.title = NSLocalizedString("Study again", comment: "")
        restartButton.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
        restartButton.accessibilityIdentifier = "study_restart"
        restartButton.addAction(UIAction { [weak self] _ in self?.onRestart?() }, for: .primaryActionTriggered)
        doneButton.addAction(UIAction { [weak self] _ in self?.onDone?() }, for: .primaryActionTriggered)

        for (card, stack) in [(totalsCard, totals), (reviewCard, reviewList)] {
            card.applyCardSurface(radius: Design.Radius.card)
            card.clipsToBounds = true
            stack.axis = .vertical
            stack.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.topAnchor.constraint(equalTo: card.topAnchor),
                stack.bottomAnchor.constraint(equalTo: card.bottomAnchor),
                stack.leadingAnchor.constraint(equalTo: card.leadingAnchor),
                stack.trailingAnchor.constraint(equalTo: card.trailingAnchor)
            ])
        }

        missedButton.configuration?.title = NSLocalizedString("Review missed cards", comment: "")
        missedButton.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
        missedButton.addAction(UIAction { [weak self] _ in self?.onReviewMissed?() }, for: .primaryActionTriggered)
        let stack = UIStackView(arrangedSubviews: [icon, titleLabel, detailLabel, totalsCard, footnote, doneButton,
                                                   reviewHeader, reviewCard, missedButton, restartButton, widgetInvitation])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = Design.Spacing.m
        stack.setCustomSpacing(Design.Spacing.xl, after: detailLabel)
        stack.setCustomSpacing(Design.Spacing.xs, after: totalsCard)
        stack.setCustomSpacing(Design.Spacing.xl, after: footnote)
        stack.setCustomSpacing(Design.Spacing.xl, after: doneButton)
        stack.translatesAutoresizingMaskIntoConstraints = false
        icon.setContentHuggingPriority(.required, for: .vertical)
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.xl),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.xl),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        accessibilityIdentifier = "study_summary"
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(with summary: StudySummary) {
        let nothingSaved = summary.saved == 0
        icon.image = UIImage(systemName: nothingSaved ? "tray" : "checkmark.circle")
        icon.tintColor = nothingSaved ? Design.Color.textSecondary : Design.Color.success
        titleLabel.text = nothingSaved
            ? NSLocalizedString("Nothing saved this time", comment: "")
            : String.localizedStringWithFormat(NSLocalizedString("Saved %lld attempts", comment: "End of session title"), summary.saved)
        detailLabel.text = NSLocalizedString("You didn't answer any card in this session, so there is nothing to record.", comment: "")
        detailLabel.isHidden = !nothingSaved

        totals.arrangedSubviews.forEach { $0.removeFromSuperview() }
        var rows: [(String, String)] = []
        if summary.answered > 0 {
            rows.append((NSLocalizedString("Quiz", comment: ""),
                         String(format: NSLocalizedString("%1$lld correct · %2$lld incorrect", comment: "Quiz result row"), summary.correct, summary.incorrect)))
        }
        if summary.selfRated > 0 {
            rows.append((NSLocalizedString("Self-rating", comment: ""),
                         String.localizedStringWithFormat(NSLocalizedString("%lld attempts", comment: ""), summary.selfRated)))
        }
        let skipped = summary.total - summary.saved
        if !nothingSaved, skipped > 0 {
            rows.append((NSLocalizedString("Skipped", comment: ""),
                         String.localizedStringWithFormat(NSLocalizedString("%lld cards", comment: ""), skipped)))
        }
        let locale = AppLanguage.current.locale
        if !summary.toReview.isEmpty {
            rows.append((NSLocalizedString("Needs review", comment: ""), summary.toReview.count.formatted(.number.locale(locale))))
        }
        if let next = summary.nextDue {
            let date = next.formatted(.dateTime.month().day().hour().minute().locale(locale))
            rows.append((NSLocalizedString("Next scheduled review", comment: ""), date))
        }
        if let count = summary.remainingDue {
            rows.append((NSLocalizedString("Still due today", comment: ""), count.formatted(.number.locale(locale))))
        }
        for (index, row) in rows.enumerated() {
            totals.addArrangedSubview(Self.makeRow(title: row.0, value: row.1, separator: index < rows.count - 1))
        }
        totalsCard.isHidden = rows.isEmpty
        footnote.text = NSLocalizedString("Your own ratings aren't counted in the correct answer rate.", comment: "")
        footnote.isHidden = summary.selfRated == 0

        reviewList.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, card) in summary.toReview.enumerated() {
            reviewList.addArrangedSubview(Self.makeReviewRow(card, separator: index < summary.toReview.count - 1))
        }
        reviewHeader.isHidden = summary.toReview.isEmpty
        reviewCard.isHidden = summary.toReview.isEmpty
        missedButton.isHidden = summary.toReview.isEmpty
        widgetInvitation.configure(visible: summary.offersWidget)
    }

    private static func makeRow(title: String, value: String, separator: Bool) -> UIView {
        let titleLabel = UILabel()
        titleLabel.apply(.meaning)
        titleLabel.text = title
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        let valueLabel = UILabel()
        valueLabel.apply(.meaning)
        valueLabel.textColor = Design.Color.textSecondary
        valueLabel.textAlignment = .right
        valueLabel.text = value
        let row = UIStackView(arrangedSubviews: [titleLabel, valueLabel])
        row.spacing = Design.Spacing.m
        row.alignment = .firstBaseline
        if titleLabel.traitCollection.preferredContentSizeCategory.isAccessibilityCategory {
            row.axis = .vertical
            row.alignment = .leading
        }
        row.isLayoutMarginsRelativeArrangement = true
        row.directionalLayoutMargins = NSDirectionalEdgeInsets(top: Design.Spacing.m, leading: Design.Spacing.l, bottom: Design.Spacing.m, trailing: Design.Spacing.l)
        row.isAccessibilityElement = true
        row.accessibilityLabel = "\(title), \(value)"
        return separator ? withSeparator(row) : row
    }

    private static func makeReviewRow(_ card: StudyReviewedCard, separator: Bool) -> UIView {
        let front = UILabel()
        front.apply(.headword)
        front.text = card.front
        front.setContentHuggingPriority(.required, for: .horizontal)
        front.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        let back = UILabel()
        back.apply(.meaning)
        back.text = card.back
        let tag = UILabel()
        tag.apply(.metadata)
        let isIncorrect = card.result == .incorrect || card.result == .typedIncorrect
        tag.textColor = isIncorrect ? Design.Color.warning : Design.Color.accent
        tag.text = isIncorrect ? NSLocalizedString("Incorrect", comment: "") : NSLocalizedString("Self-rating", comment: "")
        tag.setContentHuggingPriority(.required, for: .horizontal)
        let texts = UIStackView(arrangedSubviews: [front, back, tag])
        texts.axis = .vertical
        texts.spacing = Design.Spacing.xs
        texts.isLayoutMarginsRelativeArrangement = true
        texts.directionalLayoutMargins = NSDirectionalEdgeInsets(top: Design.Spacing.m, leading: Design.Spacing.l, bottom: Design.Spacing.m, trailing: Design.Spacing.l)
        texts.isAccessibilityElement = true
        texts.accessibilityLabel = "\(card.front), \(card.back), \(tag.text ?? "")"
        return separator ? withSeparator(texts) : texts
    }

    private static func withSeparator(_ view: UIView) -> UIView {
        let line = UIView()
        line.backgroundColor = Design.Color.separator
        line.translatesAutoresizingMaskIntoConstraints = false
        line.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
        let container = UIStackView(arrangedSubviews: [view, line])
        container.axis = .vertical
        return container
    }
}


final class StudyWidgetInvitationView: UIStackView {
    private var dismissed = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        axis = .vertical
        spacing = Design.Spacing.xs
        let title = UILabel()
        title.apply(.sectionTitle)
        title.text = NSLocalizedString("Add the study widget", comment: "")
        title.accessibilityTraits = .header
        let instructions = UILabel()
        instructions.apply(.explanation)
        let appName = Bundle.main.localizedInfoDictionary?["CFBundleDisplayName"] as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? "Kiokoto"
        instructions.text = String(format: NSLocalizedString("Touch and hold the Home Screen, choose Edit, then Add Widget. Search for %@. Tap the widget to open review.", comment: ""),
                                   locale: AppLanguage.current.locale, appName)
        let dismiss = UIButton(configuration: .plain())
        dismiss.configuration?.title = NSLocalizedString("Dismiss", comment: "")
        dismiss.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
        dismiss.addAction(UIAction { [weak self] _ in
            self?.dismissed = true
            self?.isHidden = true
        }, for: .primaryActionTriggered)
        [title, instructions, dismiss].forEach(addArrangedSubview)
        isHidden = true
    }

    @available(*, unavailable) required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(visible: Bool) { isHidden = !visible || dismissed }
}
