import UIKit

final class OnboardingViewController: BaseViewController {
    var presenter: OnboardingPresenterInterface!

    // MARK: - Top Bar

    private let topBar = UIView()
    private let backButton = UIButton(type: .system)
    private let progressContainer = UIView()
    private let progressStack = UIStackView()
    private var progressSegments: [UIView] = []
    private let skipButton = UIButton(type: .system)

    // MARK: - Content

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let stepEyebrowLabel = UILabel()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let stepBodyContainer = UIView()
    private let stepBodyStack = UIStackView()

    // MARK: - Bottom Bar

    private let bottomBar = UIView()
    private let bottomSeparator = UIView()
    private let bottomStack = UIStackView()
    private let primaryButton = UIButton(type: .system)
    private let secondaryButton = UIButton(type: .system)

    // MARK: - Cached State

    private var lastRenderedStep: OnboardingStep?
    private var currentState: OnboardingViewState?
    private var minutesRowStack: UIStackView?
    private var quickHoursStack: UIStackView?

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        registerTraitObservers()
        presenter.viewDidLoad()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: false)
    }

    // MARK: - Setup

    func setupUI() {
        view.backgroundColor = Design.Color.background

        setupTopBar()
        setupScrollArea()
        setupBottomBar()
        activateLayout()
    }

    func subscribe() {}

    private func setupTopBar() {
        topBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topBar)

        var backConfig = UIButton.Configuration.plain()
        backConfig.image = UIImage(systemName: "chevron.backward",
                                   withConfiguration: UIImage.SymbolConfiguration(weight: .semibold))
        backConfig.baseForegroundColor = Design.Color.textPrimary
        backConfig.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10)
        backButton.configuration = backConfig
        backButton.accessibilityLabel = NSLocalizedString("Previous step", comment: "Onboarding back button")
        backButton.accessibilityIdentifier = "onboarding_back_button"
        backButton.translatesAutoresizingMaskIntoConstraints = false
        backButton.addAction(UIAction { [weak self] _ in
            self?.presenter.goBack()
        }, for: .touchUpInside)

        progressContainer.isAccessibilityElement = true
        progressContainer.accessibilityTraits = .updatesFrequently
        progressContainer.accessibilityIdentifier = "onboarding_progress"
        progressContainer.translatesAutoresizingMaskIntoConstraints = false

        progressStack.axis = .horizontal
        progressStack.spacing = Design.Spacing.xs + 2
        progressStack.distribution = .fillEqually
        progressStack.alignment = .center
        progressStack.accessibilityElementsHidden = true
        progressStack.translatesAutoresizingMaskIntoConstraints = false
        progressContainer.addSubview(progressStack)
        NSLayoutConstraint.activate([
            progressStack.topAnchor.constraint(equalTo: progressContainer.topAnchor),
            progressStack.leadingAnchor.constraint(equalTo: progressContainer.leadingAnchor),
            progressStack.trailingAnchor.constraint(equalTo: progressContainer.trailingAnchor),
            progressStack.bottomAnchor.constraint(equalTo: progressContainer.bottomAnchor)
        ])

        progressSegments = OnboardingStep.allCases.map { _ in
            let segment = UIView()
            segment.layer.cornerRadius = 3
            segment.layer.cornerCurve = .continuous
            segment.backgroundColor = Design.Color.surfaceTint
            segment.translatesAutoresizingMaskIntoConstraints = false
            segment.heightAnchor.constraint(equalToConstant: 6).isActive = true
            return segment
        }
        progressSegments.forEach(progressStack.addArrangedSubview)

        var skipConfig = UIButton.Configuration.plain()
        skipConfig.title = NSLocalizedString("Skip", comment: "Onboarding skip button")
        skipConfig.baseForegroundColor = Design.Color.textPrimary
        skipConfig.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 4)
        skipButton.configuration = skipConfig
        skipButton.titleLabel?.adjustsFontForContentSizeCategory = true
        skipButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        skipButton.setContentCompressionResistancePriority(.required, for: .vertical)
        skipButton.accessibilityIdentifier = "onboarding_skip_button"
        skipButton.accessibilityHint = NSLocalizedString("Skip setup and open the app", comment: "VoiceOver hint for onboarding skip button")
        skipButton.translatesAutoresizingMaskIntoConstraints = false
        skipButton.addAction(UIAction { [weak self] _ in
            self?.presenter.skip()
        }, for: .touchUpInside)

        topBar.addSubview(backButton)
        topBar.addSubview(progressContainer)
        topBar.addSubview(skipButton)
    }

    private func setupScrollArea() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = true
        scrollView.showsVerticalScrollIndicator = false
        scrollView.keyboardDismissMode = .onDrag
        scrollView.accessibilityIdentifier = "onboarding_scroll_view"
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = Design.Spacing.l
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        let headerStack = UIStackView()
        headerStack.axis = .vertical
        headerStack.spacing = Design.Spacing.s

        stepEyebrowLabel.apply(.eyebrow)
        stepEyebrowLabel.textColor = Design.Color.accent
        stepEyebrowLabel.accessibilityIdentifier = "onboarding_step_eyebrow"

        titleLabel.apply(.display)
        titleLabel.accessibilityTraits.insert(.header)
        titleLabel.accessibilityIdentifier = "onboarding_title"

        subtitleLabel.apply(.meaning)
        subtitleLabel.textColor = Design.Color.textSecondary
        subtitleLabel.accessibilityIdentifier = "onboarding_subtitle"

        [stepEyebrowLabel, titleLabel, subtitleLabel].forEach(headerStack.addArrangedSubview)

        stepBodyContainer.translatesAutoresizingMaskIntoConstraints = false
        stepBodyStack.axis = .vertical
        stepBodyStack.spacing = Design.Spacing.m
        stepBodyStack.translatesAutoresizingMaskIntoConstraints = false
        stepBodyContainer.addSubview(stepBodyStack)

        NSLayoutConstraint.activate([
            stepBodyStack.topAnchor.constraint(equalTo: stepBodyContainer.topAnchor),
            stepBodyStack.leadingAnchor.constraint(equalTo: stepBodyContainer.leadingAnchor),
            stepBodyStack.trailingAnchor.constraint(equalTo: stepBodyContainer.trailingAnchor),
            stepBodyStack.bottomAnchor.constraint(equalTo: stepBodyContainer.bottomAnchor)
        ])

        contentStack.addArrangedSubview(headerStack)
        contentStack.addArrangedSubview(stepBodyContainer)
    }

    private func setupBottomBar() {
        bottomBar.backgroundColor = Design.Color.background
        bottomBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bottomBar)

        bottomSeparator.backgroundColor = Design.Color.separator.withAlphaComponent(0.4)
        bottomSeparator.translatesAutoresizingMaskIntoConstraints = false
        bottomBar.addSubview(bottomSeparator)

        bottomStack.axis = .vertical
        bottomStack.spacing = Design.Spacing.s
        bottomStack.translatesAutoresizingMaskIntoConstraints = false
        bottomBar.addSubview(bottomStack)

        primaryButton.configuration = Design.Button.primary(
            title: NSLocalizedString("Continue", comment: "Onboarding primary continue button"),
            traits: traitCollection
        )
        primaryButton.enableAdaptiveCornerStyle()
        primaryButton.accessibilityIdentifier = "onboarding_primary_button"
        primaryButton.translatesAutoresizingMaskIntoConstraints = false
        primaryButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true
        primaryButton.addAction(UIAction { [weak self] _ in
            self?.presenter.continueFromCurrentStep()
        }, for: .touchUpInside)

        var secondaryConfig = UIButton.Configuration.plain()
        secondaryConfig.title = NSLocalizedString("Go to Today", comment: "Onboarding step 4 secondary button to enter Today tab")
        secondaryConfig.baseForegroundColor = Design.Color.textSecondary
        secondaryConfig.buttonSize = .medium
        secondaryButton.configuration = secondaryConfig
        secondaryButton.titleLabel?.adjustsFontForContentSizeCategory = true
        secondaryButton.accessibilityIdentifier = "onboarding_secondary_button"
        secondaryButton.translatesAutoresizingMaskIntoConstraints = false
        secondaryButton.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
        secondaryButton.addAction(UIAction { [weak self] _ in
            self?.presenter.goToToday()
        }, for: .touchUpInside)
        secondaryButton.isHidden = true

        bottomStack.addArrangedSubview(primaryButton)
        bottomStack.addArrangedSubview(secondaryButton)
    }

    private func activateLayout() {
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: safe.topAnchor, constant: Design.Spacing.xs),
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: Design.Spacing.l),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -Design.Spacing.l),
            topBar.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum),

            backButton.leadingAnchor.constraint(equalTo: topBar.leadingAnchor),
            backButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            backButton.topAnchor.constraint(greaterThanOrEqualTo: topBar.topAnchor),
            backButton.bottomAnchor.constraint(lessThanOrEqualTo: topBar.bottomAnchor),
            backButton.widthAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum),
            backButton.heightAnchor.constraint(equalToConstant: Design.HitTarget.minimum),

            skipButton.trailingAnchor.constraint(equalTo: topBar.trailingAnchor),
            skipButton.topAnchor.constraint(equalTo: topBar.topAnchor),
            skipButton.bottomAnchor.constraint(equalTo: topBar.bottomAnchor),
            skipButton.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum),

            progressContainer.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            progressContainer.leadingAnchor.constraint(equalTo: backButton.trailingAnchor, constant: Design.Spacing.m),
            progressContainer.trailingAnchor.constraint(equalTo: skipButton.leadingAnchor, constant: -Design.Spacing.m),

            scrollView.topAnchor.constraint(equalTo: topBar.bottomAnchor, constant: Design.Spacing.s),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomBar.topAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: Design.Spacing.m),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: Design.Spacing.xl),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -Design.Spacing.xl),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -Design.Spacing.xl),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -(Design.Spacing.xl * 2)),

            bottomBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomBar.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            bottomSeparator.topAnchor.constraint(equalTo: bottomBar.topAnchor),
            bottomSeparator.leadingAnchor.constraint(equalTo: bottomBar.leadingAnchor),
            bottomSeparator.trailingAnchor.constraint(equalTo: bottomBar.trailingAnchor),
            bottomSeparator.heightAnchor.constraint(equalToConstant: 1 / max(traitCollection.displayScale, 1)),

            bottomStack.topAnchor.constraint(equalTo: bottomBar.topAnchor, constant: Design.Spacing.m),
            bottomStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: Design.Spacing.xl),
            bottomStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -Design.Spacing.xl),
            bottomStack.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -Design.Spacing.m)
        ])
    }

    private func registerTraitObservers() {
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: OnboardingViewController, _) in
            controller.updateAdaptiveStackAxes()
            if let state = controller.currentState {
                controller.render(state, direction: .none)
            }
        }
    }

    private func updateAdaptiveStackAxes() {
        let isAX = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        minutesRowStack?.axis = isAX ? .vertical : .horizontal
        minutesRowStack?.distribution = isAX ? .fill : .fillEqually
        quickHoursStack?.axis = isAX ? .vertical : .horizontal
        quickHoursStack?.distribution = isAX ? .fill : .fillEqually
    }
}

// MARK: - OnboardingViewInterface

extension OnboardingViewController: OnboardingViewInterface {
    func render(_ state: OnboardingViewState, direction: OnboardingTransitionDirection) {
        currentState = state
        let stepChanged = lastRenderedStep != state.step
        lastRenderedStep = state.step

        updateTopBar(for: state)
        updateHeader(for: state)
        rebuildStepBody(for: state)
        updateBottomBar(for: state)

        if stepChanged {
            scrollView.setContentOffset(.zero, animated: false)
            animateStepTransition(direction: direction)
            UIAccessibility.post(notification: .screenChanged, argument: titleLabel)
        }
    }

    private func updateTopBar(for state: OnboardingViewState) {
        let showBack = state.step.previous != nil
        backButton.isHidden = false
        backButton.alpha = showBack ? 1 : 0
        backButton.isEnabled = showBack && !state.isRequestingPermission
        backButton.isAccessibilityElement = showBack

        skipButton.isEnabled = !state.isRequestingPermission

        for (index, segment) in progressSegments.enumerated() {
            segment.backgroundColor = index <= state.step.rawValue ? Design.Color.accent : Design.Color.surfaceTint
        }
        progressContainer.accessibilityLabel = String(
            format: NSLocalizedString("Step %lld of %lld", comment: "Onboarding step progress label"),
            state.step.stepNumber,
            OnboardingStep.totalSteps
        )
    }

    private func updateHeader(for state: OnboardingViewState) {
        stepEyebrowLabel.text = String(
            format: NSLocalizedString("Step %lld of %lld", comment: "Onboarding step progress label"),
            state.step.stepNumber,
            OnboardingStep.totalSteps
        ).uppercased(with: AppLanguage.current.locale)

        switch state.step {
        case .goal:
            titleLabel.text = NSLocalizedString("What's your main goal?", comment: "Onboarding step 1 title")
            subtitleLabel.text = NSLocalizedString("Set up your Japanese study plan in under a minute.", comment: "Onboarding step 1 subtitle")
        case .level:
            titleLabel.text = NSLocalizedString("What's your current level?", comment: "Onboarding step 2 title")
            subtitleLabel.text = NSLocalizedString("Pick where you feel comfortable. You can change this anytime in Settings.", comment: "Onboarding step 2 subtitle")
        case .schedule:
            titleLabel.text = NSLocalizedString("Build your daily habit", comment: "Onboarding step 3 title")
            subtitleLabel.text = NSLocalizedString("Choose a daily target and reminder time that fits your routine.", comment: "Onboarding step 3 subtitle")
        case .summary:
            titleLabel.text = NSLocalizedString("Your study plan is ready", comment: "Onboarding step 4 title")
            subtitleLabel.text = NSLocalizedString("Everything is saved locally and can be updated anytime in Settings.", comment: "Onboarding step 4 subtitle")
        }
    }

    private func updateBottomBar(for state: OnboardingViewState) {
        let title: String
        let symbol: String?
        if state.step == .summary {
            title = state.startDestination == .createDeck && !state.isLoadingStarter
                ? NSLocalizedString("Create a deck", comment: "")
                : NSLocalizedString("Start learning now", comment: "Onboarding step 4 primary button")
            symbol = "arrow.right"
        } else {
            title = NSLocalizedString("Continue", comment: "Onboarding primary continue button")
            symbol = nil
        }

        var config = Design.Button.primary(title: title, systemImage: symbol, traits: traitCollection)
        if symbol != nil {
            config.imagePlacement = .trailing
        }
        config.showsActivityIndicator = state.isRequestingPermission || (state.step == .summary && state.isLoadingStarter)
        primaryButton.configuration = config
        primaryButton.isEnabled = state.canContinue && !state.isRequestingPermission

        secondaryButton.isHidden = state.step != .summary
    }

    private func animateStepTransition(direction: OnboardingTransitionDirection) {
        guard direction != .none, !UIAccessibility.isReduceMotionEnabled else { return }
        let offset: CGFloat = direction == .forward ? 20 : -20
        contentStack.alpha = 0.0
        contentStack.transform = CGAffineTransform(translationX: offset, y: 0)
        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut]) {
            self.contentStack.alpha = 1.0
            self.contentStack.transform = .identity
        }
    }

    // MARK: - Step Builders

    private func rebuildStepBody(for state: OnboardingViewState) {
        minutesRowStack = nil
        quickHoursStack = nil
        stepBodyStack.arrangedSubviews.forEach {
            stepBodyStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        switch state.step {
        case .goal:
            buildGoalStep(selected: state.draft.goal)
        case .level:
            buildLevelStep(selected: state.draft.level)
        case .schedule:
            buildScheduleStep(draft: state.draft)
        case .summary:
            buildSummaryStep(state: state)
        }
    }

    private func buildGoalStep(selected: OnboardingGoal?) {
        for goal in OnboardingGoal.allCases {
            let card = OnboardingOptionCard(
                leading: .symbol(goal.symbolName),
                title: goal.title,
                subtitle: goal.subtitle,
                isSelected: selected == goal,
                accessibilityIdentifier: goal.accessibilityIdentifier
            ) { [weak self] in
                self?.presenter.selectGoal(goal)
            }
            stepBodyStack.addArrangedSubview(card)
        }
    }

    private func buildLevelStep(selected: OnboardingLevel?) {
        for level in OnboardingLevel.allCases {
            let card = OnboardingOptionCard(
                leading: .badge(level.badgeText),
                title: level.title,
                subtitle: level.subtitle,
                isSelected: selected == level,
                accessibilityIdentifier: level.accessibilityIdentifier
            ) { [weak self] in
                self?.presenter.selectLevel(level)
            }
            stepBodyStack.addArrangedSubview(card)
        }
    }

    private func buildScheduleStep(draft: OnboardingDraft) {
        let isAX = traitCollection.preferredContentSizeCategory.isAccessibilityCategory

        let minutesSectionLabel = UILabel()
        minutesSectionLabel.apply(.sectionTitle)
        minutesSectionLabel.text = NSLocalizedString("Daily study goal", comment: "Onboarding step 3 minutes section title")
        stepBodyStack.addArrangedSubview(minutesSectionLabel)

        let minutesRow = UIStackView()
        minutesRow.axis = isAX ? .vertical : .horizontal
        minutesRow.spacing = Design.Spacing.m
        minutesRow.distribution = isAX ? .fill : .fillEqually
        minutesRowStack = minutesRow

        for option in OnboardingDailyMinutes.allCases {
            let tile = OnboardingPaceCard(
                title: option.title,
                subtitle: option.subtitle,
                isSelected: draft.dailyMinutes == option,
                accessibilityIdentifier: option.accessibilityIdentifier
            ) { [weak self] in
                self?.presenter.selectDailyMinutes(option)
            }
            minutesRow.addArrangedSubview(tile)
        }
        stepBodyStack.addArrangedSubview(minutesRow)
        stepBodyStack.setCustomSpacing(Design.Spacing.xl, after: minutesRow)

        let reminderSectionLabel = UILabel()
        reminderSectionLabel.apply(.sectionTitle)
        reminderSectionLabel.text = NSLocalizedString("Daily reminder", comment: "Onboarding step 3 reminder section title")
        stepBodyStack.addArrangedSubview(reminderSectionLabel)

        let reminderCard = UIView()
        reminderCard.applyCardSurface()
        reminderCard.translatesAutoresizingMaskIntoConstraints = false

        let cardStack = UIStackView()
        cardStack.axis = .vertical
        cardStack.spacing = Design.Spacing.m
        cardStack.translatesAutoresizingMaskIntoConstraints = false
        reminderCard.addSubview(cardStack)
        NSLayoutConstraint.activate([
            cardStack.topAnchor.constraint(equalTo: reminderCard.topAnchor, constant: Design.Spacing.l),
            cardStack.leadingAnchor.constraint(equalTo: reminderCard.leadingAnchor, constant: Design.Spacing.l),
            cardStack.trailingAnchor.constraint(equalTo: reminderCard.trailingAnchor, constant: -Design.Spacing.l),
            cardStack.bottomAnchor.constraint(equalTo: reminderCard.bottomAnchor, constant: -Design.Spacing.l)
        ])

        let topRow = UIStackView()
        topRow.axis = isAX ? .vertical : .horizontal
        topRow.alignment = isAX ? .leading : .center
        topRow.spacing = Design.Spacing.m

        let bellRow = UIStackView()
        bellRow.axis = .horizontal
        bellRow.alignment = .center
        bellRow.spacing = Design.Spacing.s

        let bellIcon = UIImageView(image: UIImage(systemName: "bell.badge.fill"))
        bellIcon.tintColor = Design.Color.accent
        bellIcon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .title3)
        bellIcon.setContentHuggingPriority(.required, for: .horizontal)
        bellIcon.isAccessibilityElement = false

        let reminderTitleLabel = UILabel()
        reminderTitleLabel.apply(.title)
        reminderTitleLabel.text = NSLocalizedString("Reminder time", comment: "Onboarding step 3 reminder time row label")

        bellRow.addArrangedSubview(bellIcon)
        bellRow.addArrangedSubview(reminderTitleLabel)

        let hourButton = UIButton(type: .system)
        var hourConfig = Design.Button.surfaceChip(
            title: OnboardingDraft.formattedHour(draft.reminderHour),
            systemImage: "clock",
            selected: true,
            traits: traitCollection
        )
        hourConfig.indicator = .popup
        hourButton.configuration = hourConfig
        hourButton.showsMenuAsPrimaryAction = true
        hourButton.menu = UIMenu(
            title: NSLocalizedString("Daily reminder time", comment: "Time of local daily notification"),
            children: (0..<24).map { hour in
                UIAction(
                    title: OnboardingDraft.formattedHour(hour),
                    state: hour == draft.reminderHour ? .on : .off
                ) { [weak self] _ in
                    self?.presenter.selectReminderHour(hour)
                }
            }
        )
        hourButton.accessibilityLabel = NSLocalizedString("Daily reminder time", comment: "Time of local daily notification")
        hourButton.accessibilityValue = OnboardingDraft.formattedHour(draft.reminderHour)
        hourButton.accessibilityIdentifier = "onboarding_reminder_hour_button"
        hourButton.setContentHuggingPriority(.required, for: .horizontal)

        topRow.addArrangedSubview(bellRow)
        topRow.addArrangedSubview(hourButton)
        cardStack.addArrangedSubview(topRow)

        let quickRow = UIStackView()
        quickRow.axis = isAX ? .vertical : .horizontal
        quickRow.spacing = Design.Spacing.s
        quickRow.distribution = isAX ? .fill : .fillEqually
        quickHoursStack = quickRow

        for hour in OnboardingDraft.quickReminderHours {
            let chip = UIButton(type: .system)
            chip.configuration = Design.Button.surfaceChip(
                title: OnboardingDraft.formattedHour(hour),
                selected: draft.reminderHour == hour,
                traits: traitCollection
            )
            chip.enableAdaptiveCornerStyle()
            chip.accessibilityIdentifier = "onboarding_hour_\(hour)"
            chip.accessibilityTraits = draft.reminderHour == hour ? [.button, .selected] : [.button]
            chip.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
            chip.addAction(UIAction { [weak self] _ in
                self?.presenter.selectReminderHour(hour)
            }, for: .touchUpInside)
            quickRow.addArrangedSubview(chip)
        }
        cardStack.addArrangedSubview(quickRow)

        let noteLabel = UILabel()
        noteLabel.apply(.metadata)
        noteLabel.text = NSLocalizedString(
            "We'll ask for notification permission after you tap Continue. You can continue even if you decline.",
            comment: "Onboarding step 3 notification permission explanation"
        )
        cardStack.addArrangedSubview(noteLabel)

        stepBodyStack.addArrangedSubview(reminderCard)
    }

    private func buildSummaryStep(state: OnboardingViewState) {
        let heroCard = UIView()
        heroCard.applyCardSurface(
            radius: Design.Radius.panel,
            background: Design.Color.hero,
            borderColor: nil
        )
        heroCard.accessibilityIdentifier = "onboarding_summary_card"

        let heroStack = UIStackView()
        heroStack.axis = .vertical
        heroStack.spacing = Design.Spacing.m
        heroStack.translatesAutoresizingMaskIntoConstraints = false
        heroCard.addSubview(heroStack)
        NSLayoutConstraint.activate([
            heroStack.topAnchor.constraint(equalTo: heroCard.topAnchor, constant: Design.Spacing.xl),
            heroStack.leadingAnchor.constraint(equalTo: heroCard.leadingAnchor, constant: Design.Spacing.xl),
            heroStack.trailingAnchor.constraint(equalTo: heroCard.trailingAnchor, constant: -Design.Spacing.xl),
            heroStack.bottomAnchor.constraint(equalTo: heroCard.bottomAnchor, constant: -Design.Spacing.xl)
        ])

        let planEyebrow = UILabel()
        planEyebrow.apply(.eyebrow)
        planEyebrow.textColor = Design.Color.onHeroSecondary
        planEyebrow.text = NSLocalizedString("YOUR PLAN", comment: "Onboarding step 4 summary card eyebrow")
        heroStack.addArrangedSubview(planEyebrow)

        let goalValue = state.draft.goal?.title ?? NSLocalizedString("Pass JLPT / BJT", comment: "Onboarding goal option: exam preparation")
        let levelValue = state.draft.level?.title ?? OnboardingLevel.n5.title
        let minutesValue = state.draft.dailyMinutes.longTitle
        let reminderValue: String
        switch state.draft.reminderState {
        case .enabled(let hour):
            reminderValue = String(
                format: NSLocalizedString("%@ daily", comment: "Onboarding summary reminder enabled time"),
                OnboardingDraft.formattedHour(hour)
            )
        case .denied:
            reminderValue = NSLocalizedString("Off (change in Settings)", comment: "Onboarding summary reminder disabled status")
        case .pending:
            reminderValue = OnboardingDraft.formattedHour(state.draft.reminderHour)
        }

        let summaryRows: [(String, String, String, String)] = [
            ("onboarding_summary_row_goal", "target", NSLocalizedString("Goal", comment: "Onboarding summary row: goal"), goalValue),
            ("onboarding_summary_row_level", "chart.bar.fill", NSLocalizedString("Level", comment: "Onboarding summary row: level"), levelValue),
            ("onboarding_summary_row_daily_goal", "timer", NSLocalizedString("Daily goal", comment: "Onboarding summary row: daily study goal"), minutesValue),
            ("onboarding_summary_row_reminder", "bell.fill", NSLocalizedString("Reminder", comment: "Onboarding summary row: reminder"), reminderValue)
        ]

        for (id, symbol, label, value) in summaryRows {
            heroStack.addArrangedSubview(makeHeroSummaryRow(id: id, symbol: symbol, label: label, value: value))
        }

        stepBodyStack.addArrangedSubview(heroCard)

        let firstSessionCard = UIView()
        firstSessionCard.applyCardSurface()
        firstSessionCard.accessibilityIdentifier = "onboarding_first_session_card"

        let previewStack = UIStackView()
        previewStack.axis = .vertical
        previewStack.spacing = Design.Spacing.xs
        previewStack.translatesAutoresizingMaskIntoConstraints = false
        firstSessionCard.addSubview(previewStack)
        NSLayoutConstraint.activate([
            previewStack.topAnchor.constraint(equalTo: firstSessionCard.topAnchor, constant: Design.Spacing.l),
            previewStack.leadingAnchor.constraint(equalTo: firstSessionCard.leadingAnchor, constant: Design.Spacing.l),
            previewStack.trailingAnchor.constraint(equalTo: firstSessionCard.trailingAnchor, constant: -Design.Spacing.l),
            previewStack.bottomAnchor.constraint(equalTo: firstSessionCard.bottomAnchor, constant: -Design.Spacing.l)
        ])

        let previewEyebrow = UILabel()
        previewEyebrow.apply(.eyebrow)
        previewEyebrow.textColor = Design.Color.accent
        previewEyebrow.text = NSLocalizedString("UP NEXT", comment: "Onboarding step 4 next session eyebrow")

        let previewTitle = UILabel()
        previewTitle.apply(.title)
        previewTitle.text = state.startPreviewTitle

        let previewDetail = UILabel()
        previewDetail.apply(.metadata)
        previewDetail.text = state.startPreviewDetail

        [previewEyebrow, previewTitle, previewDetail].forEach(previewStack.addArrangedSubview)
        previewDetail.isHidden = state.startPreviewDetail.isEmpty
        if state.startDestination == .createDeck && !state.isLoadingStarter {
            let retry = UIButton(configuration: .plain())
            retry.configuration?.title = NSLocalizedString("Try again", comment: "")
            retry.accessibilityIdentifier = "onboarding_retry_starter"
            retry.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
            retry.addAction(UIAction { [weak self] _ in self?.presenter.retryStarter() }, for: .primaryActionTriggered)
            previewStack.addArrangedSubview(retry)
        }
        stepBodyStack.addArrangedSubview(firstSessionCard)
    }

    private func makeHeroSummaryRow(id: String, symbol: String, label: String, value: String) -> UIView {
        let isAX = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        let row = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.isAccessibilityElement = true
        row.accessibilityTraits = .staticText
        row.accessibilityIdentifier = id
        row.accessibilityLabel = "\(label): \(value)"

        let container = UIStackView()
        container.axis = .horizontal
        container.alignment = .top
        container.spacing = Design.Spacing.m
        container.translatesAutoresizingMaskIntoConstraints = false
        container.accessibilityElementsHidden = true

        let icon = UIImageView(image: UIImage(systemName: symbol))
        icon.tintColor = Design.Color.onHero
        icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .body)
        icon.setContentHuggingPriority(.required, for: .horizontal)
        icon.widthAnchor.constraint(equalToConstant: 22).isActive = true
        icon.isAccessibilityElement = false

        let textStack = UIStackView()
        textStack.axis = isAX ? .vertical : .horizontal
        textStack.alignment = isAX ? .leading : .firstBaseline
        textStack.spacing = Design.Spacing.xs

        let title = UILabel()
        title.apply(.metadata)
        title.textColor = Design.Color.onHeroSecondary
        title.text = label
        title.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        title.isAccessibilityElement = false

        let val = UILabel()
        val.apply(.title)
        val.textColor = Design.Color.onHero
        val.text = value
        val.textAlignment = isAX ? .natural : .right
        val.isAccessibilityElement = false

        textStack.addArrangedSubview(title)
        textStack.addArrangedSubview(val)

        container.addArrangedSubview(icon)
        container.addArrangedSubview(textStack)

        row.addSubview(container)
        NSLayoutConstraint.activate([
            container.topAnchor.constraint(equalTo: row.topAnchor),
            container.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            container.bottomAnchor.constraint(equalTo: row.bottomAnchor)
        ])
        return row
    }
}

// MARK: - Selectable Option Card

private final class OnboardingOptionCard: UIControl {
    enum Leading {
        case symbol(String)
        case badge(String)
    }

    private let onTap: () -> Void
    private let selectedState: Bool

    init(leading: Leading,
         title: String,
         subtitle: String,
         isSelected: Bool,
         accessibilityIdentifier: String,
         onTap: @escaping () -> Void) {
        self.onTap = onTap
        self.selectedState = isSelected
        super.init(frame: .zero)

        self.accessibilityIdentifier = accessibilityIdentifier
        isAccessibilityElement = true
        accessibilityTraits = isSelected ? [.button, .selected] : [.button]
        accessibilityLabel = "\(title). \(subtitle)"

        applyCardSurface(
            radius: Design.Radius.card,
            background: Design.Color.surface,
            borderColor: isSelected ? Design.Color.accent : Design.Color.border,
            borderWidth: isSelected ? 2 : 1
        )

        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = Design.Spacing.m
        row.isUserInteractionEnabled = false
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        let leadingTile = UIView()
        leadingTile.backgroundColor = isSelected ? Design.Color.accent : Design.Color.surfaceTint
        leadingTile.layer.cornerRadius = Design.Radius.chip
        leadingTile.layer.cornerCurve = .continuous
        leadingTile.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            leadingTile.widthAnchor.constraint(equalToConstant: 44),
            leadingTile.heightAnchor.constraint(equalToConstant: 44)
        ])

        switch leading {
        case .symbol(let name):
            let icon = UIImageView(image: UIImage(systemName: name))
            icon.tintColor = isSelected ? Design.Color.onAccent : Design.Color.accent
            icon.contentMode = .scaleAspectFit
            icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)
            icon.translatesAutoresizingMaskIntoConstraints = false
            leadingTile.addSubview(icon)
            NSLayoutConstraint.activate([
                icon.centerXAnchor.constraint(equalTo: leadingTile.centerXAnchor),
                icon.centerYAnchor.constraint(equalTo: leadingTile.centerYAnchor)
            ])
        case .badge(let text):
            let badgeLabel = UILabel()
            badgeLabel.font = Design.TextRole.weighted(.headline, weight: .bold, maximum: 24)
            badgeLabel.adjustsFontForContentSizeCategory = true
            badgeLabel.textColor = isSelected ? Design.Color.onAccent : Design.Color.accent
            badgeLabel.text = text
            badgeLabel.translatesAutoresizingMaskIntoConstraints = false
            leadingTile.addSubview(badgeLabel)
            NSLayoutConstraint.activate([
                badgeLabel.centerXAnchor.constraint(equalTo: leadingTile.centerXAnchor),
                badgeLabel.centerYAnchor.constraint(equalTo: leadingTile.centerYAnchor)
            ])
        }

        let textStack = UIStackView()
        textStack.axis = .vertical
        textStack.spacing = 2

        let titleLabel = UILabel()
        titleLabel.apply(.title)
        titleLabel.text = title

        let subtitleLabel = UILabel()
        subtitleLabel.apply(.metadata)
        subtitleLabel.text = subtitle

        textStack.addArrangedSubview(titleLabel)
        textStack.addArrangedSubview(subtitleLabel)

        let checkIcon = UIImageView(image: UIImage(systemName: isSelected ? "checkmark.circle.fill" : "circle"))
        checkIcon.tintColor = isSelected ? Design.Color.accent : Design.Color.textSecondary
        checkIcon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 22, weight: .regular)
        checkIcon.setContentHuggingPriority(.required, for: .horizontal)

        [leadingTile, textStack, checkIcon].forEach(row.addArrangedSubview)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: 64),
            row.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.m + 2),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.l),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.l),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -(Design.Spacing.m + 2))
        ])

        addAction(UIAction { [weak self] _ in
            self?.onTap()
        }, for: .touchUpInside)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isHighlighted: Bool {
        didSet {
            alpha = isHighlighted ? 0.78 : 1.0
        }
    }
}

// MARK: - Selectable Pace Card (Step 3 Minutes)

private final class OnboardingPaceCard: UIControl {
    private let onTap: () -> Void

    init(title: String,
         subtitle: String,
         isSelected: Bool,
         accessibilityIdentifier: String,
         onTap: @escaping () -> Void) {
        self.onTap = onTap
        super.init(frame: .zero)

        self.accessibilityIdentifier = accessibilityIdentifier
        isAccessibilityElement = true
        accessibilityTraits = isSelected ? [.button, .selected] : [.button]
        accessibilityLabel = "\(title), \(subtitle)"

        applyCardSurface(
            radius: Design.Radius.control,
            background: isSelected ? Design.Color.accent : Design.Color.surface,
            borderColor: isSelected ? Design.Color.accent : Design.Color.border,
            borderWidth: isSelected ? 2 : 1
        )

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = Design.Spacing.xs
        stack.isUserInteractionEnabled = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        let titleLabel = UILabel()
        titleLabel.apply(.title)
        titleLabel.textAlignment = .center
        titleLabel.textColor = isSelected ? Design.Color.onAccent : Design.Color.textPrimary
        titleLabel.text = title

        let subtitleLabel = UILabel()
        subtitleLabel.apply(.metadata)
        subtitleLabel.textAlignment = .center
        subtitleLabel.textColor = isSelected ? Design.Color.onAccent.withAlphaComponent(0.85) : Design.Color.textSecondary
        subtitleLabel.text = subtitle

        stack.addArrangedSubview(titleLabel)
        stack.addArrangedSubview(subtitleLabel)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: 72),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.m),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.s),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.s),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.m)
        ])

        addAction(UIAction { [weak self] _ in
            self?.onTap()
        }, for: .touchUpInside)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isHighlighted: Bool {
        didSet {
            alpha = isHighlighted ? 0.78 : 1.0
        }
    }
}
