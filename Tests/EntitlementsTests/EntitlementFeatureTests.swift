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

    @MainActor
    @Test("Authority evaluates single-entitlement and multi-entitlement features across active and inactive states")
    func authorityEvaluatesSingletonAndMultiEntitlementFeatures() {
        let proOnly = makeAuthority(holding: [.pro])
        let lifetimeOnly = makeAuthority(holding: [.lifetime])
        let none = makeAuthority(holding: [])

        #expect(proOnly.isEntitled(to: TestFeature.sync))
        #expect(proOnly.isEntitled(to: TestFeature.export))
        #expect(proOnly.isNotEntitled(to: StoreOnlyFeature.archive))

        #expect(lifetimeOnly.isNotEntitled(to: TestFeature.sync))
        #expect(lifetimeOnly.isEntitled(to: TestFeature.export))
        #expect(lifetimeOnly.isEntitled(to: StoreOnlyFeature.archive))

        #expect(none.isNotEntitled(to: TestFeature.sync))
        #expect(none.isNotEntitled(to: TestFeature.export))
        #expect(none.isEntitled(to: TestFeature.export, given: true))
        #expect(none.isNotEntitled(to: TestFeature.export, given: false))
        #expect(none.product(for: TestFeature.sync) == nil)
        #expect(none.product(for: TestFeature.export) == nil)
    }
}
