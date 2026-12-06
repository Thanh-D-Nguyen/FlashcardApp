import RxSwift
import UIKit

final class PaywallViewController: BaseVC {
    var presenter: PaywallPresenterInterface!

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()

    private let contextCard = UIView()
    private let contextLabel = UILabel()

    private let heroCard = UIView()
    private let heroEyebrowLabel = UILabel()
    private let heroTitleLabel = UILabel()
    private let heroPromiseLabel = UILabel()

    private let benefitsCard = UIView()
    private let benefitsStack = UIStackView()

    private let stateContainer = UIStackView()
    private let noticeCard = UIView()
    private let noticeLabel = UILabel()

    private let primaryButton = UIButton(type: .system)
    private let manageButton = UIButton(type: .system)
    private let disclosureLabel = UILabel()

    private let footerStack = UIStackView()
    private let restoreButton = UIButton(type: .system)
    private let legalLinksStack = UIStackView()
    private let termsButton = UIButton(type: .system)
    private let privacyButton = UIButton(type: .system)

    private var lastBenefits: [PaywallBenefit] = []
    private var lastNotice: PaywallStatusNotice?

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        subscribe()
        presenter.viewDidLoad()
    }

    private func setupUI() {
        view.backgroundColor = Design.Color.background
        title = NSLocalizedString("Unlock Kiokoto Pro", comment: "Paywall screen navigation title")
        navigationItem.largeTitleDisplayMode = .never

        let closeItem = UIBarButtonItem(
            image: UIImage(systemName: "xmark"),
            style: .plain,
            target: self,
            action: #selector(handleClose)
        )
        closeItem.accessibilityLabel = NSLocalizedString("Close", comment: "Paywall close button")
        closeItem.accessibilityIdentifier = "paywall_close"
        navigationItem.rightBarButtonItem = closeItem

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = true
        scrollView.showsVerticalScrollIndicator = true
        scrollView.accessibilityIdentifier = "paywall_scroll"
        view.addSubview(scrollView)

        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.axis = .vertical
        contentStack.spacing = Design.Spacing.l
        contentStack.alignment = .fill
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: Design.Spacing.l),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: Design.Spacing.gutter),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -Design.Spacing.gutter),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -Design.Spacing.xxl)
        ])

        buildContextCard()
        buildHeroCard()
        buildBenefitsCard()
        buildStateContainer()
        buildNoticeCard()
        buildActionsAndFooter()

        [contextCard, heroCard, benefitsCard, stateContainer, noticeCard, primaryButton, manageButton, disclosureLabel, footerStack]
            .forEach { contentStack.addArrangedSubview($0) }

        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: PaywallViewController, _) in
            controller.updateFooterLayoutForDynamicType()
        }
        updateFooterLayoutForDynamicType()
    }

    private func buildContextCard() {
        contextCard.applyCardSurface(
            radius: Design.Radius.control,
            background: Design.Color.statusFill(Design.Color.accent),
            borderColor: Design.Color.accent.withAlphaComponent(0.35),
            borderWidth: 1
        )
        contextCard.isHidden = true
        contextCard.accessibilityIdentifier = "paywall_context_banner"

        contextLabel.translatesAutoresizingMaskIntoConstraints = false
        contextLabel.apply(.reading)
        contextLabel.textColor = Design.Color.textPrimary
        contextCard.addSubview(contextLabel)
        NSLayoutConstraint.activate([
            contextLabel.topAnchor.constraint(equalTo: contextCard.topAnchor, constant: Design.Spacing.m),
            contextLabel.leadingAnchor.constraint(equalTo: contextCard.leadingAnchor, constant: Design.Spacing.l),
            contextLabel.trailingAnchor.constraint(equalTo: contextCard.trailingAnchor, constant: -Design.Spacing.l),
            contextLabel.bottomAnchor.constraint(equalTo: contextCard.bottomAnchor, constant: -Design.Spacing.m)
        ])
    }

    private func buildHeroCard() {
        heroCard.applyCardSurface(
            radius: Design.Radius.panel,
            background: Design.Color.hero,
            borderColor: nil,
            borderWidth: 0
        )

        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = Design.Spacing.s
        heroCard.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: heroCard.topAnchor, constant: Design.Spacing.xl),
            stack.leadingAnchor.constraint(equalTo: heroCard.leadingAnchor, constant: Design.Spacing.xl),
            stack.trailingAnchor.constraint(equalTo: heroCard.trailingAnchor, constant: -Design.Spacing.xl),
            stack.bottomAnchor.constraint(equalTo: heroCard.bottomAnchor, constant: -Design.Spacing.xl)
        ])

        heroEyebrowLabel.apply(.eyebrow)
        heroEyebrowLabel.textColor = Design.Color.onHeroSecondary
        heroEyebrowLabel.text = NSLocalizedString("Kiokoto Pro Subscription", comment: "Paywall hero eyebrow label")

        heroTitleLabel.apply(.display)
        heroTitleLabel.textColor = Design.Color.onHero
        heroTitleLabel.text = NSLocalizedString("Learn Japanese faster, without limits", comment: "Paywall hero headline")
        heroTitleLabel.accessibilityTraits = .header

        heroPromiseLabel.apply(.reading)
        heroPromiseLabel.textColor = Design.Color.onHeroSecondary
        heroPromiseLabel.text = NSLocalizedString("FSRS flashcard reviews and basic dictionary search stay free forever.", comment: "Paywall free-forever reassurance")

        stack.addArrangedSubview(heroEyebrowLabel)
        stack.addArrangedSubview(heroTitleLabel)
        stack.addArrangedSubview(heroPromiseLabel)
    }

    private func buildBenefitsCard() {
        benefitsCard.applyCardSurface()

        benefitsStack.translatesAutoresizingMaskIntoConstraints = false
        benefitsStack.axis = .vertical
        benefitsStack.spacing = Design.Spacing.m
        benefitsCard.addSubview(benefitsStack)
        NSLayoutConstraint.activate([
            benefitsStack.topAnchor.constraint(equalTo: benefitsCard.topAnchor, constant: Design.Spacing.l),
            benefitsStack.leadingAnchor.constraint(equalTo: benefitsCard.leadingAnchor, constant: Design.Spacing.l),
            benefitsStack.trailingAnchor.constraint(equalTo: benefitsCard.trailingAnchor, constant: -Design.Spacing.l),
            benefitsStack.bottomAnchor.constraint(equalTo: benefitsCard.bottomAnchor, constant: -Design.Spacing.l)
        ])
    }

    private func buildStateContainer() {
        stateContainer.axis = .vertical
        stateContainer.spacing = Design.Spacing.m
        stateContainer.alignment = .fill
    }

    private func buildNoticeCard() {
        noticeCard.isHidden = true
        noticeCard.accessibilityIdentifier = "paywall_status_notice"

        noticeLabel.translatesAutoresizingMaskIntoConstraints = false
        noticeLabel.apply(.reading)
        noticeCard.addSubview(noticeLabel)
        NSLayoutConstraint.activate([
            noticeLabel.topAnchor.constraint(equalTo: noticeCard.topAnchor, constant: Design.Spacing.m),
            noticeLabel.leadingAnchor.constraint(equalTo: noticeCard.leadingAnchor, constant: Design.Spacing.l),
            noticeLabel.trailingAnchor.constraint(equalTo: noticeCard.trailingAnchor, constant: -Design.Spacing.l),
            noticeLabel.bottomAnchor.constraint(equalTo: noticeCard.bottomAnchor, constant: -Design.Spacing.m)
        ])
    }

    private func buildActionsAndFooter() {
        primaryButton.configuration = Design.Button.primary(
            title: NSLocalizedString("Continue with Pro", comment: "Paywall primary subscribe button"),
            traits: traitCollection
        )
        primaryButton.enableAdaptiveCornerStyle()
        primaryButton.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.Button.largeActionHeight).isActive = true
        primaryButton.addTarget(self, action: #selector(handlePrimaryAction), for: .touchUpInside)
        primaryButton.accessibilityIdentifier = "paywall_cta"

        manageButton.configuration = Design.Button.secondary(
            title: NSLocalizedString("Manage Subscription", comment: "Open App Store subscription management"),
            systemImage: "gearshape",
            traits: traitCollection
        )
        manageButton.enableAdaptiveCornerStyle()
        manageButton.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
        manageButton.addTarget(self, action: #selector(handleManageSubscriptions), for: .touchUpInside)
        manageButton.accessibilityIdentifier = "paywall_manage"
        manageButton.isHidden = true

        disclosureLabel.apply(.metadata)
        disclosureLabel.textAlignment = .center
        disclosureLabel.text = NSLocalizedString("Subscriptions renew automatically unless canceled at least 24 hours before the end of the current period. You can manage or cancel anytime in your App Store settings.", comment: "Required Apple auto-renewal subscription disclosure")
        disclosureLabel.accessibilityIdentifier = "paywall_disclosure"

        footerStack.axis = .vertical
        footerStack.spacing = Design.Spacing.s
        footerStack.alignment = .center

        configureLinkButton(
            restoreButton,
            title: NSLocalizedString("Restore Purchases", comment: "Restore StoreKit subscriptions"),
            identifier: "paywall_restore",
            action: #selector(handleRestore)
        )
        configureLinkButton(
            termsButton,
            title: NSLocalizedString("Terms of Use", comment: ""),
            identifier: "paywall_terms",
            action: #selector(handleTerms)
        )
        configureLinkButton(
            privacyButton,
            title: NSLocalizedString("Privacy Policy", comment: ""),
            identifier: "paywall_privacy",
            action: #selector(handlePrivacy)
        )

        legalLinksStack.axis = .horizontal
        legalLinksStack.spacing = Design.Spacing.l
        legalLinksStack.alignment = .center
        legalLinksStack.addArrangedSubview(termsButton)
        legalLinksStack.addArrangedSubview(privacyButton)

        footerStack.addArrangedSubview(restoreButton)
        footerStack.addArrangedSubview(legalLinksStack)
    }

    private func configureLinkButton(_ button: UIButton, title: String, identifier: String, action: Selector) {
        var config = UIButton.Configuration.plain()
        config.title = title
        config.baseForegroundColor = Design.Color.accent
        config.buttonSize = .small
        config.contentInsets = NSDirectionalEdgeInsets(top: Design.Spacing.s, leading: Design.Spacing.m, bottom: Design.Spacing.s, trailing: Design.Spacing.m)
        button.configuration = config
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
        button.accessibilityIdentifier = identifier
        button.addTarget(self, action: action, for: .touchUpInside)
    }

    private func updateFooterLayoutForDynamicType() {
        let isAX = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        legalLinksStack.axis = isAX ? .vertical : .horizontal
        legalLinksStack.spacing = isAX ? Design.Spacing.xs : Design.Spacing.l
    }

    private func subscribe() {
        presenter.stateRelay
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] state in
                self?.render(state)
            })
            .disposed(by: disposeBag)
    }

    private func render(_ state: PaywallViewState) {
        if let banner = state.contextBanner, !banner.isEmpty {
            contextLabel.text = banner
            contextCard.isHidden = false
        } else {
            contextCard.isHidden = true
        }

        if state.benefits != lastBenefits {
            lastBenefits = state.benefits
            rebuildBenefits(state.benefits)
        }

        rebuildContent(state.content, isBusy: state.isBusy)

        if let notice = state.statusNotice {
            switch notice {
            case .info(let text):
                noticeCard.applyCardSurface(
                    radius: Design.Radius.control,
                    background: Design.Color.statusFill(Design.Color.success),
                    borderColor: Design.Color.success.withAlphaComponent(0.4),
                    borderWidth: 1
                )
                noticeLabel.textColor = Design.Color.textPrimary
                noticeLabel.text = text
            case .error(let text):
                noticeCard.applyCardSurface(
                    radius: Design.Radius.control,
                    background: Design.Color.statusFill(Design.Color.error),
                    borderColor: Design.Color.error.withAlphaComponent(0.4),
                    borderWidth: 1
                )
                noticeLabel.textColor = Design.Color.error
                noticeLabel.text = text
            }
            noticeCard.isHidden = false
            if notice != lastNotice {
                let spoken: String
                switch notice {
                case .info(let text), .error(let text): spoken = text
                }
                UIAccessibility.post(notification: .announcement, argument: spoken)
            }
        } else {
            noticeCard.isHidden = true
        }
        lastNotice = state.statusNotice

        if let ctaTitle = state.primaryButtonTitle {
            var config = Design.Button.primary(title: ctaTitle, traits: traitCollection)
            config.showsActivityIndicator = state.isBusy
            primaryButton.configuration = config
            primaryButton.isEnabled = state.isPrimaryButtonEnabled
            primaryButton.isHidden = false
        } else {
            primaryButton.isHidden = true
        }

        manageButton.isHidden = !state.showManageSubscriptionButton
        restoreButton.isHidden = !state.showRestoreButton
        restoreButton.isEnabled = !state.isBusy
    }

    private func rebuildBenefits(_ benefits: [PaywallBenefit]) {
        benefitsStack.arrangedSubviews.forEach {
            benefitsStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        for benefit in benefits {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = Design.Spacing.m
            row.alignment = .top
            row.isAccessibilityElement = true
            row.accessibilityLabel = "\(benefit.title). \(benefit.detail)"

            let iconContainer = UIView()
            iconContainer.translatesAutoresizingMaskIntoConstraints = false
            iconContainer.backgroundColor = Design.Color.surfaceTint
            iconContainer.layer.cornerRadius = Design.Radius.badge
            iconContainer.layer.cornerCurve = .continuous

            let iconView = UIImageView(image: UIImage(systemName: benefit.iconName))
            iconView.translatesAutoresizingMaskIntoConstraints = false
            iconView.tintColor = Design.Color.accent
            iconView.contentMode = .scaleAspectFit
            iconView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
            iconContainer.addSubview(iconView)

            NSLayoutConstraint.activate([
                iconContainer.widthAnchor.constraint(equalToConstant: 34),
                iconContainer.heightAnchor.constraint(equalToConstant: 34),
                iconView.centerXAnchor.constraint(equalTo: iconContainer.centerXAnchor),
                iconView.centerYAnchor.constraint(equalTo: iconContainer.centerYAnchor)
            ])

            let textStack = UIStackView()
            textStack.axis = .vertical
            textStack.spacing = 2

            let titleLabel = UILabel()
            titleLabel.apply(.title)
            titleLabel.text = benefit.title

            let detailLabel = UILabel()
            detailLabel.apply(.metadata)
            detailLabel.text = benefit.detail

            textStack.addArrangedSubview(titleLabel)
            textStack.addArrangedSubview(detailLabel)

            row.addArrangedSubview(iconContainer)
            row.addArrangedSubview(textStack)
            benefitsStack.addArrangedSubview(row)
        }
    }

    private func rebuildContent(_ content: PaywallContentState, isBusy: Bool) {
        stateContainer.arrangedSubviews.forEach {
            stateContainer.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        switch content {
        case .loading:
            let card = makeStatusCard(
                symbol: nil,
                symbolColor: Design.Color.accent,
                title: NSLocalizedString("Loading subscription plans…", comment: "Paywall loading products state"),
                detail: nil,
                showSpinner: true,
                actionTitle: nil,
                actionSelector: nil,
                identifier: "paywall_loading"
            )
            stateContainer.addArrangedSubview(card)

        case .plans(let plans):
            for plan in plans {
                let card = PaywallPlanCardView(plan: plan, isEnabled: !isBusy) { [weak self] in
                    self?.presenter.selectPlan(plan.id)
                }
                stateContainer.addArrangedSubview(card)
            }

        case .comingSoon:
            let card = makeStatusCard(
                symbol: "sparkles",
                symbolColor: Design.Color.accent,
                title: NSLocalizedString("Kiokoto Pro is coming soon", comment: "Paywall state when StoreKit returns no products yet"),
                detail: NSLocalizedString("Subscription plans are being prepared on the App Store. FSRS flashcard reviews and basic dictionary search remain free.", comment: "Paywall coming soon explanation"),
                showSpinner: false,
                actionTitle: NSLocalizedString("Check again", comment: "Retry loading StoreKit products"),
                actionSelector: #selector(handleRetry),
                identifier: "paywall_coming_soon"
            )
            stateContainer.addArrangedSubview(card)

        case .failed(let message):
            let card = makeStatusCard(
                symbol: "exclamationmark.triangle",
                symbolColor: Design.Color.warning,
                title: NSLocalizedString("Unable to load plans", comment: "Paywall load failure title"),
                detail: message,
                showSpinner: false,
                actionTitle: NSLocalizedString("Retry", comment: ""),
                actionSelector: #selector(handleRetry),
                identifier: "paywall_error"
            )
            stateContainer.addArrangedSubview(card)

        case .activePro(let planName, let expirationText):
            let detailParts = [planName, expirationText].compactMap { $0 }.filter { !$0.isEmpty }
            let detail = detailParts.isEmpty
                ? NSLocalizedString("All Kiokoto Pro features are unlocked on this device.", comment: "Active Pro fallback description")
                : detailParts.joined(separator: "\n")
            let card = makeStatusCard(
                symbol: "checkmark.seal.fill",
                symbolColor: Design.Color.success,
                title: NSLocalizedString("Kiokoto Pro is active", comment: "Paywall active subscription title"),
                detail: detail,
                showSpinner: false,
                actionTitle: nil,
                actionSelector: nil,
                identifier: "paywall_active_pro"
            )
            stateContainer.addArrangedSubview(card)
        }
    }

    private func makeStatusCard(symbol: String?,
                                symbolColor: UIColor,
                                title: String,
                                detail: String?,
                                showSpinner: Bool,
                                actionTitle: String?,
                                actionSelector: Selector?,
                                identifier: String) -> UIView {
        let card = UIView()
        card.applyCardSurface()
        card.accessibilityIdentifier = identifier

        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = Design.Spacing.s
        stack.alignment = .center
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: Design.Spacing.xl),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: Design.Spacing.l),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -Design.Spacing.l),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -Design.Spacing.xl)
        ])

        if showSpinner {
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.startAnimating()
            stack.addArrangedSubview(spinner)
        } else if let symbol {
            let imageView = UIImageView(image: UIImage(systemName: symbol))
            imageView.tintColor = symbolColor
            imageView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 28, weight: .semibold)
            stack.addArrangedSubview(imageView)
        }

        let titleLabel = UILabel()
        titleLabel.apply(.title)
        titleLabel.textAlignment = .center
        titleLabel.text = title
        stack.addArrangedSubview(titleLabel)

        if let detail, !detail.isEmpty {
            let detailLabel = UILabel()
            detailLabel.apply(.metadata)
            detailLabel.textAlignment = .center
            detailLabel.text = detail
            stack.addArrangedSubview(detailLabel)
        }

        if let actionTitle, let actionSelector {
            let button = UIButton(type: .system)
            button.configuration = Design.Button.secondary(title: actionTitle, traits: traitCollection)
            button.enableAdaptiveCornerStyle()
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
            button.addTarget(self, action: actionSelector, for: .touchUpInside)
            stack.addArrangedSubview(button)
        }

        return card
    }

    @objc private func handleClose() { presenter.tapClose() }
    @objc private func handlePrimaryAction() { presenter.tapPrimaryAction() }
    @objc private func handleRestore() { presenter.tapRestorePurchases() }
    @objc private func handleRetry() { presenter.tapRetry() }
    @objc private func handleManageSubscriptions() { presenter.tapManageSubscriptions() }
    @objc private func handleTerms() { presenter.tapTermsOfService() }
    @objc private func handlePrivacy() { presenter.tapPrivacyPolicy() }
}

// MARK: - Plan Card

private final class PaywallPlanCardView: UIControl {
    private let onSelect: () -> Void

    init(plan: PaywallPlanDisplay, isEnabled: Bool, onSelect: @escaping () -> Void) {
        self.onSelect = onSelect
        super.init(frame: .zero)
        self.isEnabled = isEnabled
        self.isSelected = plan.isSelected
        setupUI(plan: plan)
        addTarget(self, action: #selector(handleTap), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI(plan: PaywallPlanDisplay) {
        let borderColor: UIColor = plan.isSelected ? Design.Color.accent : Design.Color.border
        let borderWidth: CGFloat = plan.isSelected ? 2 : 1
        let background: UIColor = plan.isSelected ? Design.Color.surfaceElevated : Design.Color.surface

        applyCardSurface(
            radius: Design.Radius.card,
            background: background,
            borderColor: borderColor,
            borderWidth: borderWidth
        )

        let outer = UIStackView()
        outer.translatesAutoresizingMaskIntoConstraints = false
        outer.axis = .vertical
        outer.spacing = Design.Spacing.s
        outer.isUserInteractionEnabled = false
        addSubview(outer)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: 68),
            outer.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.l),
            outer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.l),
            outer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.l),
            outer.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.l)
        ])

        if let badgeText = plan.savingsBadgeText {
            let badgeWrap = UIStackView()
            badgeWrap.axis = .horizontal
            badgeWrap.alignment = .leading

            let pill = UIView()
            pill.backgroundColor = Design.Color.accent
            pill.layer.cornerRadius = Design.Radius.badge
            pill.layer.cornerCurve = .continuous

            let badgeLabel = UILabel()
            badgeLabel.translatesAutoresizingMaskIntoConstraints = false
            badgeLabel.apply(.eyebrow)
            badgeLabel.textColor = Design.Color.onAccent
            badgeLabel.text = badgeText
            pill.addSubview(badgeLabel)
            NSLayoutConstraint.activate([
                badgeLabel.topAnchor.constraint(equalTo: pill.topAnchor, constant: 4),
                badgeLabel.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: Design.Spacing.s),
                badgeLabel.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -Design.Spacing.s),
                badgeLabel.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -4)
            ])

            badgeWrap.addArrangedSubview(pill)
            badgeWrap.addArrangedSubview(UIView())
            outer.addArrangedSubview(badgeWrap)
        }

        let mainRow = UIStackView()
        mainRow.axis = .horizontal
        mainRow.spacing = Design.Spacing.m
        mainRow.alignment = .center

        let radioIcon = UIImageView(image: UIImage(systemName: plan.isSelected ? "checkmark.circle.fill" : "circle"))
        radioIcon.tintColor = plan.isSelected ? Design.Color.accent : Design.Color.textSecondary
        radioIcon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold)
        radioIcon.setContentHuggingPriority(.required, for: .horizontal)
        radioIcon.setContentCompressionResistancePriority(.required, for: .horizontal)

        let leftStack = UIStackView()
        leftStack.axis = .vertical
        leftStack.spacing = 2

        let titleLabel = UILabel()
        titleLabel.apply(.title)
        titleLabel.text = plan.title
        leftStack.addArrangedSubview(titleLabel)

        if let trial = plan.trialBadgeText {
            let trialLabel = UILabel()
            trialLabel.apply(.metadata)
            trialLabel.textColor = Design.Color.success
            trialLabel.text = trial
            leftStack.addArrangedSubview(trialLabel)
        }

        let priceStack = UIStackView()
        priceStack.axis = .vertical
        priceStack.alignment = .trailing
        priceStack.spacing = 2
        priceStack.setContentHuggingPriority(.required, for: .horizontal)
        priceStack.setContentCompressionResistancePriority(.required, for: .horizontal)

        let priceLabel = UILabel()
        priceLabel.apply(.title)
        priceLabel.text = plan.priceText
        priceLabel.textAlignment = .right

        let periodLabel = UILabel()
        periodLabel.apply(.metadata)
        periodLabel.text = plan.periodText
        periodLabel.textAlignment = .right

        priceStack.addArrangedSubview(priceLabel)
        priceStack.addArrangedSubview(periodLabel)

        mainRow.addArrangedSubview(radioIcon)
        mainRow.addArrangedSubview(leftStack)
        mainRow.addArrangedSubview(priceStack)
        outer.addArrangedSubview(mainRow)

        isAccessibilityElement = true
        accessibilityIdentifier = plan.id == .yearly ? "paywall_plan_yearly" : "paywall_plan_monthly"
        var spokenParts = [plan.title, plan.priceText, plan.periodText]
        if let badge = plan.savingsBadgeText { spokenParts.append(badge) }
        if let trial = plan.trialBadgeText { spokenParts.append(trial) }
        accessibilityLabel = spokenParts.joined(separator: ", ")
        accessibilityTraits = plan.isSelected ? [.button, .selected] : [.button]
    }

    override var isHighlighted: Bool {
        didSet {
            let targetAlpha: CGFloat = isHighlighted ? 0.78 : 1.0
            if UIAccessibility.isReduceMotionEnabled {
                alpha = targetAlpha
            } else {
                UIView.animate(withDuration: 0.14) { self.alpha = targetAlpha }
            }
        }
    }

    @objc private func handleTap() {
        onSelect()
    }
}
