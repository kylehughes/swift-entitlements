//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import Testing

@MainActor
@Suite("Entitlement Authority Resolution")
struct EntitlementAuthorityResolutionTests {
    @Test("Resolving a mapped, unrevoked transaction grants the entitlement from an in-progress state")
    func resolvingMappedTransactionGrantsEntitlementFromInProgressState() {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))

        let granted = authority.resolve(TransactionFixture(), mappedTo: TestEntitlement.pro)

        #expect(granted == .pro)
        #expect(authority.entitlements.completedEntitlements == [.pro])
    }

    @Test("Resolving a mapped, unrevoked transaction grants the entitlement from a failed state")
    func resolvingMappedTransactionGrantsEntitlementFromFailedState() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.failure(TestFailure())))
        )

        let granted = authority.resolve(TransactionFixture(), mappedTo: TestEntitlement.pro)

        #expect(granted == .pro)
        #expect(authority.entitlements.completedEntitlements == [.pro])
    }

    @Test("Resolving a mapped, unrevoked transaction adds the entitlement to existing entitlements")
    func resolvingMappedTransactionAddsEntitlementToExistingEntitlements() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.lifetime])))
        )

        let granted = authority.resolve(TransactionFixture(), mappedTo: TestEntitlement.pro)

        #expect(granted == .pro)
        #expect(authority.entitlements.completedEntitlements == [.lifetime, .pro])
    }

    @Test("Resolving an unmapped, unrevoked transaction fails an in-progress state and returns no entitlement")
    func resolvingUnmappedTransactionFailsInProgressState() {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))

        let granted = authority.resolve(TransactionFixture(), mappedTo: nil)

        #expect(granted == nil)
        #expect(authority.entitlements.completedEntitlements == nil)
    }

    @Test("Resolving an unmapped, unrevoked transaction fails a failed state and returns no entitlement")
    func resolvingUnmappedTransactionFailsFailedState() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.failure(TestFailure())))
        )

        let granted = authority.resolve(TransactionFixture(), mappedTo: nil)

        #expect(granted == nil)
        #expect(authority.entitlements.completedEntitlements == nil)
    }

    @Test("Resolving an unmapped, unrevoked transaction leaves existing entitlements unchanged")
    func resolvingUnmappedTransactionLeavesExistingEntitlementsUnchanged() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])))
        )

        let granted = authority.resolve(TransactionFixture(), mappedTo: nil)

        #expect(granted == nil)
        #expect(authority.entitlements.completedEntitlements == [.pro])
    }

    @Test("Resolving a mapped, revoked transaction removes the entitlement and returns no entitlement")
    func resolvingRevokedTransactionRemovesEntitlement() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])))
        )

        let granted = authority.resolve(
            TransactionFixture(revocationDate: .now),
            mappedTo: TestEntitlement.pro
        )

        #expect(granted == nil)
        #expect(authority.entitlements.completedEntitlements == [])
    }

    @Test("Resolving a mapped, expired transaction removes the entitlement and returns no entitlement")
    func resolvingExpiredTransactionRemovesEntitlement() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])))
        )

        let granted = authority.resolve(
            TransactionFixture(expirationDate: .now.addingTimeInterval(-3600)),
            mappedTo: TestEntitlement.pro
        )

        #expect(granted == nil)
        #expect(authority.entitlements.completedEntitlements == [])
    }

    @Test("Resolving a mapped transaction with a future expiration date grants the entitlement")
    func resolvingTransactionWithFutureExpirationDateGrantsEntitlement() {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))

        let granted = authority.resolve(
            TransactionFixture(expirationDate: .now.addingTimeInterval(3600)),
            mappedTo: TestEntitlement.pro
        )

        #expect(granted == .pro)
        #expect(authority.entitlements.completedEntitlements == [.pro])
    }

    @Test("Resolving a revoked and expired transaction removes the entitlement and returns no entitlement")
    func resolvingRevokedAndExpiredTransactionRemovesEntitlement() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])))
        )

        let granted = authority.resolve(
            TransactionFixture(expirationDate: .now.addingTimeInterval(-3600), revocationDate: .now),
            mappedTo: TestEntitlement.pro
        )

        #expect(granted == nil)
        #expect(authority.entitlements.completedEntitlements == [])
    }

    @Test("Resolving an upgraded transaction leaves entitlements unchanged, returns no entitlement, and finishes")
    func resolvingUpgradedTransactionLeavesEntitlementsUnchanged() async {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.lifetime])))
        )
        let counter = FinishCounter()

        let granted = authority.resolve(
            TransactionFixture(isUpgraded: true, onFinish: { counter.increment() }),
            mappedTo: TestEntitlement.pro
        )

        #expect(granted == nil)
        #expect(authority.entitlements.completedEntitlements == [.lifetime])

        for _ in 0..<10 where counter.count == 0 {
            await Task.yield()
        }

        #expect(counter.count == 1)
    }

    @Test("Resolving a transaction finishes it exactly once")
    func resolvingTransactionFinishesItExactlyOnce() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        let counter = FinishCounter()

        authority.resolve(
            TransactionFixture(onFinish: { counter.increment() }),
            mappedTo: TestEntitlement.pro
        )

        for _ in 0..<10 where counter.count == 0 {
            await Task.yield()
        }

        #expect(counter.count == 1)
    }

    @Test("Resolving an unverified transaction fails an in-progress state")
    func resolvingUnverifiedTransactionFailsInProgressState() {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))

        authority.resolveUnverified(TestEntitlement.pro, error: TestFailure())

        switch authority.entitlements {
        case .completed(.failure): break
        default: Issue.record("Expected a failed entitlement state.")
        }
    }

    @Test("Resolving an unverified transaction fails an already-failed state")
    func resolvingUnverifiedTransactionFailsFailedState() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.failure(TestFailure())))
        )

        authority.resolveUnverified(TestEntitlement.pro, error: TestFailure())

        switch authority.entitlements {
        case .completed(.failure): break
        default: Issue.record("Expected a failed entitlement state.")
        }
    }

    @Test("Resolving an unverified, mapped transaction removes the entitlement from a successful state")
    func resolvingUnverifiedMappedTransactionRemovesEntitlement() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])))
        )

        authority.resolveUnverified(TestEntitlement.pro, error: TestFailure())

        #expect(authority.entitlements.completedEntitlements == [])
    }

    @Test("Resolving an unverified, unmapped transaction leaves a successful state unchanged")
    func resolvingUnverifiedUnmappedTransactionLeavesEntitlementsUnchanged() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])))
        )

        authority.resolveUnverified(nil, error: TestFailure())

        #expect(authority.entitlements.completedEntitlements == [.pro])
    }

    @Test("Settling prunes entitlements missing from the granted set")
    func settlingPrunesEntitlementsMissingFromGrantedSet() {
        let authority = EntitlementAuthority<TestEntitlement>.unlocked(
            with: [.lifetime, .pro],
            configuration: makeConfiguration()
        )

        authority.settleCurrentEntitlements(granting: [.pro], resolvedAnyResult: true)

        #expect(authority.entitlements.completedEntitlements == [.pro])
    }

    @Test("Settling with no resolved results clears entitlements")
    func settlingWithNoResolvedResultsClearsEntitlements() {
        let authority = EntitlementAuthority<TestEntitlement>.unlocked(
            with: [.pro],
            configuration: makeConfiguration()
        )

        authority.settleCurrentEntitlements(granting: [], resolvedAnyResult: false)

        #expect(authority.entitlements.completedEntitlements == [])
    }

    @Test("Settling preserves failures recorded during resolution")
    func settlingPreservesFailuresRecordedDuringResolution() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .inProgress)
        )

        authority.resolveUnverified(TestEntitlement.pro, error: TestFailure())
        authority.settleCurrentEntitlements(granting: [], resolvedAnyResult: true)

        switch authority.entitlements {
        case .completed(.failure): break
        default: Issue.record("Expected a failed entitlement state.")
        }
    }

    @Test("Settling from an in-progress state adopts the granted set")
    func settlingFromInProgressStateAdoptsGrantedSet() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .inProgress)
        )

        authority.settleCurrentEntitlements(granting: [.pro], resolvedAnyResult: true)

        #expect(authority.entitlements.completedEntitlements == [.pro])
    }
}

@MainActor
private final class FinishCounter {
    private(set) var count = 0

    func increment() {
        count += 1
    }
}
