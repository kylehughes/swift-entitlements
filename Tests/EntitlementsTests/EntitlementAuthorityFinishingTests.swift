//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import EntitlementsUI
import Foundation
import Observation
import StoreKit
import Testing

@MainActor
@Suite("Entitlement Authority Finishing and Guards", .timeLimit(.minutes(1)))
struct EntitlementAuthorityFinishingTests {
    @Test("An already-cancelled refresh does not discard an in-flight refresh")
    func cancelledRefreshDoesNotDiscardInFlightRefresh() async {
        let checkpoint = TestSignal()
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: .inProgress,
            recorder: recorder,
            logDebug: { if $0.contains("transaction-checkpoint") { checkpoint.signal() } }
        ))
        let (stream, continuation) = AsyncStream<TestTransactionResult>.makeStream()
        let inFlight = Task { await authority.processCurrentEntitlements(stream) }
        continuation.yield(.verified(TransactionFixture(), mappedTo: .pro))
        continuation.yield(.unverified(TransactionFixture(), mappedTo: nil, error: TransactionCheckpoint()))
        #expect(await checkpoint.wait())

        let cancelled = Task { await authority.processCurrentEntitlements(transactionResults([])) }
        cancelled.cancel()
        #expect(await cancelled.value.isEmpty)
        continuation.finish()

        #expect(await inFlight.value.count == 1)
        #expect(authority.has(.pro))
        #expect(recorder.values.map(\.completedEntitlements) == [[.pro]])
    }

    @Test("A delivered purchase finishes exactly once, after its access is published")
    func deliveredPurchaseFinishesOnceAfterPublishing() async {
        var finishCount = 0
        var finishSawAccess = false
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        let purchase = TransactionFixture(onFinish: {
            finishCount += 1
            finishSawAccess = authority.has(.pro)
        })

        let finishTasks = await authority.processTransactionEvent(
            .verified(purchase, mappedTo: .pro),
            refreshingWith: transactionResults([.verified(purchase, mappedTo: .pro)])
        )
        for finishTask in finishTasks {
            await finishTask.value
        }

        #expect(finishTasks.count == 1)
        #expect(finishCount == 1)
        #expect(finishSawAccess)
    }

    @Test("A past-expiry subscription update stays unfinished when its reconciliation is cancelled")
    func pastExpiryUpdateStaysUnfinishedWhenReconciliationIsCancelled() async {
        let checkpoint = TestSignal()
        var finishCount = 0
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: .inProgress,
            logDebug: { if $0.contains("transaction-checkpoint") { checkpoint.signal() } }
        ))
        let update = TransactionFixture(
            expirationDate: .now.addingTimeInterval(-60),
            id: 7,
            onFinish: { finishCount += 1 },
            productType: .autoRenewable
        )
        let (stream, continuation) = AsyncStream<TestTransactionResult>.makeStream()
        let operation = Task {
            await authority.processTransactionEvent(.verified(update, mappedTo: .pro), refreshingWith: stream)
        }
        continuation.yield(.verified(update, mappedTo: .pro))
        continuation.yield(.unverified(TransactionFixture(), mappedTo: nil, error: TransactionCheckpoint()))
        #expect(await checkpoint.wait())
        operation.cancel()
        continuation.finish()

        #expect(await operation.value.isEmpty)
        #expect(finishCount == 0)
        #expect(!authority.has(.pro))
    }

    @Test("A past-expiry subscription update stays unfinished when reconciliation cannot verify its product")
    func pastExpiryUpdateStaysUnfinishedWhenItsProductIsUnverified() async {
        var finishCount = 0
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        let update = TransactionFixture(
            expirationDate: .now.addingTimeInterval(-60),
            id: 7,
            onFinish: { finishCount += 1 },
            productType: .autoRenewable
        )

        let finishTasks = await authority.processTransactionEvent(
            .verified(update, mappedTo: .pro),
            refreshingWith: transactionResults([.unverified(update, mappedTo: .pro, error: TestFailure())])
        )

        #expect(finishTasks.isEmpty)
        #expect(finishCount == 0)
    }

    @Test("A lapsed subscription update is finished once a committed reconciliation omits it")
    func lapsedSubscriptionUpdateIsFinishedByCommittedReconciliation() async {
        var finishCount = 0
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        let update = TransactionFixture(
            expirationDate: .now.addingTimeInterval(-60),
            id: 7,
            onFinish: { finishCount += 1 },
            productType: .autoRenewable
        )

        let finishTasks = await authority.processTransactionEvent(
            .verified(update, mappedTo: .pro),
            refreshingWith: transactionResults([])
        )
        for finishTask in finishTasks {
            await finishTask.value
        }

        #expect(finishCount == 1)
        #expect(!authority.has(.pro))
    }

    @Test("A past-expiry subscription update finishes once reconciliation verifies the same transaction")
    func pastExpiryUpdateFinishesAfterConfirmation() async {
        var eventFinishCount = 0
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        let expiration = Date.now.addingTimeInterval(-60)
        let update = TransactionFixture(
            expirationDate: expiration,
            id: 7,
            onFinish: { eventFinishCount += 1 },
            productType: .autoRenewable
        )
        let member = TransactionFixture(expirationDate: expiration, id: 7, productType: .autoRenewable)

        let finishTasks = await authority.processTransactionEvent(
            .verified(update, mappedTo: .pro),
            refreshingWith: transactionResults([.verified(member, mappedTo: .pro)])
        )
        for finishTask in finishTasks {
            await finishTask.value
        }

        #expect(authority.has(.pro))
        #expect(finishTasks.count == 1)
        #expect(eventFinishCount == 1)
    }

    @Test("A past-expiry subscription update is finished when reconciliation settles access through another purchase")
    func pastExpiryUpdateIsFinishedWhenAnotherPurchaseGrants() async {
        var finishCount = 0
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        let update = TransactionFixture(
            expirationDate: .now.addingTimeInterval(-60),
            id: 7,
            onFinish: { finishCount += 1 },
            productType: .autoRenewable
        )
        let other = TransactionFixture(id: 8, productID: TestProductIdentifier.yearly.id)

        let finishTasks = await authority.processTransactionEvent(
            .verified(update, mappedTo: .pro),
            refreshingWith: transactionResults([.verified(other, mappedTo: .pro)])
        )
        for finishTask in finishTasks {
            await finishTask.value
        }

        #expect(authority.has(.pro))
        #expect(!authority.hasPurchased(.monthly))
        #expect(finishCount == 1)
    }

    @Test("A past-expiry subscription update stays unfinished when reconciliation is disabled")
    func pastExpiryUpdateStaysUnfinishedWhenReconciliationIsDisabled() async {
        var finishCount = 0
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            shouldLoadCurrentEntitlementsFromStoreKit: { false }
        ))
        authority.resolve(TransactionFixture(id: 1, productType: .autoRenewable), mappedTo: .pro)
        let expiredUpdate = TransactionFixture(
            expirationDate: .now.addingTimeInterval(-60),
            id: 2,
            onFinish: { finishCount += 1 },
            productType: .autoRenewable,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )

        let finishTasks = await authority.processTransactionEvent(
            .verified(expiredUpdate, mappedTo: .pro),
            refreshingWith: transactionResults([])
        )

        #expect(finishTasks.isEmpty)
        #expect(finishCount == 0)
        #expect(authority.has(.pro))
    }

    @Test("A refund whose reconciliation is cancelled still withdraws access")
    func refundWithCancelledReconciliationWithdrawsAccess() async {
        let checkpoint = TestSignal()
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: .inProgress,
            logDebug: { if $0.contains("transaction-checkpoint") { checkpoint.signal() } }
        ))
        let lifetime = TransactionFixture(productID: TestProductIdentifier.lifetime.id)
        await authority.processCurrentEntitlements(transactionResults([.verified(lifetime, mappedTo: .lifetime)]))
        var refund = lifetime
        refund.revocationDate = .now
        let (stream, continuation) = AsyncStream<TestTransactionResult>.makeStream()
        let operation = Task {
            await authority.processTransactionEvent(.verified(refund, mappedTo: .lifetime), refreshingWith: stream)
        }
        continuation.yield(.unverified(TransactionFixture(), mappedTo: nil, error: TransactionCheckpoint()))
        #expect(await checkpoint.wait())
        #expect(authority.has(.lifetime))

        operation.cancel()
        continuation.finish()
        _ = await operation.value

        #expect(!authority.has(.lifetime))
    }

    @Test("A direct grant is finished even when its reconciliation is superseded")
    func directGrantFinishesWhenReconciliationIsSuperseded() async {
        let checkpoint = TestSignal()
        var finishCount = 0
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: .inProgress,
            logDebug: { if $0.contains("transaction-checkpoint") { checkpoint.signal() } }
        ))
        let purchase = TransactionFixture(onFinish: { finishCount += 1 })
        let (stream, continuation) = AsyncStream<TestTransactionResult>.makeStream()
        let operation = Task {
            await authority.processTransactionEvent(.verified(purchase, mappedTo: .pro), refreshingWith: stream)
        }
        continuation.yield(.unverified(TransactionFixture(), mappedTo: nil, error: TransactionCheckpoint()))
        #expect(await checkpoint.wait())

        await authority.processCurrentEntitlements(transactionResults([.verified(TransactionFixture(), mappedTo: .pro)]))
        continuation.finish()
        let finishTasks = await operation.value
        for finishTask in finishTasks {
            await finishTask.value
        }

        #expect(finishTasks.count == 1)
        #expect(finishCount == 1)
        #expect(authority.has(.pro))
    }

    @Test("An older product load completing last does not replace a newer product state")
    func olderProductLoadDoesNotReplaceNewerState() {
        let authority = EntitlementAuthority<EmptyEntitlement>(configuration: makeEmptyConfiguration())
        let older = authority.beginProductLoad()
        let newer = authority.beginProductLoad()

        authority.applyProductLoad(.failure(TestFailure()), generation: newer)
        authority.applyProductLoad(.success([]), generation: older)

        #expect(authority.products.isFailure)
    }

    @Test("A newer product load that never completes does not block an older load")
    func unfinishedNewerProductLoadDoesNotBlockOlderLoad() {
        let authority = EntitlementAuthority<EmptyEntitlement>(configuration: makeEmptyConfiguration())
        let older = authority.beginProductLoad()
        _ = authority.beginProductLoad()

        authority.applyProductLoad(.success([]), generation: older)

        #expect(authority.products.isSuccess)
    }

    @Test("An observer of access never sees purchase state change without its access")
    func observerNeverSeesMixedAccessSnapshot() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        var observed: (hasAccess: Bool, hasPurchased: Bool)?
        withObservationTracking {
            _ = authority.has(.pro)
        } onChange: {
            MainActor.assumeIsolated {
                observed = (authority.has(.pro), authority.hasPurchased(.yearly))
            }
        }

        await authority.processCurrentEntitlements(transactionResults([
            .verified(TransactionFixture(productID: TestProductIdentifier.yearly.id), mappedTo: .pro),
        ]))

        #expect(observed?.hasAccess == observed?.hasPurchased)
        #expect(authority.has(.pro))
        #expect(authority.hasPurchased(.yearly))
    }

    @Test("Stopping from the startup log leaves no transaction observation running")
    func stoppingFromStartupLogLeavesNoObservation() async {
        let box = AuthorityBox()
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            shouldLoadCurrentEntitlementsFromStoreKit: { false },
            logDebug: { if $0 == "Observing transaction updates..." { box.authority?.stop() } }
        ))
        box.authority = authority

        await authority.start()

        #expect(!authority.isStarted)
        #expect(!authority.isObservingTransactionUpdates)
    }

    @Test("Cancelling a state observation releases its update's captures")
    func cancellingObservationReleasesCaptures() {
        let authority = makeAuthority()
        var owner: ObservationOwner? = ObservationOwner()
        weak let weakOwner = owner
        owner?.observation = authority.observeState { [owner] _ in
            _ = owner
        }

        owner?.observation?.cancel()
        owner = nil

        #expect(weakOwner == nil)
    }

    @Test("Configurations accept a non-renewing subscription cutoff")
    func configurationsAcceptNonRenewingSubscriptionCutoff() {
        let cutoff: @Sendable (Transaction) -> Date? = { $0.purchaseDate.addingTimeInterval(30 * 24 * 60 * 60) }

        _ = EntitlementAuthorityConfiguration<TestEntitlement>(
            loadCachedEntitlements: { .inProgress },
            storeCachedEntitlements: { _ in },
            nonRenewingSubscriptionExpirationDate: cutoff
        )
        _ = EntitlementAuthorityConfiguration<TestEntitlement>.cached(
            loadEntitlements: { nil },
            storeEntitlements: { _ in },
            nonRenewingSubscriptionExpirationDate: cutoff
        )
    }
}

@MainActor
private final class AuthorityBox {
    weak var authority: EntitlementAuthority<TestEntitlement>?
}

@MainActor
private final class ObservationOwner {
    var observation: EntitlementAuthorityObservation<TestEntitlement>?
}
