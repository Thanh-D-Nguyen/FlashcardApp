import Foundation

/// Central feature flags for iOS releases.
///
/// Surfaces that are web-only or pose App Review 4.2 / 5.3 risk on iOS 1.0 default to `false` here while keeping
/// their underlying modules intact so they can be re-enabled in tests or future releases without deleting code.
struct FeatureFlags: Equatable {
    /// Controls all Loto surfaces in Discover (hero card, entry, countdown, deep-link / debug entry).
    var isLotoEnabled: Bool
    /// Controls the Horoscope ("Tử vi") category tag, filter chip, and articles in Magazine.
    var isMagazineHoroscopeEnabled: Bool

    init(isLotoEnabled: Bool = false, isMagazineHoroscopeEnabled: Bool = false) {
        self.isLotoEnabled = isLotoEnabled
        self.isMagazineHoroscopeEnabled = isMagazineHoroscopeEnabled
    }

    /// Default iOS 1.0 configuration: Loto and Magazine Horoscope are off.
    static let defaultIOS = FeatureFlags(isLotoEnabled: false, isMagazineHoroscopeEnabled: false)

    private static let lock = NSLock()
    private static var overrideFlags: FeatureFlags?

    /// Active flags for the running process.
    ///
    /// Release builds always use `defaultIOS` (unless overridden in memory).
    /// Debug builds also recognize `-EnableLotoAndHoroscope`, `-EnableLoto`, and `-EnableHoroscope` launch arguments
    /// for UI tests and visual verification.
    static var current: FeatureFlags {
        get {
            lock.lock()
            let overridden = overrideFlags
            lock.unlock()
            if let overridden { return overridden }
            #if DEBUG
            let arguments = ProcessInfo.processInfo.arguments
            let both = arguments.contains("-EnableLotoAndHoroscope")
            let loto = both || arguments.contains("-EnableLoto")
            let horoscope = both || arguments.contains("-EnableHoroscope")
            if loto || horoscope {
                return FeatureFlags(isLotoEnabled: loto, isMagazineHoroscopeEnabled: horoscope)
            }
            #endif
            return .defaultIOS
        }
        set {
            lock.lock()
            overrideFlags = newValue
            lock.unlock()
        }
    }

    /// Clears any test override and restores `defaultIOS`.
    static func reset() {
        lock.lock()
        overrideFlags = nil
        lock.unlock()
    }
}
