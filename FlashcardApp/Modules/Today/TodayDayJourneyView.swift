import UIKit

private final class InsetPillLabel: UILabel {
    var contentInsets = UIEdgeInsets(top: 3, left: 8, bottom: 3, right: 8)

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: contentInsets))
    }

    override var intrinsicContentSize: CGSize {
        let base = super.intrinsicContentSize
        guard !(text ?? "").isEmpty else { return .zero }
        return CGSize(width: base.width + contentInsets.left + contentInsets.right,
                      height: base.height + contentInsets.top + contentInsets.bottom)
    }
}

// MARK: - Daypart Hero View

/// Atmospheric hero changing gradient, sky silhouette, greeting, and seasonal Japanese context by daypart.
final class TodayDayHeroView: UIView {
    var onSelectLevel: ((String) -> Void)?

    private let gradientLayer = CAGradientLayer()
    private let horizonLayer = CAShapeLayer()
    private let celestialIcon = UIImageView()
    private let rhythmPill = InsetPillLabel()
    private let xpPill = InsetPillLabel()
    private let greetingJaLabel = UILabel()
    private let greetingLocLabel = UILabel()
    private let dateLabel = UILabel()
    private let seasonLabel = UILabel()
    private let onboardingContainer = UIStackView()
    private var currentDaypart: Daypart?
    private var displayedXP = 0
    private var xpTimer: Timer?

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = Design.Radius.panel
        layer.cornerCurve = .continuous
        clipsToBounds = true
        accessibilityIdentifier = "today_day_hero"

        gradientLayer.startPoint = CGPoint(x: 0.05, y: 0)
        gradientLayer.endPoint = CGPoint(x: 0.95, y: 1)
        layer.addSublayer(gradientLayer)
        horizonLayer.fillColor = UIColor.white.withAlphaComponent(0.09).cgColor
        layer.addSublayer(horizonLayer)

        celestialIcon.tintColor = UIColor.white.withAlphaComponent(0.24)
        celestialIcon.contentMode = .scaleAspectFit
        celestialIcon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(celestialIcon)

        for pill in [rhythmPill, xpPill] {
            pill.apply(.eyebrow)
            pill.numberOfLines = 1
            pill.setContentHuggingPriority(.required, for: .horizontal)
            pill.setContentCompressionResistancePriority(.required, for: .horizontal)
            pill.textColor = Design.Color.onHero
            pill.backgroundColor = Design.Color.heroChipFill
            pill.layer.cornerRadius = Design.Radius.badge
            pill.layer.cornerCurve = .continuous
            pill.clipsToBounds = true
        }
        let topSpacer = UIView()
        topSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let topRow = UIStackView(arrangedSubviews: [rhythmPill, topSpacer, xpPill])
        topRow.alignment = .center
        topRow.spacing = Design.Spacing.s

        greetingJaLabel.font = Design.TextRole.mincho(size: 26, style: .title1, maximum: 36)
        greetingJaLabel.textColor = Design.Color.onHero
        greetingJaLabel.numberOfLines = 0
        greetingJaLabel.adjustsFontForContentSizeCategory = true
        greetingJaLabel.accessibilityTraits = .header
        greetingLocLabel.apply(.reading)
        greetingLocLabel.textColor = Design.Color.onHeroSecondary
        dateLabel.apply(.eyebrow)
        dateLabel.textColor = Design.Color.onHero
        seasonLabel.apply(.metadata)
        seasonLabel.textColor = Design.Color.onHeroSecondary

        let metaCard = UIStackView(arrangedSubviews: [dateLabel, seasonLabel])
        metaCard.axis = .vertical
        metaCard.spacing = 2
        metaCard.isLayoutMarginsRelativeArrangement = true
        metaCard.layoutMargins = UIEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        metaCard.backgroundColor = UIColor.black.withAlphaComponent(0.18)
        metaCard.layer.cornerRadius = Design.Radius.chip
        metaCard.layer.cornerCurve = .continuous

        let prompt = UILabel()
        prompt.apply(.eyebrow)
        prompt.textColor = Design.Color.onHero
        prompt.text = NSLocalizedString("Pick your JLPT level to start", comment: "")
        let levelRow = UIStackView()
        levelRow.spacing = Design.Spacing.xs
        levelRow.distribution = .fillEqually
        for lvl in DayJourneyState.onboardingLevels {
            var cfg = UIButton.Configuration.filled()
            cfg.title = lvl; cfg.baseBackgroundColor = Design.Color.heroChipFill
            cfg.baseForegroundColor = Design.Color.onHero; cfg.cornerStyle = .capsule
            cfg.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6)
            let btn = UIButton(configuration: cfg)
            btn.accessibilityIdentifier = "today_onboarding_\(lvl)"
            btn.addAction(UIAction { [weak self] _ in self?.onSelectLevel?(lvl) }, for: .primaryActionTriggered)
            levelRow.addArrangedSubview(btn)
        }
        onboardingContainer.axis = .vertical
        onboardingContainer.spacing = Design.Spacing.xs
        [prompt, levelRow].forEach(onboardingContainer.addArrangedSubview)
        onboardingContainer.isHidden = true

        let content = UIStackView(arrangedSubviews: [topRow, greetingJaLabel, greetingLocLabel, metaCard, onboardingContainer])
        content.axis = .vertical
        content.spacing = Design.Spacing.xs
        content.setCustomSpacing(Design.Spacing.m, after: topRow)
        content.setCustomSpacing(Design.Spacing.m, after: greetingLocLabel)
        content.setCustomSpacing(Design.Spacing.m, after: metaCard)
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            celestialIcon.topAnchor.constraint(equalTo: topAnchor, constant: 18),
            celestialIcon.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            celestialIcon.widthAnchor.constraint(equalToConstant: 78),
            celestialIcon.heightAnchor.constraint(equalToConstant: 78),
            content.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.l),
            content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.l),
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.l),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.l)
        ])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    deinit { xpTimer?.invalidate() }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradientLayer.frame = bounds
        let p = UIBezierPath(), w = bounds.width, h = bounds.height
        p.move(to: CGPoint(x: 0, y: h)); p.addLine(to: CGPoint(x: 0, y: h * 0.78))
        p.addQuadCurve(to: CGPoint(x: w * 0.56, y: h * 0.72), controlPoint: CGPoint(x: w * 0.28, y: h * 0.62))
        p.addLine(to: CGPoint(x: w * 0.74, y: h * 0.48)); p.addLine(to: CGPoint(x: w * 0.80, y: h * 0.48))
        p.addLine(to: CGPoint(x: w, y: h * 0.76)); p.addLine(to: CGPoint(x: w, y: h)); p.close()
        horizonLayer.path = p.cgPath
    }

    func configure(_ state: DayJourneyState) {
        applyPalette(for: state.daypart, animated: currentDaypart != nil && currentDaypart != state.daypart)
        currentDaypart = state.daypart
        let lvl = state.inferredLevel.map { " · \($0)" } ?? ""
        rhythmPill.text = "\(state.rhythmBadge)\(lvl)"
        greetingJaLabel.text = state.greetingJapanese
        greetingLocLabel.text = state.greetingLocalized
        greetingLocLabel.isHidden = state.greetingLocalized.isEmpty || state.greetingLocalized == state.greetingJapanese
        dateLabel.text = state.dateLine
        seasonLabel.text = state.seasonBadge
        onboardingContainer.isHidden = !state.showsLevelOnboarding
        animateXP(to: state.dailyXP, completed: state.completedCount, total: state.totalCount)
    }

    private func applyPalette(for daypart: Daypart, animated: Bool) {
        let rgb: (CGFloat, CGFloat, CGFloat) -> CGColor = { UIColor(red: $0, green: $1, blue: $2, alpha: 1).cgColor }
        let (colors, symbol): ([CGColor], String) = {
            switch daypart {
            case .dawn:  return ([rgb(0.17, 0.21, 0.42), rgb(0.60, 0.34, 0.45), rgb(0.88, 0.56, 0.40)], "sunrise.fill")
            case .day:   return ([rgb(0.12, 0.25, 0.48), rgb(0.19, 0.43, 0.66), rgb(0.32, 0.59, 0.78)], "sun.max.fill")
            case .dusk:  return ([rgb(0.19, 0.15, 0.34), rgb(0.64, 0.29, 0.27), rgb(0.86, 0.55, 0.28)], "sunset.fill")
            case .night: return ([rgb(0.06, 0.09, 0.18), rgb(0.11, 0.16, 0.31), rgb(0.18, 0.24, 0.42)], "moon.stars.fill")
            }
        }()
        celestialIcon.image = UIImage(systemName: symbol)
        if animated && !UIAccessibility.isReduceMotionEnabled {
            let anim = CABasicAnimation(keyPath: "colors")
            anim.fromValue = gradientLayer.colors; anim.toValue = colors; anim.duration = 0.6
            gradientLayer.add(anim, forKey: "daypartGradient")
        }
        gradientLayer.colors = colors
    }

    private func formatXP(_ val: Int, completed: Int, total: Int) -> String {
        let loc = AppLanguage.current.locale
        return "\(completed.formatted(.number.locale(loc)))/\(total.formatted(.number.locale(loc))) 済 · +\(val.formatted(.number.locale(loc))) XP"
    }

    private func animateXP(to target: Int, completed: Int, total: Int) {
        xpTimer?.invalidate()
        guard target != displayedXP, !UIAccessibility.isReduceMotionEnabled, window != nil else {
            displayedXP = target; xpPill.text = formatXP(target, completed: completed, total: total); return
        }
        let start = displayedXP; var step = 0
        xpTimer = Timer.scheduledTimer(withTimeInterval: 0.03, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            step += 1
            let val = start + Int((Double(target - start) * min(1, Double(step) / 12.0)).rounded())
            self.displayedXP = val; self.xpPill.text = self.formatXP(val, completed: completed, total: total)
            if step >= 12 { t.invalidate() }
        }
    }
}

// MARK: - Yamanote-style Day Line View

final class TodayDayLineView: UIView {
    enum Style { case full, slim }

    var onSelectStation: ((DayStationID) -> Void)?

    static let yamanoteGreen = UIColor(red: 0.50, green: 0.76, blue: 0.25, alpha: 1)
    /// Line green is only 2.2:1 against white: text and white-on-green badges use a deeper green (5.3:1).
    static let yamanoteDeep = Design.Color.rgb(0x3A7A1C)
    static let yamanoteInk = Design.Color.dynamic(light: 0x3A7A1C, dark: 0x80C240)
    static let hankoRed = UIColor(red: 0.79, green: 0.23, blue: 0.17, alpha: 1)
    private static let standardNodeWidth: CGFloat = 82
    private static let slimNodeWidth: CGFloat = 84
    private static let accessibilityNodeWidth: CGFloat = 116
    private let style: Style
    private var currentNodeWidth: CGFloat {
        if traitCollection.preferredContentSizeCategory.isAccessibilityCategory { return Self.accessibilityNodeWidth }
        return style == .slim ? Self.slimNodeWidth : Self.standardNodeWidth
    }

    private let countLabel = UILabel()
    private let holidayBadge = InsetPillLabel()
    private let scrollView = UIScrollView()
    private let canvas = UIView()
    private let trainBadge = UIView()
    private var trainCenterX: NSLayoutConstraint?
    private var railCenterY: NSLayoutConstraint?
    private var railLeading: NSLayoutConstraint?
    private var railTrailing: NSLayoutConstraint?
    private var nodeWidthConstraints: [NSLayoutConstraint] = []
    private var lastFocusedStationID: DayStationID = .wake
    private var nodeViews: [DayStationID: TodayStationNodeView] = [:]
    private var hasPositionedOnce = false

    private var railVerticalOffset: CGFloat {
        if style == .slim { return 22 }
        let timeFont = TodayStationNodeView.timeFont
        return ceil(timeFont.lineHeight) + 2 + 22
    }

    convenience override init(frame: CGRect) {
        self.init(style: .full)
    }

    init(style: Style = .full) {
        self.style = style
        super.init(frame: .zero)
        let isSlim = style == .slim
        applyCardSurface(radius: Design.Radius.card)
        accessibilityIdentifier = "today_day_line"

        let badge = UILabel()
        badge.font = UIFontMetrics(forTextStyle: .caption2).scaledFont(for: .monospacedSystemFont(ofSize: isSlim ? 10 : 11, weight: .bold), maximumPointSize: 16)
        badge.text = "JY"; badge.textColor = .white; badge.textAlignment = .center
        badge.backgroundColor = Self.yamanoteDeep; badge.layer.cornerRadius = isSlim ? 6 : 7; badge.clipsToBounds = true
        let badgeSize: CGFloat = isSlim ? 20 : 24
        NSLayoutConstraint.activate([badge.widthAnchor.constraint(equalToConstant: badgeSize), badge.heightAnchor.constraint(equalToConstant: badgeSize)])

        let titleLabel = UILabel()
        titleLabel.apply(.eyebrow); titleLabel.numberOfLines = 1; titleLabel.textColor = Design.Color.textPrimary
        titleLabel.text = isSlim ? NSLocalizedString("Day Journey", comment: "") : NSLocalizedString("DAY LINE · A DAY IN JAPAN", comment: "")
        countLabel.apply(.figure); countLabel.numberOfLines = 1; countLabel.textColor = Self.yamanoteInk
        countLabel.setContentHuggingPriority(.required, for: .horizontal)

        holidayBadge.apply(.eyebrow)
        holidayBadge.text = NSLocalizedString("Holiday badge", comment: "Short Japanese symbol for a national holiday")
        holidayBadge.textColor = Design.Color.error
        holidayBadge.backgroundColor = Design.Color.statusFill(Design.Color.error)
        holidayBadge.layer.cornerRadius = Design.Radius.badge
        holidayBadge.clipsToBounds = true
        holidayBadge.setContentCompressionResistancePriority(.required, for: .horizontal)
        holidayBadge.accessibilityIdentifier = "today_holiday_badge"
        holidayBadge.isHidden = true
        let headerSpacer = UIView(); headerSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let header = UIStackView(arrangedSubviews: [badge, titleLabel, holidayBadge, headerSpacer, countLabel])
        header.alignment = .center; header.spacing = Design.Spacing.s; header.translatesAutoresizingMaskIntoConstraints = false
        addSubview(header)

        scrollView.showsHorizontalScrollIndicator = false; scrollView.alwaysBounceHorizontal = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scrollView)
        canvas.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(canvas)

        let railTrack = UIView()
        railTrack.backgroundColor = Design.Color.surfaceTint; railTrack.layer.cornerRadius = isSlim ? 2 : 3; railTrack.translatesAutoresizingMaskIntoConstraints = false
        canvas.addSubview(railTrack)

        trainBadge.backgroundColor = Self.yamanoteDeep; trainBadge.layer.cornerRadius = 11; trainBadge.translatesAutoresizingMaskIntoConstraints = false
        trainBadge.isHidden = isSlim
        let trainIcon = UIImageView(image: UIImage(systemName: "tram.fill"))
        trainIcon.tintColor = .white; trainIcon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 11, weight: .bold)
        trainIcon.translatesAutoresizingMaskIntoConstraints = false
        trainBadge.addSubview(trainIcon); canvas.addSubview(trainBadge)

        let nodesStack = UIStackView()
        nodesStack.axis = .horizontal; nodesStack.spacing = isSlim ? 6 : 4; nodesStack.alignment = .top
        nodesStack.translatesAutoresizingMaskIntoConstraints = false
        canvas.addSubview(nodesStack)
        let initialWidth = currentNodeWidth
        for id in DayStationID.allCases {
            let node = TodayStationNodeView(id: id, slim: isSlim)
            let widthConstraint = node.widthAnchor.constraint(equalToConstant: initialWidth)
            widthConstraint.isActive = true
            nodeWidthConstraints.append(widthConstraint)
            node.addAction(UIAction { [weak self] _ in self?.onSelectStation?(id) }, for: .touchUpInside)
            nodeViews[id] = node; nodesStack.addArrangedSubview(node)
        }

        let trainX = trainBadge.centerXAnchor.constraint(equalTo: canvas.leadingAnchor, constant: initialWidth / 2); trainCenterX = trainX
        let leading = railTrack.leadingAnchor.constraint(equalTo: nodesStack.leadingAnchor, constant: initialWidth / 2); railLeading = leading
        let trailing = railTrack.trailingAnchor.constraint(equalTo: nodesStack.trailingAnchor, constant: -initialWidth / 2); railTrailing = trailing
        let centerY = railTrack.centerYAnchor.constraint(equalTo: nodesStack.topAnchor, constant: railVerticalOffset); railCenterY = centerY
        let headerSideInset = isSlim ? Design.Spacing.m : Design.Spacing.l
        let nodesTopOffset: CGFloat = isSlim ? 2 : 24
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.m),
            header.leadingAnchor.constraint(equalTo: leadingAnchor, constant: headerSideInset),
            header.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -headerSideInset),
            scrollView.topAnchor.constraint(equalTo: header.bottomAnchor, constant: isSlim ? Design.Spacing.xs : Design.Spacing.s),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: isSlim ? -Design.Spacing.s : -Design.Spacing.m),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor), scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.heightAnchor.constraint(equalTo: canvas.heightAnchor),
            canvas.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            canvas.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            canvas.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: Design.Spacing.m),
            canvas.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -Design.Spacing.m),
            nodesStack.topAnchor.constraint(equalTo: canvas.topAnchor, constant: nodesTopOffset),
            nodesStack.leadingAnchor.constraint(equalTo: canvas.leadingAnchor), nodesStack.trailingAnchor.constraint(equalTo: canvas.trailingAnchor),
            nodesStack.bottomAnchor.constraint(equalTo: canvas.bottomAnchor, constant: -4),
            centerY, leading, trailing,
            railTrack.heightAnchor.constraint(equalToConstant: isSlim ? 4 : 6),
            trainBadge.topAnchor.constraint(equalTo: canvas.topAnchor),
            trainBadge.widthAnchor.constraint(equalToConstant: 26), trainBadge.heightAnchor.constraint(equalToConstant: 22), trainX,
            trainIcon.centerXAnchor.constraint(equalTo: trainBadge.centerXAnchor), trainIcon.centerYAnchor.constraint(equalTo: trainBadge.centerYAnchor)
        ])
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: TodayDayLineView, _) in
            view.updateNodeWidths()
        }
    }

    private func updateNodeWidths() {
        let width = currentNodeWidth
        nodeWidthConstraints.forEach { $0.constant = width }
        railLeading?.constant = width / 2
        railTrailing?.constant = -width / 2
        railCenterY?.constant = railVerticalOffset
        let step = width + (style == .slim ? 6 : 4)
        let fIdx = DayStationID.allCases.firstIndex(of: lastFocusedStationID) ?? 0
        trainCenterX?.constant = width / 2 + CGFloat(fIdx) * step
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ state: DayJourneyState) {
        lastFocusedStationID = state.focusedStationID
        countLabel.text = "\(state.completedCount)/\(state.totalCount) 済"
        holidayBadge.isHidden = !state.showsHolidayIdentity
        holidayBadge.accessibilityLabel = state.holidayName
        for item in state.stations {
            nodeViews[item.id]?.configure(item, isFocused: item.id == state.focusedStationID, bounceStamp: item.id == state.justCompletedStationID)
        }
        let width = currentNodeWidth
        let step = width + (style == .slim ? 6 : 4)
        let fIdx = DayStationID.allCases.firstIndex(of: state.focusedStationID) ?? 0
        let targetX = width / 2 + CGFloat(fIdx) * step
        let animate = hasPositionedOnce && !UIAccessibility.isReduceMotionEnabled && window != nil
        hasPositionedOnce = true
        trainCenterX?.constant = targetX
        if animate {
            UIView.animate(withDuration: 0.45, delay: 0, usingSpringWithDamping: 0.72, initialSpringVelocity: 0.4) { self.canvas.layoutIfNeeded() }
        }

        DispatchQueue.main.async { [weak self] in
            guard let self, self.scrollView.bounds.width > 0 else { return }
            let centered = targetX + Design.Spacing.m - self.scrollView.bounds.width / 2
            let maxOff = max(0, self.scrollView.contentSize.width - self.scrollView.bounds.width)
            self.scrollView.setContentOffset(CGPoint(x: min(max(0, centered), maxOff), y: 0), animated: animate)
        }
        if state.justCompletedStationID != nil { fireConfetti() }
    }

    private func fireConfetti() {
        guard !UIAccessibility.isReduceMotionEnabled, bounds.width > 0 else { return }
        let emitter = CAEmitterLayer()
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: 40); emitter.emitterShape = .line
        emitter.emitterSize = CGSize(width: bounds.width * 0.7, height: 1)
        let img = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 6)).image { UIColor.white.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 10, height: 6)) }.cgImage
        let palette: [UIColor] = [Self.yamanoteGreen, Self.hankoRed, .systemPink, .systemYellow, Design.Color.accent]
        emitter.emitterCells = palette.map { color in
            let c = CAEmitterCell()
            c.birthRate = 14; c.lifetime = 1.2; c.velocity = 135; c.velocityRange = 45
            c.emissionLongitude = .pi * 0.5; c.emissionRange = .pi * 0.7
            c.spin = 3.5; c.spinRange = 2; c.scale = 0.5; c.scaleRange = 0.25
            c.color = color.cgColor; c.contents = img
            return c
        }
        layer.addSublayer(emitter)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { emitter.birthRate = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { emitter.removeFromSuperlayer() }
    }
}

private final class TodayStationNodeView: UIControl {
    static var timeFont: UIFont {
        UIFontMetrics(forTextStyle: .caption2).scaledFont(for: .monospacedDigitSystemFont(ofSize: 10, weight: .semibold), maximumPointSize: 16)
    }

    private let timeLabel = UILabel(), pulseRing = UIView(), circle = UIView(), icon = UIImageView()
    private let stampLabel = UILabel(), jpLabel = UILabel(), subLabel = UILabel()
    private let slim: Bool
    private var lastStatus: DayStationStatus = .upcoming
    private var lastFocused = false

    init(id: DayStationID, slim: Bool = false) {
        self.slim = slim
        super.init(frame: .zero)
        accessibilityIdentifier = "today_station_\(id.rawValue)"; isAccessibilityElement = true; accessibilityTraits = .button

        timeLabel.font = Self.timeFont
        timeLabel.adjustsFontForContentSizeCategory = true
        timeLabel.textColor = Design.Color.textSecondary; timeLabel.textAlignment = .center
        timeLabel.isHidden = slim
        pulseRing.layer.cornerRadius = 22; pulseRing.layer.borderWidth = 2
        pulseRing.translatesAutoresizingMaskIntoConstraints = false
        let circleSize: CGFloat = slim ? 34 : 36
        circle.layer.cornerRadius = circleSize / 2; circle.layer.borderWidth = 2; circle.translatesAutoresizingMaskIntoConstraints = false
        icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: slim ? 13 : 14, weight: .semibold)
        icon.translatesAutoresizingMaskIntoConstraints = false; circle.addSubview(icon)

        stampLabel.text = "済"; stampLabel.font = Design.TextRole.mincho(size: 10, style: .caption2, maximum: 12)
        stampLabel.textColor = TodayDayLineView.hankoRed; stampLabel.textAlignment = .center; stampLabel.backgroundColor = Design.Color.surface
        stampLabel.layer.cornerRadius = 9; stampLabel.layer.borderWidth = 1.5
        stampLabel.clipsToBounds = true
        stampLabel.isHidden = true; stampLabel.translatesAutoresizingMaskIntoConstraints = false

        jpLabel.font = Design.TextRole.weighted(slim ? .caption2 : .caption1, weight: slim ? .semibold : .bold)
        jpLabel.adjustsFontForContentSizeCategory = true
        jpLabel.textColor = Design.Color.textPrimary
        jpLabel.textAlignment = .center; jpLabel.numberOfLines = 1; jpLabel.adjustsFontSizeToFitWidth = true; jpLabel.minimumScaleFactor = 0.78
        subLabel.font = Design.TextRole.weighted(.caption2, weight: .medium)
        subLabel.adjustsFontForContentSizeCategory = true
        subLabel.textColor = Design.Color.textSecondary
        subLabel.textAlignment = .center; subLabel.numberOfLines = 1; subLabel.adjustsFontSizeToFitWidth = true; subLabel.minimumScaleFactor = 0.8
        subLabel.isHidden = slim

        let holder = UIView(); holder.isUserInteractionEnabled = false; holder.translatesAutoresizingMaskIntoConstraints = false
        [pulseRing, circle, stampLabel].forEach(holder.addSubview)

        let col = UIStackView(arrangedSubviews: [timeLabel, holder, jpLabel, subLabel])
        col.axis = .vertical; col.alignment = .center; col.spacing = 2; col.isUserInteractionEnabled = false; col.translatesAutoresizingMaskIntoConstraints = false
        addSubview(col)
        NSLayoutConstraint.activate([
            col.topAnchor.constraint(equalTo: topAnchor), col.bottomAnchor.constraint(equalTo: bottomAnchor),
            col.leadingAnchor.constraint(equalTo: leadingAnchor), col.trailingAnchor.constraint(equalTo: trailingAnchor),
            holder.widthAnchor.constraint(equalToConstant: 46), holder.heightAnchor.constraint(equalToConstant: 44),
            pulseRing.centerXAnchor.constraint(equalTo: holder.centerXAnchor), pulseRing.centerYAnchor.constraint(equalTo: holder.centerYAnchor),
            pulseRing.widthAnchor.constraint(equalToConstant: 44), pulseRing.heightAnchor.constraint(equalToConstant: 44),
            circle.centerXAnchor.constraint(equalTo: holder.centerXAnchor), circle.centerYAnchor.constraint(equalTo: holder.centerYAnchor),
            circle.widthAnchor.constraint(equalToConstant: circleSize), circle.heightAnchor.constraint(equalToConstant: circleSize),
            icon.centerXAnchor.constraint(equalTo: circle.centerXAnchor), icon.centerYAnchor.constraint(equalTo: circle.centerYAnchor),
            stampLabel.widthAnchor.constraint(equalToConstant: 18), stampLabel.heightAnchor.constraint(equalToConstant: 18),
            stampLabel.topAnchor.constraint(equalTo: holder.topAnchor, constant: 1), stampLabel.trailingAnchor.constraint(equalTo: holder.trailingAnchor, constant: -1)
        ])
        applyBorderColors()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: TodayStationNodeView, _) in
            view.applyBorderColors()
        }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func applyBorderColors() {
        let trait = traitCollection
        pulseRing.layer.borderColor = TodayDayLineView.yamanoteGreen.resolvedColor(with: trait).cgColor
        stampLabel.layer.borderColor = TodayDayLineView.hankoRed.resolvedColor(with: trait).cgColor
        let circleBorder: UIColor
        switch lastStatus {
        case .done: circleBorder = lastFocused ? Design.Color.accent : TodayDayLineView.yamanoteGreen
        case .current: circleBorder = TodayDayLineView.yamanoteGreen
        case .missed: circleBorder = lastFocused ? Design.Color.accent : Design.Color.warning
        case .upcoming: circleBorder = lastFocused ? Design.Color.accent : Design.Color.separator
        }
        circle.layer.borderColor = circleBorder.resolvedColor(with: trait).cgColor
    }

    func configure(_ item: DayStationItem, isFocused: Bool, bounceStamp: Bool) {
        lastStatus = item.status
        lastFocused = isFocused
        timeLabel.text = item.startTime; icon.image = UIImage(systemName: item.symbolName)
        if slim {
            jpLabel.text = item.localizedTitle
        } else {
            jpLabel.text = item.railLabel; subLabel.text = item.localizedTitle
            subLabel.alpha = (item.localizedTitle == item.railLabel || item.localizedTitle == item.japaneseTitle) ? 0 : 1
        }
        pulseRing.layer.removeAllAnimations(); pulseRing.isHidden = item.status != .current
        stampLabel.isHidden = item.status != .done
        alpha = (item.status == .upcoming && !isFocused) ? 0.62 : 1.0

        switch item.status {
        case .done:
            circle.backgroundColor = TodayDayLineView.yamanoteDeep; icon.tintColor = .white
        case .current:
            circle.backgroundColor = Design.Color.accent; icon.tintColor = Design.Color.onAccent
            if !UIAccessibility.isReduceMotionEnabled {
                let p = CABasicAnimation(keyPath: "transform.scale")
                p.fromValue = 0.94; p.toValue = 1.12; p.duration = 1.15; p.autoreverses = true; p.repeatCount = .infinity
                pulseRing.layer.add(p, forKey: "pulse")
            }
        case .missed:
            circle.backgroundColor = Design.Color.surface; icon.tintColor = Design.Color.warning
        case .upcoming:
            circle.backgroundColor = Design.Color.surfaceTint; icon.tintColor = Design.Color.textSecondary
        }
        applyBorderColors()
        if bounceStamp && !UIAccessibility.isReduceMotionEnabled {
            let pop = CASpringAnimation(keyPath: "transform.scale")
            pop.fromValue = 1.85; pop.toValue = 1.0; pop.damping = 10; pop.stiffness = 180; pop.duration = pop.settlingDuration
            stampLabel.layer.add(pop, forKey: "stampPop")
        }
        jpLabel.textColor = isFocused ? Design.Color.accent : Design.Color.textPrimary
        accessibilityTraits = isFocused ? [.button, .selected] : .button
        accessibilityLabel = [item.japaneseTitle, item.localizedTitle == item.japaneseTitle ? nil : item.localizedTitle, item.timeRange]
            .compactMap { $0 }.joined(separator: ", ")
        switch item.status {
        case .current:  accessibilityValue = NSLocalizedString("CURRENT STATION", comment: "")
        case .done:     accessibilityValue = NSLocalizedString("DONE · 済", comment: "")
        case .missed:   accessibilityValue = NSLocalizedString("CATCH UP", comment: "")
        case .upcoming: accessibilityValue = NSLocalizedString("UPCOMING", comment: "")
        }
    }
}

// MARK: - Current / Focused Station Action Card

final class TodayStationActionCardView: UIView {
    var onStart: ((DayStationID) -> Void)?

    private var stationID: DayStationID = .wake
    private let statusBadge = InsetPillLabel(), timeLabel = UILabel(), recTag = InsetPillLabel()
    private let titleLabel = UILabel(), goalLabel = UILabel(), subtitleLabel = UILabel()
    private let primaryButton = UIButton(type: .system)

    override init(frame: CGRect) {
        super.init(frame: frame)
        applyCardSurface(radius: Design.Radius.card, background: Design.Color.surface, borderColor: Design.Color.accent, borderWidth: 1.5)
        accessibilityIdentifier = "today_station_action_card"

        for b in [statusBadge, recTag] {
            b.apply(.eyebrow); b.numberOfLines = 1
            b.setContentHuggingPriority(.required, for: .horizontal)
            b.setContentCompressionResistancePriority(.required, for: .horizontal)
            b.layer.cornerRadius = Design.Radius.badge; b.clipsToBounds = true
        }
        recTag.textColor = Design.Color.accent; recTag.backgroundColor = Design.Color.statusFill(Design.Color.accent); recTag.isHidden = true
        timeLabel.apply(.metadata); timeLabel.numberOfLines = 1
        let spacer = UIView(); spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let topRow = UIStackView(arrangedSubviews: [statusBadge, timeLabel, spacer, recTag])
        topRow.alignment = .center; topRow.spacing = Design.Spacing.s

        titleLabel.apply(.eyebrow); titleLabel.textColor = Design.Color.textSecondary
        goalLabel.apply(.headword); goalLabel.font = Design.TextRole.weighted(.title3, weight: .bold)
        subtitleLabel.apply(.reading)

        primaryButton.heightAnchor.constraint(greaterThanOrEqualToConstant: Design.HitTarget.minimum).isActive = true
        primaryButton.enableAdaptiveCornerStyle(); primaryButton.accessibilityIdentifier = "today_station_cta"
        primaryButton.addAction(UIAction { [weak self] _ in guard let self else { return }; self.onStart?(self.stationID) }, for: .primaryActionTriggered)

        let stack = UIStackView(arrangedSubviews: [topRow, titleLabel, goalLabel, subtitleLabel, primaryButton])
        stack.axis = .vertical; stack.spacing = Design.Spacing.xs
        stack.setCustomSpacing(Design.Spacing.s, after: topRow); stack.setCustomSpacing(Design.Spacing.m, after: subtitleLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false; addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.l),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.l),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.l),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.l)
        ])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ item: DayStationItem) {
        stationID = item.id
        let (tint, badge): (UIColor, String) = {
            switch item.status {
            case .current:  return (Design.Color.accent, NSLocalizedString("CURRENT STATION", comment: ""))
            case .done:     return (Design.Color.success, NSLocalizedString("DONE · 済", comment: ""))
            case .missed:   return (Design.Color.warning, NSLocalizedString("CATCH UP", comment: ""))
            case .upcoming: return (Design.Color.textSecondary, NSLocalizedString("UPCOMING", comment: ""))
            }
        }()
        statusBadge.text = badge; statusBadge.textColor = tint; statusBadge.backgroundColor = Design.Color.statusFill(tint)
        let borderColor = item.status == .upcoming ? Design.Color.separator : tint
        observeAdaptiveBorder { borderColor }
        timeLabel.text = item.timeRange
        recTag.isHidden = item.recommendationTag == nil; recTag.text = item.recommendationTag
        titleLabel.text = item.localizedTitle == item.japaneseTitle ? item.japaneseTitle : "\(item.japaneseTitle) · \(item.localizedTitle)"
        goalLabel.text = item.microGoal; subtitleLabel.text = item.subtitle
        var cfg = Design.Button.primary(title: item.ctaTitle, systemImage: "arrow.right", traits: traitCollection)
        cfg.imagePlacement = .trailing; primaryButton.configuration = cfg
    }
}

// MARK: - Day Progress & End-of-Day Footer

final class TodayDayFooterView: UIView {
    private let percentLabel = UILabel(), headlineLabel = UILabel(), hintLabel = UILabel()
    private let track = UIView(), fill = UIView()
    private var fillWidth: NSLayoutConstraint?, displayedPercent = 0, timer: Timer?

    override init(frame: CGRect) {
        super.init(frame: frame)
        applyCardSurface(radius: Design.Radius.card); accessibilityIdentifier = "today_day_footer"

        percentLabel.font = Design.TextRole.mincho(size: 28, style: .title2, maximum: 38)
        percentLabel.textColor = Design.Color.accent; percentLabel.setContentHuggingPriority(.required, for: .horizontal)
        headlineLabel.apply(.title); hintLabel.apply(.metadata)

        let textCol = UIStackView(arrangedSubviews: [headlineLabel, hintLabel]); textCol.axis = .vertical; textCol.spacing = 2
        let topRow = UIStackView(arrangedSubviews: [textCol, percentLabel]); topRow.alignment = .center; topRow.spacing = Design.Spacing.m

        track.backgroundColor = Design.Color.surfaceTint; track.layer.cornerRadius = 4; track.clipsToBounds = true; track.translatesAutoresizingMaskIntoConstraints = false
        fill.backgroundColor = Design.Color.accent; fill.layer.cornerRadius = 4; fill.translatesAutoresizingMaskIntoConstraints = false
        track.addSubview(fill)
        let w = fill.widthAnchor.constraint(equalTo: track.widthAnchor, multiplier: 0.02); fillWidth = w
        NSLayoutConstraint.activate([track.heightAnchor.constraint(equalToConstant: 8), fill.topAnchor.constraint(equalTo: track.topAnchor),
                                     fill.bottomAnchor.constraint(equalTo: track.bottomAnchor), fill.leadingAnchor.constraint(equalTo: track.leadingAnchor), w])

        let col = UIStackView(arrangedSubviews: [topRow, track]); col.axis = .vertical; col.spacing = Design.Spacing.m; col.translatesAutoresizingMaskIntoConstraints = false
        addSubview(col)
        NSLayoutConstraint.activate([
            col.topAnchor.constraint(equalTo: topAnchor, constant: Design.Spacing.l),
            col.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Design.Spacing.l),
            col.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Design.Spacing.l),
            col.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Design.Spacing.l)
        ])
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    deinit { timer?.invalidate() }

    func configure(_ state: DayJourneyState) {
        headlineLabel.text = state.footerHeadline; hintLabel.text = state.footerHint
        fillWidth?.isActive = false
        let w = fill.widthAnchor.constraint(equalTo: track.widthAnchor, multiplier: max(0.02, min(1.0, CGFloat(state.completionPercent) / 100.0)))
        w.isActive = true; fillWidth = w
        let tint = state.completionPercent == 100 ? Design.Color.success : Design.Color.accent
        fill.backgroundColor = tint; percentLabel.textColor = tint
        animatePercent(to: state.completionPercent)
    }

    private func animatePercent(to target: Int) {
        let loc = AppLanguage.current.locale
        timer?.invalidate()
        guard target != displayedPercent, !UIAccessibility.isReduceMotionEnabled, window != nil else {
            displayedPercent = target; percentLabel.text = "\(target.formatted(.number.locale(loc)))%"; return
        }
        let start = displayedPercent; var step = 0
        timer = Timer.scheduledTimer(withTimeInterval: 0.03, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            step += 1
            let val = start + Int((Double(target - start) * Double(step) / 12.0).rounded())
            self.displayedPercent = val; self.percentLabel.text = "\(val.formatted(.number.locale(loc)))%"
            if step >= 12 { t.invalidate() }
        }
    }
}
