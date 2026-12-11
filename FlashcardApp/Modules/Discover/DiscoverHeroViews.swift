import UIKit

//  The top of the Discover tab: an indigo "expedition" block with drifting light and today's reading, one Magazine article
//  shown in full. The article comes from the server; when none can be read the card is not shown (nothing is made up).
//  Motion is skipped under Reduce Motion.

/// Drifting specks of light. Decorative.
final class DiscoverStarfieldView: UIView {
    private let emitter = CAEmitterLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        layer.addSublayer(emitter)
        emitter.renderMode = .additive
        emitter.emitterShape = .line
        emitter.emitterCells = [Self.cell(color: LotoPalette.gold, scale: 0.05, velocity: 14, birth: 5),
                                Self.cell(color: .white, scale: 0.03, velocity: 8, birth: 7)]
        // Under Reduce Motion the specks are not emitted at all.
        emitter.birthRate = UIAccessibility.isReduceMotionEnabled ? 0 : 1
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private static func cell(color: UIColor, scale: CGFloat, velocity: CGFloat, birth: Float) -> CAEmitterCell {
        let cell = CAEmitterCell()
        cell.contents = dot.cgImage
        cell.birthRate = birth
        cell.lifetime = 9
        cell.velocity = velocity
        cell.velocityRange = velocity / 2
        cell.emissionLongitude = -.pi / 2
        cell.emissionRange = .pi / 5
        cell.scale = scale
        cell.scaleRange = scale / 2
        cell.alphaSpeed = -0.1
        cell.alphaRange = 0.4
        cell.color = color.withAlphaComponent(0.85).cgColor
        return cell
    }

    private static let dot: UIImage = {
        UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).image { context in
            UIColor.white.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: 32, height: 32))
        }
    }()

    override func layoutSubviews() {
        super.layoutSubviews()
        emitter.frame = bounds
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: bounds.maxY + 4)
        emitter.emitterSize = CGSize(width: bounds.width, height: 1)
    }
}

/// Today's reading: the article picked for the day, shown in full at once. A tap anywhere opens it.
/// There is no picture: `/api/magazine` sends none, so the kind's symbol stands in and nothing is made up.
final class DiscoverReadingCard: UIControl {
    private static let ink = Design.Color.heroDeep
    private let tile = MagazineSymbolTile(side: 44)
    private let eyebrowLabel = UILabel()
    private let titleLabel = UILabel()
    private let summaryLabel = UILabel()
    private let readLabel = UILabel()
    var onOpen: (() -> Void)?

    init() {
        super.init(frame: .zero)
        // The face stays paper in both appearances (it sits on the indigo hero), so its inks are fixed, not adaptive.
        backgroundColor = Design.Color.onHero
        layer.cornerRadius = Design.Radius.card
        layer.cornerCurve = .continuous

        eyebrowLabel.apply(.eyebrow)
        eyebrowLabel.textColor = Design.Color.hero
        titleLabel.apply(.headword)
        titleLabel.textColor = Self.ink
        summaryLabel.apply(.reading)
        summaryLabel.textColor = Design.Color.hero

        readLabel.apply(.metadata)
        readLabel.font = Design.TextRole.weighted(.subheadline, weight: .semibold)
        readLabel.textColor = Design.Color.onHero
        let chevron = UIImageView(image: UIImage(systemName: "arrow.right"))
        chevron.tintColor = Design.Color.onHero
        chevron.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .subheadline, scale: .small)
        let button = UIStackView(arrangedSubviews: [readLabel, chevron])
        button.spacing = Design.Spacing.xs
        button.alignment = .center
        button.isLayoutMarginsRelativeArrangement = true
        button.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 14)
        button.backgroundColor = Design.Color.hero
        button.layer.cornerRadius = Design.Radius.control
        button.layer.cornerCurve = .continuous
        let buttonRow = UIStackView(arrangedSubviews: [button, UIView()])

        let text = UIStackView(arrangedSubviews: [eyebrowLabel, titleLabel, summaryLabel])
        text.axis = .vertical
        text.spacing = Design.Spacing.xs
        let top = UIStackView(arrangedSubviews: [tile, text])
        top.spacing = Design.Spacing.m
        top.alignment = .top
        let stack = UIStackView(arrangedSubviews: [top, buttonRow])
        stack.axis = .vertical
        stack.spacing = Design.Spacing.m
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.l),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.l),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.l),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.l),
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum)
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityIdentifier = "discover_reading"
        addAction(UIAction { [weak self] _ in self?.onOpen?() }, for: .touchUpInside)
        updateLineLimits()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: DiscoverReadingCard, _) in view.updateLineLimits() }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ reading: DiscoverReading) {
        let eyebrow: String
        if reading.isTravelScenario {
            eyebrow = NSLocalizedString("Daily-life situations", comment: "Name of the situation lessons")
            let practice = NSLocalizedString("Practise situations", comment: "Discover: opens the travel practice")
            readLabel.text = practice
            accessibilityHint = practice
        } else {
            eyebrow = NSLocalizedString("Today's reading", comment: "Discover: title of the card with the article of the day")
            readLabel.text = NSLocalizedString("Read article", comment: "Discover: CTA on the daily reading card")
            accessibilityHint = NSLocalizedString("Opens the article", comment: "VoiceOver hint of the daily reading card on Discover")
        }
        eyebrowLabel.text = eyebrow.uppercased()
        tile.configure(symbol: reading.symbol, tint: Design.Color.hero)
        titleLabel.text = reading.title
        summaryLabel.text = reading.summary
        summaryLabel.isHidden = reading.summary.isEmpty
        accessibilityLabel = [eyebrow, reading.title].joined(separator: ", ")
        accessibilityValue = reading.summary
    }

    /// One line of description at standard sizes; the whole text at accessibility sizes rather than a cut-off line.
    private func updateLineLimits() {
        let large = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        titleLabel.numberOfLines = large ? 0 : 2
        summaryLabel.numberOfLines = large ? 0 : 1
    }

    override var isHighlighted: Bool {
        didSet {
            guard !UIAccessibility.isReduceMotionEnabled else { alpha = isHighlighted ? 0.85 : 1; return }
            UIView.animate(withDuration: 0.18, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0, options: [.allowUserInteraction]) {
                self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.97, y: 0.97) : .identity
            }
        }
    }
}

/// The expedition block at the top of the hub.
final class DiscoverHeroView: UIView {
    private let gradient = CAGradientLayer()
    private let starfield = DiscoverStarfieldView()
    private let watermark = UILabel()
    private let eyebrow = UILabel()
    private let headline = UILabel()
    let readingCard = DiscoverReadingCard()

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = Design.Radius.panel
        layer.cornerCurve = .continuous
        layer.masksToBounds = true
        gradient.startPoint = CGPoint(x: 0, y: 0)
        gradient.endPoint = CGPoint(x: 1, y: 1)
        layer.insertSublayer(gradient, at: 0)
        starfield.translatesAutoresizingMaskIntoConstraints = false
        addSubview(starfield)

        watermark.text = "探検"
        watermark.font = Design.TextRole.mincho(size: 88, style: .largeTitle, maximum: 112)
        watermark.adjustsFontForContentSizeCategory = true
        watermark.textColor = LotoPalette.gold.withAlphaComponent(0.16)
        watermark.isAccessibilityElement = false
        watermark.translatesAutoresizingMaskIntoConstraints = false
        addSubview(watermark)

        eyebrow.apply(.eyebrow)
        eyebrow.textColor = LotoPalette.gold
        eyebrow.text = NSLocalizedString("Today's expedition", comment: "Discover: hero eyebrow").uppercased() + " · 探検"
        headline.apply(.display)
        headline.textColor = Design.Color.onHero
        headline.numberOfLines = 0
        headline.text = NSLocalizedString("Japanese beyond the lessons", comment: "Discover: hero headline")
        headline.accessibilityTraits = .header

        readingCard.isHidden = true
        let stack = UIStackView(arrangedSubviews: [eyebrow, headline, readingCard])
        stack.axis = .vertical
        stack.spacing = Design.Spacing.s
        stack.setCustomSpacing(Design.Spacing.l, after: headline)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.xl),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.l),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.l),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.l),
            starfield.topAnchor.constraint(equalTo: topAnchor), starfield.bottomAnchor.constraint(equalTo: bottomAnchor),
            starfield.leadingAnchor.constraint(equalTo: leadingAnchor), starfield.trailingAnchor.constraint(equalTo: trailingAnchor),
            watermark.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.m),
            watermark.topAnchor.constraint(equalTo: topAnchor, constant: -8)
        ])
        applyColors()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: DiscoverHeroView, _) in view.applyColors() }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func applyColors() {
        gradient.colors = [Design.Color.hero.resolvedColor(with: traitCollection).cgColor, LotoPalette.rgb(0x142548).cgColor]
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradient.frame = bounds
    }

    func show(reading: DiscoverReading?, animated: Bool) {
        guard let reading else { readingCard.isHidden = true; return }
        readingCard.configure(reading)
        guard readingCard.isHidden else { return }
        readingCard.isHidden = false
        guard animated, !UIAccessibility.isReduceMotionEnabled else { return }
        readingCard.alpha = 0
        readingCard.transform = CGAffineTransform(translationX: 0, y: 18)
        UIView.animate(withDuration: 0.6, delay: 0.1, usingSpringWithDamping: 0.75, initialSpringVelocity: 0.4) {
            self.readingCard.alpha = 1
            self.readingCard.transform = .identity
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { startBreathing() }
    }

    /// The headline's watermark slowly breathes, so the block is never quite still.
    private func startBreathing() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let breathe = CABasicAnimation(keyPath: "opacity")
        breathe.fromValue = 0.55
        breathe.toValue = 1
        breathe.duration = 3
        breathe.autoreverses = true
        breathe.repeatCount = .infinity
        breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        watermark.layer.add(breathe, forKey: "breathe")
    }
}

/// Poster-style hero entry for "Kanji by theme" on Discover, visually paired with `KanjiCardCell`.
/// Shows real sample kanji and theme/card counts only after the API responds; never fabricates numbers.
final class DiscoverKanjiPosterCard: UIControl {
    private let mainStack = UIStackView()
    private let posterBox = UIView()
    private let posterReadingLabel = UILabel()
    private let posterKanjiLabel = UILabel()
    private let posterGlossLabel = UILabel()
    private let infoStack = UIStackView()
    private let eyebrowLabel = UILabel()
    private let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let previewRow = UIStackView()
    private let sampleStack = UIStackView()
    private let statsLabel = UILabel()
    private var posterWidthConstraint: NSLayoutConstraint?

    private let feature: DiscoverFeature
    private var currentSummary: KanjiThemeSummary?

    init(feature: DiscoverFeature = .kanjiThemes) {
        self.feature = feature
        super.init(frame: .zero)
        setupUI()
        applySummary(nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func setupUI() {
        backgroundColor = KanjiPosterPalette.surface
        layer.cornerRadius = Design.Radius.card
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        observeAdaptiveBorder { Design.Color.border }
        clipsToBounds = true

        posterBox.backgroundColor = KanjiPosterPalette.tileFill
        posterBox.layer.cornerRadius = Design.Radius.chip
        posterBox.layer.cornerCurve = .continuous
        posterBox.layer.borderWidth = 1
        posterBox.layer.borderColor = KanjiPosterPalette.border.withAlphaComponent(0.6).cgColor
        posterBox.isUserInteractionEnabled = false
        posterBox.translatesAutoresizingMaskIntoConstraints = false

        posterReadingLabel.font = Design.TextRole.weighted(.caption2, weight: .medium, maximum: 18)
        posterReadingLabel.adjustsFontForContentSizeCategory = true
        posterReadingLabel.textColor = KanjiPosterPalette.secondaryInk
        posterReadingLabel.textAlignment = .center
        posterReadingLabel.numberOfLines = 1
        posterReadingLabel.adjustsFontSizeToFitWidth = true
        posterReadingLabel.minimumScaleFactor = 0.75

        posterKanjiLabel.font = Design.TextRole.mincho(size: 44, style: .largeTitle, maximum: 62)
        posterKanjiLabel.adjustsFontForContentSizeCategory = true
        posterKanjiLabel.textColor = KanjiPosterPalette.ink
        posterKanjiLabel.textAlignment = .center

        posterGlossLabel.font = Design.TextRole.weighted(.caption1, weight: .bold, maximum: 20)
        posterGlossLabel.adjustsFontForContentSizeCategory = true
        posterGlossLabel.textColor = KanjiPosterPalette.glossCrimson
        posterGlossLabel.textAlignment = .center
        posterGlossLabel.numberOfLines = 1
        posterGlossLabel.adjustsFontSizeToFitWidth = true
        posterGlossLabel.minimumScaleFactor = 0.75

        let posterInner = UIStackView(arrangedSubviews: [posterReadingLabel, posterKanjiLabel, posterGlossLabel])
        posterInner.axis = .vertical
        posterInner.alignment = .center
        posterInner.spacing = 2
        posterInner.translatesAutoresizingMaskIntoConstraints = false
        posterBox.addSubview(posterInner)

        eyebrowLabel.font = Design.TextRole.weighted(.caption2, weight: .bold)
        eyebrowLabel.adjustsFontForContentSizeCategory = true
        eyebrowLabel.textColor = KanjiPosterPalette.glossCrimson
        eyebrowLabel.text = NSLocalizedString("Poster grid", comment: "Discover/Dictionary: eyebrow for thematic kanji poster card").uppercased()
        eyebrowLabel.numberOfLines = 0

        chevron.tintColor = KanjiPosterPalette.secondaryInk
        chevron.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .subheadline, scale: .medium)
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        chevron.setContentCompressionResistancePriority(.required, for: .horizontal)

        let topRow = UIStackView(arrangedSubviews: [eyebrowLabel, UIView(), chevron])
        topRow.axis = .horizontal
        topRow.alignment = .center
        topRow.spacing = Design.Spacing.s

        titleLabel.font = Design.TextRole.weighted(.title3, weight: .bold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = KanjiPosterPalette.ink
        titleLabel.numberOfLines = 0
        titleLabel.text = feature.title

        subtitleLabel.font = .preferredFont(forTextStyle: .subheadline)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = KanjiPosterPalette.secondaryInk
        subtitleLabel.numberOfLines = 0
        subtitleLabel.text = feature.subtitle

        sampleStack.axis = .horizontal
        sampleStack.alignment = .center
        sampleStack.spacing = Design.Spacing.xs
        sampleStack.isHidden = true

        statsLabel.font = Design.TextRole.weighted(.caption1, weight: .semibold)
        statsLabel.adjustsFontForContentSizeCategory = true
        statsLabel.textColor = Design.Color.heroDeep
        statsLabel.numberOfLines = 0
        statsLabel.accessibilityIdentifier = "discover_kanji_stats"
        statsLabel.isHidden = true

        previewRow.axis = .vertical
        previewRow.alignment = .leading
        previewRow.spacing = Design.Spacing.xs
        previewRow.addArrangedSubview(sampleStack)
        previewRow.addArrangedSubview(statsLabel)
        previewRow.isHidden = true

        infoStack.axis = .vertical
        infoStack.alignment = .fill
        infoStack.spacing = Design.Spacing.xs
        [topRow, titleLabel, subtitleLabel, previewRow].forEach(infoStack.addArrangedSubview)
        infoStack.setCustomSpacing(Design.Spacing.s, after: subtitleLabel)

        mainStack.alignment = .center
        mainStack.spacing = Design.Spacing.l
        mainStack.isUserInteractionEnabled = false
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        mainStack.addArrangedSubview(posterBox)
        mainStack.addArrangedSubview(infoStack)
        addSubview(mainStack)

        let widthConstraint = posterBox.widthAnchor.constraint(equalToConstant: 88)
        posterWidthConstraint = widthConstraint
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum),
            mainStack.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.l),
            mainStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.l),
            mainStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.l),
            mainStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.l),
            widthConstraint,
            posterBox.heightAnchor.constraint(greaterThanOrEqualToConstant: 102),
            posterInner.topAnchor.constraint(equalTo: posterBox.topAnchor, constant: Design.Spacing.s),
            posterInner.bottomAnchor.constraint(equalTo: posterBox.bottomAnchor, constant: -Design.Spacing.s),
            posterInner.leadingAnchor.constraint(equalTo: posterBox.leadingAnchor, constant: Design.Spacing.xs),
            posterInner.trailingAnchor.constraint(equalTo: posterBox.trailingAnchor, constant: -Design.Spacing.xs)
        ])

        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityIdentifier = feature.accessibilityIdentifier
        accessibilityLabel = feature.title
        accessibilityHint = feature.subtitle

        updateLayoutForContentSize()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (card: DiscoverKanjiPosterCard, _) in
            card.updateLayoutForContentSize()
        }
    }

    func applySummary(_ summary: KanjiThemeSummary?) {
        currentSummary = summary
        sampleStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard let summary else {
            posterKanjiLabel.text = "漢"
            posterReadingLabel.text = nil
            posterReadingLabel.isHidden = true
            posterGlossLabel.text = nil
            posterGlossLabel.isHidden = true
            statsLabel.text = nil
            statsLabel.isHidden = true
            sampleStack.isHidden = true
            previewRow.isHidden = true
            accessibilityValue = nil
            return
        }

        let card = summary.featuredCard
        posterKanjiLabel.text = card.character
        posterReadingLabel.text = card.reading.isEmpty ? nil : card.reading
        posterReadingLabel.isHidden = card.reading.isEmpty
        let gloss = card.glossVi ?? card.meaningVi
        posterGlossLabel.text = gloss
        posterGlossLabel.isHidden = (gloss ?? "").isEmpty

        for character in summary.sampleCharacters {
            sampleStack.addArrangedSubview(Self.makeSampleChip(character))
        }
        sampleStack.isHidden = summary.sampleCharacters.isEmpty

        let statsText = String.localizedStringWithFormat(
            NSLocalizedString("%1$lld themes · %2$lld characters", comment: "Kanji by theme catalogue count"),
            summary.themeCount, summary.cardCount
        )
        statsLabel.text = statsText
        statsLabel.isHidden = false
        previewRow.isHidden = false

        let samples = ([card.character] + summary.sampleCharacters).joined(separator: ", ")
        accessibilityValue = "\(statsText). \(samples)"
    }

    private static func makeSampleChip(_ character: String) -> UILabel {
        let label = UILabel()
        label.text = character
        label.font = Design.TextRole.mincho(size: 16, style: .callout, maximum: 24)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = KanjiPosterPalette.ink
        label.textAlignment = .center
        label.backgroundColor = KanjiPosterPalette.chipFill
        label.layer.cornerRadius = Design.Radius.badge
        label.layer.cornerCurve = .continuous
        label.layer.borderWidth = 1
        label.layer.borderColor = KanjiPosterPalette.border.withAlphaComponent(0.75).cgColor
        label.layer.masksToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            label.widthAnchor.constraint(greaterThanOrEqualToConstant: 30),
            label.heightAnchor.constraint(greaterThanOrEqualToConstant: 30)
        ])
        return label
    }

    private func updateLayoutForContentSize() {
        let isAX = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        mainStack.axis = isAX ? .vertical : .horizontal
        mainStack.alignment = isAX ? .fill : .center
        posterWidthConstraint?.isActive = !isAX
        subtitleLabel.numberOfLines = 0
    }

    override var isHighlighted: Bool {
        didSet {
            backgroundColor = isHighlighted
                ? Design.Color.highlight.blended(over: KanjiPosterPalette.surface)
                : KanjiPosterPalette.surface
            guard !UIAccessibility.isReduceMotionEnabled else { return }
            if isHighlighted { UISelectionFeedbackGenerator().selectionChanged() }
            UIView.animate(withDuration: 0.2, delay: 0, usingSpringWithDamping: 0.65, initialSpringVelocity: 0, options: [.allowUserInteraction]) {
                self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.97, y: 0.97) : .identity
            }
        }
    }
}
