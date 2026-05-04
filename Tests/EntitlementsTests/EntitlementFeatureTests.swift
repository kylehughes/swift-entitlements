//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import Testing

@Suite("Entitlement Feature")
struct EntitlementFeatureTests {
    @Test("Features expose the entitlements that unlock them")
    func featuresExposeUnlockingEntitlements() {
        #expect(TestFeature.export.entitlements == [.pro, .lifetime])
        #expect(TestFeature.sync.entitlements == [.pro])
        #expect(TestFeature.export.preferredEntitlement == .lifetime)
        #expect(TestFeature.sync.preferredEntitlement == .pro)
    }

    @Test("Requirements always include their preferred entitlement")
    func requirementsAlwaysIncludePreferredEntitlement() {
        let requirement = EntitlementRequirement<TestEntitlement>(
            preferredEntitlement: .lifetime,
            entitlements: [.pro]
        )

        #expect(requirement.preferredEntitlement == .lifetime)
        #expect(requirement.entitlements == [.pro, .lifetime])
        #expect(requirement.contains(.lifetime))
    }

    @Test("Store-only features do not provide alternative entitlement")
    func storeOnlyFeatureDoesNotProvideAlternativeEntitlement() {
        #expect(!StoreOnlyFeature.archive.isAlternativelyEntitled())
    }
}
