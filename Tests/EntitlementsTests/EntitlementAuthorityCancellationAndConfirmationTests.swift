//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import Foundation
import StoreKit
import Synchronization
import Testing

@MainActor
@Suite("Entitlement Authority Cancellation and Confirmation", .timeLimit(.minutes(1)))
struct EntitlementAuthorityCancellationAndConfirmationTests {
    @Test("An already-cancelled refresh does not publish a live pass's deferred withdrawal")
    func alreadyCancelledRefreshDoesNotPublishLiveDeferredWithdrawal() async throws {
        let liveWaiting = TestSignal()
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .inProgress, recorder: recorder),
            store: makeStoreBoundary()
        )
        let monthly = TransactionFixture(id: 1, productID: TestProductIdentifier.monthly.id)
        let yearly = TransactionFixture(
            id: 2,
            productID: TestProductIdentifier.yearly.id,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )
        await authority.processCurrentEntitlements(transactionResults([.verified(monthly, mappedTo: .pro)]))
        #expect(authority.has(.pro))
        #expect(recorder.values.map(\.completedEntitlements) == [[.pro]])

        var refundMonthly = monthly
        refundMonthly.revocationDate = Date(timeIntervalSince1970: 150)
        let liveStream = GatedAsyncSequence<TestTransactionResult>(onConsumerWaiting: { liveWaiting.signal() })
        let livePass = Task {
            await authority.processTransactionEvent(.verified(refundMonthly, mappedTo: .pro), refreshingWith: liveStream)
        }
        defer {
            livePass.cancel()
            liveStream.finish()
        }

        try #require(await liveWaiting.wait())
        #expect(authority.has(.pro))

        // An already-cancelled refresh must neither steal ownership nor flush the live pass's deferred withdrawal.
        let cancelledRefresh = Task { await authority.refreshEntitlements() }
        cancelledRefresh.cancel()
        await cancelledRefresh.value

        #expect(authority.has(.pro))
        #expect(recorder.values.map(\.completedEntitlements) == [[.pro]])

        liveStream.yield(.verified(yearly, mappedTo: .pro))
        liveStream.finish()
        for finishTask in await livePass.value {
            await finishTask.value
        }

        #expect(authority.has(.pro))
        #expect(authority.hasPurchased(.yearly))
        #expect(!authority.hasPurchased(.monthly))
        #expect(recorder.values.map(\.completedEntitlements) == [[.pro]])
    }

    @Test("Cancelling an older superseded pass does not publish a newer live pass's deferred withdrawal")
    func cancellingSupersededPassDoesNotPublishNewerDeferredWithdrawal() async throws {
        let olderWaiting = TestSignal()
        let newerWaiting = TestSignal()
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: .inProgress,
            recorder: recorder
        ))
        let monthly = TransactionFixture(id: 1, productID: TestProductIdentifier.monthly.id)
        let yearly = TransactionFixture(
            id: 2,
            productID: TestProductIdentifier.yearly.id,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )
        await authority.processCurrentEntitlements(transactionResults([.verified(monthly, mappedTo: .pro)]))

        let olderStream = GatedAsyncSequence<TestTransactionResult>(onConsumerWaiting: { olderWaiting.signal() })
        let olderPass = Task { await authority.processCurrentEntitlements(olderStream) }
        defer {
            olderPass.cancel()
            olderStream.finish()
        }
        try #require(await olderWaiting.wait())

        var refundMonthly = monthly
        refundMonthly.revocationDate = Date(timeIntervalSince1970: 150)
        let newerStream = GatedAsyncSequence<TestTransactionResult>(onConsumerWaiting: { newerWaiting.signal() })
        let newerPass = Task {
            await authority.processTransactionEvent(.verified(refundMonthly, mappedTo: .pro), refreshingWith: newerStream)
        }
        defer {
            newerPass.cancel()
            newerStream.finish()
        }
        try #require(await newerWaiting.wait())

        olderPass.cancel()
        olderStream.finish()
        #expect(await olderPass.value.isEmpty)
        #expect(authority.has(.pro))
        #expect(recorder.values.map(\.completedEntitlements) == [[.pro]])

        newerStream.yield(.verified(yearly, mappedTo: .pro))
        newerStream.finish()
        for finishTask in await newerPass.value {
            await finishTask.value
        }

        #expect(authority.has(.pro))
        #expect(authority.hasPurchased(.yearly))
        #expect(!authority.hasPurchased(.monthly))
        #expect(recorder.values.map(\.completedEntitlements) == [[.pro]])
    }

    @Test(
        "Superseding a live deferred withdrawal with a non-reconciling event flushes the withdrawal immediately",
        arguments: [SupersedingEventKind.nonGrantingWithdraw, .grantingPreserve]
    )
    func nonReconcilingEventSupersedingLivePassFlushesDeferredWithdrawal(kind: SupersedingEventKind) async throws {
        let liveWaiting = TestSignal()
        let policy = DynamicPolicy(isEnabled: true)
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: .inProgress,
            recorder: recorder,
            shouldLoadCurrentEntitlementsFromStoreKit: { policy.isEnabled }
        ))
        let monthly = TransactionFixture(id: 1, productID: TestProductIdentifier.monthly.id)
        let lifetime = TransactionFixture(id: 2, productID: TestProductIdentifier.lifetime.id)
        if kind == .grantingPreserve {
            await authority.processCurrentEntitlements(transactionResults([
                .verified(monthly, mappedTo: .pro),
                .verified(lifetime, mappedTo: .lifetime),
            ]))
        } else {
            await authority.processCurrentEntitlements(transactionResults([.verified(monthly, mappedTo: .pro)]))
        }

        var refundMonthly = monthly
        refundMonthly.revocationDate = Date(timeIntervalSince1970: 150)
        let liveStream = GatedAsyncSequence<TestTransactionResult>(onConsumerWaiting: { liveWaiting.signal() })
        let livePass = Task {
            await authority.processTransactionEvent(.verified(refundMonthly, mappedTo: .pro), refreshingWith: liveStream)
        }
        defer {
            livePass.cancel()
            liveStream.finish()
        }
        try #require(await liveWaiting.wait())
        #expect(authority.has(.pro))

        policy.isEnabled = false
        let supersedingEvent: TransactionFixture = switch kind {
        case .nonGrantingWithdraw:
            TransactionFixture(
                id: 3,
                productID: TestProductIdentifier.lifetime.id,
                revocationDate: Date(timeIntervalSince1970: 200)
            )
        case .grantingPreserve:
            TransactionFixture(
                id: 2,
                isUpgraded: true,
                productID: TestProductIdentifier.lifetime.id,
                purchaseDate: Date(timeIntervalSince1970: 100),
                signedDateOverride: Date(timeIntervalSince1970: 200)
            )
        }
        for finishTask in await authority.processTransactionEvent(
            .verified(supersedingEvent, mappedTo: .lifetime),
            refreshingWith: transactionResults([])
        ) {
            await finishTask.value
        }

        #expect(!authority.has(.pro))
        #expect(!authority.hasPurchased(.monthly))
        if kind == .grantingPreserve {
            #expect(authority.has(.lifetime))
            #expect(recorder.values.last?.completedEntitlements == [.lifetime])
        } else {
            #expect(recorder.values.last?.completedEntitlements == [])
        }

        liveStream.finish()
        for finishTask in await livePass.value {
            await finishTask.value
        }
        #expect(!authority.has(.pro))
    }

    @Test("An already-cancelled withdrawal event publishes its withdrawal instead of stranding it")
    func alreadyCancelledWithdrawalEventPublishesWithdrawal() async {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: .inProgress,
            recorder: recorder
        ))
        let monthly = TransactionFixture(id: 1, productID: TestProductIdentifier.monthly.id)
        await authority.processCurrentEntitlements(transactionResults([.verified(monthly, mappedTo: .pro)]))
        #expect(authority.has(.pro))

        var refundMonthly = monthly
        refundMonthly.revocationDate = Date(timeIntervalSince1970: 150)
        let cancelled = Task {
            await authority.processTransactionEvent(
                .verified(refundMonthly, mappedTo: .pro),
                refreshingWith: transactionResults([])
            )
        }
        cancelled.cancel()
        for finishTask in await cancelled.value {
            await finishTask.value
        }

        #expect(!authority.has(.pro))
        #expect(!authority.hasPurchased(.monthly))
        #expect(recorder.values.last?.completedEntitlements == [])
    }

    @Test(
        "A redelivered unsettled past-expiry auto-renewable update stays unfinished until a committed reconciliation settles it",
        arguments: [false, true]
    )
    func redeliveredPastExpiryUpdateStaysUnfinishedUntilSettled(settlesAsGrace: Bool) async throws {
        let policy = DynamicPolicy(isEnabled: false)
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: .inProgress,
            shouldLoadCurrentEntitlementsFromStoreKit: { policy.isEnabled }
        ))
        let initial = TransactionFixture(
            id: 1,
            productType: .autoRenewable,
            purchaseDate: Date(timeIntervalSince1970: 100)
        )
        authority.resolve(initial, mappedTo: .pro)

        var finishCount = 0
        let expiredUpdate = TransactionFixture(
            expirationDate: Date.now.addingTimeInterval(-60),
            id: 2,
            onFinish: { finishCount += 1 },
            productType: .autoRenewable,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )

        // 1. With reconciliation disabled, first delivery and exact redelivery both stay unfinished.
        for _ in 0..<2 {
            let tasks = await authority.processTransactionEvent(
                .verified(expiredUpdate, mappedTo: .pro),
                refreshingWith: transactionResults([])
            )
            #expect(tasks.isEmpty)
            #expect(finishCount == 0)
            #expect(authority.has(.pro))
        }

        // 2. With an unverified reconciliation, repeated redeliveries stay unfinished while the source stays unverified.
        policy.isEnabled = true
        for _ in 0..<2 {
            let tasks = await authority.processTransactionEvent(
                .verified(expiredUpdate, mappedTo: .pro),
                refreshingWith: transactionResults([.unverified(expiredUpdate, mappedTo: .pro, error: TestFailure())])
            )
            #expect(tasks.isEmpty)
            #expect(finishCount == 0)
            #expect(authority.has(.pro))
        }

        // 3. With a cancelled reconciliation, redelivery stays unfinished.
        let cancelledWaiting = TestSignal()
        let cancelledStream = GatedAsyncSequence<TestTransactionResult>(onConsumerWaiting: { cancelledWaiting.signal() })
        let cancelledTask = Task {
            await authority.processTransactionEvent(.verified(expiredUpdate, mappedTo: .pro), refreshingWith: cancelledStream)
        }
        defer {
            cancelledTask.cancel()
            cancelledStream.finish()
        }
        try #require(await cancelledWaiting.wait())
        cancelledTask.cancel()
        cancelledStream.finish()
        #expect(await cancelledTask.value.isEmpty)
        #expect(finishCount == 0)

        // 4. When superseded without a committed settlement, the update stays unfinished.
        let supersededWaiting = TestSignal()
        let supersededStream = GatedAsyncSequence<TestTransactionResult>(onConsumerWaiting: { supersededWaiting.signal() })
        let supersededTask = Task {
            await authority.processTransactionEvent(.verified(expiredUpdate, mappedTo: .pro), refreshingWith: supersededStream)
        }
        defer {
            supersededTask.cancel()
            supersededStream.finish()
        }
        try #require(await supersededWaiting.wait())
        let supersedingWaiting = TestSignal()
        let supersedingStream = GatedAsyncSequence<TestTransactionResult>(onConsumerWaiting: { supersedingWaiting.signal() })
        let supersedingTask = Task { await authority.processCurrentEntitlements(supersedingStream) }
        defer {
            supersedingTask.cancel()
            supersedingStream.finish()
        }
        try #require(await supersedingWaiting.wait())
        supersededStream.finish()
        #expect(await supersededTask.value.isEmpty)
        supersedingTask.cancel()
        supersedingStream.finish()
        #expect(await supersedingTask.value.isEmpty)
        #expect(finishCount == 0)

        // 5. A delayed refund of transaction 1 is still rejected because transaction 2 is newer.
        var delayedRefund = initial
        delayedRefund.revocationDate = Date(timeIntervalSince1970: 150)
        authority.resolve(delayedRefund, mappedTo: .pro)
        #expect(authority.has(.pro))

        // 6. A committed reconciliation settles the source (either grace or omission) and finishes transaction 2.
        let settlingSnapshot: [TestTransactionResult] = settlesAsGrace
            ? [.verified(expiredUpdate, mappedTo: .pro)]
            : []
        let settledTasks = await authority.processTransactionEvent(
            .verified(expiredUpdate, mappedTo: .pro),
            refreshingWith: transactionResults(settlingSnapshot)
        )
        for finishTask in settledTasks {
            await finishTask.value
        }
        #expect(finishCount == 1)
        #expect(authority.has(.pro) == settlesAsGrace)

        // 7. Once settled, a subsequent replay finishes immediately even with reconciliation disabled.
        policy.isEnabled = false
        let replayTasks = await authority.processTransactionEvent(
            .verified(expiredUpdate, mappedTo: .pro),
            refreshingWith: transactionResults([])
        )
        for finishTask in replayTasks {
            await finishTask.value
        }
        #expect(replayTasks.count == 1)
        #expect(finishCount == 2)
    }

    @Test("A distinct past-expiry transaction with the same purchase date does not reuse another transaction's confirmation hold")
    func distinctPastExpiryTransactionWithTiedPurchaseDateFinishesNormally() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: .inProgress,
            shouldLoadCurrentEntitlementsFromStoreKit: { false }
        ))
        let initial = TransactionFixture(
            id: 1,
            productType: .autoRenewable,
            purchaseDate: Date(timeIntervalSince1970: 100)
        )
        authority.resolve(initial, mappedTo: .pro)

        var headFinishCount = 0
        let unsettledHead = TransactionFixture(
            expirationDate: Date.now.addingTimeInterval(-60),
            id: 2,
            onFinish: { headFinishCount += 1 },
            productType: .autoRenewable,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )
        var distinctFinishCount = 0
        let distinctTied = TransactionFixture(
            expirationDate: Date.now.addingTimeInterval(-60),
            id: 3,
            onFinish: { distinctFinishCount += 1 },
            productType: .autoRenewable,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )

        #expect(await authority.processTransactionEvent(
            .verified(unsettledHead, mappedTo: .pro),
            refreshingWith: transactionResults([])
        ).isEmpty)
        #expect(headFinishCount == 0)

        // A different transaction ID with an equal purchaseDate is not a redelivery of transaction 2.
        let distinctTasks = await authority.processTransactionEvent(
            .verified(distinctTied, mappedTo: .pro),
            refreshingWith: transactionResults([])
        )
        for finishTask in distinctTasks {
            await finishTask.value
        }
        #expect(distinctTasks.count == 1)
        #expect(distinctFinishCount == 1)

        // Exact redelivery of transaction 2 still stays unfinished.
        #expect(await authority.processTransactionEvent(
            .verified(unsettledHead, mappedTo: .pro),
            refreshingWith: transactionResults([])
        ).isEmpty)
        #expect(headFinishCount == 0)
    }

    @Test("An already-cancelled start leaves the authority stopped without observing or loading")
    func alreadyCancelledStartLeavesAuthorityStoppedWithoutObservingOrLoading() async {
        let loadProductsCalls = Mutex(0)
        let currentEntitlementsCalls = Mutex(0)
        let statusUpdatesCalls = Mutex(0)
        let transactionUpdatesCalls = Mutex(0)
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { true }),
            store: makeStoreBoundary(
                currentEntitlements: {
                    currentEntitlementsCalls.withLock { $0 += 1 }
                    return AsyncStream { $0.finish() }
                },
                loadProducts: { _ in
                    loadProductsCalls.withLock { $0 += 1 }
                    return []
                },
                statusUpdates: {
                    statusUpdatesCalls.withLock { $0 += 1 }
                    return AsyncStream { $0.finish() }
                },
                transactionUpdates: {
                    transactionUpdatesCalls.withLock { $0 += 1 }
                    return AsyncStream { $0.finish() }
                }
            )
        )

        let task = Task { await authority.start() }
        task.cancel()
        await task.value

        #expect(!authority.isStarted)
        #expect(!authority.isObservingTransactionUpdates)
        #expect(loadProductsCalls.withLock { $0 } == 0)
        #expect(currentEntitlementsCalls.withLock { $0 } == 0)
        #expect(statusUpdatesCalls.withLock { $0 } == 0)
        #expect(transactionUpdatesCalls.withLock { $0 } == 0)
    }

    @Test("Stopping from the startup log skips product and entitlement refreshes and exits observers")
    func stoppingFromStartupLogSkipsRefreshesAndExitsObservers() async throws {
        let box = WeakAuthorityBox()
        let loadProductsCalls = Mutex(0)
        let currentEntitlementsCalls = Mutex(0)
        let transactionIteratorExited = TestSignal()
        let statusIteratorExited = TestSignal()
        let transactionStream = GatedAsyncSequence<@Sendable () -> TestTransactionResult>(
            onIteratorDeinit: { transactionIteratorExited.signal() }
        )
        let statusStream = GatedAsyncSequence<Void>(
            onIteratorDeinit: { statusIteratorExited.signal() }
        )
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(
                shouldLoadCurrentEntitlementsFromStoreKit: { true },
                logDebug: { if $0 == "Observing transaction updates..." { box.authority?.stop() } }
            ),
            store: makeStoreBoundary(
                currentEntitlements: {
                    currentEntitlementsCalls.withLock { $0 += 1 }
                    return AsyncStream { $0.finish() }
                },
                loadProducts: { _ in
                    loadProductsCalls.withLock { $0 += 1 }
                    return []
                },
                statusUpdates: { statusStream },
                transactionUpdates: { transactionStream }
            )
        )
        box.authority = authority
        defer {
            authority.stop()
            transactionStream.finish()
            statusStream.finish()
        }

        await authority.start()

        #expect(!authority.isStarted)
        #expect(!authority.isObservingTransactionUpdates)
        #expect(authority.products.isInProgress)
        #expect(loadProductsCalls.withLock { $0 } == 0)
        #expect(currentEntitlementsCalls.withLock { $0 } == 0)

        transactionStream.finish()
        statusStream.finish()
        try #require(await transactionIteratorExited.wait())
        try #require(await statusIteratorExited.wait())
    }
}

enum SupersedingEventKind: Sendable {
    case grantingPreserve
    case nonGrantingWithdraw
}

@MainActor
private final class DynamicPolicy {
    var isEnabled: Bool

    init(isEnabled: Bool) {
        self.isEnabled = isEnabled
    }
}

@MainActor
private final class WeakAuthorityBox {
    weak var authority: EntitlementAuthority<TestEntitlement>?
}
