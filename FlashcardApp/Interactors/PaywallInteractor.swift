import Foundation
import RxRelay

protocol PaywallInteractorInterface: AnyObject {
    var entitlementRelay: BehaviorRelay<ProEntitlement> { get }
    var currentEntitlement: ProEntitlement { get }
    var isPro: Bool { get }
    func loadProducts() async throws -> [ProProduct]
    func purchase(productID: ProProductID) async throws -> ProPurchaseOutcome
    func restorePurchases() async throws -> ProEntitlement
    @discardableResult func refreshEntitlements() async -> ProEntitlement
}

final class PaywallInteractor: PaywallInteractorInterface {
    private let service: ProEntitlementServiceProtocol

    init(service: ProEntitlementServiceProtocol = ProEntitlementService.shared) {
        self.service = service
    }

    var entitlementRelay: BehaviorRelay<ProEntitlement> { service.entitlementRelay }
    var currentEntitlement: ProEntitlement { service.currentEntitlement }
    var isPro: Bool { service.isPro }

    func loadProducts() async throws -> [ProProduct] {
        try await service.loadProducts()
    }

    func purchase(productID: ProProductID) async throws -> ProPurchaseOutcome {
        try await service.purchase(productID: productID)
    }

    func restorePurchases() async throws -> ProEntitlement {
        try await service.restorePurchases()
    }

    @discardableResult
    func refreshEntitlements() async -> ProEntitlement {
        await service.refreshEntitlements()
    }
}
