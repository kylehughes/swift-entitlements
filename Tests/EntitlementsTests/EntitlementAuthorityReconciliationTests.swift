//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import Foundation
import StoreKit
import Testing

@MainActor
@Suite("Entitlement Authority Reconciliation", .timeLimit(.minutes(1)))
struct EntitlementAuthorityReconciliationTests {
    @Test("Current auto-renewable membership preserves billing grace despite ordinary expiry")
    func currentMembershipGrantsGrace() async {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(configuration: makeConfiguration(recorder: recorder))
        let grace = TransactionFixture(expirationDate: .distantPast, productType: .autoRenewable)

        await authority.processCurrentEntitlements(transactionResults([.verified(grace, mappedTo: .pro)]))

        #expect(authority.has(.pro))
        #expect(recorder.values.map(\.completedEntitlements) == [[.pro]])

        await authority.processCurrentEntitlements(transactionResults([]))

        #expect(!authority.has(.pro))
        #expect(recorder.values.map(\.completedEntitlements) == [[.pro], []])
    }

    @Test("Current revoked, upgraded, expired non-subscription, consumable, and unmapped transactions cannot grant")
    func ineligibleCurrentMembersDoNotGrant() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        await authority.processCurrentEntitlements(transactionResults([
            .verified(TransactionFixture(revocationDate: .now), mappedTo: .pro),
            .verified(TransactionFixture(isUpgraded: true), mappedTo: .pro),
            .verified(TransactionFixture(expirationDate: .distantPast), mappedTo: .pro),
            .verified(TransactionFixture(productType: .consumable), mappedTo: .pro),
            .verified(TransactionFixture(), mappedTo: nil),
        ]))
        #expect(authority.entitlements.completedEntitlements == [])
    }

    @Test("A current pass selects the newest product head even when it cannot grant", arguments: [false, true])
    func currentPassUsesNewestIneligibleHead(reverseOrder: Bool) async {
        let authority = EntitlementAuthority(configuration: makeConfiguration())
        let older = TestTransactionResult.verified(TransactionFixture(id: 1), mappedTo: .pro)
        let newer = TestTransactionResult.verified(
            TransactionFixture(id: 2, purchaseDate: Date(timeIntervalSince1970: 200), revocationDate: .now),
            mappedTo: .pro
        )
        await authority.processCurrentEntitlements(transactionResults(reverseOrder ? [newer, older] : [older, newer]))
        #expect(!authority.has(.pro))
    }

    @Test("Revoking one product retains another product's support without a cache denial", arguments: [false, true])
    func independentProductsRetainAccess(shouldReconcile: Bool) async {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            recorder: recorder,
            shouldLoadCurrentEntitlementsFromStoreKit: { shouldReconcile }
        ))
        let monthly = TransactionFixture(id: 1, productID: "monthly")
        let yearly = TransactionFixture(id: 2, productID: "yearly")
        authority.resolve(monthly, mappedTo: .pro)
        authority.resolve(yearly, mappedTo: .pro)
        var refunded = monthly
        refunded.revocationDate = .now

        await authority.processTransactionEvent(
            .verified(refunded, mappedTo: .pro),
            refreshingWith: transactionResults([.verified(yearly, mappedTo: .pro)])
        )

        #expect(authority.has(.pro))
        #expect(recorder.values.map(\.completedEntitlements) == [[.pro]])
        var lastRefund = yearly
        lastRefund.revocationDate = .now
        await authority.processTransactionEvent(
            .verified(lastRefund, mappedTo: .pro),
            refreshingWith: transactionResults([])
        )
        #expect(!authority.has(.pro))
        #expect(recorder.values.map(\.completedEntitlements) == [[.pro], []])
    }

    @Test("Opaque cache survives observed grants and refunds until an allowed complete pass")
    func opaqueCacheSurvivesUntilReconciliation() async {
        let policy = ReconciliationPolicy()
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: .completed(.success([.pro])),
            recorder: recorder,
            shouldLoadCurrentEntitlementsFromStoreKit: { policy.isEnabled }
        ))
        var transaction = TransactionFixture()
        await authority.processTransactionEvent(
            .verified(transaction, mappedTo: .pro), refreshingWith: transactionResults([])
        )
        transaction.revocationDate = .now
        await authority.processTransactionEvent(
            .verified(transaction, mappedTo: .pro), refreshingWith: transactionResults([])
        )
        #expect(authority.has(.pro))
        #expect(recorder.values.isEmpty)

        policy.isEnabled = true
        await authority.processTransactionEvent(
            .unverified(TransactionFixture(), mappedTo: nil, error: TestFailure()), refreshingWith: transactionResults([])
        )
        #expect(!authority.has(.pro))
        #expect(recorder.values.map(\.completedEntitlements) == [[]])
    }

    @Test("A pass preserves only held unverified entitlements")
    func unverifiedMembershipPreservesHeldAccessOnly() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: .completed(.success([.pro]))
        ))
        await authority.processCurrentEntitlements(transactionResults([
            .unverified(TransactionFixture(), mappedTo: .pro, error: TestFailure()),
            .unverified(TransactionFixture(productID: TestProductIdentifier.lifetime.id), mappedTo: .lifetime, error: TestFailure()),
        ]))
        #expect(authority.entitlements.completedEntitlements == [.pro])
        await authority.processCurrentEntitlements(transactionResults([]))
        #expect(authority.entitlements.completedEntitlements == [])
    }

    @Test("Newer renewal evidence prevents older refunds and grants from changing product support")
    func newerRenewalReplacesOlderSupport() {
        let authority = EntitlementAuthority(configuration: makeConfiguration())
        let old = TransactionFixture(id: 1)
        var renewed = TransactionFixture(id: 2, purchaseDate: Date(timeIntervalSince1970: 200))
        authority.resolve(old, mappedTo: .pro)
        authority.resolve(renewed, mappedTo: .pro)
        var oldRefund = old
        oldRefund.revocationDate = .now
        authority.resolve(oldRefund, mappedTo: .pro)
        #expect(authority.has(.pro))

        renewed.revocationDate = .now
        authority.resolve(renewed, mappedTo: .pro)
        authority.resolve(old, mappedTo: .pro)
        #expect(!authority.has(.pro))

        renewed.revocationDate = nil
        renewed.signedDateOverride = .now.addingTimeInterval(60)
        authority.resolve(renewed, mappedTo: .pro)
        #expect(authority.has(.pro))
    }

    @Test("Tied purchase dates of distinct transactions are settled by current membership, not delivery order")
    func tiedDatesAreSettledByCurrentMembership() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration())
        let granted = TransactionFixture(id: 999)
        authority.resolve(granted, mappedTo: .pro)
        authority.resolve(TransactionFixture(id: 1, revocationDate: .now), mappedTo: .pro)
        #expect(authority.has(.pro))

        await authority.processCurrentEntitlements(transactionResults([
            .verified(TransactionFixture(id: 1, revocationDate: .now), mappedTo: .pro),
        ]))
        #expect(!authority.has(.pro))
    }

    @Test("Repeated renewals replace a product's support rather than leaving historical fallback grants")
    func renewalsDoNotLeaveFallbackSupport() {
        let authority = EntitlementAuthority(configuration: makeConfiguration())
        for id in UInt64(1)...100 {
            authority.resolve(
                TransactionFixture(id: id, purchaseDate: Date(timeIntervalSince1970: Double(id))),
                mappedTo: .pro
            )
        }
        authority.resolve(
            TransactionFixture(id: 100, purchaseDate: Date(timeIntervalSince1970: 100), revocationDate: .now),
            mappedTo: .pro
        )
        #expect(!authority.has(.pro))
    }

    @Test("Past-expiry auto-renewable evidence grants nothing new and preserves existing support")
    func ambiguousExpiryPreservesSupportAndAdvancesHead() {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        let old = TransactionFixture(id: 1)
        let expired = TransactionFixture(
            expirationDate: .distantPast, id: 2, productType: .autoRenewable,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )
        authority.resolve(expired, mappedTo: .pro)
        #expect(authority.entitlements.isInProgress)

        let held = EntitlementAuthority(configuration: makeConfiguration())
        held.resolve(old, mappedTo: .pro)
        held.resolve(expired, mappedTo: .pro)
        var oldRefund = old
        oldRefund.revocationDate = .now
        held.resolve(oldRefund, mappedTo: .pro)
        #expect(held.has(.pro))
    }

    @Test("A scan publishes one complete snapshot and finishes only after committing")
    func completeScanCommitsOnceBeforeFinishing() async {
        let checkpoint = TestSignal()
        let finished = TestSignal()
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: .inProgress,
            recorder: recorder,
            logDebug: { if $0.contains("transaction-checkpoint") { checkpoint.signal() } }
        ))
        var finishSawGrant = false
        let fixture = TransactionFixture(onFinish: {
            finishSawGrant = authority.has(.pro)
            finished.signal()
        })
        let (stream, continuation) = AsyncStream<TestTransactionResult>.makeStream()
        let operation = Task { await authority.processCurrentEntitlements(stream) }
        continuation.yield(.verified(fixture, mappedTo: .pro))
        continuation.yield(.unverified(TransactionFixture(), mappedTo: nil, error: TransactionCheckpoint()))
        #expect(await checkpoint.wait())
        #expect(authority.entitlements.isInProgress)
        #expect(recorder.values.isEmpty)
        #expect(!finishSawGrant)

        continuation.yield(.verified(TransactionFixture(id: 2, productID: "lifetime"), mappedTo: .lifetime))
        continuation.finish()
        let finishTasks = await operation.value
        #expect(finishTasks.count == 2)
        for finishTask in finishTasks {
            await finishTask.value
        }
        #expect(await finished.wait())
        #expect(finishSawGrant)
        #expect(recorder.values.map(\.completedEntitlements) == [[.pro, .lifetime]])
    }

    @Test("Cancelled and superseded scans discard support, cache writes, and finish actions", arguments: [false, true])
    func interruptedScanDoesNotCommit(cancel: Bool) async {
        let checkpoint = TestSignal()
        let recorder = EntitlementStateRecorder()
        var finishCount = 0
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: .inProgress,
            recorder: recorder,
            logDebug: { if $0.contains("transaction-checkpoint") { checkpoint.signal() } }
        ))
        let (stream, continuation) = AsyncStream<TestTransactionResult>.makeStream()
        let operation = Task { await authority.processCurrentEntitlements(stream) }
        continuation.yield(.verified(TransactionFixture(onFinish: { finishCount += 1 }), mappedTo: .pro))
        continuation.yield(.unverified(TransactionFixture(), mappedTo: nil, error: TransactionCheckpoint()))
        #expect(await checkpoint.wait())
        if cancel {
            operation.cancel()
        } else {
            await authority.processCurrentEntitlements(transactionResults([
                .verified(TransactionFixture(id: 2, productID: "lifetime"), mappedTo: .lifetime),
            ]))
        }
        continuation.finish()
        let finishTasks = await operation.value
        #expect(finishTasks.isEmpty)
        for finishTask in finishTasks {
            await finishTask.value
        }
        #expect(finishCount == 0)
        if cancel {
            #expect(authority.entitlements.isInProgress)
            #expect(recorder.values.isEmpty)
        } else {
            #expect(authority.entitlements.completedEntitlements == [.lifetime])
            #expect(recorder.values.map(\.completedEntitlements) == [[.lifetime]])
        }
    }

    @Test("Direct events invalidate scans and publish grants immediately even when scanning is disabled")
    func directEventInvalidatesPass() async {
        let checkpoint = TestSignal()
        let recorder = EntitlementStateRecorder()
        var policyCalls = 0
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            recorder: recorder,
            shouldLoadCurrentEntitlementsFromStoreKit: { policyCalls += 1; return false },
            logDebug: { if $0.contains("transaction-checkpoint") { checkpoint.signal() } }
        ))
        let (stream, continuation) = AsyncStream<TestTransactionResult>.makeStream()
        let operation = Task { await authority.processCurrentEntitlements(stream) }
        continuation.yield(.verified(TransactionFixture(), mappedTo: .pro))
        continuation.yield(.unverified(TransactionFixture(), mappedTo: nil, error: TransactionCheckpoint()))
        #expect(await checkpoint.wait())

        await authority.processTransactionEvent(
            .verified(TransactionFixture(id: 2, productID: "lifetime"), mappedTo: .lifetime),
            refreshingWith: transactionResults([])
        )
        #expect(authority.entitlements.completedEntitlements == [.lifetime])
        #expect(policyCalls == 1)
        continuation.finish()
        let finishTasks = await operation.value
        #expect(finishTasks.isEmpty)
        for finishTask in finishTasks {
            await finishTask.value
        }
        #expect(authority.entitlements.completedEntitlements == [.lifetime])
        #expect(recorder.values.map(\.completedEntitlements) == [[.lifetime]])
    }

    @Test("Negative events retain published access while allowed reconciliation is pending")
    func negativeEventDefersDenial() async {
        let checkpoint = TestSignal()
        let recorder = EntitlementStateRecorder()
        var policyCalls = 0
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            recorder: recorder,
            shouldLoadCurrentEntitlementsFromStoreKit: { policyCalls += 1; return true },
            logDebug: { if $0.contains("transaction-checkpoint") { checkpoint.signal() } }
        ))
        authority.resolve(TransactionFixture(id: 1, productID: "monthly"), mappedTo: .pro)
        authority.resolve(TransactionFixture(id: 2, productID: "yearly"), mappedTo: .pro)
        let (stream, continuation) = AsyncStream<TestTransactionResult>.makeStream()
        let operation = Task {
            await authority.processTransactionEvent(
                .verified(TransactionFixture(id: 1, productID: "monthly", revocationDate: .now), mappedTo: .pro),
                refreshingWith: stream
            )
        }
        continuation.yield(.unverified(TransactionFixture(), mappedTo: nil, error: TransactionCheckpoint()))
        #expect(await checkpoint.wait())
        #expect(authority.has(.pro))
        #expect(recorder.values.map(\.completedEntitlements) == [[.pro]])
        continuation.yield(.verified(TransactionFixture(id: 2, productID: "yearly"), mappedTo: .pro))
        continuation.finish()
        for finishTask in await operation.value {
            await finishTask.value
        }
        #expect(authority.has(.pro))
        #expect(policyCalls == 1)
        #expect(recorder.values.map(\.completedEntitlements) == [[.pro]])
    }

    @Test("Direct valid grants publish before their allowed reconciliation completes")
    func directGrantPublishesBeforeScanCompletes() async {
        let checkpoint = TestSignal()
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: .inProgress,
            recorder: recorder,
            logDebug: { if $0.contains("transaction-checkpoint") { checkpoint.signal() } }
        ))
        let transaction = TransactionFixture()
        let (stream, continuation) = AsyncStream<TestTransactionResult>.makeStream()
        let operation = Task {
            await authority.processTransactionEvent(.verified(transaction, mappedTo: .pro), refreshingWith: stream)
        }
        continuation.yield(.unverified(TransactionFixture(), mappedTo: nil, error: TransactionCheckpoint()))
        #expect(await checkpoint.wait())
        #expect(authority.has(.pro))
        #expect(recorder.values.map(\.completedEntitlements) == [[.pro]])
        continuation.yield(.verified(transaction, mappedTo: .pro))
        continuation.finish()
        for finishTask in await operation.value {
            await finishTask.value
        }
        #expect(recorder.values.map(\.completedEntitlements) == [[.pro]])
    }

    @Test("An expired auto-renewable update never publishes denial before a grace-eligible scan")
    func expiredUpdateDefersToGraceMembership() async {
        let checkpoint = TestSignal()
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            recorder: recorder,
            logDebug: { if $0.contains("transaction-checkpoint") { checkpoint.signal() } }
        ))
        authority.resolve(TransactionFixture(), mappedTo: .pro)
        let grace = TransactionFixture(
            expirationDate: .distantPast, id: 2, productType: .autoRenewable,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )
        let (stream, continuation) = AsyncStream<TestTransactionResult>.makeStream()
        let operation = Task {
            await authority.processTransactionEvent(.verified(grace, mappedTo: .pro), refreshingWith: stream)
        }
        continuation.yield(.unverified(TransactionFixture(), mappedTo: nil, error: TransactionCheckpoint()))
        #expect(await checkpoint.wait())
        #expect(authority.has(.pro))
        #expect(recorder.values.map(\.completedEntitlements) == [[.pro]])
        continuation.yield(.verified(grace, mappedTo: .pro))
        continuation.finish()
        for finishTask in await operation.value {
            await finishTask.value
        }
        #expect(authority.has(.pro))
        #expect(recorder.values.map(\.completedEntitlements) == [[.pro]])
    }

    @Test("A superseded scan exits when another element arrives without processing or finishing it")
    func supersededScanExitsOnLateElementWithoutProcessing() async throws {
        let checkpoint = TestSignal()
        let iteratorExited = TestSignal()
        let recorder = EntitlementStateRecorder()
        var loggedMessages: [String] = []
        var firstFinishCount = 0
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: .inProgress,
            recorder: recorder,
            logDebug: { message in
                loggedMessages.append(message)
                if message.contains("transaction-checkpoint") {
                    checkpoint.signal()
                }
            }
        ))
        let sequence = GatedAsyncSequence<TestTransactionResult>(
            onIteratorDeinit: { Task { @MainActor in iteratorExited.signal() } }
        )
        let superseded = Task { await authority.processCurrentEntitlements(sequence) }
        defer {
            superseded.cancel()
            sequence.finish()
        }

        sequence.yield(.verified(TransactionFixture(id: 1, onFinish: { firstFinishCount += 1 }), mappedTo: .pro))
        sequence.yield(.unverified(TransactionFixture(), mappedTo: nil, error: TransactionCheckpoint()))
        try #require(await checkpoint.wait())

        await authority.processCurrentEntitlements(transactionResults([
            .verified(TransactionFixture(id: 2, productID: TestProductIdentifier.lifetime.id), mappedTo: .lifetime),
        ]))

        // Yielding a late unverified element must terminate the loop before entering `switch result` and before EOF.
        sequence.yield(.unverified(TransactionFixture(), mappedTo: nil, error: LateSupersededError()))

        try #require(await iteratorExited.wait())
        let finishTasks = await superseded.value
        #expect(finishTasks.isEmpty)
        #expect(firstFinishCount == 0)
        #expect(!loggedMessages.contains { $0.contains("late-superseded-error") })
        #expect(authority.entitlements.completedEntitlements == [.lifetime])
        #expect(recorder.values.map(\.completedEntitlements) == [[.lifetime]])
    }

    @Test("A cancelled scan exits when another element arrives and publishes any deferred withdrawal")
    func cancelledScanExitsOnLateElementAndPublishesDeferredWithdrawal() async throws {
        let checkpoint = TestSignal()
        let waitingForNext = TestSignal()
        let iteratorExited = TestSignal()
        var lateFinishCount = 0
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: .inProgress,
            logDebug: { if $0.contains("transaction-checkpoint") { checkpoint.signal() } }
        ))
        let lifetime = TransactionFixture(id: 1, productID: TestProductIdentifier.lifetime.id)
        await authority.processCurrentEntitlements(transactionResults([.verified(lifetime, mappedTo: .lifetime)]))
        var refund = lifetime
        refund.revocationDate = .now

        let sequence = GatedAsyncSequence<TestTransactionResult>(
            onConsumerWaiting: { Task { @MainActor in waitingForNext.signal() } },
            onIteratorDeinit: { Task { @MainActor in iteratorExited.signal() } }
        )
        sequence.yield(.unverified(TransactionFixture(), mappedTo: nil, error: TransactionCheckpoint()))
        let operation = Task {
            await authority.processTransactionEvent(.verified(refund, mappedTo: .lifetime), refreshingWith: sequence)
        }
        defer {
            operation.cancel()
            sequence.finish()
        }

        try #require(await checkpoint.wait())
        try #require(await waitingForNext.wait())
        #expect(authority.has(.lifetime))

        operation.cancel()
        sequence.yield(.verified(TransactionFixture(id: 2, onFinish: { lateFinishCount += 1 }), mappedTo: .pro))

        try #require(await iteratorExited.wait())
        let finishTasks = await operation.value
        for finishTask in finishTasks {
            await finishTask.value
        }

        #expect(!authority.has(.lifetime))
        #expect(!authority.hasPurchased(.lifetime))
        #expect(!authority.has(.pro))
        #expect(lateFinishCount == 0)
    }

    @Test("A lagging snapshot does not restore a refunded transaction with an older or equal signing date", arguments: [false, true])
    func laggingSnapshotDoesNotRestoreRefundedTransaction(sameSignedDate: Bool) async {
        var laggingFinishCount = 0
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        let purchaseDate = Date(timeIntervalSince1970: 100)
        let revocationDate = Date(timeIntervalSince1970: 200)
        let original = TransactionFixture(
            id: 1,
            productID: TestProductIdentifier.lifetime.id,
            purchaseDate: purchaseDate
        )
        var refund = original
        refund.revocationDate = revocationDate
        await authority.processCurrentEntitlements(transactionResults([.verified(original, mappedTo: .lifetime)]))
        await authority.processTransactionEvent(
            .verified(refund, mappedTo: .lifetime),
            refreshingWith: transactionResults([])
        )
        #expect(!authority.has(.lifetime))

        var laggingOriginal = original
        if sameSignedDate {
            laggingOriginal.signedDateOverride = revocationDate
        }
        laggingOriginal.onFinish = { laggingFinishCount += 1 }
        let finishTasks = await authority.processCurrentEntitlements(transactionResults([
            .verified(laggingOriginal, mappedTo: .lifetime),
        ]))
        for finishTask in finishTasks {
            await finishTask.value
        }

        #expect(!authority.has(.lifetime))
        #expect(!authority.hasPurchased(.lifetime))
        #expect(laggingFinishCount == 1)
    }

    @Test("A lagging snapshot does not restore an older purchase after a newer purchase of the same product was refunded")
    func laggingSnapshotDoesNotRestoreOlderPurchaseAfterNewerRefund() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        let older = TransactionFixture(
            id: 1,
            productID: TestProductIdentifier.lifetime.id,
            purchaseDate: Date(timeIntervalSince1970: 100)
        )
        var newer = TransactionFixture(
            id: 2,
            productID: TestProductIdentifier.lifetime.id,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )
        await authority.processCurrentEntitlements(transactionResults([.verified(newer, mappedTo: .lifetime)]))
        newer.revocationDate = Date(timeIntervalSince1970: 300)
        await authority.processTransactionEvent(
            .verified(newer, mappedTo: .lifetime),
            refreshingWith: transactionResults([])
        )

        await authority.processCurrentEntitlements(transactionResults([.verified(older, mappedTo: .lifetime)]))

        #expect(!authority.has(.lifetime))
        #expect(!authority.hasPurchased(.lifetime))
    }

    @Test("A snapshot with a later-signed reversal or newer repurchase restores a refunded product")
    func newerSnapshotEvidenceRestoresRefundedProduct() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        var purchase = TransactionFixture(
            id: 1,
            productID: TestProductIdentifier.lifetime.id,
            purchaseDate: Date(timeIntervalSince1970: 100)
        )
        await authority.processCurrentEntitlements(transactionResults([.verified(purchase, mappedTo: .lifetime)]))
        purchase.revocationDate = Date(timeIntervalSince1970: 200)
        await authority.processTransactionEvent(
            .verified(purchase, mappedTo: .lifetime),
            refreshingWith: transactionResults([])
        )
        #expect(!authority.has(.lifetime))

        var reversal = TransactionFixture(
            id: 1,
            productID: TestProductIdentifier.lifetime.id,
            purchaseDate: Date(timeIntervalSince1970: 100)
        )
        reversal.signedDateOverride = Date(timeIntervalSince1970: 300)
        await authority.processCurrentEntitlements(transactionResults([.verified(reversal, mappedTo: .lifetime)]))
        #expect(authority.has(.lifetime))
        #expect(authority.hasPurchased(.lifetime))

        purchase.revocationDate = Date(timeIntervalSince1970: 400)
        await authority.processTransactionEvent(
            .verified(purchase, mappedTo: .lifetime),
            refreshingWith: transactionResults([])
        )
        #expect(!authority.has(.lifetime))

        let repurchase = TransactionFixture(
            id: 2,
            productID: TestProductIdentifier.lifetime.id,
            purchaseDate: Date(timeIntervalSince1970: 500)
        )
        await authority.processCurrentEntitlements(transactionResults([.verified(repurchase, mappedTo: .lifetime)]))
        #expect(authority.has(.lifetime))
        #expect(authority.hasPurchased(.lifetime))
    }

    @Test("A single snapshot selects the later-signed revision of one transaction regardless of order", arguments: [false, true])
    func singleSnapshotSelectsLaterSignedRevision(reverseOrder: Bool) async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        let older = TestTransactionResult.verified(
            TransactionFixture(id: 1, purchaseDate: Date(timeIntervalSince1970: 100)),
            mappedTo: .pro
        )
        let newerRevoked = TestTransactionResult.verified(
            TransactionFixture(
                id: 1,
                purchaseDate: Date(timeIntervalSince1970: 100),
                revocationDate: Date(timeIntervalSince1970: 200)
            ),
            mappedTo: .pro
        )

        await authority.processCurrentEntitlements(
            transactionResults(reverseOrder ? [newerRevoked, older] : [older, newerRevoked])
        )

        #expect(!authority.has(.pro))
        #expect(!authority.hasPurchased(.monthly))
    }
}

@MainActor
private final class ReconciliationPolicy {
    var isEnabled = false
}

private struct LateSupersededError: Error, CustomStringConvertible {
    var description: String { "late-superseded-error" }
}
