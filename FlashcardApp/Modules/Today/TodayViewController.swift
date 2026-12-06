import UIKit

/// Today: the day and what was saved in it, then the life hub as the banner to learn from, then the deck being studied with its session
/// length (the learner scrolls for it), and the levels at the end. Native large title and tab bar; the hero is content, never glass.
final class TodayViewController: BaseViewController, TodayViewInterface {
    var presenter: TodayPresenterInterface!

    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let dayHeroView = TodayDayHeroView()
    private let dayLineView = TodayDayLineView()
    private let stationActionCard = TodayStationActionCardView()
    private let dayFooterView = TodayDayFooterView()
    private let dateHeader = TodayDateHeaderView()
    private let resumeCard = TodayResumeCardView()
    private let questView = TodayQuestCardView()
    private let progressGroup = UIStackView()
    private let progressTitle = UILabel()
    private let progressDetail = UILabel()
    private let deckControls = TodayDeckControlsView()
    private let failureView = TodayFailureView()
    private let hubView = TodayLifeHubView()
    private let scenarioBanner = TodayScenarioBannerView()
    private let levelsRow = TodayRowView()
    private let lessonSlot = TodayLessonSlotView()
    private let streakView = TodayStreakView()
    private let radarCard = TodayRadarCardView()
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
        navigationItem.largeTitleDisplayMode = .always
        title = NSLocalizedString("Today", comment: "Tab and screen title")

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = true
        scrollView.accessibilityIdentifier = "today_screen"
        stack.axis = .vertical
        stack.spacing = Design.Spacing.m
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        view.addSubview(scrollView)

        // The title says "today" itself ("Hôm nay …"), so the block needs no separate heading.
        progressGroup.axis = .vertical
        progressGroup.spacing = Design.Spacing.xs
        progressTitle.apply(.meaning)
        progressTitle.accessibilityIdentifier = "today_progress"
        progressDetail.apply(.metadata)
        [progressTitle, progressDetail].forEach(progressGroup.addArrangedSubview)

        levelsRow.configure(title: NSLocalizedString("Study by level", comment: "Row that opens the JLPT levels"), value: nil)
        levelsRow.accessibilityIdentifier = "today_levels_row"

        dayHeroView.isHidden = true
        dayLineView.isHidden = true
        stationActionCard.isHidden = true
        dayFooterView.isHidden = true
        dateHeader.isHidden = true
        resumeCard.isHidden = true
        questView.isHidden = true
        hubView.isHidden = true
        hubView.accessibilityIdentifier = "today_life_hub"
        [dayHeroView, dayLineView, stationActionCard, failureView, dateHeader, resumeCard, streakView, questView, radarCard, hubView, deckControls, progressGroup, scenarioBanner, lessonSlot, levelsRow, dayFooterView].forEach(stack.addArrangedSubview)
        stack.setCustomSpacing(Design.Spacing.m, after: dayHeroView)
        stack.setCustomSpacing(Design.Spacing.m, after: dayLineView)
        stack.setCustomSpacing(Design.Spacing.l, after: stationActionCard)
        stack.setCustomSpacing(Design.Spacing.m, after: streakView)
        stack.setCustomSpacing(Design.Spacing.m, after: resumeCard)
        stack.setCustomSpacing(Design.Spacing.m, after: questView)
        stack.setCustomSpacing(Design.Spacing.m, after: progressGroup)
        streakView.isHidden = true
        stack.setCustomSpacing(Design.Spacing.m, after: hubView)
        stack.setCustomSpacing(Design.Spacing.l, after: scenarioBanner)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: Design.Spacing.s),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -Design.Spacing.xl),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: Design.Spacing.gutter),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -Design.Spacing.gutter)
        ])

        let banner = AdsBannerView(owner: self)
        adBanner = banner
        stack.addArrangedSubview(banner)

        dayHeroView.onSelectLevel = { [weak self] level in self?.presenter.selectOnboardingLevel(level) }
        dayLineView.onSelectStation = { [weak self] id in self?.presenter.selectDayStation(id) }
        stationActionCard.onStart = { [weak self] id in self?.presenter.startDayStation(id) }
        resumeCard.addAction(UIAction { [weak self] _ in self?.presenter.openResume() }, for: .touchUpInside)
        questView.onSelectItem = { [weak self] action in self?.presenter.openQuestItem(action) }
        deckControls.onPrimary = { [weak self] in self?.presenter.primaryAction() }
        deckControls.onChangeDeck = { [weak self] in self?.presenter.changeDeck() }
        deckControls.onChangeBudget = { [weak self] in self?.presenter.changeBudget() }
        failureView.onRetry = { [weak self] in self?.presenter.retry() }
        hubView.onCardAction = { [weak self] id in self?.presenter.openLifeCard(id: id) }
        hubView.onCardSpeak = { [weak self] id in self?.presenter.speakLifeCard(id: id) }
        hubView.onCardSaveToDeck = { [weak self] id in self?.presenter.saveLifeCardToDeck(id: id) }
        hubView.onChangeCity = { [weak self] in self?.presenter.changeLifeCity() }
        scenarioBanner.addAction(UIAction { [weak self] _ in self?.presenter.openScenarios() }, for: .touchUpInside)
        levelsRow.addAction(UIAction { [weak self] _ in self?.presenter.openLevels() }, for: .touchUpInside)
        lessonSlot.isHidden = true
        lessonSlot.addAction(UIAction { [weak self] _ in self?.presenter.openLessonSlot() }, for: .touchUpInside)
        radarCard.isHidden = true
        radarCard.onOpenCard = { [weak self] in self?.presenter.openRadar() }
        radarCard.onSpeak = { [weak self] in self?.presenter.speakRadar() }
        radarCard.onSaveToDeck = { [weak self] in self?.presenter.saveRadarToDeck() }
        radarCard.onStudyNow = { [weak self] in self?.presenter.studyRadarNow() }
    }

    // MARK: TodayViewInterface

    private var lastRenderedState: TodayViewState?

    func render(_ state: TodayViewState) {
        let previous = lastRenderedState
        defer { lastRenderedState = state }

        if previous == nil || previous?.phase != state.phase || previous?.failureTitle != state.failureTitle
            || previous?.failureMessage != state.failureMessage || previous?.hero != state.hero || previous?.rows != state.rows {
            switch state.phase {
            case .failed:
                deckControls.isHidden = true
                failureView.isHidden = false
                failureView.configure(title: state.failureTitle ?? "", message: state.failureMessage ?? "")
            case .loaded:
                failureView.isHidden = true
                deckControls.isHidden = state.hero == nil
                if let hero = state.hero { deckControls.configure(hero, rows: state.rows) }
            }
        }
        if previous == nil || previous?.lessonCard != state.lessonCard {
            lessonSlot.isHidden = state.lessonCard == nil
            if let card = state.lessonCard { lessonSlot.configure(card) }
        }
        if previous == nil || previous?.radar != state.radar {
            radarCard.isHidden = state.radar == nil
            if let radar = state.radar { radarCard.configure(radar) }
        }
        if previous == nil || previous?.streak != state.streak {
            streakView.isHidden = state.streak == nil
            if let streak = state.streak { streakView.configure(streak) }
        }
        if previous == nil || previous?.resumeCard != state.resumeCard {
            resumeCard.isHidden = state.resumeCard == nil
            if let resume = state.resumeCard { resumeCard.configure(resume) }
        }
        if previous == nil || previous?.quest != state.quest {
            questView.isHidden = state.quest == nil
            if let quest = state.quest { questView.configure(quest) }
        }
        if previous == nil || previous?.progress != state.progress {
            progressGroup.isHidden = state.progress == nil
            if let progress = state.progress {
                progressTitle.text = progress.title
                progressDetail.text = progress.detail
                progressDetail.isHidden = progress.detail == nil
            }
        }
        let hasJourney = state.dayJourney != nil
        if previous == nil || previous?.dayJourney != state.dayJourney {
            dayHeroView.isHidden = !hasJourney
            dayLineView.isHidden = !hasJourney
            stationActionCard.isHidden = !hasJourney
            dayFooterView.isHidden = !hasJourney
            if let journey = state.dayJourney {
                dayHeroView.configure(journey)
                dayLineView.configure(journey)
                stationActionCard.configure(journey.focusedStation)
                dayFooterView.configure(journey)
            }
        }
        let hadJourney = previous?.dayJourney != nil
        if previous == nil || previous?.life != state.life || hadJourney != hasJourney {
            dateHeader.isHidden = hasJourney || state.life == nil
            hubView.isHidden = state.life == nil
            if let life = state.life {
                dateHeader.configure(life.header, monthNumber: life.header.month)
                hubView.configure(life)
            }
        }
    }

    func showNotice(_ text: String) {
        toast.show(text, in: view)
    }
}

/// Compact deck controls below the daily content. The title changes the deck and the chip changes the session length.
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
    var onRetry: (() -> Void)?

    private let icon = UIImageView(image: UIImage(systemName: "exclamationmark.triangle"))
    private let titleLabel = UILabel()
    private let messageLabel = UILabel()
    private let retryButton = UIButton(configuration: Design.Button.primary(title: NSLocalizedString("Try again", comment: "")))

    override init(frame: CGRect) {
        super.init(frame: frame)
        applyCardSurface(radius: Design.Radius.card)
        icon.tintColor = Design.Color.warning
        icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .title1)
        icon.isAccessibilityElement = false
        titleLabel.apply(.title)
        titleLabel.textAlignment = .center
        titleLabel.accessibilityTraits = .header
        messageLabel.apply(.reading)
        messageLabel.textAlignment = .center
        retryButton.accessibilityIdentifier = "today_retry"
        retryButton.enableAdaptiveCornerStyle()
        retryButton.addAction(UIAction { [weak self] _ in self?.onRetry?() }, for: .primaryActionTriggered)
        let stack = UIStackView(arrangedSubviews: [icon, titleLabel, messageLabel, retryButton])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = Design.Spacing.s
        stack.setCustomSpacing(Design.Spacing.l, after: messageLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.xl),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.xl),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.l),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.l)
        ])
        isHidden = true
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(title: String, message: String) {
        titleLabel.text = title
        messageLabel.text = message
    }
}
