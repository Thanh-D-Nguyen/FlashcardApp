import GoogleMobileAds
import UIKit
import XCTest
@testable import FlashcardApp

final class ProUsageGateTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var tokyoCalendar: Calendar!

    override func setUp() {
        super.setUp()
        suiteName = "ProUsageGateTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        tokyoCalendar = cal
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    private func date(year: Int, month: Int, day: Int, hour: Int, minute: Int = 0) -> Date {
        tokyoCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    func test_dailyCounterAllowsFiveSharedUsesAcrossScanVoiceHandwritingAndBlocksSixth() {
        let now = date(year: 2026, month: 12, day: 7, hour: 10)
        let counter = ProDailyUsageCounter(defaults: defaults, calendar: tokyoCalendar, now: { now })
        let gate = ProFeatureGate(isPro: { false }, dailyCounter: counter)

        XCTAssertEqual(gate.remainingDailyToolUses, 5)
        XCTAssertTrue(gate.consumeDailyToolUse(.scan))
        XCTAssertTrue(gate.consumeDailyToolUse(.voice))
        XCTAssertTrue(gate.consumeDailyToolUse(.handwriting))
        XCTAssertTrue(gate.consumeDailyToolUse(.scan))
        XCTAssertTrue(gate.consumeDailyToolUse(.scan))
        XCTAssertEqual(gate.remainingDailyToolUses, 0)

        XCTAssertFalse(gate.consumeDailyToolUse(.scan), "6th daily use must be gated for free learners")
        XCTAssertFalse(gate.consumeDailyToolUse(.voice), "Limit is shared across scan, voice, and handwriting")
        XCTAssertFalse(gate.consumeDailyToolUse(.handwriting))
        XCTAssertEqual(counter.usedToday, 5, "Rejected attempts must not inflate count past limit")
    }

    func test_dailyCounterResetsOnNextLocalCalendarDay() {
        var current = date(year: 2026, month: 12, day: 7, hour: 23, minute: 59)
        let counter = ProDailyUsageCounter(defaults: defaults, calendar: tokyoCalendar, now: { current })
        let gate = ProFeatureGate(isPro: { false }, dailyCounter: counter)

        for _ in 0..<5 {
            XCTAssertTrue(gate.consumeDailyToolUse(.scan))
        }
        XCTAssertFalse(gate.consumeDailyToolUse(.scan))

        // Two minutes later crosses local midnight into Dec 8.
        current = date(year: 2026, month: 12, day: 8, hour: 0, minute: 1)
        XCTAssertEqual(counter.usedToday, 0)
        XCTAssertEqual(gate.remainingDailyToolUses, 5)
        XCTAssertTrue(gate.consumeDailyToolUse(.scan))
        XCTAssertEqual(gate.remainingDailyToolUses, 4)
    }

    func test_proUserHasUnlimitedScanVoiceHandwriting() {
        let now = date(year: 2026, month: 12, day: 7, hour: 12)
        let counter = ProDailyUsageCounter(defaults: defaults, calendar: tokyoCalendar, now: { now })
        let gate = ProFeatureGate(isPro: { true }, dailyCounter: counter)

        XCTAssertNil(gate.remainingDailyToolUses, "nil signals unlimited for Pro")
        for _ in 0..<20 {
            XCTAssertTrue(gate.consumeDailyToolUse(.scan))
            XCTAssertTrue(gate.consumeDailyToolUse(.voice))
            XCTAssertTrue(gate.consumeDailyToolUse(.handwriting))
        }
        XCTAssertEqual(counter.usedToday, 0, "Pro turns do not consume free counter")
    }

    func test_lessonGatingKeepsJ5FreeAndGatesJ4ThroughJ1ForFreeUsers() {
        let freeGate = ProFeatureGate(isPro: { false }, dailyCounter: ProDailyUsageCounter(defaults: defaults))

        XCTAssertFalse(freeGate.requiresPro(lessonLevelCode: "J5"))
        XCTAssertTrue(freeGate.canAccessLesson(levelCode: "J5"))
        XCTAssertTrue(freeGate.canAccessLesson(levelCode: "j5 "))

        for level in ["J4", "J3", "J2", "J1", "J1+"] {
            XCTAssertTrue(freeGate.requiresPro(lessonLevelCode: level), "\(level) requires Pro")
            XCTAssertFalse(freeGate.canAccessLesson(levelCode: level), "\(level) must be gated for free learners")
        }

        // Unknown codes stay unlocked rather than falsely blocking unknown content.
        XCTAssertFalse(freeGate.requiresPro(lessonLevelCode: "UNKNOWN"))
        XCTAssertTrue(freeGate.canAccessLesson(levelCode: "UNKNOWN"))
    }

    func test_onlyTheReviewedJ4SampleIsFree() {
        let gate = ProFeatureGate(isPro: { false })
        XCTAssertTrue(gate.canAccessLesson(levelCode: "J4", slug: "j4-01-greetings-intro"))
        XCTAssertFalse(gate.canAccessLesson(levelCode: "J4", slug: "another-lesson"))
        XCTAssertFalse(gate.canAccessLesson(levelCode: "J3", slug: "j4-01-greetings-intro"))
        XCTAssertFalse(gate.canAccessLesson(levelCode: "", slug: "j4-01-greetings-intro"))
    }

    func test_proUserCanAccessAllLessonLevels() {
        let proGate = ProFeatureGate(isPro: { true }, dailyCounter: ProDailyUsageCounter(defaults: defaults))

        for level in ["J5", "J4", "J3", "J2", "J1", "J1+"] {
            XCTAssertTrue(proGate.canAccessLesson(levelCode: level))
        }
    }

    func test_fsrsReviewAndBasicDictionarySearchAreNeverLocked() {
        let freeGate = ProFeatureGate(isPro: { false }, dailyCounter: ProDailyUsageCounter(defaults: defaults))
        let proGate = ProFeatureGate(isPro: { true }, dailyCounter: ProDailyUsageCounter(defaults: defaults))

        XCTAssertTrue(freeGate.canReviewFlashcards)
        XCTAssertTrue(freeGate.canSearchDictionary)
        XCTAssertTrue(proGate.canReviewFlashcards)
        XCTAssertTrue(proGate.canSearchDictionary)
        XCTAssertTrue(freeGate.shouldShowAds)
        XCTAssertFalse(proGate.shouldShowAds)
    }

    @MainActor
    func test_adsServiceDisablesAdsAndBannerCollapsesWhenProIsActive() {
        var pro = false
        let adsService = AdsService(enabled: true, isPro: { pro }, update: { $0(nil) }, form: { _ in })

        XCTAssertFalse(pro)
        pro = true
        XCTAssertFalse(adsService.canLoadAds)
        XCTAssertFalse(adsService.privacyOptionsRequired)

        var allowAds = true
        let bannerView = AdsBannerView(owner: UIViewController(), canLoadAds: { allowAds })
        let banner = BannerView()
        banner.adSize = AdSizeBanner
        bannerView.bannerViewDidReceiveAd(banner)
        XCTAssertGreaterThan(bannerView.bannerHeight, 0)

        allowAds = false
        NotificationCenter.default.post(name: AdsService.stateDidChange, object: nil)
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(bannerView.bannerHeight, 0, "Banner collapses immediately when Pro disables ads")
    }
}
