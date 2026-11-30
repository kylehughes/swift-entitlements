//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import Foundation
import StoreKit
import Testing

/// A purchase delivered by `Transaction.updates` can reach the authority before `Transaction.currentEntitlements`
/// includes it, for example while the App Store is returning errors. The reconciliation that the delivery
/// triggers must not erase the product the delivery just granted.
@MainActor
@Suite("Entitlement Authority Stale Reconciliation", .timeLimit(.minutes(1)))
struct EntitlementAuthorityStaleReconciliationTests {
    @Test("A delivered purchase survives a reconciliation snapshot that does not include it yet")
    func deliveredPurchaseSurvivesStaleSnapshot() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))
        let yearly = TransactionFixture(
            expirationDate: .distantFuture,
            id: 1,
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable
        )
        let lifetime = TransactionFixture(
            id: 2,
            productID: TestProductIdentifier.lifetime.id,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )
        await authority.processCurrentEntitlements(transactionResults([.verified(yearly, mappedTo: .pro)]))

        await authority.processTransactionEvent(
            .verified(lifetime, mappedTo: .lifetime),
            refreshingWith: transactionResults([.verified(yearly, mappedTo: .pro)])
        )

        #expect(authority.hasActivePurchase(of:.lifetime))
        #expect(authority.hasActivePurchase(of:.yearly))
        #expect(authority.has(.lifetime))
    }

    @Test("A delivered subscription change still prunes the subscription it supersedes")
    func deliveredSubscriptionChangeStillPrunesSupersededProduct() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))
        let monthly = TransactionFixture(
            expirationDate: .distantFuture,
            id: 1,
            productID: TestProductIdentifier.monthly.id,
            productType: .autoRenewable
        )
        let yearly = TransactionFixture(
            expirationDate: .distantFuture,
            id: 2,
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )
        await authority.processCurrentEntitlements(transactionResults([.verified(monthly, mappedTo: .pro)]))

        await authority.processTransactionEvent(
            .verified(yearly, mappedTo: .pro),
            refreshingWith: transactionResults([.verified(yearly, mappedTo: .pro)])
        )

        #expect(authority.hasActivePurchase(of:.yearly))
        #expect(!authority.hasActivePurchase(of:.monthly))
    }

    @Test("A delivered revocation is not retained by the reconciliation it triggers")
    func deliveredRevocationIsNotRetained() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))
        var lifetime = TransactionFixture(id: 1, productID: TestProductIdentifier.lifetime.id)
        await authority.processCurrentEntitlements(transactionResults([.verified(lifetime, mappedTo: .lifetime)]))
        lifetime.revocationDate = .now

        await authority.processTransactionEvent(.verified(lifetime, mappedTo: .lifetime), refreshingWith: transactionResults([]))

        #expect(!authority.hasActivePurchase(of:.lifetime))
        #expect(!authority.has(.lifetime))
    }

    @Test("A delivered repurchase survives a lagging snapshot containing an older revoked purchase of the same product")
    func deliveredRepurchaseSurvivesLaggingOlderSnapshotRow() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))
        let olderRevoked = TransactionFixture(
            id: 1,
            productID: TestProductIdentifier.lifetime.id,
            purchaseDate: Date(timeIntervalSince1970: 100),
            revocationDate: Date(timeIntervalSince1970: 150)
        )
        let repurchase = TransactionFixture(
            id: 2,
            productID: TestProductIdentifier.lifetime.id,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )

        await authority.processTransactionEvent(
            .verified(repurchase, mappedTo: .lifetime),
            refreshingWith: transactionResults([.verified(olderRevoked, mappedTo: .lifetime)])
        )

        #expect(authority.has(.lifetime))
        #expect(authority.hasActivePurchase(of:.lifetime))
    }

    @Test("A delivered refund reversal survives a lagging snapshot containing the older revoked revision")
    func deliveredRefundReversalSurvivesLaggingRevokedRevision() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))
        let revoked = TransactionFixture(
            id: 1,
            productID: TestProductIdentifier.lifetime.id,
            purchaseDate: Date(timeIntervalSince1970: 100),
            revocationDate: Date(timeIntervalSince1970: 200)
        )
        var reversal = TransactionFixture(
            id: 1,
            productID: TestProductIdentifier.lifetime.id,
            purchaseDate: Date(timeIntervalSince1970: 100)
        )
        reversal.signedDateOverride = Date(timeIntervalSince1970: 300)

        await authority.processTransactionEvent(
            .verified(revoked, mappedTo: .lifetime),
            refreshingWith: transactionResults([])
        )
        #expect(!authority.has(.lifetime))

        await authority.processTransactionEvent(
            .verified(reversal, mappedTo: .lifetime),
            refreshingWith: transactionResults([.verified(revoked, mappedTo: .lifetime)])
        )

        #expect(authority.has(.lifetime))
        #expect(authority.hasActivePurchase(of:.lifetime))
    }

    @Test("A snapshot containing a newer revocation replaces an older delivered purchase")
    func newerSnapshotRevocationReplacesOlderDeliveredPurchase() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))
        let olderPurchase = TransactionFixture(
            id: 1,
            productID: TestProductIdentifier.lifetime.id,
            purchaseDate: Date(timeIntervalSince1970: 100)
        )
        let newerRevoked = TransactionFixture(
            id: 2,
            productID: TestProductIdentifier.lifetime.id,
            purchaseDate: Date(timeIntervalSince1970: 200),
            revocationDate: Date(timeIntervalSince1970: 250)
        )

        await authority.processTransactionEvent(
            .verified(olderPurchase, mappedTo: .lifetime),
            refreshingWith: transactionResults([.verified(newerRevoked, mappedTo: .lifetime)])
        )

        #expect(!authority.has(.lifetime))
        #expect(!authority.hasActivePurchase(of:.lifetime))
    }

    @Test("An older eligible snapshot does not downgrade a settled refund reversal or allow an obsolete refund replay")
    func settledRefundReversalSurvivesOlderEligibleSnapshotAndSubsequentRefundReplay() async {
        let scenario = await makeSettledRefundReversal()
        let cacheWritesAfterReversal = scenario.recorder.values.count
        var originalFinishCount = 0
        var original = scenario.original
        original.onFinish = { originalFinishCount += 1 }
        var obsoleteRefundFinishCount = 0
        var revoked = scenario.revoked
        revoked.onFinish = { obsoleteRefundFinishCount += 1 }

        // A later snapshot returning the older eligible revision (signed at 100s) must not downgrade the settled reversal (signed at 300s).
        for finishTask in await scenario.authority.processCurrentEntitlements(
            transactionResults([.verified(original, mappedTo: .lifetime)])
        ) {
            await finishTask.value
        }
        #expect(scenario.authority.has(.lifetime))
        #expect(scenario.authority.hasActivePurchase(of:.lifetime))
        #expect(scenario.recorder.values.count == cacheWritesAfterReversal)
        #expect(originalFinishCount == 1)

        // Redelivering the obsolete refund (signed at 200s) must be rejected against the preserved reversal (signed at 300s).
        for finishTask in await scenario.authority.processTransactionEvent(
            .verified(revoked, mappedTo: .lifetime),
            refreshingWith: transactionResults([.verified(original, mappedTo: .lifetime)])
        ) {
            await finishTask.value
        }
        #expect(scenario.authority.has(.lifetime))
        #expect(scenario.authority.hasActivePurchase(of:.lifetime))
        #expect(scenario.recorder.values.count == cacheWritesAfterReversal)
        #expect(obsoleteRefundFinishCount == 1)

        // A genuinely newer refund (signed at 400s) still withdraws access and writes the updated cache.
        var newerRefund = scenario.original
        newerRefund.revocationDate = Date(timeIntervalSince1970: 400)
        for finishTask in await scenario.authority.processTransactionEvent(
            .verified(newerRefund, mappedTo: .lifetime),
            refreshingWith: transactionResults([])
        ) {
            await finishTask.value
        }
        #expect(!scenario.authority.has(.lifetime))
        #expect(!scenario.authority.hasActivePurchase(of:.lifetime))
        #expect(scenario.recorder.values.count == cacheWritesAfterReversal + 1)
        #expect(scenario.recorder.values.last == [])
    }

    @Test("Omission still withdraws a settled refund reversal and verified membership still restores it")
    func settledRefundReversalRespondsToOmissionAndVerifiedRestoration() async {
        let scenario = await makeSettledRefundReversal()

        // Omission is distinct from an older eligible member and removes access.
        await scenario.authority.processCurrentEntitlements(transactionResults([]))
        #expect(!scenario.authority.has(.lifetime))
        #expect(!scenario.authority.hasActivePurchase(of:.lifetime))

        // Direct replay of the omitted revision does not restore access, but verified current membership does.
        scenario.authority.resolve(scenario.reversal, mappedTo: .lifetime)
        #expect(!scenario.authority.has(.lifetime))

        await scenario.authority.processCurrentEntitlements(transactionResults([
            .verified(scenario.original, mappedTo: .lifetime),
        ]))
        #expect(scenario.authority.has(.lifetime))
        #expect(scenario.authority.hasActivePurchase(of:.lifetime))
    }

    @Test("A repeated older revoked revision in a later snapshot cannot undo a settled refund reversal")
    func repeatedOlderRevokedRevisionInLaterSnapshotCannotUndoRefundReversal() async {
        let scenario = await makeSettledRefundReversal()
        let cacheWritesAfterReversal = scenario.recorder.values.count
        var staleRevokedFinishCount = 0
        var revoked = scenario.revoked
        revoked.onFinish = { staleRevokedFinishCount += 1 }

        // A second completed refresh carrying the same older revoked revision (signed at 200s) must not undo the reversal (signed at 300s).
        for finishTask in await scenario.authority.processCurrentEntitlements(
            transactionResults([.verified(revoked, mappedTo: .lifetime)])
        ) {
            await finishTask.value
        }
        #expect(scenario.authority.has(.lifetime))
        #expect(scenario.authority.hasActivePurchase(of:.lifetime))
        #expect(scenario.recorder.values.count == cacheWritesAfterReversal)
        #expect(staleRevokedFinishCount == 1)

        // A newer signed refund (signed at 400s) in a snapshot still withdraws access and updates the cache.
        var newerRevoked = scenario.original
        newerRevoked.revocationDate = Date(timeIntervalSince1970: 400)
        for finishTask in await scenario.authority.processCurrentEntitlements(
            transactionResults([.verified(newerRevoked, mappedTo: .lifetime)])
        ) {
            await finishTask.value
        }
        #expect(!scenario.authority.has(.lifetime))
        #expect(!scenario.authority.hasActivePurchase(of:.lifetime))
        #expect(scenario.recorder.values.count == cacheWritesAfterReversal + 1)
        #expect(scenario.recorder.values.last == [])
    }

    private struct SettledRefundReversal {
        let authority: EntitlementAuthority<TestEntitlement>
        let original: TransactionFixture
        let recorder: EntitlementStateRecorder
        let reversal: TransactionFixture
        let revoked: TransactionFixture
    }

    /// Runs a purchase (100s), refund (200s), and verified reversal (300s) whose triggering pass settles against
    /// the lagging 200s refund, leaving the 300s reversal as a settled grant with no pending retention.
    private func makeSettledRefundReversal() async -> SettledRefundReversal {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: nil,
            recorder: recorder
        ))
        let original = TransactionFixture(
            id: 1,
            productID: TestProductIdentifier.lifetime.id,
            purchaseDate: Date(timeIntervalSince1970: 100)
        )
        var revoked = original
        revoked.revocationDate = Date(timeIntervalSince1970: 200)
        var reversal = original
        reversal.signedDateOverride = Date(timeIntervalSince1970: 300)

        for finishTask in await authority.processTransactionEvent(
            .verified(original, mappedTo: .lifetime),
            refreshingWith: transactionResults([.verified(original, mappedTo: .lifetime)])
        ) {
            await finishTask.value
        }
        for finishTask in await authority.processTransactionEvent(
            .verified(revoked, mappedTo: .lifetime),
            refreshingWith: transactionResults([])
        ) {
            await finishTask.value
        }
        #expect(!authority.has(.lifetime))

        for finishTask in await authority.processTransactionEvent(
            .verified(reversal, mappedTo: .lifetime),
            refreshingWith: transactionResults([.verified(revoked, mappedTo: .lifetime)])
        ) {
            await finishTask.value
        }
        #expect(authority.has(.lifetime))
        #expect(authority.hasActivePurchase(of:.lifetime))

        return SettledRefundReversal(
            authority: authority,
            original: original,
            recorder: recorder,
            reversal: reversal,
            revoked: revoked
        )
    }
}
