import Kingfisher
import UIKit

/// Shared poster visual tokens for the illustrated kanji grid, its Discover/Dictionary
/// entry cards, and the kanji detail poster header. Poster faces intentionally stay on a
/// light paper surface in dark mode (SPEC 2.3), so text colors are fixed dark tones.
enum KanjiPosterPalette {
    static let surface: UIColor = .white
    static let ink = UIColor(white: 0.12, alpha: 1)
    static let secondaryInk = UIColor(white: 0.38, alpha: 1)
    static let glossCrimson = UIColor(red: 0xB3 / 255, green: 0x26 / 255, blue: 0x1E / 255, alpha: 1)
    static let tileFill = UIColor(red: 0xEE / 255, green: 0xF2 / 255, blue: 0xF8 / 255, alpha: 1)
    static let chipFill = UIColor(red: 0xF6 / 255, green: 0xF3 / 255, blue: 0xED / 255, alpha: 1)
    static let border = UIColor(white: 0.86, alpha: 1)
}

/// One illustrated kanji card (SPEC 2.1): reading on top, big kanji on the
/// left with the illustration area on the right, Vietnamese gloss at the
/// bottom. The card face keeps its light poster surface in dark mode
/// (SPEC 2.3), so its text colors are fixed dark tones, not adaptive ones.
/// When the card has no usable illustration — or the image fails to load —
/// the illustration area shows the typographic radical placeholder with an
/// honest caption (SPEC 6.1); a broken image is never rendered.
final class KanjiCardCell: UICollectionViewCell {
    static let identifier = "KanjiCardCell"

    private let readingLabel = UILabel()
    private let kanjiLabel = UILabel()
    private let illustrationBox = UIView()
    private let imageView = UIImageView()
    private let placeholderStack = UIStackView()
    private let radicalLabel = UILabel()
    private let captionLabel = UILabel()
    private let glossLabel = UILabel()
    private let meaningLabel = UILabel()

    private static let faceText = KanjiPosterPalette.ink
    private static let faceSecondary = KanjiPosterPalette.secondaryInk
    private static let glossColor = KanjiPosterPalette.glossCrimson

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func setupUI() {
        contentView.backgroundColor = .white
        contentView.layer.cornerRadius = Design.Radius.card
        contentView.layer.cornerCurve = .continuous
        contentView.layer.borderWidth = 1
        contentView.observeAdaptiveBorder { Design.Color.border }
        contentView.clipsToBounds = true

        readingLabel.font = .preferredFont(forTextStyle: .subheadline)
        readingLabel.adjustsFontForContentSizeCategory = true
        readingLabel.textColor = Self.faceText
        kanjiLabel.font = Self.kanjiFont
        kanjiLabel.textColor = Self.faceText
        kanjiLabel.textAlignment = .center
        glossLabel.font = Design.TextRole.weighted(.subheadline, weight: .bold)
        glossLabel.adjustsFontForContentSizeCategory = true
        glossLabel.textColor = Self.glossColor
        glossLabel.numberOfLines = 2
        meaningLabel.font = .preferredFont(forTextStyle: .caption1)
        meaningLabel.adjustsFontForContentSizeCategory = true
        meaningLabel.textColor = Self.faceSecondary

        illustrationBox.backgroundColor = Design.Color.highlight
        illustrationBox.layer.cornerRadius = Design.Radius.chip
        illustrationBox.layer.cornerCurve = .continuous
        illustrationBox.clipsToBounds = true
        imageView.contentMode = .scaleAspectFit
        radicalLabel.font = Self.radicalFont
        radicalLabel.textColor = Design.Color.hero.withAlphaComponent(0.72)
        radicalLabel.textAlignment = .center
        captionLabel.font = .preferredFont(forTextStyle: .caption2)
        captionLabel.adjustsFontForContentSizeCategory = true
        captionLabel.textColor = Self.faceSecondary
        captionLabel.textAlignment = .center
        captionLabel.numberOfLines = 2
        captionLabel.text = NSLocalizedString("Illustration coming soon", comment: "")

        placeholderStack.addArrangedSubview(radicalLabel)
        placeholderStack.addArrangedSubview(captionLabel)
        placeholderStack.axis = .vertical
        placeholderStack.alignment = .center
        placeholderStack.spacing = Design.Spacing.xs
        placeholderStack.isUserInteractionEnabled = false

        let middleRow = UIStackView(arrangedSubviews: [kanjiLabel, illustrationBox])
        middleRow.axis = .horizontal
        middleRow.alignment = .center
        middleRow.spacing = Design.Spacing.s
        kanjiLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let textStack = UIStackView(arrangedSubviews: [glossLabel, meaningLabel])
        textStack.axis = .vertical
        textStack.spacing = 2

        let root = UIStackView(arrangedSubviews: [readingLabel, middleRow, textStack])
        root.axis = .vertical
        root.spacing = Design.Spacing.s
        root.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(root)
        illustrationBox.addSubview(imageView)
        illustrationBox.addSubview(placeholderStack)
        imageView.translatesAutoresizingMaskIntoConstraints = false
        placeholderStack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: contentView.topAnchor, constant: Design.Spacing.m),
            root.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: Design.Spacing.m),
            root.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -Design.Spacing.m),
            root.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -Design.Spacing.m),
            illustrationBox.widthAnchor.constraint(equalTo: contentView.widthAnchor, multiplier: 0.45),
            illustrationBox.heightAnchor.constraint(equalTo: illustrationBox.widthAnchor),
            imageView.topAnchor.constraint(equalTo: illustrationBox.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: illustrationBox.bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: illustrationBox.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: illustrationBox.trailingAnchor),
            placeholderStack.centerXAnchor.constraint(equalTo: illustrationBox.centerXAnchor),
            placeholderStack.centerYAnchor.constraint(equalTo: illustrationBox.centerYAnchor),
            placeholderStack.leadingAnchor.constraint(greaterThanOrEqualTo: illustrationBox.leadingAnchor, constant: Design.Spacing.xs),
            placeholderStack.trailingAnchor.constraint(lessThanOrEqualTo: illustrationBox.trailingAnchor, constant: -Design.Spacing.xs)
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
        updateLineLimits()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (cell: KanjiCardCell, _) in
            cell.updateLineLimits()
        }
    }

    private func updateLineLimits() {
        let isAX = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        glossLabel.numberOfLines = isAX ? 0 : 2
        meaningLabel.numberOfLines = isAX ? 0 : 1
    }

    private static var kanjiFont: UIFont {
        UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: .systemFont(ofSize: 44, weight: .semibold), maximumPointSize: 64)
    }

    private static var radicalFont: UIFont {
        UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: .systemFont(ofSize: 34, weight: .semibold), maximumPointSize: 52)
    }

    func configure(_ card: KanjiCardItem) {
        readingLabel.text = card.reading
        kanjiLabel.text = card.character
        glossLabel.text = card.glossVi ?? card.meaningVi
        meaningLabel.text = card.glossVi != nil ? card.meaningVi : nil
        radicalLabel.text = card.radical ?? card.character
        let voiceOverParts: [String?] = AppLanguage.current == .japanese
            ? [card.character, card.reading]
            : [card.character, card.reading, card.glossVi ?? card.meaningVi]
        accessibilityLabel = voiceOverParts
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        showPlaceholder()
        guard let url = card.illustrationURL else { return }
        let side = max(illustrationBox.bounds.width, 120)
        let scale = max(traitCollection.displayScale, 2)
        let targetPixels = CGSize(width: side * scale, height: side * scale)
        let options: KingfisherOptionsInfo = [
            .processor(DownsamplingImageProcessor(size: targetPixels)),
            .scaleFactor(1),
            .cacheOriginalImage
        ]
        imageView.kf.setImage(with: url, options: options) { [weak self] result in
            guard let self else { return }
            if case .success = result {
                self.imageView.isHidden = false
                self.placeholderStack.isHidden = true
            } else {
                self.showPlaceholder()
            }
        }
    }

    private func showPlaceholder() {
        imageView.kf.cancelDownloadTask()
        imageView.image = nil
        imageView.isHidden = true
        placeholderStack.isHidden = false
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        showPlaceholder()
        readingLabel.text = nil
        kanjiLabel.text = nil
        glossLabel.text = nil
        meaningLabel.text = nil
        accessibilityLabel = nil
    }
}
