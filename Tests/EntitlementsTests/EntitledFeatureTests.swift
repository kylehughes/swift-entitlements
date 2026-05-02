//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Testing

@Suite("Entitled Feature")
struct EntitledFeatureTests {
    @Test("Features expose the entitlements that unlock them")
    func featuresExposeUnlockingEntitlements() {
        #expect(TestFeature.export.entitlements == [.pro, .lifetime])
        #expect(TestFeature.sync.entitlements == [.pro])
        #expect(TestFeature.export.idealEntitlement == .lifetime)
        #expect(TestFeature.sync.idealEntitlement == .pro)
    }

    @Test("Store-only features do not provide alternative entitlement")
    func storeOnlyFeatureDoesNotProvideAlternativeEntitlement() {
        #expect(!StoreOnlyFeature.archive.isAlternativelyEntitled())
    }
}
