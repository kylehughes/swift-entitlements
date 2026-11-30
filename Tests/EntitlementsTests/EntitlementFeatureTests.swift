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
        let requirement = EntitlementRequirement<TestEntitlement>(.lifetime, or: [.pro])

        #expect(requirement.preferredEntitlement == .lifetime)
        #expect(requirement.entitlements == [.pro, .lifetime])
        #expect(requirement.contains(.lifetime))
    }

    @MainActor
    @Test("Authority evaluates unconditional and conditional features across active and inactive states")
    func authorityEvaluatesSingletonAndMultiEntitlementFeatures() {
        let proOnly = makeAuthority(holding: [.pro])
        let lifetimeOnly = makeAuthority(holding: [.lifetime])
        let none = makeAuthority(holding: [])

        #expect(proOnly.isEntitled(to: StoreOnlyFeature.export))
        #expect(!proOnly.isEntitled(to: StoreOnlyFeature.archive))
        #expect(proOnly.isEntitled(to: TestFeature.sync, given: false))
        #expect(proOnly.isEntitled(to: TestFeature.export, given: false))
        #expect(proOnly.has(anyOf: TestFeature.export.entitlements))

        #expect(lifetimeOnly.isEntitled(to: StoreOnlyFeature.archive))
        #expect(lifetimeOnly.isEntitled(to: StoreOnlyFeature.export))
        #expect(!lifetimeOnly.isEntitled(to: TestFeature.sync, given: false))
        #expect(lifetimeOnly.isEntitled(to: TestFeature.export, given: false))

        #expect(!none.isEntitled(to: StoreOnlyFeature.archive))
        #expect(!none.isEntitled(to: StoreOnlyFeature.export))
        #expect(none.isEntitled(to: TestFeature.export, given: true))
        #expect(!none.isEntitled(to: TestFeature.export, given: false))
        #expect(none.product(for: TestFeature.sync) == nil)
        #expect(none.product(for: TestFeature.export) == nil)
    }
}
