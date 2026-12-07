import UIKit

/// One search result or history row. The layout follows what each kind of entry is: a headword with its reading and meaning,
/// a kanji as a large character with its Sino-Vietnamese meaning, or a whole sentence with its translation.
final class DictionaryResultCell: UITableViewCell {
    static let identifier = "DictionaryResultCell"

    private let glyph = UILabel()
    private let lead = UILabel()
    private let level = UILabel()
    private let second = UILabel()
    private let third = UILabel()
    private let textStack = UIStackView()
    private let headRow = UIStackView()
    private let rowStack = UIStackView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .default
        accessoryType = .none
        let selected = UIView()
        selected.backgroundColor = Design.Color.highlight
        selectedBackgroundView = selected

        glyph.font = Design.TextRole.numeral.font
        glyph.textColor = Design.Color.accent
        glyph.adjustsFontForContentSizeCategory = true
        glyph.setContentHuggingPriority(.required, for: .horizontal)
        glyph.setContentCompressionResistancePriority(.required, for: .horizontal)
        glyph.textAlignment = .center
        glyph.widthAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true

        level.apply(.metadata)
        level.font = Design.TextRole.weighted(.caption1, weight: .semibold)
        level.textColor = Design.Color.accent
        level.numberOfLines = 1
        level.setContentHuggingPriority(.required, for: .horizontal)
        level.setContentCompressionResistancePriority(.required, for: .horizontal)

        lead.numberOfLines = 0
        lead.adjustsFontForContentSizeCategory = true
        second.numberOfLines = 0
        [second, third].forEach { $0.adjustsFontForContentSizeCategory = true }

        headRow.axis = .horizontal
        headRow.alignment = .firstBaseline
        headRow.spacing = Design.Spacing.s
        headRow.addArrangedSubview(lead)
        headRow.addArrangedSubview(level)

        textStack.axis = .vertical
        textStack.spacing = 2
        [headRow, second, third].forEach(textStack.addArrangedSubview)

        rowStack.axis = .horizontal
        rowStack.alignment = .center
        rowStack.spacing = Design.Spacing.m
        rowStack.translatesAutoresizingMaskIntoConstraints = false
        rowStack.addArrangedSubview(glyph)
        rowStack.addArrangedSubview(textStack)
        contentView.addSubview(rowStack)
        NSLayoutConstraint.activate([
            rowStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: Design.Spacing.m),
            rowStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -Design.Spacing.m),
            rowStack.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            rowStack.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor)
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
        updateDensity()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (cell: DictionaryResultCell, _) in
            cell.updateDensity()
        }
    }

    private func updateDensity() {
        let isAX = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        rowStack.axis = isAX ? .vertical : .horizontal
        rowStack.alignment = isAX ? .leading : .center
        third.numberOfLines = isAX ? 0 : 3
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// `terms` are marked inside the text; `showReading` is the learner's readings preference (sentences only).
    func configure(_ item: DictionaryItem, terms: [String], showReading: Bool) {
        let isKanji = item.kind == .kanji
        glyph.isHidden = !isKanji
        level.text = item.level
        level.isHidden = item.level == nil

        switch item.kind {
        case .kanji:
            glyph.text = item.title
            lead.attributedText = nil
            lead.text = item.meaning ?? item.title
            lead.font = Design.TextRole.title.font
            lead.textColor = Design.Color.textPrimary
            second.text = item.reading
            third.text = nil
        case .sentence:
            lead.attributedText = TextHighlight.attributed(item.title, terms: terms, font: Design.TextRole.sentence.font, color: Design.Color.textPrimary)
            second.text = showReading ? item.reading : nil
            second.font = Design.TextRole.metadata.font
            second.textColor = Design.Color.textSecondary
            third.attributedText = item.meaning.map {
                TextHighlight.attributed($0, terms: terms, font: Design.TextRole.meaning.font, color: Design.Color.textSecondary)
            }
        case .vocabulary, .grammar:
            lead.attributedText = TextHighlight.attributed(item.title, terms: terms, font: Design.TextRole.weighted(.title2, weight: .semibold), color: Design.Color.textPrimary)
            second.text = item.reading
            second.font = Design.TextRole.reading.font
            second.textColor = Design.Color.textSecondary
            third.attributedText = item.meaning.map {
                TextHighlight.attributed($0, terms: terms, font: Design.TextRole.meaning.font, color: Design.Color.textPrimary)
            }
        }
        if isKanji {
            second.font = Design.TextRole.reading.font
            second.textColor = Design.Color.textSecondary
        }
        second.isHidden = (second.text ?? "").isEmpty && second.attributedText == nil
        third.isHidden = third.attributedText == nil && (third.text ?? "").isEmpty
        updateDensity()
        accessibilityLabel = [item.title, item.reading, item.meaning, item.level.map { String(format: NSLocalizedString("JLPT level %@", comment: ""), $0) }]
            .compactMap { $0 }.joined(separator: ", ")
    }
}

/// A history query row: the text with a clock icon.
final class DictionaryQueryCell: UITableViewCell {
    static let identifier = "DictionaryQueryCell"

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        let selected = UIView()
        selected.backgroundColor = Design.Color.highlight
        selectedBackgroundView = selected
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(query: String, symbol: String = "clock.arrow.circlepath", hint: String? = nil) {
        var content = defaultContentConfiguration()
        content.text = query
        content.textProperties.font = Design.TextRole.sentence.font
        content.textProperties.adjustsFontForContentSizeCategory = true
        content.textProperties.numberOfLines = 0
        content.image = UIImage(systemName: symbol)
        content.imageProperties.tintColor = Design.Color.textSecondary
        contentConfiguration = content
        accessibilityLabel = query
        accessibilityHint = hint
    }
}

/// The header of a history section ("Recent searches" with its Clear button). A real header/footer view, so the table
/// exposes it to VoiceOver once.
final class DictionaryHistoryHeader: UITableViewHeaderFooterView {
    static let identifier = "DictionaryHistoryHeader"
    private var content: SectionTitleView?

    func configure(title: String, clearTitle: String, identifier: String, clear: @escaping () -> Void) {
        content?.removeFromSuperview()
        let view = SectionTitleView(title: title, actionTitle: clearTitle, action: clear, actionIdentifier: identifier)
        view.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: contentView.topAnchor, constant: Design.Spacing.m),
            view.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -Design.Spacing.xs),
            view.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: Design.Spacing.gutter),
            view.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -Design.Spacing.gutter)
        ])
        content = view
    }
}

/// Prominent poster-styled entry card shown on the Dictionary home (idle) screen so learners can discover
/// "Kanji by theme" by label rather than relying only on the top-right grid icon.
final class DictionaryKanjiEntryBannerView: UIView {
    let card: DictionaryKanjiEntryCard

    init(onTap: @escaping () -> Void) {
        card = DictionaryKanjiEntryCard(onTap: onTap)
        super.init(frame: .zero)
        backgroundColor = .clear
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.m),
            card.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.s),
            card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.gutter),
            card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.gutter)
        ])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ summary: KanjiThemeSummary?) {
        card.configure(summary)
    }
}

final class DictionaryKanjiEntryCard: UIControl {
    private let rowStack = UIStackView()
    private let glyphTile = UIView()
    private let glyphLabel = UILabel()
    private let textStack = UIStackView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let samplesLabel = UILabel()
    private let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
    private let topRow = UIStackView()
    private let spacer = UIView()
    private var glyphWidthConstraint: NSLayoutConstraint?

    init(onTap: @escaping () -> Void) {
        super.init(frame: .zero)
        setupUI()
        configure(nil)
        addAction(UIAction { _ in onTap() }, for: .touchUpInside)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func setupUI() {
        backgroundColor = KanjiPosterPalette.surface
        layer.cornerRadius = Design.Radius.card
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        observeAdaptiveBorder { Design.Color.border }
        clipsToBounds = true

        glyphTile.backgroundColor = KanjiPosterPalette.tileFill
        glyphTile.layer.cornerRadius = Design.Radius.chip
        glyphTile.layer.cornerCurve = .continuous
        glyphTile.layer.borderWidth = 1
        glyphTile.layer.borderColor = KanjiPosterPalette.border.withAlphaComponent(0.6).cgColor
        glyphTile.isUserInteractionEnabled = false
        glyphTile.setContentHuggingPriority(.required, for: .horizontal)
        glyphTile.setContentCompressionResistancePriority(.required, for: .horizontal)

        glyphLabel.font = Design.TextRole.mincho(size: 30, style: .title1, maximum: 44)
        glyphLabel.adjustsFontForContentSizeCategory = true
        glyphLabel.textColor = KanjiPosterPalette.ink
        glyphLabel.textAlignment = .center
        glyphLabel.translatesAutoresizingMaskIntoConstraints = false
        glyphTile.addSubview(glyphLabel)

        titleLabel.font = Design.TextRole.weighted(.headline, weight: .bold)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = KanjiPosterPalette.ink
        titleLabel.numberOfLines = 0
        titleLabel.text = NSLocalizedString("Kanji by theme", comment: "")

        subtitleLabel.font = .preferredFont(forTextStyle: .footnote)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = KanjiPosterPalette.secondaryInk
        subtitleLabel.numberOfLines = 0

        samplesLabel.font = Design.TextRole.weighted(.caption1, weight: .semibold)
        samplesLabel.adjustsFontForContentSizeCategory = true
        samplesLabel.textColor = KanjiPosterPalette.glossCrimson
        samplesLabel.numberOfLines = 0
        samplesLabel.isHidden = true

        textStack.axis = .vertical
        textStack.spacing = 2
        textStack.setContentHuggingPriority(.defaultLow, for: .horizontal)
        textStack.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        [titleLabel, subtitleLabel, samplesLabel].forEach(textStack.addArrangedSubview)

        chevron.tintColor = KanjiPosterPalette.secondaryInk
        chevron.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .subheadline, scale: .medium)
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        chevron.setContentCompressionResistancePriority(.required, for: .horizontal)

        topRow.axis = .horizontal
        topRow.alignment = .center
        topRow.spacing = Design.Spacing.m

        rowStack.spacing = Design.Spacing.m
        rowStack.isUserInteractionEnabled = false
        rowStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rowStack)

        let tileWidth = glyphTile.widthAnchor.constraint(equalToConstant: 56)
        glyphWidthConstraint = tileWidth
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum),
            tileWidth,
            glyphTile.widthAnchor.constraint(greaterThanOrEqualToConstant: 56),
            glyphTile.heightAnchor.constraint(greaterThanOrEqualToConstant: 56),
            glyphLabel.centerXAnchor.constraint(equalTo: glyphTile.centerXAnchor),
            glyphLabel.centerYAnchor.constraint(equalTo: glyphTile.centerYAnchor),
            glyphLabel.leadingAnchor.constraint(greaterThanOrEqualTo: glyphTile.leadingAnchor, constant: Design.Spacing.xs),
            glyphLabel.trailingAnchor.constraint(lessThanOrEqualTo: glyphTile.trailingAnchor, constant: -Design.Spacing.xs),
            rowStack.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.m),
            rowStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.m),
            rowStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.m),
            rowStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.l)
        ])

        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityIdentifier = "dictionary_kanji_entry_card"
        accessibilityLabel = NSLocalizedString("Kanji by theme", comment: "")
        accessibilityHint = NSLocalizedString("Browse illustrated kanji poster cards", comment: "Dictionary home: Kanji by theme entry subtitle")

        updateLayoutForContentSize()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (card: DictionaryKanjiEntryCard, _) in
            card.updateLayoutForContentSize()
        }
    }

    func configure(_ summary: KanjiThemeSummary?) {
        let fallbackSubtitle = NSLocalizedString("Browse illustrated kanji poster cards", comment: "Dictionary home: Kanji by theme entry subtitle")
        guard let summary else {
            glyphLabel.text = "漢"
            subtitleLabel.text = fallbackSubtitle
            samplesLabel.text = nil
            samplesLabel.isHidden = true
            accessibilityValue = nil
            return
        }
        glyphLabel.text = summary.featuredCard.character
        let statsText = String.localizedStringWithFormat(
            NSLocalizedString("%1$lld themes · %2$lld characters", comment: "Kanji by theme catalogue count"),
            summary.themeCount, summary.cardCount
        )
        let samples = ([summary.featuredCard.character] + summary.sampleCharacters).joined(separator: " · ")
        subtitleLabel.text = samples
        samplesLabel.text = statsText
        samplesLabel.isHidden = false
        accessibilityValue = "\(statsText). \(samples)"
    }

    private func updateLayoutForContentSize() {
        let isAX = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        glyphWidthConstraint?.isActive = !isAX
        rowStack.arrangedSubviews.forEach { rowStack.removeArrangedSubview($0); $0.removeFromSuperview() }
        topRow.arrangedSubviews.forEach { topRow.removeArrangedSubview($0); $0.removeFromSuperview() }
        if isAX {
            rowStack.axis = .vertical
            rowStack.alignment = .fill
            [glyphTile, spacer, chevron].forEach(topRow.addArrangedSubview)
            rowStack.addArrangedSubview(topRow)
            rowStack.addArrangedSubview(textStack)
        } else {
            rowStack.axis = .horizontal
            rowStack.alignment = .center
            [glyphTile, textStack, chevron].forEach(rowStack.addArrangedSubview)
        }
    }

    override var isHighlighted: Bool {
        didSet {
            backgroundColor = isHighlighted
                ? Design.Color.highlight.blended(over: KanjiPosterPalette.surface)
                : KanjiPosterPalette.surface
            guard !UIAccessibility.isReduceMotionEnabled else { return }
            if isHighlighted { UISelectionFeedbackGenerator().selectionChanged() }
            UIView.animate(withDuration: 0.18, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0, options: [.allowUserInteraction]) {
                self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.98, y: 0.98) : .identity
            }
        }
    }
}
