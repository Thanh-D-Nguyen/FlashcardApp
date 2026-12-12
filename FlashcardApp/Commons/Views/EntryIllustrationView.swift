import Kingfisher
import UIKit

/// An optional illustration published by the content API. Keeps the same frame
/// while loading or unavailable, so the entry's text and actions stay in place.
final class EntryIllustrationView: UIView {
    private let picture = UIImageView()
    private let indicator = UIActivityIndicatorView(style: .medium)
    private let unavailable = UIImageView(image: UIImage(systemName: "photo.badge.exclamationmark"))

    init(url: URL?, title: String, identifier: String, width: CGFloat? = nil) {
        super.init(frame: .zero)
        backgroundColor = Design.Color.surfaceTint
        layer.cornerRadius = Design.Radius.control
        layer.cornerCurve = .continuous
        clipsToBounds = true
        translatesAutoresizingMaskIntoConstraints = false

        picture.contentMode = .scaleAspectFit
        picture.isAccessibilityElement = false
        indicator.hidesWhenStopped = true
        indicator.isAccessibilityElement = false
        unavailable.tintColor = Design.Color.textSecondary
        unavailable.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .title2)
        unavailable.isHidden = true
        unavailable.isAccessibilityElement = false
        for child in [picture, indicator, unavailable] as [UIView] {
            child.translatesAutoresizingMaskIntoConstraints = false
            addSubview(child)
        }
        NSLayoutConstraint.activate([
            picture.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.s),
            picture.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.s),
            picture.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.s),
            picture.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.s),
            indicator.centerXAnchor.constraint(equalTo: centerXAnchor),
            indicator.centerYAnchor.constraint(equalTo: centerYAnchor),
            unavailable.centerXAnchor.constraint(equalTo: centerXAnchor),
            unavailable.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        if let width {
            NSLayoutConstraint.activate([
                widthAnchor.constraint(equalToConstant: width),
                heightAnchor.constraint(equalTo: widthAnchor)
            ])
        } else {
            let preferredHeight = heightAnchor.constraint(equalTo: widthAnchor, multiplier: 0.5625)
            preferredHeight.priority = .defaultHigh
            NSLayoutConstraint.activate([preferredHeight, heightAnchor.constraint(lessThanOrEqualToConstant: 240)])
        }

        accessibilityIdentifier = identifier
        accessibilityTraits = .image
        configure(url: url, title: title)
    }

    /// Points the view at a new picture (or none, while hidden). Used by surfaces that keep
    /// one illustration view in a stack and show/hide it as content arrives.
    func configure(url: URL?, title: String) {
        accessibilityLabel = String(format: NSLocalizedString("Picture for %@", comment: ""), title)
        isAccessibilityElement = false
        unavailable.isHidden = true
        picture.image = nil
        guard let url else {
            indicator.stopAnimating()
            picture.kf.cancelDownloadTask()
            return
        }
        indicator.startAnimating()
        picture.kf.setImage(with: url, options: [
            .processor(DownsamplingImageProcessor(size: CGSize(width: 800, height: 800))),
            .scaleFactor(1),
            .cacheOriginalImage
        ]) { [weak self] result in
            guard let self else { return }
            self.indicator.stopAnimating()
            switch result {
            case .success:
                self.isAccessibilityElement = true
            case .failure:
                self.unavailable.isHidden = false
                self.isAccessibilityElement = true
                self.accessibilityTraits = .staticText
                self.accessibilityLabel = NSLocalizedString("Picture unavailable", comment: "Published entry illustration failed to load")
            }
        }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    deinit { picture.kf.cancelDownloadTask() }
}
