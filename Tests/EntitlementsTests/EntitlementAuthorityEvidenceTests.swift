//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import Foundation
import StoreKit
import Synchronization
import Testing

@MainActor
@Suite("Entitlement Authority Evidence", .timeLimit(.minutes(1)))
struct EntitlementAuthorityEvidenceTests {
    @Test("A delayed original purchase does not restore refunded access", arguments: [false, true])
    func delayedOriginalPurchaseDoesNotRestoreRefundedAccess(withInterveningScan: Bool) async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))
        let original = TransactionFixture(id: 1, productID: TestProductIdentifier.lifetime.id)
        var refund = original
        refund.revocationDate = .now
        await authority.processTransactionEvent(
            .verified(original, mappedTo: .lifetime),
            refreshingWith: transactionResults([.verified(original, mappedTo: .lifetime)])
        )
        await authority.processTransactionEvent(.verified(refund, mappedTo: .lifetime), refreshingWith: transactionResults([]))
        if withInterveningScan {
            await authority.processCurrentEntitlements(transactionResults([]))
        }

        await authority.processTransactionEvent(.verified(original, mappedTo: .lifetime), refreshingWith: transactionResults([]))
        #expect(!authority.has(.lifetime))

        await authority.processCurrentEntitlements(transactionResults([]))
        #expect(!authority.has(.lifetime))
        #expect(!authority.hasActivePurchase(of:.lifetime))
    }

    @Test("A delayed original purchase does not restore refunded access without reconciliation")
    func delayedOriginalPurchaseDoesNotRestoreRefundedAccessWithoutReconciliation() {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            recorder: recorder,
            shouldLoadCurrentEntitlementsFromStoreKit: { false }
        ))
        let original = TransactionFixture(id: 1, productID: TestProductIdentifier.lifetime.id)
        var refund = original
        refund.revocationDate = .now
        authority.resolve(original, mappedTo: .lifetime)
        authority.resolve(refund, mappedTo: .lifetime)

        authority.resolve(original, mappedTo: .lifetime)

        #expect(!authority.has(.lifetime))
        #expect(recorder.values.last == [])
    }

    @Test("A refund reversal signed after the refund restores access")
    func laterSignedRefundReversalRestoresAccess() {
        let authority = EntitlementAuthority(configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }))
        let original = TransactionFixture(id: 1, productID: TestProductIdentifier.lifetime.id)
        var refund = original
        refund.revocationDate = .now
        var reversal = original
        reversal.signedDateOverride = .now.addingTimeInterval(60)
        authority.resolve(original, mappedTo: .lifetime)
        authority.resolve(refund, mappedTo: .lifetime)
        #expect(!authority.has(.lifetime))

        authority.resolve(reversal, mappedTo: .lifetime)

        #expect(authority.has(.lifetime))
        #expect(authority.hasActivePurchase(of:.lifetime))
    }

    @Test("A repurchase after a refund grants access")
    func repurchaseAfterRefundGrantsAccess() {
        let authority = EntitlementAuthority(configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }))
        let original = TransactionFixture(id: 1, productID: TestProductIdentifier.lifetime.id)
        var refund = original
        refund.revocationDate = .now
        authority.resolve(original, mappedTo: .lifetime)
        authority.resolve(refund, mappedTo: .lifetime)

        authority.resolve(
            TransactionFixture(
                id: 2,
                productID: TestProductIdentifier.lifetime.id,
                purchaseDate: .now.addingTimeInterval(60)
            ),
            mappedTo: .lifetime
        )

        #expect(authority.has(.lifetime))
    }

    @Test("A purchase omitted by a reconciliation rejects direct replays but returns as a current member")
    func omittedPurchaseReturnsOnlyAsCurrentMember() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))
        let lifetime = TransactionFixture(id: 1, productID: TestProductIdentifier.lifetime.id)
        await authority.processCurrentEntitlements(transactionResults([.verified(lifetime, mappedTo: .lifetime)]))
        await authority.processCurrentEntitlements(transactionResults([]))
        #expect(!authority.has(.lifetime))

        authority.resolve(lifetime, mappedTo: .lifetime)
        #expect(!authority.has(.lifetime))

        await authority.processCurrentEntitlements(transactionResults([.verified(lifetime, mappedTo: .lifetime)]))
        #expect(authority.has(.lifetime))
        #expect(authority.hasActivePurchase(of:.lifetime))
    }

    @Test("Overlapping deliveries both survive the reconciliation that wins until a later refresh prunes them")
    func overlappingDeliveriesSurviveWinningReconciliation() async {
        let checkpoint = TestSignal()
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: nil,
            logDebug: { if $0.contains("transaction-checkpoint") { checkpoint.signal() } }
        ))
        let lifetime = TransactionFixture(id: 1, productID: TestProductIdentifier.lifetime.id)
        let yearly = TransactionFixture(
            expirationDate: .distantFuture,
            id: 2,
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )
        let (stream, continuation) = AsyncStream<TestTransactionResult>.makeStream()
        let first = Task {
            await authority.processTransactionEvent(.verified(lifetime, mappedTo: .lifetime), refreshingWith: stream)
        }
        continuation.yield(.unverified(TransactionFixture(), mappedTo: nil, error: TransactionCheckpoint()))
        #expect(await checkpoint.wait())

        await authority.processTransactionEvent(.verified(yearly, mappedTo: .pro), refreshingWith: transactionResults([]))
        continuation.finish()
        _ = await first.value

        #expect(authority.has(.lifetime))
        #expect(authority.has(.pro))
        #expect(authority.hasActivePurchase(of:.lifetime))
        #expect(authority.hasActivePurchase(of:.yearly))

        await authority.processCurrentEntitlements(transactionResults([]))
        #expect(!authority.has(.lifetime))
        #expect(!authority.has(.pro))
    }

    @Test("A purchase left unverified by a later reconciliation stays attributed and can still be refunded")
    func unverifiedPurchaseKeepsProvenance() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: nil,
            shouldLoadCurrentEntitlementsFromStoreKit: { false }
        ))
        let yearly = TransactionFixture(id: 1, productID: TestProductIdentifier.yearly.id)
        await authority.processCurrentEntitlements(transactionResults([.verified(yearly, mappedTo: .pro)]))
        await authority.processCurrentEntitlements(transactionResults([
            .unverified(yearly, mappedTo: .pro, error: TestFailure()),
        ]))
        #expect(authority.has(.pro))
        #expect(authority.hasActivePurchase(of:.yearly))

        var refund = yearly
        refund.revocationDate = .now
        await authority.processTransactionEvent(.verified(refund, mappedTo: .pro), refreshingWith: transactionResults([]))

        #expect(!authority.has(.pro))
        #expect(!authority.hasActivePurchase(of:.yearly))
    }

    @Test("An unverified purchase of one product does not keep an omitted purchase of another product")
    func unverifiedPurchaseDoesNotKeepOmittedOtherProduct() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))
        await authority.processCurrentEntitlements(transactionResults([
            .verified(TransactionFixture(id: 1, productID: TestProductIdentifier.monthly.id), mappedTo: .pro),
        ]))

        await authority.processCurrentEntitlements(transactionResults([
            .unverified(TransactionFixture(id: 2, productID: TestProductIdentifier.yearly.id), mappedTo: .pro, error: TestFailure()),
        ]))

        #expect(!authority.has(.pro))
        #expect(!authority.hasActivePurchase(of:.monthly))
    }

    @Test("Attributing cached access to a purchase records the purchase without rewriting the cache")
    func attributingCachedAccessDoesNotRewriteCache() async {
        let recorder = EntitlementStateRecorder()
        let authority = makeAuthority(holding: [.pro], recorder: recorder)

        await authority.processCurrentEntitlements(transactionResults([
            .verified(TransactionFixture(productID: TestProductIdentifier.yearly.id), mappedTo: .pro),
        ]))

        #expect(authority.hasActivePurchase(of:.yearly))
        #expect(recorder.values.isEmpty)
    }

    @Test("An assigned purchase grants its entitlement but is not reported as the person's purchase")
    func assignedPurchaseGrantsWithoutBeingPurchased() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))

        await authority.processCurrentEntitlements(transactionResults([
            .verified(
                TransactionFixture(ownershipType: .assigned, productID: TestProductIdentifier.lifetime.id),
                mappedTo: .lifetime
            ),
        ]))

        #expect(authority.has(.lifetime))
        #expect(!authority.hasActivePurchase(of:.lifetime))
    }

    @Test("Assigned and personal purchases of one product are tracked independently")
    func assignedAndPersonalPurchasesAreIndependent() {
        let authority = EntitlementAuthority(configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }))
        var personal = TransactionFixture(id: 1, productID: TestProductIdentifier.lifetime.id)
        var assigned = TransactionFixture(
            id: 2,
            ownershipType: .assigned,
            productID: TestProductIdentifier.lifetime.id,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )
        authority.resolve(personal, mappedTo: .lifetime)
        authority.resolve(assigned, mappedTo: .lifetime)

        assigned.revocationDate = .now
        authority.resolve(assigned, mappedTo: .lifetime)
        #expect(authority.has(.lifetime))
        #expect(authority.hasActivePurchase(of:.lifetime))

        personal.revocationDate = .now
        authority.resolve(personal, mappedTo: .lifetime)
        #expect(!authority.has(.lifetime))
        #expect(!authority.hasActivePurchase(of:.lifetime))
    }

    @Test("A non-renewing subscription without an app-supplied cutoff grants nothing and stays unfinished")
    func nonRenewingSubscriptionWithoutCutoffIsUndeliverable() async {
        var messages: [String] = []
        var finishCount = 0
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: nil,
            logDebug: { messages.append($0) }
        ))
        let pass = TransactionFixture(onFinish: { finishCount += 1 }, productType: .nonRenewable)

        let finishTasks = await authority.processTransactionEvent(
            .verified(pass, mappedTo: .pro),
            refreshingWith: transactionResults([.verified(pass, mappedTo: .pro)])
        )

        #expect(finishTasks.isEmpty)
        #expect(finishCount == 0)
        #expect(!authority.has(.pro))
        #expect(messages.contains { $0.contains("without an app-supplied expiration date") })
    }

    @Test("An undeliverable non-renewing subscription stays unfinished even when newer support exists for the product")
    func undeliverableNonRenewingSubscriptionStaysUnfinishedAlongsideNewerSupport() async {
        var finishCount = 0
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            shouldLoadCurrentEntitlementsFromStoreKit: { false }
        ))
        let activePass = TransactionFixture(
            expirationDate: .now.addingTimeInterval(3600),
            id: 2,
            productType: .nonRenewable,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )
        let missingCutoffPass = TransactionFixture(
            id: 1,
            onFinish: { finishCount += 1 },
            productType: .nonRenewable,
            purchaseDate: Date(timeIntervalSince1970: 100)
        )
        authority.resolve(activePass, mappedTo: .pro)

        let finishTasks = await authority.processTransactionEvent(
            .verified(missingCutoffPass, mappedTo: .pro),
            refreshingWith: transactionResults([])
        )

        #expect(finishTasks.isEmpty)
        #expect(finishCount == 0)
        #expect(authority.has(.pro))
        #expect(authority.hasActivePurchase(of:.monthly))
    }

    @Test("A non-renewing subscription grants access until its app-supplied cutoff")
    func nonRenewingSubscriptionGrantsUntilCutoff() {
        let authority = EntitlementAuthority(configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }))

        authority.resolve(
            TransactionFixture(expirationDate: .now.addingTimeInterval(3600), productType: .nonRenewable),
            mappedTo: .pro
        )

        #expect(authority.has(.pro))
        #expect(authority.hasActivePurchase(of:.monthly))
    }

    @Test("A non-renewing subscription delivered after its cutoff is withdrawn and finished")
    func nonRenewingSubscriptionPastCutoffIsFinished() async {
        var finishCount = 0
        let authority = EntitlementAuthority(configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }))

        let finishTasks = await authority.processTransactionEvent(
            .verified(
                TransactionFixture(
                    expirationDate: .now.addingTimeInterval(-60),
                    onFinish: { finishCount += 1 },
                    productType: .nonRenewable
                ),
                mappedTo: .pro
            ),
            refreshingWith: transactionResults([])
        )
        for finishTask in finishTasks {
            await finishTask.value
        }

        #expect(!authority.has(.pro))
        #expect(finishCount == 1)
    }

    @Test("A reconciliation after a non-renewing subscription's cutoff withdraws it")
    func reconciliationAfterCutoffWithdrawsNonRenewingSubscription() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))
        var pass = TransactionFixture(expirationDate: .now.addingTimeInterval(3600), productType: .nonRenewable)
        await authority.processCurrentEntitlements(transactionResults([.verified(pass, mappedTo: .pro)]))
        #expect(authority.has(.pro))

        pass.expirationDate = .now.addingTimeInterval(-60)
        let finishTasks = await authority.processCurrentEntitlements(transactionResults([.verified(pass, mappedTo: .pro)]))

        #expect(!authority.has(.pro))
        #expect(finishTasks.count == 1)
    }

    @Test("A non-renewing subscription stops granting once its cutoff passes, at the next publication")
    func nonRenewingSubscriptionLapsesAtNextPublication() async {
        let start = Date(timeIntervalSince1970: 1_000)
        let cutoff = start.addingTimeInterval(60)
        let clock = Mutex(start)
        let store = EntitlementAuthority<TestEntitlement>.StoreBoundary(
            currentEntitlements: { AsyncStream { $0.finish() } },
            loadProducts: { _ in [] },
            now: { clock.withLock { $0 } },
            statusUpdates: { AsyncStream { $0.finish() } },
            transactionUpdates: { AsyncStream { $0.finish() } }
        )
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }),
            store: store
        )
        let pass = TransactionFixture(
            expirationDate: cutoff,
            productType: .nonRenewable,
            purchaseDate: start
        )
        authority.resolve(pass, mappedTo: .pro)
        #expect(authority.has(.pro))
        #expect(authority.hasActivePurchase(of:.monthly))

        // Advancing the injected clock to the cutoff lapses access deterministically on the next publication.
        clock.withLock { $0 = cutoff }
        authority.resolve(
            TransactionFixture(id: 2, productID: TestProductIdentifier.lifetime.id, purchaseDate: cutoff),
            mappedTo: .lifetime
        )

        #expect(!authority.has(.pro))
        #expect(!authority.hasActivePurchase(of:.monthly))
        #expect(authority.has(.lifetime))

        // Reconciliation uses the same injected clock and treats the elapsed cutoff as withdrawn.
        await authority.processCurrentEntitlements(transactionResults([.verified(pass, mappedTo: .pro)]))
        #expect(!authority.has(.pro))
        #expect(!authority.hasActivePurchase(of:.monthly))
    }

    @Test("A refunded renewal does not block a later renewal that is in billing grace")
    func refundedRenewalDoesNotBlockLaterRenewalInGrace() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))
        let refundedRenewal = TransactionFixture(
            expirationDate: .now.addingTimeInterval(-7200),
            id: 1,
            productType: .autoRenewable,
            revocationDate: .now
        )
        let renewalInGrace = TransactionFixture(
            expirationDate: .now.addingTimeInterval(-60),
            id: 2,
            productType: .autoRenewable,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )
        authority.resolve(refundedRenewal, mappedTo: .pro)
        authority.resolve(renewalInGrace, mappedTo: .pro)

        await authority.processCurrentEntitlements(transactionResults([.verified(renewalInGrace, mappedTo: .pro)]))

        #expect(authority.has(.pro))
        #expect(authority.hasActivePurchase(of:.monthly))
    }

    @Test("A billing grace period ending in reconciliation withdraws access")
    func billingGraceEndingWithdrawsAccess() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))
        let lapsed = TransactionFixture(
            expirationDate: .now.addingTimeInterval(-60),
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable
        )
        await authority.processCurrentEntitlements(transactionResults([.verified(lapsed, mappedTo: .pro)]))
        #expect(authority.has(.pro))

        await authority.processCurrentEntitlements(transactionResults([]))

        #expect(!authority.has(.pro))
    }
}
