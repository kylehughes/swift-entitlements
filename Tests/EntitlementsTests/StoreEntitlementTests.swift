//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import Foundation
import StoreKit
import Testing

@Suite("Store Entitlement")
struct StoreEntitlementTests {
    @Test("Entitlements expose purchase preference without requiring Codable, Identifiable, or title")
    func entitlementsExposePurchasePreference() {
        #expect(TestEntitlement.pro.preferredProductIdentifier == .yearly)
        #expect(TestEntitlement.lifetime.preferredProductIdentifier == .lifetime)
        #expect(EmptyEntitlement.placeholder.preferredProductIdentifier == .unused)
    }

    @Test("Product identifiers expose every StoreKit identifier")
    func productIdentifiersExposeEveryStoreKitIdentifier() {
        #expect(TestProductIdentifier.allIDs == [
            "com.example.entitlements.lifetime",
            "com.example.entitlements.monthly",
            "com.example.entitlements.yearly",
        ])
    }

    @Test("Raw product identifiers expose their raw value as id through protocol defaults")
    func rawProductIdentifiersUseProtocolDefaults() {
        #expect(TestProductIdentifier.yearly.id == "com.example.entitlements.yearly")
        #expect(TestProductIdentifier(rawValue: "com.example.entitlements.yearly") == .yearly)
    }

    @MainActor
    @Test("StoreKit boundaries key on rawValue even when a product identifier overrides Identifiable.id")
    func storeKitBoundariesKeyOnRawValueWhenIDDiffers() {
        let expiration = Date.now.addingTimeInterval(3_600)
        #expect(AliasedProductIdentifier.allIDs == ["com.example.aliased.monthly", "com.example.aliased.yearly"])

        let authority = EntitlementAuthority<AliasedEntitlement>(
            configuration: .ephemeral(shouldLoadCurrentEntitlementsFromStoreKit: { false })
        )
        let fixture = TransactionFixture(
            expirationDate: expiration,
            id: 1,
            productID: AliasedProductIdentifier.yearly.rawValue,
            productType: .autoRenewable
        )
        authority.resolve(fixture, mappedTo: .pro)

        #expect(authority.has(.pro))
        #expect(authority.hasActivePurchase(of: .yearly))
        #expect(authority.ownershipTypes(for: AliasedProductIdentifier.yearly) == [.purchased])
        #expect(authority.expirationDate(for: AliasedProductIdentifier.yearly) == expiration)

        let sameProductRenewal = EntitlementSubscriptionStatus<AliasedEntitlement>(
            productIdentifier: .yearly,
            entitlement: .pro,
            state: .subscribed,
            subscriptionGroupID: "group.aliased",
            renewalInfo: .init(willAutoRenew: true, autoRenewPreferenceProductID: AliasedProductIdentifier.yearly.rawValue)
        )
        #expect(sameProductRenewal.renewalInfo?.autoRenewPreference == .yearly)
        #expect(!sameProductRenewal.isPendingRenewalChange)
    }
}

private enum AliasedProductIdentifier: String, CaseIterable, StoreProductIdentifier {
    case monthly = "com.example.aliased.monthly"
    case yearly = "com.example.aliased.yearly"

    var id: String {
        "display.\(rawValue)"
    }
}

private enum AliasedEntitlement: StoreEntitlement {
    case pro

    var preferredProductIdentifier: AliasedProductIdentifier { .yearly }

    init?(transaction: Transaction) {
        guard AliasedProductIdentifier(transaction: transaction) != nil else {
            return nil
        }
        self = .pro
    }
}
