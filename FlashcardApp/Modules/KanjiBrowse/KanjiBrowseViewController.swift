import RxSwift
import UIKit

/// The illustrated thematic kanji grid (SPEC 2.2): one section per theme
/// group ("one group per day"), two card columns, cards opening the existing
/// kanji entry. All decisions belong to the presenter; this class only
/// draws state.
final class KanjiBrowseViewController: BaseVC, UICollectionViewDataSource, UICollectionViewDelegate {
    var presenter: KanjiBrowsePresenterInterface!

    private let layout = UICollectionViewFlowLayout()
    private lazy var collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
    private let stateView = StateView()
    private var groups: [KanjiThemeGroup] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        subscribe()
        presenter.viewDidLoad()
    }

    private func setupUI() {
        view.backgroundColor = Design.Color.background
        layout.minimumInteritemSpacing = Design.Spacing.m
        layout.minimumLineSpacing = Design.Spacing.m
        layout.sectionInset = UIEdgeInsets(top: Design.Spacing.m, left: Design.Spacing.gutter,
                                           bottom: Design.Spacing.xl, right: Design.Spacing.gutter)
        layout.headerReferenceSize = CGSize(width: 0, height: 40)
        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(KanjiCardCell.self, forCellWithReuseIdentifier: KanjiCardCell.identifier)
        collectionView.register(KanjiGroupHeaderView.self,
                                forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
                                withReuseIdentifier: KanjiGroupHeaderView.identifier)
        collectionView.accessibilityIdentifier = "kanji_browse_grid"
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        collectionView.backgroundView = stateView
        stateView.isHidden = true
    }

    private func subscribe() {
        presenter.state.observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] state in self?.render(state) })
            .disposed(by: disposeBag)
    }

    private func render(_ state: KanjiBrowseState) {
        switch state {
        case .loading:
            groups = []
            collectionView.reloadData()
            stateView.isHidden = false
            stateView.configure(.loading(NSLocalizedString("Loading", comment: "")))
        case .loaded(let loaded):
            groups = loaded
            collectionView.reloadData()
            stateView.isHidden = true
        case .empty:
            groups = []
            collectionView.reloadData()
            stateView.isHidden = false
            stateView.configure(.empty(title: NSLocalizedString("No kanji groups yet", comment: ""), message: nil))
        case .error(let message):
            groups = []
            collectionView.reloadData()
            stateView.isHidden = false
            stateView.configure(.error(message: message, retryTitle: NSLocalizedString("Try again", comment: ""))) { [weak self] in
                self?.presenter.retry()
            }
        }
    }

    // MARK: Collection view

    func numberOfSections(in collectionView: UICollectionView) -> Int { groups.count }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        groups[section].cards.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: KanjiCardCell.identifier, for: indexPath)
        (cell as? KanjiCardCell)?.configure(groups[indexPath.section].cards[indexPath.item])
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView {
        let header = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: KanjiGroupHeaderView.identifier, for: indexPath)
        (header as? KanjiGroupHeaderView)?.configure(groups[indexPath.section])
        return header
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        presenter.select(groups[indexPath.section].cards[indexPath.item])
    }
}

extension KanjiBrowseViewController: UICollectionViewDelegateFlowLayout {
    /// Two columns; cards keep the poster's 4:5 face at every width (SPEC 2.2).
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let available = collectionView.bounds.width - Design.Spacing.gutter * 2 - Design.Spacing.m
        let width = floor(available / 2)
        return CGSize(width: width, height: width * 5 / 4)
    }
}

/// Section header: "Ngày N" badge, the group's Vietnamese title with its
/// Japanese subtitle, and the card count.
final class KanjiGroupHeaderView: UICollectionReusableView {
    static let identifier = "KanjiGroupHeaderView"

    private let badgeLabel = UILabel()
    private let titleLabel = UILabel()
    private let countLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        badgeLabel.font = .preferredFont(forTextStyle: .caption1).withTraits(.traitBold)
        badgeLabel.adjustsFontForContentSizeCategory = true
        badgeLabel.textColor = Design.Color.heroDeep
        badgeLabel.backgroundColor = Design.Color.highlight
        badgeLabel.layer.cornerRadius = Design.Radius.badge
        badgeLabel.layer.masksToBounds = true
        badgeLabel.textAlignment = .center
        titleLabel.apply(.title)
        countLabel.apply(.metadata)
        let row = UIStackView(arrangedSubviews: [badgeLabel, titleLabel, countLabel])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = Design.Spacing.s
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.gutter),
            row.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -Design.Spacing.gutter),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
            badgeLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 56),
            badgeLabel.heightAnchor.constraint(equalToConstant: 24)
        ])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ group: KanjiThemeGroup) {
        badgeLabel.text = String(format: NSLocalizedString("Day %lld", comment: ""), group.dayIndex)
        titleLabel.text = group.titleJa.map { "\(group.titleVi) · \($0)" } ?? group.titleVi
        countLabel.text = String.localizedStringWithFormat(NSLocalizedString("%lld characters", comment: ""), group.cards.count)
    }
}

private extension UIFont {
    func withTraits(_ traits: UIFontDescriptor.SymbolicTraits) -> UIFont {
        guard let descriptor = fontDescriptor.withSymbolicTraits(traits) else { return self }
        return UIFont(descriptor: descriptor, size: 0)
    }
}
