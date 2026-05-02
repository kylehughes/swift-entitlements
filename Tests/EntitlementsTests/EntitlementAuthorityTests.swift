//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import Testing

@MainActor
@Suite("Entitlement Authority")
struct EntitlementAuthorityTests {
    @Test("Failure entitlement state denies access")
    func failureStateDeniesAccess() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.failure(TestFailure())))
        )

        #expect(!authority.has(.pro))
        #expect(!authority.has(anyOf: [.pro, .lifetime]))
        #expect(authority.isNotEntitled(to: StoreOnlyFeature.archive))
    }

    @Test("In-progress entitlement state denies access")
    func inProgressStateDeniesAccess() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .inProgress)
        )

        #expect(!authority.has(.pro))
        #expect(!authority.has(anyOf: [.pro]))
        #expect(authority.isNotEntitled(to: TestFeature.sync))
    }

    @Test("The public initializer loads cached entitlements without writing them back")
    func initializerLoadsCachedEntitlementsWithoutStoring() {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])), recorder: recorder)
        )

        #expect(authority.has(.pro))
        #expect(!authority.has(.lifetime))
        #expect(recorder.values.isEmpty)
    }

    @Test("Locked debug authorities report no active entitlements")
    func lockedAuthorityReportsNoActiveEntitlements() {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority<TestEntitlement>.locked(
            configuration: makeConfiguration(recorder: recorder)
        )

        #expect(!authority.has(.pro))
        #expect(authority.doesNotHave(.pro))
        #expect(!authority.has(anyOf: [.pro, .lifetime]))
        #expect(authority.doesNotHave(anyOf: [.pro, .lifetime]))
        #expect(authority.isNotEntitled(to: TestFeature.sync))
        #expect(authority.product(for: TestEntitlement.pro) == nil)
        #expect(authority.product(for: TestFeature.sync) == nil)
        #expect(recorder.values.isEmpty)
    }

    @Test("Pending and cancelled purchase results do not change cached entitlements")
    func noOpPurchaseResultsDoNotStoreEntitlements() {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])), recorder: recorder)
        )

        authority.process(.pending)
        authority.process(.userCancelled)

        #expect(authority.has(.pro))
        #expect(recorder.values.isEmpty)
    }

    @Test("Product lookup returns nil before products load")
    func productLookupReturnsNilBeforeProductsLoad() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])))
        )

        #expect(authority.product(for: TestProductIdentifier.yearly) == nil)
        #expect(authority.product(for: TestEntitlement.pro) == nil)
        #expect(authority.product(for: TestFeature.sync) == nil)
    }

    @Test("Unlocked debug authorities report the supplied active entitlements")
    func unlockedAuthorityReportsSuppliedEntitlements() {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority<TestEntitlement>.unlocked(
            with: [.pro],
            configuration: makeConfiguration(recorder: recorder)
        )

        #expect(authority.has(.pro))
        #expect(!authority.has(.lifetime))
        #expect(authority.has(anyOf: [.lifetime, .pro]))
        #expect(!authority.has(anyOf: []))
        #expect(authority.doesNotHave(.lifetime))
        #expect(authority.isEntitled(to: TestFeature.sync))
        #expect(authority.isNotEntitled(to: StoreOnlyFeature.archive))
        #expect(recorder.values.isEmpty)
    }
}

private struct TestFailure: Error {
}
