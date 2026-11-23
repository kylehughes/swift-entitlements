//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import StoreKit
import Testing

@MainActor
@Suite("Entitlement Authority Resolution", .timeLimit(.minutes(1)))
struct EntitlementAuthorityResolutionTests {
    @Test(
        "Resolving a valid mapped transaction grants the entitlement",
        arguments: [
            TransactionFixture(),
            TransactionFixture(productType: .autoRenewable),
            TransactionFixture(expirationDate: .now.addingTimeInterval(3600)),
        ]
    )
    func resolvingValidMappedTransactionGrantsEntitlement(transaction: TransactionFixture) {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))

        let granted = authority.resolve(transaction, mappedTo: TestEntitlement.pro)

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
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress, shouldLoadCurrentEntitlementsFromStoreKit: { false }))
        let counter = FinishCounter()

        let finishTasks = await authority.processTransactionEvent(
            .verified(TransactionFixture(onFinish: { counter.increment() }), mappedTo: nil),
            refreshingWith: transactionResults([])
        )

        #expect(finishTasks.isEmpty)
        #expect(authority.entitlements.isInProgress)

        #expect(counter.count == 0)
    }

    @Test("Resolving an unmapped transaction is a no-op from a failed state and does not finish")
    func resolvingUnmappedTransactionIsNoOpFromFailedState() async {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.failure(TestFailure())), shouldLoadCurrentEntitlementsFromStoreKit: { false })
        )
        let counter = FinishCounter()

        let finishTasks = await authority.processTransactionEvent(
            .verified(TransactionFixture(onFinish: { counter.increment() }), mappedTo: nil),
            refreshingWith: transactionResults([])
        )

        #expect(finishTasks.isEmpty)
        #expect(authority.entitlements.isFailure)

        #expect(counter.count == 0)
    }

    @Test("Resolving an unmapped transaction leaves existing entitlements unchanged and does not finish")
    func resolvingUnmappedTransactionLeavesExistingEntitlementsUnchanged() async {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])), shouldLoadCurrentEntitlementsFromStoreKit: { false })
        )
        let counter = FinishCounter()

        let finishTasks = await authority.processTransactionEvent(
            .verified(TransactionFixture(onFinish: { counter.increment() }), mappedTo: nil),
            refreshingWith: transactionResults([])
        )

        #expect(finishTasks.isEmpty)
        #expect(authority.entitlements.completedEntitlements == [.pro])

        #expect(counter.count == 0)
    }

    @Test("Resolving a consumable transaction does not grant the entitlement and does not finish")
    func resolvingConsumableTransactionDoesNotGrantEntitlement() async {
        let authority = makeAuthority(shouldLoadCurrentEntitlementsFromStoreKit: { false })
        let counter = FinishCounter()

        let finishTasks = await authority.processTransactionEvent(
            .verified(TransactionFixture(onFinish: { counter.increment() }, productType: .consumable), mappedTo: .pro),
            refreshingWith: transactionResults([])
        )

        #expect(finishTasks.isEmpty)
        #expect(authority.entitlements.completedEntitlements == [])

        #expect(counter.count == 0)
    }

    @Test("Resolving a mapped, revoked transaction leaves an in-progress state in progress")
    func resolvingRevokedTransactionLeavesInProgressStateUnchanged() {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))

        let granted = authority.resolve(
            TransactionFixture(revocationDate: .now),
            mappedTo: TestEntitlement.pro
        )

        #expect(granted == nil)
        #expect(authority.entitlements.isInProgress)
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
        #expect(authority.entitlements.isFailure)
    }

    @Test(
        "Resolving a revoked or expired transaction removes the entitlement and returns no entitlement",
        arguments: [
            TransactionFixture(revocationDate: .now),
            TransactionFixture(
                expirationDate: .now.addingTimeInterval(-3600),
                signedDateOverride: Date(timeIntervalSince1970: 200)
            ),
            TransactionFixture(expirationDate: .now.addingTimeInterval(-3600), revocationDate: .now),
        ]
    )
    func resolvingRevokedOrExpiredTransactionRemovesEntitlement(transaction: TransactionFixture) {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([])))
        )

        authority.resolve(TransactionFixture(), mappedTo: TestEntitlement.pro)
        let granted = authority.resolve(transaction, mappedTo: TestEntitlement.pro)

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

        #expect(await counter.finished.wait())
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

        #expect(await counter.finished.wait())
        #expect(counter.count == 1)
    }

    @Test(
        "Processing a settled transaction event schedules and runs finish exactly once",
        arguments: [
            TransactionFixture(),
            TransactionFixture(revocationDate: .now),
            TransactionFixture(expirationDate: .now.addingTimeInterval(-3600)),
            TransactionFixture(isUpgraded: true),
        ]
    )
    func resolvingTransactionFinishesItExactlyOnce(fixture: TransactionFixture) async {
        let authority = makeAuthority(
            holding: [.pro],
            shouldLoadCurrentEntitlementsFromStoreKit: { false }
        )
        var finishCount = 0

        var transaction = fixture
        transaction.onFinish = { finishCount += 1 }

        let finishTasks = await authority.processTransactionEvent(
            .verified(transaction, mappedTo: .pro),
            refreshingWith: transactionResults([])
        )
        for finishTask in finishTasks {
            await finishTask.value
        }

        #expect(finishTasks.count == 1)
        #expect(finishCount == 1)
    }

    @Test("Resolving an unverified transaction leaves an in-progress state in progress")
    func resolvingUnverifiedTransactionLeavesInProgressStateUnchanged() {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))

        authority.resolveUnverified(error: TestFailure())

        #expect(authority.entitlements.isInProgress)
    }

    @Test("Resolving an unverified transaction leaves an already-failed state unchanged")
    func resolvingUnverifiedTransactionLeavesFailedStateUnchanged() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.failure(TestFailure())))
        )

        authority.resolveUnverified(error: TestFailure())

        #expect(authority.entitlements.isFailure)
    }

    @Test("Resolving an unverified transaction leaves a successful state unchanged")
    func resolvingUnverifiedTransactionLeavesEntitlementsUnchanged() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])))
        )

        authority.resolveUnverified(error: TestFailure())

        #expect(authority.entitlements.completedEntitlements == [.pro])
    }

    @Test("Settling prunes entitlements missing from the granted set")
    func settlingPrunesEntitlementsMissingFromGrantedSet() async {
        let authority = makeAuthority(holding: [.lifetime, .pro])

        await authority.processCurrentEntitlements(transactionResults([
            .verified(TransactionFixture(), mappedTo: .pro),
        ]))

        #expect(authority.entitlements.completedEntitlements == [.pro])
    }

    @Test("Settling with an empty pass clears entitlements")
    func settlingWithEmptyPassClearsEntitlements() async {
        let authority = makeAuthority(holding: [.pro])

        await authority.processCurrentEntitlements(transactionResults([]))

        #expect(authority.entitlements.completedEntitlements == [])
    }

    @Test("Settling preserves previously held entitlements whose transactions failed verification")
    func settlingPreservesPreviouslyHeldUnverifiedEntitlements() async {
        let authority = makeAuthority(holding: [.lifetime, .pro])

        await authority.processCurrentEntitlements(transactionResults([
            .verified(TransactionFixture(), mappedTo: .lifetime),
            .unverified(TransactionFixture(), mappedTo: .pro, error: TestFailure()),
        ]))

        #expect(authority.entitlements.completedEntitlements == [.lifetime, .pro])
    }

    @Test("Settling does not resurrect unverified entitlements that were not previously held")
    func settlingDoesNotResurrectUnverifiedEntitlementsNotPreviouslyHeld() async {
        let authority = makeAuthority()

        await authority.processCurrentEntitlements(transactionResults([
            .unverified(TransactionFixture(), mappedTo: .pro, error: TestFailure()),
        ]))

        #expect(authority.entitlements.completedEntitlements == [])
    }

    @Test(
        "Settling adopts the granted set",
        arguments: [
            EntitlementAuthority<TestEntitlement>.EntitlementState.inProgress,
            .completed(.failure(TestFailure())),
        ]
    )
    func settlingAdoptsGrantedSet(initialState: EntitlementAuthority<TestEntitlement>.EntitlementState) async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: initialState))

        await authority.processCurrentEntitlements(transactionResults([
            .verified(TransactionFixture(), mappedTo: .pro),
        ]))

        #expect(authority.entitlements.completedEntitlements == [.pro])
    }
}

@MainActor
private final class FinishCounter {
    let finished = TestSignal()
    private(set) var count = 0

    func increment() {
        count += 1
        finished.signal()
    }
}
