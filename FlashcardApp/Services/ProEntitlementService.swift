import Foundation
import RxRelay
import Security
import StoreKit

// MARK: - Product & Entitlement Models

enum ProProductID: String, CaseIterable, Codable, Sendable {
    case monthly = "com.ds.FlashcardApp.pro.monthly"
    case yearly = "com.ds.FlashcardApp.pro.yearly"

    static var allRawValues: Set<String> {
        Set(allCases.map(\.rawValue))
    }
}

struct ProSubscriptionPeriod: Equatable, Sendable {
    enum Unit: Equatable, Sendable {
        case day
        case week
        case month
        case year
    }

    let unit: Unit
    let value: Int
}

struct ProIntroductoryOffer: Equatable, Sendable {
    enum PaymentMode: Equatable, Sendable {
        case freeTrial
        case payAsYouGo
        case payUpFront
    }

    let displayPrice: String
    let period: ProSubscriptionPeriod
    let paymentMode: PaymentMode
}

/// Value-type projection of a StoreKit 2 `Product`. Prices always come from StoreKit; never hardcoded.
struct ProProduct: Equatable, Sendable {
    let id: ProProductID
    let displayName: String
    let description: String
    let displayPrice: String
    let price: Decimal
    let subscriptionPeriod: ProSubscriptionPeriod?
    let introductoryOffer: ProIntroductoryOffer?
}

/// Cached & verified entitlement snapshot. `isActive(at:)` ensures expired cached subscriptions
/// never keep Pro unlocked offline after expiration.
struct ProEntitlement: Codable, Equatable, Sendable {
    let isPro: Bool
    let activeProductID: ProProductID?
    let expirationDate: Date?
    let updatedAt: Date

    static let free = ProEntitlement(isPro: false, activeProductID: nil, expirationDate: nil, updatedAt: .distantPast)

    func isActive(at date: Date = Date()) -> Bool {
        guard isPro else { return false }
        if let expirationDate {
            return expirationDate > date
        }
        return true
    }
}

enum ProPurchaseOutcome: Equatable, Sendable {
    case purchased(ProEntitlement)
    case userCancelled
    case pending
}

enum ProStoreError: LocalizedError, Equatable, Sendable {
    case productNotFound
    case verificationFailed
    case storeUnavailable
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .productNotFound:
            return NSLocalizedString("This subscription plan is not available right now.", comment: "StoreKit product missing")
        case .verificationFailed:
            return NSLocalizedString("Could not verify your purchase with the App Store. Please try restoring purchases.", comment: "StoreKit JWS verification failure")
        case .storeUnavailable:
            return NSLocalizedString("Could not connect to the App Store. Check your connection and try again.", comment: "StoreKit network or store failure")
        case .unknown(let message):
            let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                return NSLocalizedString("Something went wrong with the App Store. Please try again.", comment: "Generic StoreKit failure")
            }
            return trimmed
        }
    }
}

// MARK: - Secure Entitlement Storage (Keychain)

protocol ProEntitlementStoring: AnyObject {
    func load() -> ProEntitlement?
    func save(_ entitlement: ProEntitlement)
    func clear()
}

final class KeychainProEntitlementStore: ProEntitlementStoring {
    static let shared = KeychainProEntitlementStore()

    private let accountKey: String
    private let serviceKey: String

    init(namespace: String = "com.ds.FlashcardApp") {
        serviceKey = "\(namespace).entitlements"
        accountKey = "\(namespace).proEntitlement"
    }

    func load() -> ProEntitlement? {
        let query = baseQuery().merging([
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]) { $1 }
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else {
            return nil
        }
        return try? JSONDecoder().decode(ProEntitlement.self, from: data)
    }

    func save(_ entitlement: ProEntitlement) {
        guard let data = try? JSONEncoder().encode(entitlement) else { return }
        let query = baseQuery()
        var status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            let attributes = query.merging([
                kSecValueData as String: data,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            ]) { $1 }
            status = SecItemAdd(attributes as CFDictionary, nil)
        }
        if status != errSecSuccess {
            NSLog("KeychainProEntitlementStore write failed with status %d", status)
        }
    }

    func clear() {
        SecItemDelete(baseQuery() as CFDictionary)
    }

    private func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceKey,
            kSecAttrAccount as String: accountKey
        ]
    }
}

// MARK: - StoreKit 2 Client Abstraction

/// Service-layer boundary over StoreKit 2 so unit tests can mock product loading,
/// purchases, restores, current entitlements, and live transaction updates cleanly.
protocol ProStoreClientProtocol: AnyObject {
    func fetchProducts(ids: [ProProductID]) async throws -> [ProProduct]
    func purchase(productID: ProProductID) async throws -> ProPurchaseOutcome
    func syncAndFetchEntitlement() async throws -> ProEntitlement
    func currentEntitlement() async -> ProEntitlement
    func transactionUpdates() -> AsyncStream<ProEntitlement>
}

final class StoreKitProClient: ProStoreClientProtocol {
    private let now: () -> Date

    init(now: @escaping () -> Date = Date.init) {
        self.now = now
    }

    func fetchProducts(ids: [ProProductID]) async throws -> [ProProduct] {
        let rawIDs = ids.map(\.rawValue)
        let storeProducts: [Product]
        do {
            storeProducts = try await Product.products(for: rawIDs)
        } catch {
            throw Self.mapError(error)
        }
        var mapped: [ProProduct] = []
        for product in storeProducts {
            guard let id = ProProductID(rawValue: product.id) else { continue }
            let period = product.subscription.map { Self.mapPeriod($0.subscriptionPeriod) }
            let intro = await Self.mapIntroOffer(for: product)
            mapped.append(ProProduct(
                id: id,
                displayName: product.displayName,
                description: product.description,
                displayPrice: product.displayPrice,
                price: product.price,
                subscriptionPeriod: period,
                introductoryOffer: intro
            ))
        }
        // Keep yearly first when present, then monthly, matching the requested order cleanly.
        return mapped.sorted { lhs, rhs in
            if lhs.id == rhs.id { return false }
            return lhs.id == .yearly
        }
    }

    func purchase(productID: ProProductID) async throws -> ProPurchaseOutcome {
        let products: [Product]
        do {
            products = try await Product.products(for: [productID.rawValue])
        } catch {
            throw Self.mapError(error)
        }
        guard let product = products.first else {
            throw ProStoreError.productNotFound
        }
        let result: Product.PurchaseResult
        do {
            result = try await product.purchase()
        } catch {
            throw Self.mapError(error)
        }
        switch result {
        case .success(let verification):
            switch verification {
            case .verified(let transaction):
                await transaction.finish()
                let entitlement = await currentEntitlement()
                return .purchased(entitlement)
            case .unverified:
                throw ProStoreError.verificationFailed
            }
        case .userCancelled:
            return .userCancelled
        case .pending:
            return .pending
        @unknown default:
            throw ProStoreError.unknown("")
        }
    }

    func syncAndFetchEntitlement() async throws -> ProEntitlement {
        do {
            try await AppStore.sync()
        } catch {
            throw Self.mapError(error)
        }
        return await currentEntitlement()
    }

    func currentEntitlement() async -> ProEntitlement {
        let currentDate = now()
        var bestProductID: ProProductID?
        var latestExpiration: Date?
        var hasLifetimeOrActive = false

        for await verification in Transaction.currentEntitlements {
            guard case .verified(let transaction) = verification,
                  let productID = ProProductID(rawValue: transaction.productID),
                  transaction.revocationDate == nil else {
                continue
            }
            if let expiration = transaction.expirationDate, expiration <= currentDate {
                continue
            }
            hasLifetimeOrActive = true
            // Prefer yearly over monthly if both appear during an upgrade window.
            if bestProductID == nil || productID == .yearly {
                bestProductID = productID
            }
            if let expiration = transaction.expirationDate {
                if let existing = latestExpiration {
                    latestExpiration = max(existing, expiration)
                } else {
                    latestExpiration = expiration
                }
            }
        }

        guard hasLifetimeOrActive else {
            return ProEntitlement(isPro: false, activeProductID: nil, expirationDate: nil, updatedAt: currentDate)
        }
        return ProEntitlement(
            isPro: true,
            activeProductID: bestProductID,
            expirationDate: latestExpiration,
            updatedAt: currentDate
        )
    }

    func transactionUpdates() -> AsyncStream<ProEntitlement> {
        AsyncStream { continuation in
            let task = Task { [weak self] in
                for await verification in Transaction.updates {
                    guard let self else { break }
                    if case .verified(let transaction) = verification {
                        await transaction.finish()
                        let entitlement = await self.currentEntitlement()
                        continuation.yield(entitlement)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private static func mapPeriod(_ period: Product.SubscriptionPeriod) -> ProSubscriptionPeriod {
        let unit: ProSubscriptionPeriod.Unit
        switch period.unit {
        case .day: unit = .day
        case .week: unit = .week
        case .month: unit = .month
        case .year: unit = .year
        @unknown default: unit = .month
        }
        return ProSubscriptionPeriod(unit: unit, value: period.value)
    }

    private static func mapIntroOffer(for product: Product) async -> ProIntroductoryOffer? {
        guard let subscription = product.subscription,
              let offer = subscription.introductoryOffer,
              await subscription.isEligibleForIntroOffer else {
            return nil
        }
        let mode: ProIntroductoryOffer.PaymentMode
        switch offer.paymentMode {
        case .freeTrial: mode = .freeTrial
        case .payAsYouGo: mode = .payAsYouGo
        case .payUpFront: mode = .payUpFront
        default: mode = .payAsYouGo
        }
        return ProIntroductoryOffer(
            displayPrice: offer.displayPrice,
            period: mapPeriod(offer.period),
            paymentMode: mode
        )
    }

    private static func mapError(_ error: Error) -> ProStoreError {
        if let known = error as? ProStoreError { return known }
        if let storeKitError = error as? StoreKitError {
            switch storeKitError {
            case .networkError, .systemError, .notAvailableInStorefront:
                return .storeUnavailable
            default:
                return .unknown(storeKitError.localizedDescription)
            }
        }
        return .unknown(error.localizedDescription)
    }
}

// MARK: - ProEntitlementService

protocol ProEntitlementServiceProtocol: AnyObject {
    var entitlementRelay: BehaviorRelay<ProEntitlement> { get }
    var currentEntitlement: ProEntitlement { get }
    var isPro: Bool { get }
    func startObservingTransactions()
    func stopObservingTransactions()
    @discardableResult func refreshEntitlements() async -> ProEntitlement
    func loadProducts() async throws -> [ProProduct]
    func purchase(productID: ProProductID) async throws -> ProPurchaseOutcome
    func restorePurchases() async throws -> ProEntitlement
}

final class ProEntitlementService: ProEntitlementServiceProtocol {
    static let shared = ProEntitlementService()
    static let stateDidChange = Notification.Name("ProEntitlementDidChange")

    let entitlementRelay: BehaviorRelay<ProEntitlement>

    private let client: ProStoreClientProtocol
    private let store: ProEntitlementStoring
    private let now: () -> Date
    private var updatesTask: Task<Void, Never>?
    private let lock = NSLock()
    private var cachedProducts: [ProProduct] = []

    init(client: ProStoreClientProtocol = StoreKitProClient(),
         store: ProEntitlementStoring = KeychainProEntitlementStore.shared,
         now: @escaping () -> Date = Date.init) {
        self.client = client
        self.store = store
        self.now = now
        let initial = store.load() ?? .free
        let resolvedInitial = initial.isActive(at: now()) ? initial : .free
        self.entitlementRelay = BehaviorRelay(value: resolvedInitial)
    }

    deinit {
        updatesTask?.cancel()
    }

    var currentEntitlement: ProEntitlement {
        entitlementRelay.value
    }

    var isPro: Bool {
        entitlementRelay.value.isActive(at: now())
    }

    func startObservingTransactions() {
        lock.lock()
        guard updatesTask == nil else {
            lock.unlock()
            return
        }
        let stream = client.transactionUpdates()
        updatesTask = Task { [weak self] in
            guard let self else { return }
            _ = await self.refreshEntitlements()
            for await updated in stream {
                if Task.isCancelled { break }
                await self.applyEntitlement(updated)
            }
        }
        lock.unlock()
    }

    func stopObservingTransactions() {
        lock.lock()
        updatesTask?.cancel()
        updatesTask = nil
        lock.unlock()
    }

    @discardableResult
    func refreshEntitlements() async -> ProEntitlement {
        let entitlement = await client.currentEntitlement()
        await applyEntitlement(entitlement)
        return entitlement
    }

    func loadProducts() async throws -> [ProProduct] {
        let products = try await client.fetchProducts(ids: ProProductID.allCases)
        storeLoadedProducts(products)
        return products
    }

    private func storeLoadedProducts(_ products: [ProProduct]) {
        lock.withLock {
            cachedProducts = products
        }
    }

    func purchase(productID: ProProductID) async throws -> ProPurchaseOutcome {
        let outcome = try await client.purchase(productID: productID)
        if case .purchased(let entitlement) = outcome {
            await applyEntitlement(entitlement)
        }
        return outcome
    }

    func restorePurchases() async throws -> ProEntitlement {
        let entitlement = try await client.syncAndFetchEntitlement()
        await applyEntitlement(entitlement)
        return entitlement
    }

    @MainActor
    private func applyEntitlement(_ entitlement: ProEntitlement) {
        let effective = entitlement.isActive(at: now())
            ? entitlement
            : ProEntitlement(isPro: false, activeProductID: nil, expirationDate: entitlement.expirationDate, updatedAt: entitlement.updatedAt)
        let previous = entitlementRelay.value
        store.save(effective)
        entitlementRelay.accept(effective)
        if previous.isPro != effective.isPro || previous.activeProductID != effective.activeProductID {
            NotificationCenter.default.post(name: Self.stateDidChange, object: nil)
        }
    }
}
