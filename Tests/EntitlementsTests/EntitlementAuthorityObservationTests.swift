//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import Foundation
import StoreKit
import Synchronization
import Testing

@MainActor
@Suite("Entitlement Authority Observation", .timeLimit(.minutes(1)))
struct EntitlementAuthorityObservationTests {
    private typealias TransactionDelivery = @Sendable () -> TestTransactionResult

    @Test("Refreshing entitlements reconciles against current StoreKit entitlements when allowed")
    func refreshEntitlementsReconcilesWhenAllowed() async {
        let recorder = EntitlementStateRecorder()
        let lifetime = TransactionFixture(id: 1, productID: TestProductIdentifier.lifetime.id)
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .inProgress, recorder: recorder),
            store: makeStoreBoundary(
                currentEntitlements: { transactionResults([.verified(lifetime, mappedTo: .lifetime)]) }
            )
        )

        await authority.refreshEntitlements()

        #expect(authority.has(.lifetime))
        #expect(authority.hasPurchased(.lifetime))
        #expect(recorder.values.map(\.completedEntitlements) == [[.lifetime]])
    }

    @Test("Syncing purchases refreshes entitlements only after App Store sync succeeds")
    func syncPurchasesRefreshesEntitlementsAfterSyncSucceeds() async throws {
        let state = Mutex((didSync: false, events: [String]()))
        let yearly = TransactionFixture(
            expirationDate: .distantFuture,
            id: 1,
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable
        )
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(
                cachedEntitlements: .inProgress,
                syncPurchasesWithAppStore: {
                    state.withLock {
                        $0.didSync = true
                        $0.events.append("sync")
                    }
                }
            ),
            store: makeStoreBoundary(
                currentEntitlements: {
                    let synced = state.withLock { current -> Bool in
                        current.events.append("refresh")
                        return current.didSync
                    }
                    return transactionResults(synced ? [.verified(yearly, mappedTo: .pro)] : [])
                }
            )
        )

        try await authority.syncPurchases()

        #expect(state.withLock { $0.events } == ["sync", "refresh"])
        #expect(authority.has(.pro))
        #expect(authority.hasPurchased(.yearly))
    }

    @Test("Transaction updates delivered while started grant access immediately, reconcile, and finish once")
    func transactionUpdatesGrantAccessReconcileAndFinish() async throws {
        let deliveredGranted = TestSignal()
        let reconciled = TestSignal()
        let finished = TestSignal()
        let reconciliationWaiting = TestSignal()
        let transactionConsumerFirstWait = TestSignal()
        let transactionConsumerSecondWait = TestSignal()
        let transactionWaitCount = Mutex(0)
        let currentEntitlementCallCount = Mutex(0)
        var lifetimeFinishCount = 0

        let yearly = TransactionFixture(
            expirationDate: .distantFuture,
            id: 1,
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable
        )
        let lifetime = TransactionFixture(
            id: 2,
            onFinish: {
                lifetimeFinishCount += 1
                finished.signal()
            },
            productID: TestProductIdentifier.lifetime.id,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )
        let transactionSequence = GatedAsyncSequence<TransactionDelivery>(
            onConsumerWaiting: {
                let count = transactionWaitCount.withLock { value -> Int in
                    value += 1
                    return value
                }
                if count == 1 {
                    Task { @MainActor in transactionConsumerFirstWait.signal() }
                } else if count == 2 {
                    Task { @MainActor in transactionConsumerSecondWait.signal() }
                }
            }
        )
        let reconciliationSequence = GatedAsyncSequence<TestTransactionResult>(
            onConsumerWaiting: { Task { @MainActor in reconciliationWaiting.signal() } }
        )
        let statusSequence = GatedAsyncSequence<Void>()
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro]))),
            store: makeStoreBoundary(
                currentEntitlements: {
                    let call = currentEntitlementCallCount.withLock { value -> Int in
                        value += 1
                        return value
                    }
                    // Keep `.pro` in the initial snapshot so `start()` preserves it before delivery.
                    if call == 1 {
                        return transactionResults([.verified(yearly, mappedTo: .pro)])
                    }
                    return reconciliationSequence
                },
                statusUpdates: { statusSequence },
                transactionUpdates: { transactionSequence }
            )
        )
        let observation = authority.observeState {
            if $0.entitlements.completedEntitlements == [.pro, .lifetime] {
                deliveredGranted.signal()
            }
            if $0.entitlements.completedEntitlements == [.lifetime] {
                reconciled.signal()
            }
        }
        defer {
            observation.cancel()
            authority.stop()
            transactionSequence.finish()
            reconciliationSequence.finish()
            statusSequence.finish()
        }

        await authority.start()
        try #require(await transactionConsumerFirstWait.wait())
        #expect(authority.entitlements.completedEntitlements == [.pro])
        #expect(authority.hasPurchased(.yearly))

        transactionSequence.yield { .verified(lifetime, mappedTo: .lifetime) }

        try #require(await deliveredGranted.wait())
        try #require(await reconciliationWaiting.wait())
        try #require(await finished.wait())
        #expect(authority.entitlements.completedEntitlements == [.pro, .lifetime])
        #expect(authority.hasPurchased(.yearly))
        #expect(authority.hasPurchased(.lifetime))
        #expect(lifetimeFinishCount == 1)

        // Complete reconciliation with only `.lifetime` (omitting `yearly`) and verify no second finish runs.
        reconciliationSequence.yield(.verified(lifetime, mappedTo: .lifetime))
        reconciliationSequence.finish()

        try #require(await reconciled.wait())
        try #require(await transactionConsumerSecondWait.wait())
        #expect(authority.entitlements.completedEntitlements == [.lifetime])
        #expect(!authority.hasPurchased(.yearly))
        #expect(authority.hasPurchased(.lifetime))
        #expect(lifetimeFinishCount == 1)
    }

    @Test("Subscription status updates trigger reconciliation while started")
    func subscriptionStatusUpdatesTriggerReconciliation() async throws {
        let revoked = TestSignal()
        let statusConsumerReady = TestSignal()
        let transactionSequence = GatedAsyncSequence<TransactionDelivery>()
        let statusSequence = GatedAsyncSequence<Void>(
            onConsumerWaiting: { Task { @MainActor in statusConsumerReady.signal() } }
        )
        let graceSubscription = TransactionFixture(
            expirationDate: .now.addingTimeInterval(-60),
            id: 1,
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable
        )
        let currentSnapshot = Mutex<[TestTransactionResult]>([.verified(graceSubscription, mappedTo: .pro)])
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .inProgress),
            store: makeStoreBoundary(
                currentEntitlements: { transactionResults(currentSnapshot.withLock { $0 }) },
                statusUpdates: { statusSequence },
                transactionUpdates: { transactionSequence }
            )
        )
        let observation = authority.observeState {
            if $0.entitlements.completedEntitlements == [] {
                revoked.signal()
            }
        }
        defer {
            observation.cancel()
            authority.stop()
            transactionSequence.finish()
            statusSequence.finish()
        }

        await authority.start()
        try #require(await statusConsumerReady.wait())
        #expect(authority.has(.pro))

        // Billing grace ends: the subscription is no longer in current entitlements when the status update fires.
        currentSnapshot.withLock { $0 = [] }
        statusSequence.yield(())

        try #require(await revoked.wait())
        #expect(!authority.has(.pro))
        #expect(!authority.hasPurchased(.yearly))
    }

    @Test("Stopping an authority skips mapping late transaction emissions and ignores late status updates")
    func stoppingAuthorityIgnoresLateEmissionsAndExitsObservers() async throws {
        let transactionConsumerReady = TestSignal()
        let transactionLoopExited = TestSignal()
        let statusConsumerReady = TestSignal()
        let statusLoopExited = TestSignal()
        let refreshCount = Mutex(0)
        let mappedCount = Mutex(0)
        var lateFinishCount = 0

        let transactionSequence = GatedAsyncSequence<TransactionDelivery>(
            onConsumerWaiting: { Task { @MainActor in transactionConsumerReady.signal() } },
            onIteratorDeinit: { Task { @MainActor in transactionLoopExited.signal() } }
        )
        let statusSequence = GatedAsyncSequence<Void>(
            onConsumerWaiting: { Task { @MainActor in statusConsumerReady.signal() } },
            onIteratorDeinit: { Task { @MainActor in statusLoopExited.signal() } }
        )
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .inProgress),
            store: makeStoreBoundary(
                currentEntitlements: {
                    refreshCount.withLock { $0 += 1 }
                    return transactionResults([])
                },
                statusUpdates: { statusSequence },
                transactionUpdates: { transactionSequence }
            )
        )
        defer {
            authority.stop()
            transactionSequence.finish()
            statusSequence.finish()
        }

        await authority.start()
        try #require(await transactionConsumerReady.wait())
        try #require(await statusConsumerReady.wait())
        let refreshesAfterStart = refreshCount.withLock { $0 }

        authority.stop()
        #expect(!authority.isStarted)
        #expect(!authority.isObservingTransactionUpdates)

        let latePurchase = TransactionFixture(
            id: 2,
            onFinish: { lateFinishCount += 1 },
            productID: TestProductIdentifier.lifetime.id
        )
        transactionSequence.yield {
            mappedCount.withLock { $0 += 1 }
            return .verified(latePurchase, mappedTo: .lifetime)
        }
        statusSequence.yield(())

        try #require(await transactionLoopExited.wait())
        try #require(await statusLoopExited.wait())
        #expect(!authority.has(.lifetime))
        #expect(mappedCount.withLock { $0 } == 0)
        #expect(lateFinishCount == 0)
        #expect(refreshCount.withLock { $0 } == refreshesAfterStart)
    }

    @Test("Deallocating a started authority cancels observation without retaining itself or mapping late transactions")
    func deallocatingStartedAuthorityCancelsObservation() async throws {
        let transactionConsumerReady = TestSignal()
        let transactionLoopExited = TestSignal()
        let statusConsumerReady = TestSignal()
        let statusLoopExited = TestSignal()
        let mappedCount = Mutex(0)
        var lateFinishCount = 0

        let transactionSequence = GatedAsyncSequence<TransactionDelivery>(
            onConsumerWaiting: { Task { @MainActor in transactionConsumerReady.signal() } },
            onIteratorDeinit: { Task { @MainActor in transactionLoopExited.signal() } }
        )
        let statusSequence = GatedAsyncSequence<Void>(
            onConsumerWaiting: { Task { @MainActor in statusConsumerReady.signal() } },
            onIteratorDeinit: { Task { @MainActor in statusLoopExited.signal() } }
        )
        defer {
            transactionSequence.finish()
            statusSequence.finish()
        }

        var authority: EntitlementAuthority<TestEntitlement>? = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .inProgress),
            store: makeStoreBoundary(
                statusUpdates: { statusSequence },
                transactionUpdates: { transactionSequence }
            )
        )
        weak let weakAuthority = authority

        await authority?.start()
        try #require(await transactionConsumerReady.wait())
        try #require(await statusConsumerReady.wait())

        authority = nil
        #expect(weakAuthority == nil)

        let lateTransaction = TransactionFixture(onFinish: { lateFinishCount += 1 })
        transactionSequence.yield {
            mappedCount.withLock { $0 += 1 }
            return .verified(lateTransaction, mappedTo: .pro)
        }
        statusSequence.yield(())

        try #require(await transactionLoopExited.wait())
        try #require(await statusLoopExited.wait())
        #expect(mappedCount.withLock { $0 } == 0)
        #expect(lateFinishCount == 0)
    }

    @Test("Restarting a stopped authority handles fresh transaction and status updates")
    func restartingStoppedAuthorityObservesFreshStreams() async throws {
        let granted = TestSignal()
        let revoked = TestSignal()
        let secondTransactionsReady = TestSignal()
        let secondTransactionsSettled = TestSignal()
        let secondStatusesReady = TestSignal()
        let secondTransactionWaits = Mutex(0)
        let firstTransactions = GatedAsyncSequence<TransactionDelivery>()
        let secondTransactions = GatedAsyncSequence<TransactionDelivery>(
            onConsumerWaiting: {
                let count = secondTransactionWaits.withLock { value -> Int in
                    value += 1
                    return value
                }
                if count == 1 {
                    Task { @MainActor in secondTransactionsReady.signal() }
                } else if count == 2 {
                    Task { @MainActor in secondTransactionsSettled.signal() }
                }
            }
        )
        let firstStatuses = GatedAsyncSequence<Void>()
        let secondStatuses = GatedAsyncSequence<Void>(
            onConsumerWaiting: { Task { @MainActor in secondStatusesReady.signal() } }
        )
        let transactionStreamCount = Mutex(0)
        let statusStreamCount = Mutex(0)
        let lifetime = TransactionFixture(id: 1, productID: TestProductIdentifier.lifetime.id)
        let currentSnapshot = Mutex<[TestTransactionResult]>([])

        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .inProgress),
            store: makeStoreBoundary(
                currentEntitlements: { transactionResults(currentSnapshot.withLock { $0 }) },
                statusUpdates: {
                    let count = statusStreamCount.withLock { value -> Int in
                        value += 1
                        return value
                    }
                    return count == 1 ? firstStatuses : secondStatuses
                },
                transactionUpdates: {
                    let count = transactionStreamCount.withLock { value -> Int in
                        value += 1
                        return value
                    }
                    return count == 1 ? firstTransactions : secondTransactions
                }
            )
        )
        var sawGrant = false
        let observation = authority.observeState {
            if $0.has(.lifetime) {
                sawGrant = true
                granted.signal()
            } else if sawGrant, $0.entitlements.completedEntitlements == [] {
                revoked.signal()
            }
        }
        defer {
            observation.cancel()
            authority.stop()
            firstTransactions.finish()
            secondTransactions.finish()
            firstStatuses.finish()
            secondStatuses.finish()
        }

        await authority.start()
        authority.stop()
        firstTransactions.finish()
        firstStatuses.finish()

        await authority.start()
        try #require(await secondTransactionsReady.wait())
        try #require(await secondStatusesReady.wait())

        currentSnapshot.withLock { $0 = [.verified(lifetime, mappedTo: .lifetime)] }
        secondTransactions.yield { .verified(lifetime, mappedTo: .lifetime) }

        try #require(await granted.wait())
        try #require(await secondTransactionsSettled.wait())
        #expect(authority.has(.lifetime))
        #expect(authority.hasPurchased(.lifetime))

        currentSnapshot.withLock { $0 = [] }
        secondStatuses.yield(())

        try #require(await revoked.wait())
        #expect(!authority.has(.lifetime))
        #expect(!authority.hasPurchased(.lifetime))
        #expect(transactionStreamCount.withLock { $0 } == 2)
        #expect(statusStreamCount.withLock { $0 } == 2)
    }
}
