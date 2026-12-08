import Foundation
import RxRelay
import RxSwift

enum PaywallContext: Equatable {
    case settings
    case lessonLevel(String)
    case dailyToolLimit(ProDailyTool)
}

struct PaywallBenefit: Equatable {
    let iconName: String
    let title: String
    let detail: String
}

struct PaywallPlanDisplay: Equatable {
    let id: ProProductID
    let title: String
    let priceText: String
    let periodText: String
    let trialBadgeText: String?
    let savingsBadgeText: String?
    let isHighlighted: Bool
    let isSelected: Bool
}

enum PaywallStatusNotice: Equatable {
    case info(String)
    case error(String)
}

enum PaywallContentState: Equatable {
    case loading
    case plans([PaywallPlanDisplay])
    case comingSoon
    case failed(String)
    case activePro(planName: String?, expirationText: String?)
}

struct PaywallViewState: Equatable {
    let contextBanner: String?
    let benefits: [PaywallBenefit]
    let content: PaywallContentState
    let primaryButtonTitle: String?
    let isPrimaryButtonEnabled: Bool
    let isBusy: Bool
    let statusNotice: PaywallStatusNotice?
    let showRestoreButton: Bool
    let showManageSubscriptionButton: Bool
}

protocol PaywallWireframeInterface: AnyObject {
    func close()
    func showTermsOfService()
    func showPrivacyPolicy()
    func showManageSubscriptions()
}

protocol PaywallPresenterInterface: AnyObject {
    var stateRelay: BehaviorRelay<PaywallViewState> { get }
    func viewDidLoad()
    func selectPlan(_ productID: ProProductID)
    func tapPrimaryAction()
    func tapRestorePurchases()
    func tapRetry()
    func tapManageSubscriptions()
    func tapTermsOfService()
    func tapPrivacyPolicy()
    func tapClose()
}

final class PaywallPresenter: PaywallPresenterInterface {
    let stateRelay: BehaviorRelay<PaywallViewState>

    private let interactor: PaywallInteractorInterface
    private let wireframe: PaywallWireframeInterface
    private let context: PaywallContext
    private let dailyFreeLimit: Int
    private let language: () -> AppLanguage
    private let disposeBag = DisposeBag()
    private var onUnlock: (() -> Void)?

    private var products: [ProProduct] = []
    private var selectedProductID: ProProductID = .yearly
    private var isLoadingProducts = false
    private var isPurchasing = false
    private var isRestoring = false
    private var loadErrorMessage: String?
    private var hasAttemptedLoad = false
    private var statusNotice: PaywallStatusNotice?
    private var loadTask: Task<Void, Never>?
    private var actionTask: Task<Void, Never>?

    init(interactor: PaywallInteractorInterface,
         wireframe: PaywallWireframeInterface,
         context: PaywallContext = .settings,
         dailyFreeLimit: Int = ProDailyUsageCounter.defaultDailyLimit,
         language: @escaping () -> AppLanguage = { .current },
         onUnlock: (() -> Void)? = nil) {
        self.onUnlock = onUnlock
        self.interactor = interactor
        self.wireframe = wireframe
        self.context = context
        self.dailyFreeLimit = dailyFreeLimit
        self.language = language
        self.stateRelay = BehaviorRelay(value: PaywallViewState(
            contextBanner: Self.contextBanner(for: context, dailyFreeLimit: dailyFreeLimit),
            benefits: Self.benefitsList(),
            content: .loading,
            primaryButtonTitle: nil,
            isPrimaryButtonEnabled: false,
            isBusy: false,
            statusNotice: nil,
            showRestoreButton: true,
            showManageSubscriptionButton: false
        ))
    }

    deinit {
        loadTask?.cancel()
        actionTask?.cancel()
    }

    func viewDidLoad() {
        AnalyticsService.shared.recordLocal(.paywallOpened)
        interactor.entitlementRelay
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                self?.publishState()
            })
            .disposed(by: disposeBag)

        publishState()
        loadProducts()
    }

    func selectPlan(_ productID: ProProductID) {
        guard !isPurchasing, !isRestoring,
              products.contains(where: { $0.id == productID }) else { return }
        selectedProductID = productID
        statusNotice = nil
        publishState()
    }

    func tapPrimaryAction() {
        guard !isPurchasing, !isRestoring, !interactor.isPro,
              let selected = products.first(where: { $0.id == selectedProductID }) else { return }
        isPurchasing = true
        statusNotice = nil
        publishState()

        actionTask?.cancel()
        actionTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let outcome = try await self.interactor.purchase(productID: selected.id)
                guard !Task.isCancelled else { return }
                self.isPurchasing = false
                switch outcome {
                case .purchased(let entitlement):
                    if entitlement.isPro {
                        AnalyticsService.shared.recordLocal(.purchaseSucceeded)
                        self.statusNotice = .info(NSLocalizedString("Welcome to Kiokoto Pro! All Pro features are now unlocked.", comment: "Paywall purchase success notice"))
                    }
                case .userCancelled:
                    AnalyticsService.shared.recordLocal(.purchaseCancelled)
                    self.statusNotice = nil
                case .pending:
                    AnalyticsService.shared.recordLocal(.purchasePending)
                    self.statusNotice = .info(NSLocalizedString("Your purchase is pending approval. Kiokoto Pro will unlock automatically once approved.", comment: "Paywall Ask to Buy pending notice"))
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.isPurchasing = false
                AnalyticsService.shared.recordLocal(.purchaseFailed)
                self.statusNotice = .error(Self.errorMessage(for: error))
            }
            self.publishState()
        }
    }

    func tapRestorePurchases() {
        guard !isPurchasing, !isRestoring else { return }
        isRestoring = true
        statusNotice = nil
        publishState()

        actionTask?.cancel()
        actionTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let entitlement = try await self.interactor.restorePurchases()
                guard !Task.isCancelled else { return }
                self.isRestoring = false
                if entitlement.isPro {
                    AnalyticsService.shared.recordLocal(.restoreSucceeded)
                    self.statusNotice = .info(NSLocalizedString("Your Kiokoto Pro subscription has been restored.", comment: "Paywall restore success notice"))
                } else {
                    AnalyticsService.shared.recordLocal(.restoreEmpty)
                    self.statusNotice = .info(NSLocalizedString("No active Kiokoto Pro subscription was found for this Apple Account.", comment: "Paywall restore empty notice"))
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.isRestoring = false
                AnalyticsService.shared.recordLocal(.restoreFailed)
                self.statusNotice = .error(Self.errorMessage(for: error))
            }
            self.publishState()
        }
    }

    func tapRetry() {
        guard !isLoadingProducts else { return }
        statusNotice = nil
        loadProducts()
    }

    func tapManageSubscriptions() {
        wireframe.showManageSubscriptions()
    }

    func tapTermsOfService() {
        wireframe.showTermsOfService()
    }

    func tapPrivacyPolicy() {
        wireframe.showPrivacyPolicy()
    }

    func tapClose() {
        AnalyticsService.shared.recordLocal(.paywallClosed)
        wireframe.close()
    }

    // MARK: - Private

    private func loadProducts() {
        isLoadingProducts = true
        loadErrorMessage = nil
        publishState()

        loadTask?.cancel()
        loadTask = Task { @MainActor [weak self] in
            guard let self else { return }
            _ = await self.interactor.refreshEntitlements()
            do {
                let loaded = try await self.interactor.loadProducts()
                guard !Task.isCancelled else { return }
                self.products = Self.sortYearlyFirst(loaded)
                self.hasAttemptedLoad = true
                self.isLoadingProducts = false
                if self.products.contains(where: { $0.id == .yearly }) {
                    self.selectedProductID = .yearly
                } else if let first = self.products.first {
                    self.selectedProductID = first.id
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.hasAttemptedLoad = true
                self.isLoadingProducts = false
                self.loadErrorMessage = Self.errorMessage(for: error)
            }
            self.publishState()
        }
    }

    private func publishState() {
        let entitlement = interactor.currentEntitlement
        let busy = isPurchasing || isRestoring
        if interactor.isPro, !busy, let onUnlock {
            self.onUnlock = nil
            onUnlock()
        }
        let content: PaywallContentState
        var primaryButtonTitle: String?
        var isPrimaryEnabled = false
        var showManage = false

        if interactor.isPro {
            let planName = entitlement.activeProductID.map(Self.planTitle(for:))
            let expirationText = entitlement.expirationDate.map { date -> String in
                let formatted = date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(language().locale))
                return String(format: NSLocalizedString("Renews or expires on %@", comment: "Active Pro subscription date"), formatted)
            }
            content = .activePro(planName: planName, expirationText: expirationText)
            showManage = true
        } else if isLoadingProducts && !hasAttemptedLoad {
            content = .loading
        } else if let loadErrorMessage, products.isEmpty {
            content = .failed(loadErrorMessage)
        } else if products.isEmpty {
            content = .comingSoon
        } else {
            let displays = makePlanDisplays(from: products)
            content = .plans(displays)
            let selected = products.first(where: { $0.id == selectedProductID }) ?? products.first
            primaryButtonTitle = Self.ctaTitle(for: selected)
            isPrimaryEnabled = !busy && selected != nil
        }

        stateRelay.accept(PaywallViewState(
            contextBanner: Self.contextBanner(for: context, dailyFreeLimit: dailyFreeLimit),
            benefits: Self.benefitsList(),
            content: content,
            primaryButtonTitle: primaryButtonTitle,
            isPrimaryButtonEnabled: isPrimaryEnabled,
            isBusy: busy,
            statusNotice: statusNotice,
            showRestoreButton: true,
            showManageSubscriptionButton: showManage
        ))
    }

    private func makePlanDisplays(from products: [ProProduct]) -> [PaywallPlanDisplay] {
        let savingsPercent = Self.yearlySavingsPercent(products: products)
        return products.map { product in
            let isYearly = product.id == .yearly
            let savingsBadge: String?
            if isYearly {
                if let savingsPercent {
                    savingsBadge = String(
                        format: NSLocalizedString("Best value · Save %lld%%", comment: "Highlighted yearly subscription badge with real computed savings"),
                        savingsPercent
                    )
                } else {
                    savingsBadge = NSLocalizedString("Best value", comment: "Highlighted yearly subscription badge")
                }
            } else {
                savingsBadge = nil
            }
            return PaywallPlanDisplay(
                id: product.id,
                title: Self.planTitle(for: product.id),
                priceText: product.displayPrice,
                periodText: Self.periodText(for: product),
                trialBadgeText: Self.trialText(for: product.introductoryOffer),
                savingsBadgeText: savingsBadge,
                isHighlighted: isYearly,
                isSelected: product.id == selectedProductID
            )
        }
    }

    static func yearlySavingsPercent(products: [ProProduct]) -> Int? {
        guard let monthly = products.first(where: { $0.id == .monthly }),
              let yearly = products.first(where: { $0.id == .yearly }),
              monthly.price > 0, yearly.price > 0 else {
            return nil
        }
        let annualized = monthly.price * 12
        guard annualized > yearly.price else { return nil }
        let ratio = NSDecimalNumber(decimal: (annualized - yearly.price) / annualized).doubleValue
        let percent = Int((ratio * 100).rounded())
        return percent >= 5 ? percent : nil
    }

    private static func sortYearlyFirst(_ products: [ProProduct]) -> [ProProduct] {
        products.sorted { lhs, rhs in
            if lhs.id == rhs.id { return false }
            return lhs.id == .yearly
        }
    }

    private static func planTitle(for id: ProProductID) -> String {
        switch id {
        case .yearly:
            return NSLocalizedString("Yearly Plan", comment: "Yearly subscription plan title")
        case .monthly:
            return NSLocalizedString("Monthly Plan", comment: "Monthly subscription plan title")
        }
    }

    private static func periodText(for product: ProProduct) -> String {
        if let period = product.subscriptionPeriod {
            switch period.unit {
            case .year:
                return NSLocalizedString("per year", comment: "Subscription billing period")
            case .month:
                return NSLocalizedString("per month", comment: "Subscription billing period")
            case .week:
                return NSLocalizedString("per week", comment: "Subscription billing period")
            case .day:
                return NSLocalizedString("per day", comment: "Subscription billing period")
            }
        }
        return product.id == .yearly
            ? NSLocalizedString("per year", comment: "Subscription billing period")
            : NSLocalizedString("per month", comment: "Subscription billing period")
    }

    private static func trialText(for offer: ProIntroductoryOffer?) -> String? {
        guard let offer, offer.paymentMode == .freeTrial, offer.period.value > 0 else { return nil }
        switch offer.period.unit {
        case .day:
            return String(format: NSLocalizedString("%lld-day free trial", comment: "StoreKit free trial badge in days"), offer.period.value)
        case .week:
            return String(format: NSLocalizedString("%lld-week free trial", comment: "StoreKit free trial badge in weeks"), offer.period.value)
        case .month:
            return String(format: NSLocalizedString("%lld-month free trial", comment: "StoreKit free trial badge in months"), offer.period.value)
        case .year:
            return String(format: NSLocalizedString("%lld-year free trial", comment: "StoreKit free trial badge in years"), offer.period.value)
        }
    }

    private static func ctaTitle(for product: ProProduct?) -> String {
        if let offer = product?.introductoryOffer, offer.paymentMode == .freeTrial {
            return NSLocalizedString("Start Free Trial", comment: "Paywall CTA when StoreKit free trial offer is eligible")
        }
        return NSLocalizedString("Continue with Pro", comment: "Paywall primary subscribe button")
    }

    private static func contextBanner(for context: PaywallContext, dailyFreeLimit: Int) -> String? {
        switch context {
        case .settings:
            return nil
        case .lessonLevel(let levelCode):
            return String(
                format: NSLocalizedString("Level %@ lessons are included in Kiokoto Pro. Level J5 stays free forever.", comment: "Paywall context when tapping a J4+ lesson"),
                levelCode
            )
        case .dailyToolLimit:
            return String(
                format: NSLocalizedString("You have used all %lld free scan, voice, and handwriting lookups for today.", comment: "Paywall context when daily free scan/voice/handwriting limit is reached"),
                dailyFreeLimit
            )
        }
    }

    private static func benefitsList() -> [PaywallBenefit] {
        [
            PaywallBenefit(
                iconName: "book.closed.fill",
                title: NSLocalizedString("Full J4–J1 & Advanced Lessons", comment: "Paywall benefit title"),
                detail: NSLocalizedString("Unlock structured J4 to J1 lessons and advanced life & work scenarios.", comment: "Paywall benefit detail")
            ),
            PaywallBenefit(
                iconName: "viewfinder",
                title: NSLocalizedString("Unlimited Scan, Voice & Handwriting", comment: "Paywall benefit title"),
                detail: NSLocalizedString("Remove the 5/day free limit across camera scan, voice search, and kanji drawing.", comment: "Paywall benefit detail")
            ),
            PaywallBenefit(
                iconName: "chart.line.uptrend.xyaxis",
                title: NSLocalizedString("Advanced Study Statistics", comment: "Paywall benefit title"),
                detail: NSLocalizedString("See deeper memory forecasts, often-missed cards, and level progress.", comment: "Paywall benefit detail")
            ),
            PaywallBenefit(
                iconName: "nosign",
                title: NSLocalizedString("Ad-Free Learning", comment: "Paywall benefit title"),
                detail: NSLocalizedString("Remove banner ads across the app for distraction-free study.", comment: "Paywall benefit detail")
            ),
            PaywallBenefit(
                iconName: "flame.fill",
                title: NSLocalizedString("Streak Freeze", comment: "Paywall benefit title"),
                detail: NSLocalizedString("Protect your study streak on busy days.", comment: "Paywall benefit detail")
            )
        ]
    }

    private static func errorMessage(for error: Error) -> String {
        if let localized = error as? LocalizedError, let desc = localized.errorDescription {
            return desc
        }
        return error.localizedDescription
    }
}
