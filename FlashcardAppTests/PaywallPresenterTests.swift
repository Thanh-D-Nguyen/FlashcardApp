import RxRelay
import RxSwift
import UIKit
import XCTest
@testable import FlashcardApp

private final class PaywallWireframeSpy: PaywallWireframeInterface {
    private(set) var closedCount = 0
    private(set) var termsOpenedCount = 0
    private(set) var privacyOpenedCount = 0
    private(set) var manageSubscriptionsCount = 0

    func close() { closedCount += 1 }
    func showTermsOfService() { termsOpenedCount += 1 }
    func showPrivacyPolicy() { privacyOpenedCount += 1 }
    func showManageSubscriptions() { manageSubscriptionsCount += 1 }
}

private final class DictionaryWireframePaywallSpy: DictionaryWireframeInterface {
    private(set) var scannerOpened = 0
    private(set) var voiceOpened = 0
    private(set) var handwritingOpened = 0
    private(set) var paywallContexts: [PaywallContext] = []

    func showEntry(_ item: DictionaryItem) {}
    func showSaved() {}
    func showScanner(fromNavigationBar: Bool) { scannerOpened += 1 }
    func showVoice() { voiceOpened += 1 }
    func showHandwriting() { handwritingOpened += 1 }
    func showKanjiGroups() {}
    func showPaywall(context: PaywallContext) { paywallContexts.append(context) }
}

private final class DictionaryInteractorNoop: DictionaryInteractorInterface {
    var recentQueries: [String] = []
    var recentItems: [DictionaryItem] = []
    func search(_ query: String, type: DictionarySearchType, offset: Int) -> Single<[BJTSearchResultDTO]> { .just([]) }
    func recordQuery(_ query: String) {}
    func removeQuery(_ query: String) {}
    func clearQueries() {}
    func removeItem(_ item: DictionaryItem) {}
    func clearItems() {}
}

private final class DictionaryScanInteractorStub: DictionaryScanInteractorInterface {
    var cameraAccess: CameraAccess = .available
    func requestCamera() -> Single<Bool> { .just(true) }
    func recognize(_ image: UIImage) -> Single<RecognizedText> { .just(RecognizedText(lines: ["日本語"])) }
}

private final class DictionaryScanWireframePaywallSpy: DictionaryScanWireframeInterface {
    private(set) var paywallContexts: [PaywallContext] = []
    func showCamera() {}
    func showPhotoPicker() {}
    func finish(lookingUp text: String) {}
    func close() {}
    func openSystemSettings() {}
    func showPaywall(context: PaywallContext) { paywallContexts.append(context) }
}

private final class LessonListPaywallWireframeSpy: LessonListWireframeInterface {
    private(set) var openedSlugs: [String] = []
    private(set) var paywallContexts: [PaywallContext] = []

    func showLesson(slug: String, title: String) { openedSlugs.append(slug) }
    func showPaywall(context: PaywallContext) { paywallContexts.append(context) }
}

private final class SettingPaywallWireframeSpy: SettingWireframeInterface {
    private(set) var paywallOpenedCount = 0

    func showLogoutConfirmation(onConfirm: @escaping () -> Void) {}
    func showDeleteAccountConfirmation(onConfirm: @escaping () -> Void) {}
    func navigateToWelcome() {}
    func showLogoutNotice(message: String, onDismiss: @escaping () -> Void) {}
    func showAccountDeletedNotice(message: String, onDismiss: @escaping () -> Void) {}
    func showError(message: String) {}
    func showNotificationDeniedAlert() {}
    func reloadInterfaceForLanguage() {}
    func openSystemSettings() {}
    func showPrivacyPolicy() {}
    func showTermsOfService() {}
    func showContactSupport() {}
    func showAbout() {}
    func showDataExport() {}
    func showPaywall() { paywallOpenedCount += 1 }
}

@MainActor
final class PaywallPresenterTests: XCTestCase {
    private let fixedNow = Date(timeIntervalSince1970: 1_796_500_000)

    private func makeStoreProducts(withTrial: Bool = true) -> [ProProduct] {
        [
            ProProduct(
                id: .monthly,
                displayName: "Monthly",
                description: "Monthly",
                displayPrice: "79.000 ₫",
                price: Decimal(79_000),
                subscriptionPeriod: ProSubscriptionPeriod(unit: .month, value: 1),
                introductoryOffer: nil
            ),
            ProProduct(
                id: .yearly,
                displayName: "Yearly",
                description: "Yearly",
                displayPrice: "499.000 ₫",
                price: Decimal(499_000),
                subscriptionPeriod: ProSubscriptionPeriod(unit: .year, value: 1),
                introductoryOffer: withTrial ? ProIntroductoryOffer(
                    displayPrice: "0 ₫",
                    period: ProSubscriptionPeriod(unit: .day, value: 7),
                    paymentMode: .freeTrial
                ) : nil
            )
        ]
    }

    private func waitUntil(_ condition: @escaping () -> Bool, timeout: TimeInterval = 2) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            try? await Task.sleep(nanoseconds: 15_000_000)
        }
    }

    func test_paywallAdvertisesOnlyAvailableProBenefits() {
        let service = ProEntitlementService(client: MockProStoreClient(), store: InMemoryProEntitlementStore(), now: { self.fixedNow })
        let presenter = PaywallPresenter(interactor: PaywallInteractor(service: service), wireframe: PaywallWireframeSpy())

        let benefits = presenter.stateRelay.value.benefits
        XCTAssertEqual(benefits.map(\.title), [
            NSLocalizedString("J4–J1 Lessons", comment: ""),
            NSLocalizedString("Unlimited Scan, Voice & Handwriting", comment: ""),
            NSLocalizedString("Ad-Free Learning", comment: "")
        ])
        XCTAssertEqual(benefits.first?.detail, NSLocalizedString("Unlock structured J4 to J1 lessons.", comment: ""))
    }

    func test_paywallLoadsProductsSelectsYearlyFirstAndComputesRealSavings() async {
        let client = MockProStoreClient()
        client.productsResult = .success(makeStoreProducts())
        let service = ProEntitlementService(client: client, store: InMemoryProEntitlementStore(), now: { self.fixedNow })
        let wireframe = PaywallWireframeSpy()
        let presenter = PaywallPresenter(interactor: PaywallInteractor(service: service), wireframe: wireframe)

        presenter.viewDidLoad()
        await waitUntil {
            if case .plans = presenter.stateRelay.value.content { return true }
            return false
        }

        guard case .plans(let plans) = presenter.stateRelay.value.content else {
            return XCTFail("Expected plans state, got \(presenter.stateRelay.value.content)")
        }
        XCTAssertEqual(plans.map(\.id), [.yearly, .monthly])
        XCTAssertTrue(plans[0].isHighlighted)
        XCTAssertTrue(plans[0].isSelected)
        XCTAssertEqual(plans[0].priceText, "499.000 ₫")
        XCTAssertNotNil(plans[0].trialBadgeText)
        XCTAssertNotNil(plans[0].savingsBadgeText)
        XCTAssertEqual(PaywallPresenter.yearlySavingsPercent(products: makeStoreProducts()), 47)
        XCTAssertEqual(presenter.stateRelay.value.primaryButtonTitle, NSLocalizedString("Start Free Trial", comment: ""))

        presenter.selectPlan(.monthly)
        guard case .plans(let updated) = presenter.stateRelay.value.content else { return XCTFail() }
        XCTAssertTrue(updated[1].isSelected)
        XCTAssertFalse(updated[0].isSelected)
        XCTAssertEqual(presenter.stateRelay.value.primaryButtonTitle, NSLocalizedString("Continue with Pro", comment: ""))
    }

    func test_paywallShowsComingSoonWithoutFakePricesWhenASCProductsMissing() async {
        let client = MockProStoreClient()
        client.productsResult = .success([])
        let service = ProEntitlementService(client: client, store: InMemoryProEntitlementStore(), now: { self.fixedNow })
        let presenter = PaywallPresenter(interactor: PaywallInteractor(service: service), wireframe: PaywallWireframeSpy())

        presenter.viewDidLoad()
        await waitUntil { presenter.stateRelay.value.content == .comingSoon }

        XCTAssertEqual(presenter.stateRelay.value.content, .comingSoon)
        XCTAssertNil(presenter.stateRelay.value.primaryButtonTitle)
        XCTAssertFalse(presenter.stateRelay.value.isPrimaryButtonEnabled)
        XCTAssertTrue(presenter.stateRelay.value.showRestoreButton)
    }

    func test_paywallShowsErrorAndRetries() async {
        let client = MockProStoreClient()
        client.productsResult = .failure(ProStoreError.storeUnavailable)
        let service = ProEntitlementService(client: client, store: InMemoryProEntitlementStore(), now: { self.fixedNow })
        let presenter = PaywallPresenter(interactor: PaywallInteractor(service: service), wireframe: PaywallWireframeSpy())

        presenter.viewDidLoad()
        await waitUntil {
            if case .failed = presenter.stateRelay.value.content { return true }
            return false
        }
        guard case .failed(let message) = presenter.stateRelay.value.content else {
            return XCTFail("Expected failed state")
        }
        XCTAssertFalse(message.isEmpty)

        client.productsResult = .success(makeStoreProducts(withTrial: false))
        presenter.tapRetry()
        await waitUntil {
            if case .plans = presenter.stateRelay.value.content { return true }
            return false
        }
        guard case .plans(let plans) = presenter.stateRelay.value.content else { return XCTFail() }
        XCTAssertEqual(plans.count, 2)
    }

    func test_paywallPurchaseFlowsHandlePendingCancelErrorAndSuccess() async {
        let client = MockProStoreClient()
        client.productsResult = .success(makeStoreProducts())
        let service = ProEntitlementService(client: client, store: InMemoryProEntitlementStore(), now: { self.fixedNow })
        let presenter = PaywallPresenter(interactor: PaywallInteractor(service: service), wireframe: PaywallWireframeSpy())

        presenter.viewDidLoad()
        await waitUntil {
            if case .plans = presenter.stateRelay.value.content { return true }
            return false
        }

        // Pending
        client.purchaseResult = .success(.pending)
        presenter.tapPrimaryAction()
        await waitUntil { !presenter.stateRelay.value.isBusy && presenter.stateRelay.value.statusNotice != nil }
        if case .info = presenter.stateRelay.value.statusNotice {} else { XCTFail("Expected pending info notice") }

        // User cancelled clears notice
        client.purchaseResult = .success(.userCancelled)
        presenter.tapPrimaryAction()
        await waitUntil { !presenter.stateRelay.value.isBusy && presenter.stateRelay.value.statusNotice == nil }
        XCTAssertNil(presenter.stateRelay.value.statusNotice)

        // Error shows error notice
        client.purchaseResult = .failure(ProStoreError.verificationFailed)
        presenter.tapPrimaryAction()
        await waitUntil { !presenter.stateRelay.value.isBusy && presenter.stateRelay.value.statusNotice != nil }
        if case .error = presenter.stateRelay.value.statusNotice {} else { XCTFail("Expected error notice") }

        // Success activates Pro
        let active = ProEntitlement(isPro: true, activeProductID: .yearly, expirationDate: fixedNow.addingTimeInterval(365 * 86_400), updatedAt: fixedNow)
        client.purchaseResult = .success(.purchased(active))
        presenter.tapPrimaryAction()
        await waitUntil {
            if case .activePro = presenter.stateRelay.value.content { return true }
            return false
        }
        XCTAssertTrue(presenter.stateRelay.value.showManageSubscriptionButton)
    }

    func test_pendingPurchaseResumesLessonOnlyAfterVerifiedEntitlementAndOnlyOnce() async {
        let client = MockProStoreClient()
        client.productsResult = .success(makeStoreProducts())
        let service = ProEntitlementService(client: client, store: InMemoryProEntitlementStore(), now: { self.fixedNow })
        service.startObservingTransactions()
        defer { service.stopObservingTransactions() }
        var resumed = 0
        let presenter = PaywallPresenter(interactor: PaywallInteractor(service: service), wireframe: PaywallWireframeSpy(),
                                         context: .lessonLevel("J4"), onUnlock: { resumed += 1 })
        presenter.viewDidLoad()
        await waitUntil {
            if case .plans = presenter.stateRelay.value.content { return true }
            return false
        }
        client.purchaseResult = .success(.pending)
        presenter.tapPrimaryAction()
        await waitUntil { !presenter.stateRelay.value.isBusy && presenter.stateRelay.value.statusNotice != nil }
        XCTAssertEqual(resumed, 0)
        let entitlement = ProEntitlement(isPro: true, activeProductID: .yearly,
                                         expirationDate: fixedNow.addingTimeInterval(86_400), updatedAt: fixedNow)
        client.emitTransactionUpdate(entitlement)
        await waitUntil { resumed == 1 }
        client.emitTransactionUpdate(entitlement)
        presenter.tapRetry()
        await waitUntil { !presenter.stateRelay.value.isBusy }
        XCTAssertEqual(resumed, 1)
    }

    func test_paywallRestoreShowsEmptyAndSuccessNotices() async {
        let client = MockProStoreClient()
        client.productsResult = .success([])
        client.restoreResult = .success(.free)
        let service = ProEntitlementService(client: client, store: InMemoryProEntitlementStore(), now: { self.fixedNow })
        let presenter = PaywallPresenter(interactor: PaywallInteractor(service: service), wireframe: PaywallWireframeSpy())

        presenter.viewDidLoad()
        await waitUntil { presenter.stateRelay.value.content == .comingSoon }

        presenter.tapRestorePurchases()
        await waitUntil { !presenter.stateRelay.value.isBusy && presenter.stateRelay.value.statusNotice != nil }
        XCTAssertEqual(
            presenter.stateRelay.value.statusNotice,
            .info(NSLocalizedString("No active Kiokoto Pro subscription was found for this Apple Account.", comment: ""))
        )

        let active = ProEntitlement(isPro: true, activeProductID: .monthly, expirationDate: fixedNow.addingTimeInterval(30 * 86_400), updatedAt: fixedNow)
        client.restoreResult = .success(active)
        presenter.tapRestorePurchases()
        await waitUntil {
            if case .activePro = presenter.stateRelay.value.content { return true }
            return false
        }
        XCTAssertEqual(
            presenter.stateRelay.value.statusNotice,
            .info(NSLocalizedString("Your Kiokoto Pro subscription has been restored.", comment: ""))
        )
    }

    func test_paywallWireframeRoutesAndContextBanners() {
        let service = ProEntitlementService(client: MockProStoreClient(), store: InMemoryProEntitlementStore(), now: { self.fixedNow })
        let spy = PaywallWireframeSpy()

        let lessonPaywall = PaywallPresenter(interactor: PaywallInteractor(service: service), wireframe: spy, context: .lessonLevel("J4"))
        XCTAssertNotNil(lessonPaywall.stateRelay.value.contextBanner)
        XCTAssertTrue(lessonPaywall.stateRelay.value.contextBanner?.contains("J4") == true)

        let limitPaywall = PaywallPresenter(interactor: PaywallInteractor(service: service), wireframe: spy, context: .dailyToolLimit(.scan), dailyFreeLimit: 5)
        XCTAssertNotNil(limitPaywall.stateRelay.value.contextBanner)
        XCTAssertTrue(limitPaywall.stateRelay.value.contextBanner?.contains("5") == true)

        lessonPaywall.tapTermsOfService()
        lessonPaywall.tapPrivacyPolicy()
        lessonPaywall.tapManageSubscriptions()
        lessonPaywall.tapClose()

        XCTAssertEqual(spy.termsOpenedCount, 1)
        XCTAssertEqual(spy.privacyOpenedCount, 1)
        XCTAssertEqual(spy.manageSubscriptionsCount, 1)
        XCTAssertEqual(spy.closedCount, 1)
    }

    // MARK: - Touchpoint Integration Tests

    func test_settingsIncludesKiokotoProRowAndOpensPaywall() {
        var pro = false
        let interactor = MockSettingInteractor()
        let wireframe = SettingPaywallWireframeSpy()
        let presenter = SettingPresenter(
            interactor: interactor,
            wireframe: wireframe,
            isPro: { pro }
        )

        presenter.viewDidLoad()
        let topItems = presenter.sectionsRelay.value[0].items
        let proRow = topItems.compactMap { item -> NavigationConfig? in
            if case .navigation(let config) = item, config.id == "kiokoto_pro" { return config }
            return nil
        }.first
        XCTAssertNotNil(proRow)
        XCTAssertEqual(proRow?.subText, NSLocalizedString("Upgrade", comment: ""))

        presenter.handleNavigationTap(config: proRow!)
        XCTAssertEqual(wireframe.paywallOpenedCount, 1)

        pro = true
        NotificationCenter.default.post(name: ProEntitlementService.stateDidChange, object: nil)
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        let updatedRow = presenter.sectionsRelay.value[0].items.compactMap { item -> NavigationConfig? in
            if case .navigation(let config) = item, config.id == "kiokoto_pro" { return config }
            return nil
        }.first
        XCTAssertEqual(updatedRow?.subText, NSLocalizedString("Active on iOS · Apple Account", comment: ""))
    }

    func test_dictionaryGatesSixthDailyToolTurnAndProRemovesLimit() {
        let suite = "PaywallPresenterTests.dict.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        var isPro = false
        let gate = ProFeatureGate(isPro: { isPro }, dailyCounter: ProDailyUsageCounter(defaults: defaults))
        let wireframe = DictionaryWireframePaywallSpy()
        let presenter = DictionaryPresenter(interactor: DictionaryInteractorNoop(), wireframe: wireframe, proGate: gate, debounce: .milliseconds(1))

        presenter.showScanner(fromNavigationBar: true)
        presenter.showVoice()
        presenter.showHandwriting()
        presenter.showScanner(fromNavigationBar: false)
        presenter.showVoice()
        XCTAssertEqual(wireframe.scannerOpened, 2)
        XCTAssertEqual(wireframe.voiceOpened, 2)
        XCTAssertEqual(wireframe.handwritingOpened, 1)
        XCTAssertTrue(wireframe.paywallContexts.isEmpty)

        // Opening, then abandoning a tool, spends nothing. Only five confirmed results exhaust the shared allowance.
        XCTAssertEqual(gate.remainingDailyToolUses, 5)
        for tool in [ProDailyTool.scan, .voice, .handwriting, .scan, .voice] {
            XCTAssertTrue(gate.consumeDailyToolUse(tool))
        }
        presenter.showScanner(fromNavigationBar: true)
        XCTAssertEqual(wireframe.scannerOpened, 2)
        XCTAssertEqual(wireframe.paywallContexts, [.dailyToolLimit(.scan)])

        // Upgrading to Pro lifts limit immediately
        isPro = true
        presenter.showScanner(fromNavigationBar: true)
        XCTAssertEqual(wireframe.scannerOpened, 3)
    }

    func test_dictionaryScanExhaustedBudgetBlocksUsingResultButAllowsDiscard() {
        let suite = "PaywallPresenterTests.scan.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let counter = ProDailyUsageCounter(defaults: defaults)
        for _ in 0..<5 { _ = counter.tryConsume() }
        let gate = ProFeatureGate(isPro: { false }, dailyCounter: counter)
        let wireframe = DictionaryScanWireframePaywallSpy()
        let presenter = DictionaryScanPresenter(interactor: DictionaryScanInteractorStub(), wireframe: wireframe, proGate: gate)

        presenter.imagePicked(UIImage())
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(presenter.state.value, .recognized("日本語"))

        presenter.lookUp("日本語")
        XCTAssertEqual(wireframe.paywallContexts, [.dailyToolLimit(.scan)])
        presenter.scanAnother()
        XCTAssertEqual(presenter.state.value, .choosing(camera: .available))
        XCTAssertEqual(wireframe.paywallContexts.count, 1)
        XCTAssertEqual(counter.usedToday, 5)
    }

    func test_lessonListAllowsJ5AndGatesJ4UntilPro() {
        let interactor = LessonListInteractorStub()
        let dto = BJTLessonSummaryDTO(
            id: "id-1", slug: "lesson-1", titleVi: "Bài 1", titleJa: "第1課",
            descriptionVi: "Mô tả", descriptionJa: "説明",
            weekNumber: 1, sortOrder: 1, unitOrder: 1, unitType: "lesson",
            estimatedDurationMin: 20, vocabCount: 5, grammarCount: 2, kanjiCount: 0,
            activityCount: 3, isCompleted: false
        )

        var isPro = false
        let gate = ProFeatureGate(isPro: { isPro })

        // J5 stays free
        let j5Spy = LessonListPaywallWireframeSpy()
        let j5Presenter = LessonListPresenter(levelCode: "J5", interactor: interactor, proGate: gate)
        j5Presenter.wireframe = j5Spy
        j5Presenter.viewDidLoad()
        interactor.respond(with: [dto])
        XCTAssertFalse(j5Presenter.isLockedForCurrentUser)
        j5Presenter.selectRow(section: 0, row: 0)
        XCTAssertEqual(j5Spy.openedSlugs, ["lesson-1"])
        XCTAssertTrue(j5Spy.paywallContexts.isEmpty)

        // J4 requires Pro
        let j4Spy = LessonListPaywallWireframeSpy()
        let j4Presenter = LessonListPresenter(levelCode: "J4", interactor: interactor, proGate: gate)
        j4Presenter.wireframe = j4Spy
        j4Presenter.viewDidLoad()
        interactor.respond(with: [dto])
        XCTAssertTrue(j4Presenter.isLockedForCurrentUser)
        j4Presenter.selectRow(section: 0, row: 0)
        XCTAssertTrue(j4Spy.openedSlugs.isEmpty)
        XCTAssertEqual(j4Spy.paywallContexts, [.lessonLevel("J4")])

        // Unlocking Pro opens J4 immediately
        isPro = true
        XCTAssertFalse(j4Presenter.isLockedForCurrentUser)
        j4Presenter.selectRow(section: 0, row: 0)
        XCTAssertEqual(j4Spy.openedSlugs, ["lesson-1"])
    }

    func test_paywallViewControllerRendersComingSoonAndPlansWithAccessibleControls() async {
        let client = MockProStoreClient()
        client.productsResult = .success([])
        let service = ProEntitlementService(client: client, store: InMemoryProEntitlementStore(), now: { self.fixedNow })
        let wireframe = PaywallWireframe(context: .settings, interactor: PaywallInteractor(service: service))
        let controller = wireframe.viewController
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        controller.view.layoutIfNeeded()

        XCTAssertEqual(controller.navigationItem.rightBarButtonItem?.accessibilityIdentifier, "paywall_close")
        XCTAssertEqual(controller.navigationItem.rightBarButtonItem?.accessibilityLabel, NSLocalizedString("Close", comment: ""))

        await waitUntil {
            controller.view.findSubview(identifier: "paywall_coming_soon") != nil
        }
        XCTAssertNotNil(controller.view.findSubview(identifier: "paywall_coming_soon"))
        XCTAssertNotNil(controller.view.findSubview(identifier: "paywall_restore"))
        XCTAssertNotNil(controller.view.findSubview(identifier: "paywall_terms"))
        XCTAssertNotNil(controller.view.findSubview(identifier: "paywall_privacy"))
        XCTAssertNotNil(controller.view.findSubview(identifier: "paywall_disclosure"))

        // Now verify rendered plans state with real StoreKit-provided products.
        let plansClient = MockProStoreClient()
        plansClient.productsResult = .success(makeStoreProducts())
        let plansService = ProEntitlementService(client: plansClient, store: InMemoryProEntitlementStore(), now: { self.fixedNow })
        let plansWireframe = PaywallWireframe(context: .lessonLevel("J4"), interactor: PaywallInteractor(service: plansService))
        let plansVC = plansWireframe.viewController
        plansVC.loadViewIfNeeded()
        plansVC.view.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        plansVC.view.layoutIfNeeded()

        await waitUntil {
            plansVC.view.findSubview(identifier: "paywall_plan_yearly") != nil
        }
        let yearlyCard = plansVC.view.findSubview(identifier: "paywall_plan_yearly")
        let monthlyCard = plansVC.view.findSubview(identifier: "paywall_plan_monthly")
        XCTAssertNotNil(yearlyCard)
        XCTAssertNotNil(monthlyCard)
        XCTAssertEqual(yearlyCard?.accessibilityTraits.contains(.selected), true)
        XCTAssertEqual(monthlyCard?.accessibilityTraits.contains(.selected), false)
        XCTAssertEqual(plansVC.view.findSubview(identifier: "paywall_context_banner")?.isHidden, false)
    }
}

private extension UIView {
    func findSubview(identifier: String) -> UIView? {
        if accessibilityIdentifier == identifier { return self }
        for subview in subviews {
            if let found = subview.findSubview(identifier: identifier) {
                return found
            }
        }
        return nil
    }
}
