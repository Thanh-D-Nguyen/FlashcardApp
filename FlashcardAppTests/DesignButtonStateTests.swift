import XCTest
@testable import FlashcardApp

/// A disabled design-system button stays readable (UIKit's default grey is about 1.7:1 on paper) and gets its own colors
/// back once enabled, even when the caller only flips `isEnabled` without setting a new configuration.
final class DesignButtonStateTests: XCTestCase {
    private var window: UIWindow!

    override func tearDown() {
        window = nil
        super.tearDown()
    }

    /// UIKit runs a button's update handler only while it is on screen.
    private func host(_ button: UIButton) -> UIButton {
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 200))
        window.addSubview(button)
        button.frame = CGRect(x: 20, y: 20, width: 300, height: 52)
        window.makeKeyAndVisible()
        settle(button)
        return button
    }

    private func settle(_ button: UIButton) {
        button.setNeedsUpdateConfiguration()
        button.updateConfiguration()
        button.layoutIfNeeded()
    }

    private func makeButton() -> UIButton {
        let button = UIButton(configuration: Design.Button.primary(title: "Continue"))
        button.enableAdaptiveCornerStyle()
        return host(button)
    }

    func test_disabledPrimaryButtonUsesReadableColorsAndRestoresItsOwnWhenEnabled() throws {
        let button = makeButton()
        let original = try XCTUnwrap(button.configuration)
        button.isEnabled = false
        settle(button)
        var configuration = try XCTUnwrap(button.configuration)
        XCTAssertTrue(configuration.baseForegroundColor === Design.Color.disabledForeground)
        XCTAssertTrue(configuration.background.backgroundColor === Design.Color.disabledFill)
        let title = try XCTUnwrap(configuration.titleTextAttributesTransformer)
        XCTAssertTrue(title(AttributeContainer()).uiKit.foregroundColor === Design.Color.disabledForeground,
                      "The title color is explicit so UIKit's disabled fade does not apply")

        button.isEnabled = true
        settle(button)
        configuration = try XCTUnwrap(button.configuration)
        XCTAssertTrue(configuration.baseForegroundColor === original.baseForegroundColor)
        XCTAssertTrue(configuration.baseBackgroundColor === original.baseBackgroundColor)
        XCTAssertEqual(configuration.titleTextAttributesTransformer == nil, original.titleTextAttributesTransformer == nil)
        // What is drawn is the accent fill again, not UIKit's or our disabled grey.
        let fill = try XCTUnwrap(Self.pixel(of: button, at: CGPoint(x: 40, y: 26)))
        let accent = Design.Color.accent.resolvedColor(with: button.traitCollection)
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        accent.getRed(&r, green: &g, blue: &b, alpha: &a)
        XCTAssertEqual(fill.0, r, accuracy: 0.06)
        XCTAssertEqual(fill.1, g, accuracy: 0.06)
        XCTAssertEqual(fill.2, b, accuracy: 0.06)
    }

    private static func pixel(of view: UIView, at point: CGPoint) -> (CGFloat, CGFloat, CGFloat)? {
        view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(bounds: view.bounds, format: format).image { _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
        }
        // The renderer may use extended-range 16-bit floating-point channels. Convert the sampled pixel to 8-bit sRGB.
        let sample = CGRect(origin: point, size: CGSize(width: 1, height: 1))
        let rgba = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let pixel = image.cgImage?.cropping(to: sample),
              let sRGB = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: sRGB, bitmapInfo: rgba),
              let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return (CGFloat(bytes[0]) / 255, CGFloat(bytes[1]) / 255, CGFloat(bytes[2]) / 255)
    }

    func test_aConfigurationSetWhileDisabledIsTheOneRestored() throws {
        let button = makeButton()
        button.isEnabled = false
        settle(button)
        let secondary = Design.Button.secondary(title: "Later")
        button.configuration = secondary
        settle(button)
        XCTAssertTrue(button.configuration?.baseForegroundColor === Design.Color.disabledForeground)

        button.isEnabled = true
        settle(button)
        XCTAssertTrue(button.configuration?.baseForegroundColor === secondary.baseForegroundColor)
        XCTAssertTrue(button.configuration?.baseBackgroundColor === secondary.baseBackgroundColor)
    }

    func test_aButtonWithItsOwnUpdateHandlerKeepsIt() {
        let button = UIButton(configuration: .plain())
        var calls = 0
        button.configurationUpdateHandler = { _ in calls += 1 }
        button.enableAdaptiveCornerStyle()
        _ = host(button)
        button.isEnabled = false
        settle(button)
        XCTAssertGreaterThan(calls, 0)
        XCTAssertFalse(button.configuration?.baseForegroundColor === Design.Color.disabledForeground)
    }

    /// Light-mode text tokens on the paper surfaces they are used on, measured with the WCAG 2.x formula.
    func test_secondaryAndPlaceholderTextReachAAOnPaperSurfaces() {
        let light = UITraitCollection(userInterfaceStyle: .light)
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        for traits in [light, dark] {
            for surface in [Design.Color.background, Design.Color.surface, Design.Color.surfaceTint] {
                for text in [Design.Color.textSecondary, Design.Color.placeholder, Design.Color.disabledForeground] {
                    let ratio = Self.contrast(text.resolvedColor(with: traits), surface.resolvedColor(with: traits))
                    XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(text) on \(surface) in \(traits.userInterfaceStyle.rawValue)")
                }
            }
        }
    }

    private static func contrast(_ foreground: UIColor, _ background: UIColor) -> CGFloat {
        func luminance(_ color: UIColor) -> CGFloat {
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            let channel = { (value: CGFloat) in value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
            return 0.2126 * channel(red) + 0.7152 * channel(green) + 0.0722 * channel(blue)
        }
        // Translucent system colors (dark secondaryLabel) are composited over the surface first.
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        foreground.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        var bgRed: CGFloat = 0, bgGreen: CGFloat = 0, bgBlue: CGFloat = 0, bgAlpha: CGFloat = 0
        background.getRed(&bgRed, green: &bgGreen, blue: &bgBlue, alpha: &bgAlpha)
        let composited = UIColor(red: red * alpha + bgRed * (1 - alpha), green: green * alpha + bgGreen * (1 - alpha),
                                 blue: blue * alpha + bgBlue * (1 - alpha), alpha: 1)
        let (a, b) = (luminance(composited), luminance(background))
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
}
