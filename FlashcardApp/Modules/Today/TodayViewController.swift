import UIKit

/// The review hero, daily goal and slim Day Journey rail stay above optional rows from saved study data.
final class TodayViewController: BaseViewController, TodayViewInterface {
    var presenter: TodayPresenterInterface!

    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let focusHeroView = TodayFocusHeroView()
    private let dailyGoalView = TodayDailyGoalView()
    private let dayLineView = TodayDayLineView(style: .slim)
    private let featuredWordView = TodaySupplementRow(identifier: "today_featured_word", titleRole: .headword)
    private let weekView = TodayWeekView()
    private let resumeView = TodaySupplementRow(identifier: "today_resume_card", titleRole: .title)
    private let failureView = TodayFailureView()
    private let toast = NoticeToastView()
    private var refreshObservers: [NSObjectProtocol] = []
    private var businessDayTimer: Timer?
    private var adBanner: AdsBannerView?

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        presenter.viewWillAppear()
        observeRefreshes()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        presenter.viewWillDisappear()
        refreshObservers.forEach(NotificationCenter.default.removeObserver)
        refreshObservers = []
        businessDayTimer?.invalidate()
        businessDayTimer = nil
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        AdsService.shared.prepare(from: self)
        adBanner?.refresh()
    }

    /// What is due and what was saved "today" change while the screen stays open: coming back to the app, a new day, a change of
    /// time or time zone. Refresh then, not only when the screen next appears.
    private func observeRefreshes() {
        guard refreshObservers.isEmpty else { return }
        let names: [Notification.Name] = [UIApplication.willEnterForegroundNotification, .NSCalendarDayChanged,
                                          UIApplication.significantTimeChangeNotification, NSNotification.Name.NSSystemTimeZoneDidChange,
                                          SyncCoordinator.didSyncNotification]
        refreshObservers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.presenter.refresh()
                self?.scheduleBusinessDayRefresh()
            }
        }
        scheduleBusinessDayRefresh()
    }

    private func scheduleBusinessDayRefresh() {
        businessDayTimer?.invalidate()
        let nextBoundary = TodayBusinessDay.range(containing: Date(), calendar: .autoupdatingCurrent).upperBound
        let timer = Timer(fire: nextBoundary, interval: 0, repeats: false) { [weak self] _ in
            guard let self, !self.refreshObservers.isEmpty else { return }
            self.presenter.refresh()
            self.scheduleBusinessDayRefresh()
        }
        RunLoop.main.add(timer, forMode: .common)
        businessDayTimer = timer
    }

    func subscribe() {}

    func setupUI() {
        view.backgroundColor = Design.Color.background
        navigationItem.largeTitleDisplayMode = .never
        title = NSLocalizedString("Today", comment: "Tab and screen title")

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.accessibilityIdentifier = "today_screen"
        stack.axis = .vertical
        stack.spacing = Design.Spacing.s
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        view.addSubview(scrollView)

        [focusHeroView, failureView, dailyGoalView, dayLineView, featuredWordView, weekView, resumeView].forEach {
            $0.isHidden = true
            stack.addArrangedSubview($0)
        }
        stack.setCustomSpacing(Design.Spacing.m, after: dayLineView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: Design.Spacing.s),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -Design.Spacing.s),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: Design.Spacing.gutter),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -Design.Spacing.gutter)
        ])

        let banner = AdsBannerView(owner: self)
        adBanner = banner
        stack.addArrangedSubview(banner)

        focusHeroView.onPrimary = { [weak self] in self?.presenter.focusPrimaryAction() }
        focusHeroView.onSecondary = { [weak self] in self?.presenter.focusSecondaryAction() }
        focusHeroView.onChangeDeck = { [weak self] in self?.presenter.changeDeck() }
        weekView.onOpen = { [weak self] in self?.presenter.openWeeklyProgress() }
        dailyGoalView.onChangeBudget = { [weak self] in self?.presenter.changeBudget() }
        dayLineView.onSelectStation = { [weak self] id in
            self?.presenter.selectDayStation(id)
            self?.presenter.startDayStation(id)
        }
        featuredWordView.addAction(UIAction { [weak self] _ in self?.presenter.openFeaturedCard() }, for: .primaryActionTriggered)
        resumeView.addAction(UIAction { [weak self] _ in self?.presenter.openResume() }, for: .primaryActionTriggered)
        failureView.onRetry = { [weak self] in self?.presenter.retry() }
    }

    // MARK: TodayViewInterface

    private var lastRenderedState: TodayViewState?

    func render(_ state: TodayViewState) {
        let previous = lastRenderedState
        defer { lastRenderedState = state }

        if previous == nil || previous?.phase != state.phase || previous?.failureTitle != state.failureTitle
            || previous?.failureMessage != state.failureMessage || previous?.focusHero != state.focusHero {
            switch state.phase {
            case .failed:
                focusHeroView.isHidden = true
                failureView.isHidden = false
                failureView.configure(title: state.failureTitle ?? "", message: state.failureMessage ?? "")
            case .loaded:
                failureView.isHidden = true
                focusHeroView.isHidden = state.focusHero == nil
                if let focusHero = state.focusHero {
                    focusHeroView.configure(focusHero)
                }
            }
        }

        if previous == nil || previous?.phase != state.phase || previous?.dailyGoal != state.dailyGoal {
            let showGoal = state.phase == .loaded && state.dailyGoal != nil
            dailyGoalView.isHidden = !showGoal
            if let goal = state.dailyGoal, state.phase == .loaded {
                dailyGoalView.configure(goal, animated: previous != nil)
            }
        }

        if previous == nil || previous?.dayJourney != state.dayJourney {
            let hasJourney = state.dayJourney != nil
            dayLineView.isHidden = !hasJourney
            if let journey = state.dayJourney {
                dayLineView.configure(journey)
            }
        }

        if previous?.featuredCard != state.featuredCard {
            featuredWordView.isHidden = state.featuredCard == nil
            if let card = state.featuredCard {
                featuredWordView.configure(heading: NSLocalizedString("Word of the day", comment: "Title of the featured vocabulary card"),
                                           title: card.headword, detail: card.meaning, imageReference: card.card.imageReference)
            } else {
                featuredWordView.clearPicture()
            }
        }

        weekView.isHidden = state.phase != .loaded
        if previous?.weekDots != state.weekDots || previous == nil { weekView.configure(state.weekDots ?? []) }

        if previous?.resumeCard != state.resumeCard {
            resumeView.isHidden = state.resumeCard == nil
            if let resume = state.resumeCard {
                resumeView.configure(heading: resume.eyebrow, title: resume.title, detail: resume.detail)
            }
        }
    }

    func showNotice(_ text: String) {
        toast.show(text, in: view)
    }
}

/// Focused hero block at the top of Today: real due card count + time estimate + one large primary CTA.
final class TodayFocusHeroView: UIView {
    var onPrimary: (() -> Void)?
    var onSecondary: (() -> Void)?
    var onChangeDeck: (() -> Void)?

    private let eyebrowIcon = UIImageView()
    private let eyebrowLabel = UILabel()
    private let headerSpacer = UIView()
    private let deckButton = UIButton(type: .system)
    private let headerRow = UIStackView()
    private let headlineLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let primaryButton = UIButton(type: .system)
    private let secondaryButton = UIButton(type: .system)

    private var currentHero: TodayFocusHero?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Design.Color.hero
        layer.cornerRadius = Design.Radius.panel
        layer.cornerCurve = .continuous
        clipsToBounds = true
        accessibilityIdentifier = "today_focus_hero"

        eyebrowIcon.tintColor = Design.Color.onHero
        eyebrowIcon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .caption1)
        eyebrowIcon.setContentHuggingPriority(.required, for: .horizontal)
        eyebrowIcon.isHidden = true

        eyebrowLabel.apply(.eyebrow)
        eyebrowLabel.textColor = Design.Color.onHeroSecondary
        eyebrowLabel.numberOfLines = 1
        eyebrowLabel.setContentHuggingPriority(.required, for: .horizontal)

        let eyebrowStack = UIStackView(arrangedSubviews: [eyebrowIcon, eyebrowLabel])
        eyebrowStack.alignment = .center
        eyebrowStack.spacing = Design.Spacing.xs

        headerSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        deckButton.accessibilityIdentifier = "today_deck_row"
        deckButton.addAction(UIAction { [weak self] _ in self?.onChangeDeck?() }, for: .primaryActionTriggered)
        deckButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        deckButton.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
        deckButton.isHidden = true

        headerRow.spacing = Design.Spacing.s
        [eyebrowStack, headerSpacer, deckButton].forEach(headerRow.addArrangedSubview)

        headlineLabel.font = Design.TextRole.weighted(.title1, weight: .bold)
        headlineLabel.textColor = Design.Color.onHero
        headlineLabel.numberOfLines = 0
        headlineLabel.adjustsFontForContentSizeCategory = true
        headlineLabel.accessibilityTraits = .header
        headlineLabel.accessibilityIdentifier = "today_focus_headline"

        subtitleLabel.apply(.reading)
        subtitleLabel.textColor = Design.Color.onHeroSecondary
        subtitleLabel.numberOfLines = 0
        subtitleLabel.accessibilityIdentifier = "today_focus_subtitle"

        primaryButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true
        primaryButton.accessibilityIdentifier = "today_primary"
        primaryButton.addAction(UIAction { [weak self] _ in self?.onPrimary?() }, for: .primaryActionTriggered)

        secondaryButton.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
        secondaryButton.accessibilityIdentifier = "today_secondary"
        secondaryButton.addAction(UIAction { [weak self] _ in self?.onSecondary?() }, for: .primaryActionTriggered)
        secondaryButton.isHidden = true

        let content = UIStackView(arrangedSubviews: [headerRow, headlineLabel, subtitleLabel, primaryButton, secondaryButton])
        content.axis = .vertical
        content.spacing = Design.Spacing.s
        content.setCustomSpacing(Design.Spacing.xs, after: primaryButton)
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)

        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.m),
            content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.m),
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.l),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.l)
        ])

        applyContrast()
        updateLayoutForContentSize()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self, UITraitAccessibilityContrast.self, UITraitUserInterfaceStyle.self]) { (view: TodayFocusHeroView, _) in
            view.applyContrast()
            view.updateLayoutForContentSize()
            if let hero = view.currentHero { view.applyButtons(hero) }
        }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func applyContrast() {
        let highContrast = traitCollection.accessibilityContrast == .high || UIAccessibility.isDarkerSystemColorsEnabled
        layer.borderWidth = highContrast ? 1.5 : 0
        layer.borderColor = highContrast ? Design.Color.onHero.withAlphaComponent(0.6).cgColor : nil
    }

    private func updateLayoutForContentSize() {
        let isAX = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        headerRow.axis = isAX ? .vertical : .horizontal
        headerRow.alignment = isAX ? .leading : .center
        headerSpacer.isHidden = isAX
    }

    func configure(_ hero: TodayFocusHero) {
        currentHero = hero
        eyebrowLabel.text = hero.eyebrow
        eyebrowIcon.image = hero.isDoneForToday ? UIImage(systemName: "checkmark.circle.fill") : nil
        eyebrowIcon.isHidden = !hero.isDoneForToday
        headlineLabel.text = hero.headline
        subtitleLabel.text = hero.subtitle
        subtitleLabel.isHidden = (hero.subtitle ?? "").isEmpty

        if let deckName = hero.deckName, !deckName.isEmpty {
            deckButton.isHidden = false
            var cfg = UIButton.Configuration.filled()
            cfg.title = deckName
            cfg.image = UIImage(systemName: "chevron.down")
            cfg.imagePlacement = .trailing
            cfg.imagePadding = Design.Spacing.xs
            cfg.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(textStyle: .caption2, scale: .small)
            cfg.baseBackgroundColor = Design.Color.heroChipFill
            cfg.baseForegroundColor = Design.Color.onHero
            cfg.cornerStyle = Design.Button.cornerStyle(for: traitCollection)
            cfg.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 10)
            cfg.titleLineBreakMode = .byTruncatingTail
            cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
                var attrs = incoming
                attrs.font = Design.TextRole.weighted(.footnote, weight: .semibold)
                return attrs
            }
            deckButton.configuration = cfg
            deckButton.accessibilityLabel = "\(NSLocalizedString("Study deck", comment: "")), \(deckName)"
        } else {
            deckButton.isHidden = true
        }

        applyButtons(hero)
    }

    private func applyButtons(_ hero: TodayFocusHero) {
        var primary = UIButton.Configuration.filled()
        primary.title = hero.primaryCTATitle
        primary.titleAlignment = .center
        primary.cornerStyle = Design.Button.cornerStyle(for: traitCollection)
        primary.buttonSize = .large
        primary.baseBackgroundColor = Design.Color.onHero
        primary.baseForegroundColor = Design.Color.heroDeep
        let symbolName: String
        switch hero.primaryAction {
        case .study, .tryLearning, .resumeReview: symbolName = "play.fill"
        case .createDeck: symbolName = "plus"
        case .chooseDeck, .openLesson, .openLevels: symbolName = "arrow.right"
        }
        primary.image = UIImage(systemName: symbolName)
        primary.imagePlacement = hero.primaryAction == .openLevels || hero.primaryAction == .chooseDeck ? .trailing : .leading
        primary.imagePadding = Design.Spacing.s
        primary.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var attrs = incoming
            attrs.font = Design.TextRole.weighted(.headline, weight: .semibold)
            return attrs
        }
        primaryButton.configuration = primary
        primaryButton.accessibilityLabel = hero.primaryCTATitle

        if let secondaryTitle = hero.secondaryCTATitle {
            secondaryButton.isHidden = false
            var secondary = UIButton.Configuration.plain()
            secondary.title = secondaryTitle
            secondary.baseForegroundColor = Design.Color.onHeroSecondary
            secondary.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12)
            secondary.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
                var attrs = incoming
                attrs.font = Design.TextRole.weighted(.subheadline, weight: .medium)
                return attrs
            }
            secondaryButton.configuration = secondary
            secondaryButton.accessibilityLabel = secondaryTitle
        } else {
            secondaryButton.isHidden = true
        }
    }
}

/// Circular ring for the single daily review goal (`reviewed/target`), adapting to Light/Dark and Reduce Motion.
final class TodayDailyGoalRingView: UIView {
    private let trackLayer = CAShapeLayer()
    private let progressLayer = CAShapeLayer()
    private let countLabel = UILabel()
    private let doneCheck = UIImageView(image: UIImage(systemName: "checkmark"))
    private var isComplete = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        trackLayer.fillColor = UIColor.clear.cgColor
        trackLayer.lineWidth = 5
        trackLayer.lineCap = .round
        progressLayer.fillColor = UIColor.clear.cgColor
        progressLayer.lineWidth = 5
        progressLayer.lineCap = .round
        progressLayer.strokeEnd = 0
        layer.addSublayer(trackLayer)
        layer.addSublayer(progressLayer)

        countLabel.font = UIFontMetrics(forTextStyle: .footnote)
            .scaledFont(for: .monospacedDigitSystemFont(ofSize: 12, weight: .semibold), maximumPointSize: 16)
        countLabel.textColor = Design.Color.textPrimary
        countLabel.adjustsFontForContentSizeCategory = true
        countLabel.numberOfLines = 1
        countLabel.textAlignment = .center
        countLabel.adjustsFontSizeToFitWidth = true
        countLabel.minimumScaleFactor = 0.65
        countLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(countLabel)

        doneCheck.tintColor = Design.Color.success
        doneCheck.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 18, weight: .bold)
        doneCheck.isHidden = true
        doneCheck.translatesAutoresizingMaskIntoConstraints = false
        addSubview(doneCheck)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 56),
            heightAnchor.constraint(equalToConstant: 56),
            countLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            countLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            countLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 6),
            countLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -6),
            doneCheck.centerXAnchor.constraint(equalTo: centerXAnchor),
            doneCheck.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])

        isAccessibilityElement = false
        applyColors()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: TodayDailyGoalRingView, _) in
            view.applyColors()
        }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let radius = max(1, min(bounds.width, bounds.height) / 2 - 4)
        let path = UIBezierPath(arcCenter: center, radius: radius, startAngle: -.pi / 2, endAngle: 1.5 * .pi, clockwise: true).cgPath
        trackLayer.path = path
        progressLayer.path = path
    }

    private func applyColors() {
        trackLayer.strokeColor = Design.Color.surfaceTint.resolvedColor(with: traitCollection).cgColor
        let activeColor = isComplete ? Design.Color.success : Design.Color.accent
        progressLayer.strokeColor = activeColor.resolvedColor(with: traitCollection).cgColor
        doneCheck.tintColor = Design.Color.success
    }

    func configure(reviewed: Int, target: Int, fraction: Double, reached: Bool, animated: Bool) {
        let clamped = CGFloat(min(max(fraction, 0), 1))
        let newlyReached = !isComplete && reached
        isComplete = reached
        countLabel.text = "\(reviewed)/\(target)"
        countLabel.isHidden = reached
        doneCheck.isHidden = !reached
        applyColors()

        let shouldAnimate = animated && !UIAccessibility.isReduceMotionEnabled && window != nil
        if shouldAnimate {
            let animation = CABasicAnimation(keyPath: "strokeEnd")
            animation.fromValue = progressLayer.presentation()?.strokeEnd ?? progressLayer.strokeEnd
            animation.toValue = clamped
            animation.duration = 0.35
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            progressLayer.strokeEnd = clamped
            progressLayer.add(animation, forKey: "stroke")
            if newlyReached {
                doneCheck.transform = CGAffineTransform(scaleX: 0.5, y: 0.5)
                UIView.animate(withDuration: 0.35, delay: 0.05, usingSpringWithDamping: 0.7, initialSpringVelocity: 0.4) {
                    self.doneCheck.transform = .identity
                }
            }
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            progressLayer.strokeEnd = clamped
            CATransaction.commit()
            doneCheck.transform = .identity
        }
    }
}

/// Single daily metric card: circular daily goal ring (reviewed/target) + optional real account streak pill.
final class TodayDailyGoalView: UIView {
    var onChangeBudget: (() -> Void)?

    private let ringView = TodayDailyGoalRingView()
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let goalSummary = UIView()
    private let streakPill = UIView()
    private let flameIcon = UIImageView(image: UIImage(systemName: "flame.fill"))
    private let streakLabel = UILabel()
    private let budgetButton = UIButton(type: .system)
    private let mainRow = UIStackView()
    private let trailingStack = UIStackView()

    private var currentBudgetMinutes = TodayBudget.defaultMinutes

    override init(frame: CGRect) {
        super.init(frame: frame)
        applyCardSurface(radius: Design.Radius.card)
        accessibilityIdentifier = "today_daily_goal"

        titleLabel.apply(.title)
        detailLabel.apply(.metadata)

        let textColumn = UIStackView(arrangedSubviews: [titleLabel, detailLabel])
        textColumn.axis = .vertical
        textColumn.spacing = Design.Spacing.xs

        let leftStack = UIStackView(arrangedSubviews: [ringView, textColumn])
        leftStack.alignment = .center
        leftStack.spacing = Design.Spacing.m
        leftStack.translatesAutoresizingMaskIntoConstraints = false
        goalSummary.addSubview(leftStack)
        NSLayoutConstraint.activate([
            leftStack.topAnchor.constraint(equalTo: goalSummary.topAnchor),
            leftStack.bottomAnchor.constraint(equalTo: goalSummary.bottomAnchor),
            leftStack.leadingAnchor.constraint(equalTo: goalSummary.leadingAnchor),
            leftStack.trailingAnchor.constraint(equalTo: goalSummary.trailingAnchor)
        ])
        goalSummary.isAccessibilityElement = true
        goalSummary.accessibilityIdentifier = "today_progress"

        flameIcon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .footnote, scale: .medium)
        flameIcon.setContentHuggingPriority(.required, for: .horizontal)
        streakLabel.apply(.figure)
        streakLabel.numberOfLines = 1
        streakLabel.setContentHuggingPriority(.required, for: .horizontal)
        streakLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let streakContent = UIStackView(arrangedSubviews: [flameIcon, streakLabel])
        streakContent.alignment = .center
        streakContent.spacing = Design.Spacing.xs
        streakContent.translatesAutoresizingMaskIntoConstraints = false
        streakPill.layer.cornerRadius = Design.Radius.chip
        streakPill.layer.cornerCurve = .continuous
        streakPill.addSubview(streakContent)
        NSLayoutConstraint.activate([
            streakContent.topAnchor.constraint(equalTo: streakPill.topAnchor, constant: 6),
            streakContent.bottomAnchor.constraint(equalTo: streakPill.bottomAnchor, constant: -6),
            streakContent.leadingAnchor.constraint(equalTo: streakPill.leadingAnchor, constant: 10),
            streakContent.trailingAnchor.constraint(equalTo: streakPill.trailingAnchor, constant: -10)
        ])
        streakPill.isAccessibilityElement = true
        streakPill.accessibilityIdentifier = "today_account_streak"
        streakPill.isHidden = true

        budgetButton.accessibilityIdentifier = "today_time_row"
        budgetButton.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
        budgetButton.setContentHuggingPriority(.required, for: .horizontal)
        budgetButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        budgetButton.addAction(UIAction { [weak self] _ in self?.onChangeBudget?() }, for: .primaryActionTriggered)

        trailingStack.axis = .vertical
        trailingStack.alignment = .trailing
        trailingStack.spacing = Design.Spacing.xs
        [streakPill, budgetButton].forEach(trailingStack.addArrangedSubview)

        mainRow.spacing = Design.Spacing.m
        [goalSummary, trailingStack].forEach(mainRow.addArrangedSubview)
        mainRow.translatesAutoresizingMaskIntoConstraints = false
        addSubview(mainRow)
        NSLayoutConstraint.activate([
            mainRow.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.m),
            mainRow.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.m),
            mainRow.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.l),
            mainRow.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.l)
        ])

        updateLayoutForContentSize()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: TodayDailyGoalView, _) in
            view.updateLayoutForContentSize()
            view.updateBudgetButton()
        }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func updateLayoutForContentSize() {
        let isAX = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        mainRow.axis = isAX ? .vertical : .horizontal
        mainRow.alignment = isAX ? .leading : .center
        trailingStack.axis = isAX ? .horizontal : .vertical
        trailingStack.alignment = isAX ? .center : .trailing
    }

    private func updateBudgetButton() {
        let minutesTitle = String(format: NSLocalizedString("%lld minutes", comment: ""), locale: AppLanguage.current.locale, currentBudgetMinutes)
        var cfg = UIButton.Configuration.tinted()
        cfg.title = minutesTitle
        cfg.baseForegroundColor = Design.Color.accent
        cfg.baseBackgroundColor = Design.Color.surfaceTint
        cfg.cornerStyle = Design.Button.cornerStyle(for: traitCollection)
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)
        cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var attrs = incoming
            attrs.font = Design.TextRole.weighted(.footnote, weight: .semibold)
            return attrs
        }
        budgetButton.configuration = cfg
        budgetButton.accessibilityLabel = "\(NSLocalizedString("Session length", comment: "")), \(minutesTitle)"
    }

    func configure(_ goal: TodayDailyGoal, animated: Bool) {
        currentBudgetMinutes = goal.budgetMinutes
        titleLabel.text = goal.title
        detailLabel.text = goal.detail
        ringView.configure(reviewed: goal.reviewedToday, target: goal.targetCards, fraction: goal.fraction, reached: goal.isReached, animated: animated)
        goalSummary.accessibilityLabel = "\(goal.title). \(goal.detail)"
        updateBudgetButton()

        if let badgeText = goal.streakBadgeText, goal.streakDays != nil {
            streakPill.isHidden = false
            let tint = goal.streakCountsToday ? Design.Color.success : Design.Color.warning
            flameIcon.tintColor = tint
            streakLabel.text = badgeText
            streakLabel.textColor = tint
            streakPill.backgroundColor = Design.Color.statusFill(tint)
            streakPill.accessibilityLabel = [badgeText, goal.streakStatusText].compactMap { $0 }.joined(separator: ". ")
        } else {
            streakPill.isHidden = true
        }
    }
}

/// Compact deck controls below the daily content. Kept for compatibility with tests and non-Today references.
final class TodayDeckControlsView: UIView {
    var onPrimary: (() -> Void)?
    var onChangeDeck: (() -> Void)?
    var onChangeBudget: (() -> Void)?

    private let titleControl = UIControl()
    private let titleLabel = UILabel()
    private let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
    private let playButton = UIButton(configuration: .tinted())
    private let figureLabel = UILabel()
    private let captionLabel = UILabel()
    private let figureSpacer = UIView()
    private let figureRow = UIStackView()
    private let button = UIButton(configuration: .tinted())
    private let sessionButton = UIButton(configuration: .tinted())
    private var buttonTitle = ""
    private var sessionTitle = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        applyCardSurface(radius: Design.Radius.card)
        titleLabel.apply(.headword)
        titleLabel.textColor = Design.Color.textPrimary
        titleLabel.accessibilityTraits = .header
        titleLabel.accessibilityIdentifier = "today_hero_title"
        chevron.tintColor = Design.Color.textSecondary
        chevron.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .footnote)
        chevron.setContentHuggingPriority(.required, for: .horizontal)

        // A plain UIControl sends touchUpInside (only a UIButton maps its tap to primaryActionTriggered).
        titleControl.accessibilityIdentifier = "today_deck_row"
        titleControl.addAction(UIAction { [weak self] _ in self?.onChangeDeck?() }, for: .touchUpInside)
        let titleRow = UIStackView(arrangedSubviews: [titleLabel, chevron])
        titleRow.alignment = .center
        titleRow.spacing = Design.Spacing.xs
        titleRow.isUserInteractionEnabled = false
        titleRow.translatesAutoresizingMaskIntoConstraints = false
        titleControl.addSubview(titleRow)
        NSLayoutConstraint.activate([
            titleControl.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum),
            titleRow.topAnchor.constraint(greaterThanOrEqualTo: titleControl.topAnchor),
            titleRow.bottomAnchor.constraint(lessThanOrEqualTo: titleControl.bottomAnchor),
            titleRow.centerYAnchor.constraint(equalTo: titleControl.centerYAnchor),
            titleRow.leadingAnchor.constraint(equalTo: titleControl.leadingAnchor),
            titleRow.trailingAnchor.constraint(equalTo: titleControl.trailingAnchor)
        ])

        playButton.configuration?.image = UIImage(systemName: "play.fill")
        playButton.accessibilityIdentifier = "today_primary"
        playButton.addAction(UIAction { [weak self] _ in self?.onPrimary?() }, for: .primaryActionTriggered)
        playButton.setContentHuggingPriority(.required, for: .horizontal)
        NSLayoutConstraint.activate([
            playButton.widthAnchor.constraint(equalToConstant: 44),
            playButton.heightAnchor.constraint(equalToConstant: 44)
        ])

        figureLabel.apply(.meaning)
        figureLabel.numberOfLines = 1
        figureLabel.adjustsFontSizeToFitWidth = true
        figureLabel.minimumScaleFactor = 0.5
        figureLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        figureLabel.accessibilityIdentifier = "today_figure"
        captionLabel.apply(.meaning)
        captionLabel.textColor = Design.Color.textSecondary
        figureRow.alignment = .lastBaseline
        figureRow.spacing = Design.Spacing.m
        // The session length sits on the figure's row, at its trailing edge: one line instead of a row of its own.
        figureSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        sessionButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        [figureLabel, captionLabel, figureSpacer, sessionButton].forEach(figureRow.addArrangedSubview)

        button.accessibilityIdentifier = "today_primary"
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        button.addAction(UIAction { [weak self] _ in self?.onPrimary?() }, for: .primaryActionTriggered)
        sessionButton.accessibilityIdentifier = "today_time_row"
        sessionButton.addAction(UIAction { [weak self] _ in self?.onChangeBudget?() }, for: .primaryActionTriggered)
        sessionButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        sessionButton.setContentHuggingPriority(.required, for: .horizontal)

        let header = UIStackView(arrangedSubviews: [titleControl, playButton])
        header.alignment = .center
        header.spacing = Design.Spacing.m

        let stack = UIStackView(arrangedSubviews: [header, figureRow, button])
        stack.axis = .vertical
        stack.spacing = Design.Spacing.s
        stack.setCustomSpacing(Design.Spacing.xs, after: figureRow)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.m),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.m),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.l),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.l)
        ])
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: TodayDeckControlsView, _) in
            view.updateFigureAxis()
            view.updateButton()
            view.updateSessionButton()
        }
        updateFigureAxis()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Number above its caption at accessibility sizes, so neither is squeezed.
    private func updateFigureAxis() {
        figureRow.axis = traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? .vertical : .horizontal
        figureRow.alignment = figureRow.axis == .vertical ? .leading : .lastBaseline
        figureSpacer.isHidden = figureRow.axis == .vertical
    }

    private func updateButton() {
        button.configuration?.title = buttonTitle
    }

    private func updateSessionButton() {
        sessionButton.configuration?.title = sessionTitle
    }

    func configure(_ hero: TodayHero, rows: TodayRows?) {
        let deckState = rows != nil
        titleLabel.text = hero.title
        // Only a deck can be changed from its title: without one the title is plain text, read on its own.
        titleControl.isUserInteractionEnabled = deckState
        titleControl.isAccessibilityElement = deckState
        titleControl.accessibilityTraits = deckState ? .button : []
        titleControl.accessibilityLabel = deckState ? "\(NSLocalizedString("Study deck", comment: "")), \(hero.title)" : nil
        titleLabel.isAccessibilityElement = !deckState
        chevron.isHidden = !deckState
        figureLabel.text = hero.figure
        captionLabel.text = hero.caption
        figureLabel.isHidden = hero.figure == nil
        captionLabel.isHidden = hero.caption == nil
        // The row stays for the session length even when there is no count to show (nothing due, done for today).
        figureRow.isHidden = hero.figure == nil && rows == nil
        playButton.isHidden = !deckState
        playButton.accessibilityLabel = hero.ctaTitle
        button.isHidden = deckState
        buttonTitle = hero.ctaTitle
        updateButton()

        sessionButton.isHidden = rows == nil
        if let rows {
            sessionTitle = rows.sessionLength
            updateSessionButton()
            sessionButton.accessibilityLabel = "\(NSLocalizedString("Session length", comment: "")), \(rows.sessionLength)"
        }

        // VoiceOver reads the number with its caption as one thing.
        figureLabel.accessibilityLabel = [hero.figure, hero.caption].compactMap { $0 }.joined(separator: " ")
        captionLabel.isAccessibilityElement = false
        let figure: [UIView] = hero.figure == nil ? [] : [figureLabel]
        if deckState {
            accessibilityElements = [titleControl] + figure + [playButton, sessionButton]
        } else {
            accessibilityElements = [titleLabel] + figure + [button]
        }
    }
}

/// A row that opens something: a title, an optional value, and a chevron.
final class TodayRowView: UIControl {
    private let titleLabel = UILabel()
    private let valueLabel = UILabel()
    private let textStack = UIStackView()
    private let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
    private let separator = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        titleLabel.apply(.meaning)
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        valueLabel.apply(.reading)
        valueLabel.isUserInteractionEnabled = false
        chevron.tintColor = Design.Color.textSecondary
        chevron.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .footnote)
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        separator.backgroundColor = Design.Color.separator

        [titleLabel, valueLabel].forEach(textStack.addArrangedSubview)
        textStack.spacing = Design.Spacing.xs
        textStack.isUserInteractionEnabled = false

        let row = UIStackView(arrangedSubviews: [textStack, chevron])
        row.alignment = .center
        row.spacing = Design.Spacing.s
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        separator.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        addSubview(separator)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum),
            row.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.m),
            row.bottomAnchor.constraint(equalTo: separator.topAnchor, constant: -Design.Spacing.m),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            separator.leadingAnchor.constraint(equalTo: leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: trailingAnchor),
            separator.bottomAnchor.constraint(equalTo: bottomAnchor),
            separator.heightAnchor.constraint(equalToConstant: 0.5)
        ])
        isAccessibilityElement = true
        accessibilityTraits = .button
        updateAxis()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: TodayRowView, _) in
            view.updateAxis()
        }
    }

    private func updateAxis() {
        let isAX = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        textStack.axis = isAX ? .vertical : .horizontal
        textStack.alignment = isAX ? .leading : .center
        valueLabel.textAlignment = isAX ? .left : .right
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isHighlighted: Bool {
        didSet { backgroundColor = isHighlighted ? Design.Color.highlight : .clear }
    }

    func configure(title: String, value: String?) {
        titleLabel.text = title
        valueLabel.text = value
        valueLabel.isHidden = value == nil
        accessibilityLabel = [title, value].compactMap { $0 }.joined(separator: ", ")
    }
}

/// Shown instead of the hero when the saved progress cannot be read.
final class TodayFailureView: UIView {
    var onRetry: (() -> Void)? {
        get { panel.onPrimary }
        set { panel.onPrimary = newValue }
    }

    private let panel = InlineErrorPanel(configuration: .init(
        symbol: "exclamationmark.triangle",
        symbolTint: Design.Color.warning,
        primaryTitle: NSLocalizedString("Try again", comment: ""),
        primaryIdentifier: "today_retry",
        primaryHeight: nil,
        secondaryTitle: nil,
        secondaryTint: nil,
        secondaryIdentifier: nil,
        messageIdentifier: nil,
        messageColor: Design.Color.textSecondary,
        detailText: nil,
        cardSurface: true
    ))

    override init(frame: CGRect) {
        super.init(frame: frame)
        fill(with: panel)
        isHidden = true
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(title: String, message: String) {
        panel.update(title: title, message: message)
    }
}
