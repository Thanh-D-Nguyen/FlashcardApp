import XCTest
@testable import FlashcardApp

final class InMemoryProEntitlementStore: ProEntitlementStoring {
    private(set) var stored: ProEntitlement?
    private(set) var saveCount = 0

    init(initial: ProEntitlement? = nil) {
        self.stored = initial
    }

    func load() -> ProEntitlement? { stored }

    func save(_ entitlement: ProEntitlement) {
        stored = entitlement
        saveCount += 1
    }

    func clear() {
        stored = nil
    }
}

final class MockProStoreClient: ProStoreClientProtocol {
    var productsResult: Result<[ProProduct], Error> = .success([])
    var purchaseResult: Result<ProPurchaseOutcome, Error> = .success(.userCancelled)
    var restoreResult: Result<ProEntitlement, Error> = .success(.free)
    var currentEntitlementValue: ProEntitlement = .free

    private(set) var requestedProductIDs: [[ProProductID]] = []
    private(set) var purchasedProductIDs: [ProProductID] = []
    private(set) var syncCallCount = 0

    private var streamContinuation: AsyncStream<ProEntitlement>.Continuation?

    func fetchProducts(ids: [ProProductID]) async throws -> [ProProduct] {
        requestedProductIDs.append(ids)
        return try productsResult.get()
    }

    func purchase(productID: ProProductID) async throws -> ProPurchaseOutcome {
        purchasedProductIDs.append(productID)
        return try purchaseResult.get()
    }

    func syncAndFetchEntitlement() async throws -> ProEntitlement {
        syncCallCount += 1
        return try restoreResult.get()
    }

    func currentEntitlement() async -> ProEntitlement {
        currentEntitlementValue
    }

    func transactionUpdates() -> AsyncStream<ProEntitlement> {
        AsyncStream { continuation in
            self.streamContinuation = continuation
        }
    }

    func emitTransactionUpdate(_ entitlement: ProEntitlement) {
        streamContinuation?.yield(entitlement)
    }

    func finishTransactionStream() {
        streamContinuation?.finish()
    }
}

final class ProEntitlementServiceTests: XCTestCase {
    private let fixedNow = Date(timeIntervalSince1970: 1_796_500_000)

    private func makeProducts() -> [ProProduct] {
        [
            ProProduct(
                id: .yearly,
                displayName: "Kiokoto Pro Yearly",
                description: "Yearly subscription",
                displayPrice: "499.000 ₫",
                price: Decimal(499_000),
                subscriptionPeriod: ProSubscriptionPeriod(unit: .year, value: 1),
                introductoryOffer: ProIntroductoryOffer(
                    displayPrice: "0 ₫",
                    period: ProSubscriptionPeriod(unit: .day, value: 7),
                    paymentMode: .freeTrial
                )
            ),
            ProProduct(
                id: .monthly,
                displayName: "Kiokoto Pro Monthly",
                description: "Monthly subscription",
                displayPrice: "79.000 ₫",
                price: Decimal(79_000),
                subscriptionPeriod: ProSubscriptionPeriod(unit: .month, value: 1),
                introductoryOffer: nil
            )
        ]
    }

    func test_initialStateStartsFreeWhenStoreEmpty() {
        let store = InMemoryProEntitlementStore()
        let service = ProEntitlementService(client: MockProStoreClient(), store: store, now: { self.fixedNow })

        XCTAssertFalse(service.isPro)
        XCTAssertEqual(service.currentEntitlement, .free)
    }

    func test_loadsActiveCachedEntitlementBeforeStoreRefresh() {
        let cached = ProEntitlement(
            isPro: true,
            activeProductID: .yearly,
            expirationDate: fixedNow.addingTimeInterval(86_400),
            updatedAt: fixedNow
        )
        let store = InMemoryProEntitlementStore(initial: cached)
        let service = ProEntitlementService(client: MockProStoreClient(), store: store, now: { self.fixedNow })

        XCTAssertTrue(service.isPro)
        XCTAssertEqual(service.currentEntitlement.activeProductID, .yearly)
    }

    func test_expiredCachedEntitlementResolvesToFree() {
        let expired = ProEntitlement(
            isPro: true,
            activeProductID: .monthly,
            expirationDate: fixedNow.addingTimeInterval(-60),
            updatedAt: fixedNow.addingTimeInterval(-3600)
        )
        let store = InMemoryProEntitlementStore(initial: expired)
        let service = ProEntitlementService(client: MockProStoreClient(), store: store, now: { self.fixedNow })

        XCTAssertFalse(service.isPro)
        XCTAssertEqual(service.currentEntitlement, .free)
    }

    func test_loadProductsRequestsBothExpectedProductIDs() async throws {
        let client = MockProStoreClient()
        client.productsResult = .success(makeProducts())
        let service = ProEntitlementService(client: client, store: InMemoryProEntitlementStore(), now: { self.fixedNow })

        let loaded = try await service.loadProducts()

        XCTAssertEqual(client.requestedProductIDs.count, 1)
        XCTAssertEqual(Set(client.requestedProductIDs[0].map(\.rawValue)), [
            "com.ds.FlashcardApp.pro.monthly",
            "com.ds.FlashcardApp.pro.yearly"
        ])
        XCTAssertEqual(loaded.count, 2)
    }

    func test_loadProductsReturnsEmptyWithoutErrorWhenASCProductsMissing() async throws {
        let client = MockProStoreClient()
        client.productsResult = .success([])
        let service = ProEntitlementService(client: client, store: InMemoryProEntitlementStore(), now: { self.fixedNow })

        let loaded = try await service.loadProducts()
        XCTAssertTrue(loaded.isEmpty)
        XCTAssertFalse(service.isPro)
    }

    func test_purchaseSuccessUpdatesEntitlementPersistsAndPostsNotification() async throws {
        let client = MockProStoreClient()
        let active = ProEntitlement(
            isPro: true,
            activeProductID: .yearly,
            expirationDate: fixedNow.addingTimeInterval(365 * 86_400),
            updatedAt: fixedNow
        )
        client.purchaseResult = .success(.purchased(active))
        let store = InMemoryProEntitlementStore()
        let service = ProEntitlementService(client: client, store: store, now: { self.fixedNow })

        let notificationExpectation = expectation(forNotification: ProEntitlementService.stateDidChange, object: nil)
        let outcome = try await service.purchase(productID: .yearly)
        await fulfillment(of: [notificationExpectation], timeout: 2)

        XCTAssertEqual(outcome, .purchased(active))
        XCTAssertTrue(service.isPro)
        XCTAssertEqual(service.currentEntitlement.activeProductID, .yearly)
        XCTAssertEqual(store.stored?.isPro, true)
        XCTAssertEqual(client.purchasedProductIDs, [.yearly])
    }

    func test_purchaseCancelledAndPendingDoNotUnlockPro() async throws {
        let client = MockProStoreClient()
        let store = InMemoryProEntitlementStore()
        let service = ProEntitlementService(client: client, store: store, now: { self.fixedNow })

        client.purchaseResult = .success(.userCancelled)
        let cancelOutcome = try await service.purchase(productID: .monthly)
        XCTAssertEqual(cancelOutcome, .userCancelled)
        XCTAssertFalse(service.isPro)

        client.purchaseResult = .success(.pending)
        let pendingOutcome = try await service.purchase(productID: .yearly)
        XCTAssertEqual(pendingOutcome, .pending)
        XCTAssertFalse(service.isPro)
    }

    func test_purchaseVerificationFailureThrowsAndKeepsFree() async {
        let client = MockProStoreClient()
        client.purchaseResult = .failure(ProStoreError.verificationFailed)
        let service = ProEntitlementService(client: client, store: InMemoryProEntitlementStore(), now: { self.fixedNow })

        do {
            _ = try await service.purchase(productID: .yearly)
            XCTFail("Expected verification failure")
        } catch let error as ProStoreError {
            XCTAssertEqual(error, .verificationFailed)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertFalse(service.isPro)
    }

    func test_restorePurchasesGrantsAndRevokesEntitlement() async throws {
        let client = MockProStoreClient()
        let store = InMemoryProEntitlementStore()
        let service = ProEntitlementService(client: client, store: store, now: { self.fixedNow })

        let active = ProEntitlement(isPro: true, activeProductID: .monthly, expirationDate: fixedNow.addingTimeInterval(30 * 86_400), updatedAt: fixedNow)
        client.restoreResult = .success(active)
        let restored = try await service.restorePurchases()
        XCTAssertTrue(restored.isPro)
        XCTAssertTrue(service.isPro)
        XCTAssertEqual(client.syncCallCount, 1)

        client.restoreResult = .success(.free)
        let revoked = try await service.restorePurchases()
        XCTAssertFalse(revoked.isPro)
        XCTAssertFalse(service.isPro)
        XCTAssertEqual(client.syncCallCount, 2)
    }

    func test_transactionUpdatesStreamGrantsAndRevokesPro() async {
        let client = MockProStoreClient()
        let store = InMemoryProEntitlementStore()
        let service = ProEntitlementService(client: client, store: store, now: { self.fixedNow })

        service.startObservingTransactions()
        try? await Task.sleep(nanoseconds: 50_000_000)

        let grantExpectation = expectation(forNotification: ProEntitlementService.stateDidChange, object: nil)
        let granted = ProEntitlement(isPro: true, activeProductID: .yearly, expirationDate: fixedNow.addingTimeInterval(86_400), updatedAt: fixedNow)
        client.emitTransactionUpdate(granted)
        await fulfillment(of: [grantExpectation], timeout: 2)
        XCTAssertTrue(service.isPro)

        let revokeExpectation = expectation(forNotification: ProEntitlementService.stateDidChange, object: nil)
        client.emitTransactionUpdate(.free)
        await fulfillment(of: [revokeExpectation], timeout: 2)
        XCTAssertFalse(service.isPro)

        client.finishTransactionStream()
        service.stopObservingTransactions()
    }

    func test_keychainEntitlementStoreSavesLoadsAndClears() throws {
        let namespace = "com.ds.FlashcardApp.test.\(UUID().uuidString)"
        let probe = KeychainAuthTokenManager(namespace: namespace)
        do { try probe.save(accessToken: "probe", userId: UUID().uuidString) }
        catch { throw XCTSkip("Keychain unavailable in unsigned build: \(error)") }
        try probe.clear()

        let store = KeychainProEntitlementStore(namespace: namespace)
        defer { store.clear() }

        XCTAssertNil(store.load())
        let active = ProEntitlement(isPro: true, activeProductID: .yearly, expirationDate: fixedNow.addingTimeInterval(1000), updatedAt: fixedNow)
        store.save(active)

        let loaded = store.load()
        XCTAssertEqual(loaded?.isPro, true)
        XCTAssertEqual(loaded?.activeProductID, .yearly)

        store.clear()
        XCTAssertNil(store.load())
    }
}
