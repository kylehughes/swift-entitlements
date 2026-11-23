//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Testing

@Suite("Store Entitlement")
struct StoreEntitlementTests {
    @Test("Entitlements expose identity, purchase preference, and title")
    func entitlementsExposeDisplayAndPurchaseMetadata() {
        #expect(TestEntitlement.pro.id == .pro)
        #expect(TestEntitlement.pro.preferredProductIdentifier == .yearly)
        #expect(TestEntitlement.pro.title == "Pro")

        #expect(TestEntitlement.lifetime.id == .lifetime)
        #expect(TestEntitlement.lifetime.preferredProductIdentifier == .lifetime)
        #expect(TestEntitlement.lifetime.title == "Lifetime")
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
    }
}
