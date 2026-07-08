//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import StoreKit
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

    @Test("Resolving an unmapped transaction is a no-op from an in-progress state and does not finish")
    func resolvingUnmappedTransactionIsNoOpFromInProgressState() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        let counter = FinishCounter()

        let granted = authority.resolve(TransactionFixture(onFinish: { counter.increment() }), mappedTo: nil)

        #expect(granted == nil)
        switch authority.entitlements {
        case .inProgress: break
        case .completed: Issue.record("Expected the in-progress state to be left unchanged.")
        }

        for _ in 0..<10 {
            await Task.yield()
        }

        #expect(counter.count == 0)
    }

    @Test("Resolving an unmapped transaction is a no-op from a failed state and does not finish")
    func resolvingUnmappedTransactionIsNoOpFromFailedState() async {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.failure(TestFailure())))
        )
        let counter = FinishCounter()

        let granted = authority.resolve(TransactionFixture(onFinish: { counter.increment() }), mappedTo: nil)

        #expect(granted == nil)
        switch authority.entitlements {
        case .completed(.failure): break
        default: Issue.record("Expected the failed state to be left unchanged.")
        }

        for _ in 0..<10 {
            await Task.yield()
        }

        #expect(counter.count == 0)
    }

    @Test("Resolving an unmapped transaction leaves existing entitlements unchanged and does not finish")
    func resolvingUnmappedTransactionLeavesExistingEntitlementsUnchanged() async {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])))
        )
        let counter = FinishCounter()

        let granted = authority.resolve(TransactionFixture(onFinish: { counter.increment() }), mappedTo: nil)

        #expect(granted == nil)
        #expect(authority.entitlements.completedEntitlements == [.pro])

        for _ in 0..<10 {
            await Task.yield()
        }

        #expect(counter.count == 0)
    }

    @Test("Resolving a consumable transaction does not grant the entitlement and does not finish")
    func resolvingConsumableTransactionDoesNotGrantEntitlement() async {
        let authority = EntitlementAuthority<TestEntitlement>.unlocked(
            with: [],
            configuration: makeConfiguration()
        )
        let counter = FinishCounter()

        let granted = authority.resolve(
            TransactionFixture(onFinish: { counter.increment() }, productType: .consumable),
            mappedTo: TestEntitlement.pro
        )

        #expect(granted == nil)
        #expect(authority.entitlements.completedEntitlements == [])

        for _ in 0..<10 {
            await Task.yield()
        }

        #expect(counter.count == 0)
    }

    @Test("Resolving a mapped, auto-renewable transaction grants the entitlement")
    func resolvingAutoRenewableTransactionGrantsEntitlement() {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))

        let granted = authority.resolve(
            TransactionFixture(productType: .autoRenewable),
            mappedTo: TestEntitlement.pro
        )

        #expect(granted == .pro)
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

    @Test("Resolving a mapped, revoked transaction leaves an in-progress state in progress")
    func resolvingRevokedTransactionLeavesInProgressStateUnchanged() {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))

        let granted = authority.resolve(
            TransactionFixture(revocationDate: .now),
            mappedTo: TestEntitlement.pro
        )

        #expect(granted == nil)
        switch authority.entitlements {
        case .inProgress: break
        case .completed: Issue.record("Expected the in-progress state to be left unchanged.")
        }
    }

    @Test("Resolving a mapped, revoked transaction leaves a failed state unchanged")
    func resolvingRevokedTransactionLeavesFailedStateUnchanged() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.failure(TestFailure())))
        )

        let granted = authority.resolve(
            TransactionFixture(revocationDate: .now),
            mappedTo: TestEntitlement.pro
        )

        #expect(granted == nil)
        switch authority.entitlements {
        case .completed(.failure): break
        default: Issue.record("Expected the failed state to be left unchanged.")
        }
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

    @Test("Resolving an upgraded and expired transaction does not remove the entitlement")
    func resolvingUpgradedAndExpiredTransactionDoesNotRemoveEntitlement() async {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])))
        )
        let counter = FinishCounter()

        let granted = authority.resolve(
            TransactionFixture(
                expirationDate: .now.addingTimeInterval(-3600),
                isUpgraded: true,
                onFinish: { counter.increment() }
            ),
            mappedTo: TestEntitlement.pro
        )

        #expect(granted == nil)
        #expect(authority.entitlements.completedEntitlements == [.pro])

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

    @Test("Resolving a revoked transaction finishes it exactly once")
    func resolvingRevokedTransactionFinishesItExactlyOnce() async {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])))
        )
        let counter = FinishCounter()

        authority.resolve(
            TransactionFixture(onFinish: { counter.increment() }, revocationDate: .now),
            mappedTo: TestEntitlement.pro
        )

        for _ in 0..<10 where counter.count == 0 {
            await Task.yield()
        }

        #expect(counter.count == 1)
    }

    @Test("Resolving an expired transaction finishes it exactly once")
    func resolvingExpiredTransactionFinishesItExactlyOnce() async {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])))
        )
        let counter = FinishCounter()

        authority.resolve(
            TransactionFixture(
                expirationDate: .now.addingTimeInterval(-3600),
                onFinish: { counter.increment() }
            ),
            mappedTo: TestEntitlement.pro
        )

        for _ in 0..<10 where counter.count == 0 {
            await Task.yield()
        }

        #expect(counter.count == 1)
    }

    @Test("Resolving an unverified transaction leaves an in-progress state in progress")
    func resolvingUnverifiedTransactionLeavesInProgressStateUnchanged() {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))

        authority.resolveUnverified(error: TestFailure())

        switch authority.entitlements {
        case .inProgress: break
        case .completed: Issue.record("Expected the in-progress state to be left unchanged.")
        }
    }

    @Test("Resolving an unverified transaction leaves an already-failed state unchanged")
    func resolvingUnverifiedTransactionLeavesFailedStateUnchanged() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.failure(TestFailure())))
        )

        authority.resolveUnverified(error: TestFailure())

        switch authority.entitlements {
        case .completed(.failure): break
        default: Issue.record("Expected the failed state to be left unchanged.")
        }
    }

    @Test("Resolving an unverified, mapped transaction leaves a successful state unchanged")
    func resolvingUnverifiedMappedTransactionLeavesEntitlementsUnchanged() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])))
        )

        authority.resolveUnverified(error: TestFailure())

        #expect(authority.entitlements.completedEntitlements == [.pro])
    }

    @Test("Resolving an unverified, unmapped transaction leaves a successful state unchanged")
    func resolvingUnverifiedUnmappedTransactionLeavesEntitlementsUnchanged() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])))
        )

        authority.resolveUnverified(error: TestFailure())

        #expect(authority.entitlements.completedEntitlements == [.pro])
    }

    @Test("Settling prunes entitlements missing from the granted set")
    func settlingPrunesEntitlementsMissingFromGrantedSet() {
        let authority = EntitlementAuthority<TestEntitlement>.unlocked(
            with: [.lifetime, .pro],
            configuration: makeConfiguration()
        )

        authority.settleCurrentEntitlements(granting: [.pro], preserving: [])

        #expect(authority.entitlements.completedEntitlements == [.pro])
    }

    @Test("Settling with an empty pass clears entitlements")
    func settlingWithEmptyPassClearsEntitlements() {
        let authority = EntitlementAuthority<TestEntitlement>.unlocked(
            with: [.pro],
            configuration: makeConfiguration()
        )

        authority.settleCurrentEntitlements(granting: [], preserving: [])

        #expect(authority.entitlements.completedEntitlements == [])
    }

    @Test("Settling preserves previously held entitlements whose transactions failed verification")
    func settlingPreservesPreviouslyHeldUnverifiedEntitlements() {
        let authority = EntitlementAuthority<TestEntitlement>.unlocked(
            with: [.lifetime, .pro],
            configuration: makeConfiguration()
        )

        authority.settleCurrentEntitlements(granting: [.lifetime], preserving: [.pro])

        #expect(authority.entitlements.completedEntitlements == [.lifetime, .pro])
    }

    @Test("Settling does not resurrect unverified entitlements that were not previously held")
    func settlingDoesNotResurrectUnverifiedEntitlementsNotPreviouslyHeld() {
        let authority = EntitlementAuthority<TestEntitlement>.locked(configuration: makeConfiguration())

        authority.settleCurrentEntitlements(granting: [], preserving: [.pro])

        #expect(authority.entitlements.completedEntitlements == [])
    }

    @Test("Settling from an in-progress state adopts the granted set")
    func settlingFromInProgressStateAdoptsGrantedSet() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .inProgress)
        )

        authority.settleCurrentEntitlements(granting: [.pro], preserving: [])

        #expect(authority.entitlements.completedEntitlements == [.pro])
    }

    @Test("Settling replaces a failed state with the granted set")
    func settlingReplacesFailedStateWithGrantedSet() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.failure(TestFailure())))
        )

        authority.settleCurrentEntitlements(granting: [.pro], preserving: [])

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
