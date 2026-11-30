//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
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
}
