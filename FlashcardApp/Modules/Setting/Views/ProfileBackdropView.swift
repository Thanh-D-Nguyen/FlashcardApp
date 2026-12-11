import UIKit

/// Decorative backdrop of the Settings (profile) tab: three pale watercolour washes that drift slowly and a few sakura petals
/// falling behind the rows. Everything runs as Core Animation on the render server, so no per-frame main-thread work.
/// The washes and petals are pale enough that every text token on top keeps ≥ 4.5:1 (see the polish2 report). Under Reduce
/// Motion the washes stay still and no petal falls; the view never takes touches or VoiceOver focus.
final class ProfileBackdropView: UIView {
    private struct Wash { let center: CGPoint; let radius: CGFloat; let drift: CGVector; let duration: CFTimeInterval }

    private static let washes = [Wash(center: CGPoint(x: 0.88, y: 0.06), radius: 0.95, drift: CGVector(dx: -0.10, dy: 0.06), duration: 19),
                                 Wash(center: CGPoint(x: 0.08, y: 0.42), radius: 0.85, drift: CGVector(dx: 0.12, dy: -0.05), duration: 23),
                                 Wash(center: CGPoint(x: 0.70, y: 0.92), radius: 0.90, drift: CGVector(dx: -0.08, dy: -0.07), duration: 27)]

    private let washLayers = ProfileBackdropView.washes.map { _ in CAGradientLayer() }
    private var petals = CAEmitterLayer()
    private var laidOutSize = CGSize.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        accessibilityIdentifier = "profile_backdrop"
        backgroundColor = Design.Color.background
        for wash in washLayers {
            wash.type = .radial
            wash.startPoint = CGPoint(x: 0.5, y: 0.5)
            wash.endPoint = CGPoint(x: 1, y: 1)
            layer.addSublayer(wash)
        }
        applyColors()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: ProfileBackdropView, _) in view.applyColors() }
        NotificationCenter.default.addObserver(self, selector: #selector(updateMotion),
                                               name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Light: sakura, ai (indigo) and kin (gold) washes on the paper; Dark: the same hues, deep and quiet.
    private func applyColors() {
        let dark = traitCollection.userInterfaceStyle == .dark
        // Alphas are capped so that even where all three washes and a petal overlap, secondary text stays ≥ 4.5:1.
        let tints: [(UInt32, CGFloat)] = dark ? [(0x5A2F40, 0.22), (0x24406E, 0.26), (0x4A3A1C, 0.20)]
                                              : [(0xF2C4CE, 0.30), (0xBCCBE6, 0.28), (0xF1DFB4, 0.30)]
        for (wash, tint) in zip(washLayers, tints) {
            let color = Design.Color.rgb(tint.0)
            wash.colors = [color.withAlphaComponent(tint.1).cgColor, color.withAlphaComponent(0).cgColor]
        }
        // The tint itself is text-safe even at full opacity, so overlapping petals stay readable.
        let petal = dark ? Design.Color.rgb(0x482531).withAlphaComponent(0.65) : Design.Color.rgb(0xFAD0DA).withAlphaComponent(0.45)
        // Already emitted petals survive an emitterCells change. Replacing the layer clears the old appearance immediately.
        petals.removeFromSuperlayer()
        petals = CAEmitterLayer()
        petals.emitterShape = .line
        petals.birthRate = 0
        petals.emitterCells = [Self.petalCell(color: petal)]
        layoutPetals()
        layer.addSublayer(petals)
        updateMotion()
    }

    private static func petalCell(color: UIColor) -> CAEmitterCell {
        let cell = CAEmitterCell()
        cell.contents = petalImage.cgImage
        // The image is drawn at screen scale: without this a petal would render three times too large.
        cell.contentsScale = petalImage.scale
        cell.color = color.cgColor
        cell.birthRate = 0.6
        cell.lifetime = 40
        // A slow random drift, then a gentle pull downwards: the fall does not depend on the emission angle convention.
        cell.velocity = 8
        cell.velocityRange = 6
        cell.emissionRange = .pi * 2
        cell.yAcceleration = 1.4
        cell.xAcceleration = 1
        cell.spin = 0.5
        cell.spinRange = 1.2
        cell.scale = 0.6
        cell.scaleRange = 0.2
        return cell
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != laidOutSize else { return }
        laidOutSize = bounds.size
        // A new size needs drift paths measured from the new positions.
        washLayers.forEach { $0.removeAnimation(forKey: "drift") }
        let side = max(bounds.width, bounds.height)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (wash, spec) in zip(washLayers, Self.washes) {
            let diameter = side * spec.radius
            wash.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
            wash.position = CGPoint(x: bounds.width * spec.center.x, y: bounds.height * spec.center.y)
        }
        layoutPetals()
        CATransaction.commit()
        updateMotion()
    }

    private func layoutPetals() {
        petals.frame = bounds
        petals.emitterPosition = CGPoint(x: bounds.midX, y: -12)
        petals.emitterSize = CGSize(width: bounds.width * 1.2, height: 1)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateMotion()
    }

    /// Moves only while on screen and while Reduce Motion is off.
    @objc private func updateMotion() {
        let moving = window != nil && !UIAccessibility.isReduceMotionEnabled && bounds.width > 0
        petals.isHidden = !moving
        guard moving else {
            washLayers.forEach { $0.removeAnimation(forKey: "drift") }
            petals.birthRate = 0
            return
        }
        if petals.birthRate == 0 {
            petals.birthRate = 1
            // Start with petals already on their way down instead of an empty sky.
            petals.beginTime = CACurrentMediaTime() - 20
        }
        for (wash, spec) in zip(washLayers, Self.washes) where wash.animation(forKey: "drift") == nil {
            let drift = CABasicAnimation(keyPath: "position")
            drift.fromValue = wash.position
            drift.toValue = CGPoint(x: wash.position.x + bounds.width * spec.drift.dx, y: wash.position.y + bounds.height * spec.drift.dy)
            drift.duration = spec.duration
            drift.autoreverses = true
            drift.repeatCount = .infinity
            drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            wash.add(drift, forKey: "drift")
        }
    }

    /// A five-cut sakura petal: an almond with a small notch at its tip, drawn once.
    private static let petalImage: UIImage = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 28)).image { _ in
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 12, y: 27))
        path.addCurve(to: CGPoint(x: 9, y: 2), controlPoint1: CGPoint(x: 0, y: 20), controlPoint2: CGPoint(x: 1, y: 6))
        path.addLine(to: CGPoint(x: 12, y: 6))
        path.addLine(to: CGPoint(x: 15, y: 2))
        path.addCurve(to: CGPoint(x: 12, y: 27), controlPoint1: CGPoint(x: 23, y: 6), controlPoint2: CGPoint(x: 24, y: 20))
        path.close()
        UIColor.white.setFill()
        path.fill()
    }
}
