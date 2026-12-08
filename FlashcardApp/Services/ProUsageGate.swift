import Foundation

enum ProDailyTool: String, Equatable, Sendable {
    case scan
    case voice
    case handwriting
}

/// Counts daily uses of scan / voice / handwriting in the learner's local calendar day.
/// Free users get `dailyLimit` shared uses per local day; resets automatically at local midnight.
final class ProDailyUsageCounter {
    static let defaultDailyLimit = 5
    static let usageDidChange = Notification.Name("ProDailyUsageDidChange")

    private let defaults: UserDefaults
    private let calendar: Calendar
    private let now: () -> Date
    private let storageKey: String
    let dailyLimit: Int

    private struct StoredDayCount: Codable {
        let dayKey: String
        let count: Int
    }

    init(defaults: UserDefaults = .standard,
         calendar: Calendar = .autoupdatingCurrent,
         now: @escaping () -> Date = Date.init,
         dailyLimit: Int = ProDailyUsageCounter.defaultDailyLimit,
         storageKey: String = "com.ds.FlashcardApp.pro.dailyToolUsage") {
        self.defaults = defaults
        self.calendar = calendar
        self.now = now
        self.dailyLimit = max(0, dailyLimit)
        self.storageKey = storageKey
    }

    var usedToday: Int {
        let today = dayKey(for: now())
        guard let stored = loadStored(), stored.dayKey == today else {
            return 0
        }
        return max(0, stored.count)
    }

    var remainingToday: Int {
        max(0, dailyLimit - usedToday)
    }

    var hasRemainingToday: Bool {
        remainingToday > 0
    }

    /// Consumes one daily turn if within limit. Returns `true` when allowed (turns 1...dailyLimit),
    /// `false` on turn `dailyLimit + 1` and beyond without incrementing past the limit.
    @discardableResult
    func tryConsume() -> Bool {
        let today = dayKey(for: now())
        let current: Int
        if let stored = loadStored(), stored.dayKey == today {
            current = max(0, stored.count)
        } else {
            current = 0
        }
        guard current < dailyLimit else {
            return false
        }
        save(StoredDayCount(dayKey: today, count: current + 1))
        NotificationCenter.default.post(name: Self.usageDidChange, object: self)
        return true
    }

    func reset() {
        defaults.removeObject(forKey: storageKey)
    }

    private func dayKey(for date: Date) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let year = comps.year ?? 0
        let month = comps.month ?? 0
        let day = comps.day ?? 0
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    private func loadStored() -> StoredDayCount? {
        guard let data = defaults.data(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(StoredDayCount.self, from: data)
    }

    private func save(_ value: StoredDayCount) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: storageKey)
    }
}

// MARK: - Feature Gate

protocol ProFeatureGateProtocol: AnyObject {
    var isPro: Bool { get }
    var shouldShowAds: Bool { get }
    /// FSRS review is free forever — never gated.
    var canReviewFlashcards: Bool { get }
    /// Basic dictionary search is free forever — never gated.
    var canSearchDictionary: Bool { get }
    var dailyFreeToolLimit: Int { get }
    var remainingDailyToolUses: Int? { get }
    func requiresPro(lessonLevelCode: String) -> Bool
    func canAccessLesson(levelCode: String) -> Bool
    @discardableResult func consumeDailyToolUse(_ tool: ProDailyTool) -> Bool
}

extension ProFeatureGateProtocol {
    static func isFreeSample(levelCode: String, slug: String) -> Bool {
        levelCode.uppercased() == "J4" && slug == "j4-01-greetings-intro"
    }

    func canAccessLesson(levelCode: String, slug: String) -> Bool {
        Self.isFreeSample(levelCode: levelCode, slug: slug)
            || ((BJTLessonAPI.levelCodes.contains(levelCode.uppercased()) || requiresPro(lessonLevelCode: levelCode)) && canAccessLesson(levelCode: levelCode))
    }
}

final class ProFeatureGate: ProFeatureGateProtocol {
    static let shared = ProFeatureGate()

    /// J5 is always free; J4 through J1 (and J1+) require Kiokoto Pro.
    private static let proLessonLevels: Set<String> = ["J4", "J3", "J2", "J1", "J1+"]

    private let entitlementProvider: () -> Bool
    private let dailyCounter: ProDailyUsageCounter

    init(entitlementService: ProEntitlementServiceProtocol = ProEntitlementService.shared,
         dailyCounter: ProDailyUsageCounter = ProDailyUsageCounter()) {
        self.entitlementProvider = { entitlementService.isPro }
        self.dailyCounter = dailyCounter
    }

    init(isPro: @escaping () -> Bool, dailyCounter: ProDailyUsageCounter = ProDailyUsageCounter()) {
        self.entitlementProvider = isPro
        self.dailyCounter = dailyCounter
    }

    var isPro: Bool { entitlementProvider() }

    var shouldShowAds: Bool { !isPro }

    /// Product invariant (Council Plan A): FSRS review is NEVER locked.
    var canReviewFlashcards: Bool { true }

    /// Product invariant (Council Plan A): basic dictionary lookup is NEVER locked.
    var canSearchDictionary: Bool { true }

    var dailyFreeToolLimit: Int { dailyCounter.dailyLimit }

    /// `nil` means unlimited (Pro). Otherwise `0...dailyFreeToolLimit`.
    var remainingDailyToolUses: Int? {
        isPro ? nil : dailyCounter.remainingToday
    }

    func requiresPro(lessonLevelCode: String) -> Bool {
        let normalized = lessonLevelCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return Self.proLessonLevels.contains(normalized)
    }

    func canAccessLesson(levelCode: String) -> Bool {
        if !requiresPro(lessonLevelCode: levelCode) {
            return true
        }
        return isPro
    }

    @discardableResult
    func consumeDailyToolUse(_ tool: ProDailyTool) -> Bool {
        if isPro {
            return true
        }
        return dailyCounter.tryConsume()
    }
}
