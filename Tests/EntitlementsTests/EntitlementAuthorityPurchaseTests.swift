//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import Foundation
import Observation
import StoreKit
import Testing

@MainActor
@Suite("Entitlement Authority Purchases", .timeLimit(.minutes(1)))
struct EntitlementAuthorityPurchaseTests {
    @Test("A granting purchase is reported for its product only")
    func grantingPurchaseIsReportedForItsProduct() {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))

        authority.resolve(TransactionFixture(productID: TestProductIdentifier.yearly.id), mappedTo: .pro)

        #expect(authority.hasActivePurchase(of: .yearly))
        #expect(!authority.hasActivePurchase(of: .monthly))
        #expect(!authority.hasActivePurchase(of: .lifetime))
    }

    @Test("Revoking one of two products keeps the entitlement and drops only that purchase", arguments: [false, true])
    func revokingOneOfTwoProductsDropsOnlyThatPurchase(shouldReconcile: Bool) async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            shouldLoadCurrentEntitlementsFromStoreKit: { shouldReconcile }
        ))
        let monthly = TransactionFixture(id: 1, productID: TestProductIdentifier.monthly.id)
        let yearly = TransactionFixture(id: 2, productID: TestProductIdentifier.yearly.id)
        authority.resolve(monthly, mappedTo: .pro)
        authority.resolve(yearly, mappedTo: .pro)
        var refunded = monthly
        refunded.revocationDate = .now

        await authority.processTransactionEvent(
            .verified(refunded, mappedTo: .pro),
            refreshingWith: transactionResults([.verified(yearly, mappedTo: .pro)])
        )

        #expect(authority.has(.pro))
        #expect(!authority.hasActivePurchase(of: .monthly))
        #expect(authority.hasActivePurchase(of: .yearly))
    }

    @Test("A family-shared purchase grants access but is not reported as the person's own")
    func familySharedPurchaseIsNotReported() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))
        let shared = TransactionFixture(ownershipType: .familyShared, productID: TestProductIdentifier.yearly.id)

        await authority.processCurrentEntitlements(transactionResults([.verified(shared, mappedTo: .pro)]))

        #expect(authority.has(.pro))
        #expect(!authority.hasActivePurchase(of: .yearly))
    }

    @Test("A personal purchase is reported alongside a newer family-shared purchase of the same product")
    func ownPurchaseIsReportedAlongsideFamilySharedPurchase() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))
        let own = TransactionFixture(id: 1, productID: TestProductIdentifier.yearly.id)
        let shared = TransactionFixture(
            id: 2,
            ownershipType: .familyShared,
            productID: TestProductIdentifier.yearly.id,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )

        await authority.processCurrentEntitlements(transactionResults([
            .verified(own, mappedTo: .pro),
            .verified(shared, mappedTo: .pro),
        ]))

        #expect(authority.hasActivePurchase(of: .yearly))
    }

    @Test("Losing a family-shared purchase keeps access from the person's own purchase of the same product")
    func losingFamilySharedPurchaseKeepsOwnPurchase() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            shouldLoadCurrentEntitlementsFromStoreKit: { false }
        ))
        let own = TransactionFixture(id: 1, productID: TestProductIdentifier.lifetime.id)
        var shared = TransactionFixture(
            id: 2,
            ownershipType: .familyShared,
            productID: TestProductIdentifier.lifetime.id,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )
        authority.resolve(own, mappedTo: .lifetime)
        authority.resolve(shared, mappedTo: .lifetime)
        shared.revocationDate = .now

        await authority.processTransactionEvent(.verified(shared, mappedTo: .lifetime), refreshingWith: transactionResults([]))

        #expect(authority.has(.lifetime))
        #expect(authority.hasActivePurchase(of: .lifetime))
    }

    @Test("A current-entitlements pass replaces the reported purchases")
    func currentEntitlementsPassReplacesPurchases() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))
        let lifetime = TransactionFixture(id: 1, productID: TestProductIdentifier.lifetime.id)
        let yearly = TransactionFixture(
            id: 2,
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable
        )

        await authority.processCurrentEntitlements(transactionResults([
            .verified(lifetime, mappedTo: .lifetime),
            .verified(yearly, mappedTo: .pro),
        ]))

        #expect(authority.hasActivePurchase(of: .lifetime))
        #expect(authority.hasActivePurchase(of: .yearly))

        await authority.processCurrentEntitlements(transactionResults([.verified(lifetime, mappedTo: .lifetime)]))

        #expect(authority.hasActivePurchase(of: .lifetime))
        #expect(!authority.hasActivePurchase(of: .yearly))
    }

    @Test("Ineligible current members are not reported as purchases")
    func ineligibleCurrentMembersAreNotPurchases() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))

        await authority.processCurrentEntitlements(transactionResults([
            .verified(TransactionFixture(id: 1, productID: TestProductIdentifier.monthly.id, revocationDate: .now), mappedTo: .pro),
            .verified(TransactionFixture(id: 2, isUpgraded: true, productID: TestProductIdentifier.yearly.id), mappedTo: .pro),
            .verified(TransactionFixture(expirationDate: .distantPast, id: 3, productID: TestProductIdentifier.lifetime.id), mappedTo: .lifetime),
        ]))

        for product in TestProductIdentifier.allCases {
            #expect(!authority.hasActivePurchase(of: product))
        }
    }

    @Test("Cached access reports no purchases until reconciliation")
    func cachedAccessReportsNoPurchases() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: [.pro]
        ))

        #expect(authority.has(.pro))
        for product in TestProductIdentifier.allCases {
            #expect(!authority.hasActivePurchase(of: product))
        }

        await authority.processCurrentEntitlements(transactionResults([
            .verified(TransactionFixture(productID: TestProductIdentifier.yearly.id), mappedTo: .pro),
        ]))

        #expect(authority.hasActivePurchase(of: .yearly))
    }

    @Test("Buying a second product for a held entitlement notifies purchase observers")
    func secondProductForHeldEntitlementNotifiesObservers() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: nil))
        authority.resolve(TransactionFixture(id: 1, productID: TestProductIdentifier.yearly.id), mappedTo: .pro)
        let probe = SplitObservationProbe()
        probe.track(on: authority, product: .monthly)

        authority.resolve(TransactionFixture(id: 2, productID: TestProductIdentifier.monthly.id), mappedTo: .pro)

        #expect(probe.counts == (entitlement: 0, purchase: 1, dual: 1))
        #expect(authority.hasActivePurchase(of: .monthly))
        #expect(authority.entitlements.value == [.pro])
    }

    @Test("Confirming cached access via attribution-only update skips entitlement observers and cache writes", arguments: [false, true])
    func attributionOnlyConfirmationSkipsEntitlementObservers(viaReconciliation: Bool) async {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: [.pro],
            recorder: recorder
        ))
        let probe = SplitObservationProbe()
        probe.track(on: authority)

        let yearly = TransactionFixture(id: 1, productID: TestProductIdentifier.yearly.id)
        if viaReconciliation {
            await authority.processCurrentEntitlements(transactionResults([.verified(yearly, mappedTo: .pro)]))
        } else {
            authority.resolve(yearly, mappedTo: .pro)
        }

        let preChange = AccessSnapshot(hasAccess: true, hasPurchased: false)
        #expect(probe.counts == (entitlement: 0, purchase: 1, dual: 1))
        #expect(probe.entitlement.preChangeSnapshot == nil)
        #expect(probe.purchase.preChangeSnapshot == preChange)
        #expect(probe.dual.preChangeSnapshot == preChange)
        #expect(authority.has(.pro))
        #expect(authority.hasActivePurchase(of: .yearly))
        #expect(recorder.values.isEmpty)
    }

    @Test("Entitlement-only transitions notify entitlement and dual observers without notifying purchase observers")
    func entitlementOnlyTransitionsSkipPurchaseObservers() async {
        let inProgressRecorder = EntitlementStateRecorder()
        let inProgressAuthority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: nil,
            recorder: inProgressRecorder
        ))
        let inProgressProbe = SplitObservationProbe()
        inProgressProbe.track(on: inProgressAuthority)
        await inProgressAuthority.processCurrentEntitlements(transactionResults([]))
        #expect(inProgressProbe.counts == (entitlement: 1, purchase: 0, dual: 1))
        #expect(inProgressRecorder.values == [[]])

        let sharedRecorder = EntitlementStateRecorder()
        let sharedAuthority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: [],
            recorder: sharedRecorder,
            shouldLoadCurrentEntitlementsFromStoreKit: { false }
        ))
        var shared = TransactionFixture(id: 1, ownershipType: .familyShared, productID: TestProductIdentifier.yearly.id)
        let grantProbe = SplitObservationProbe()
        grantProbe.track(on: sharedAuthority)
        sharedAuthority.resolve(shared, mappedTo: .pro)
        #expect(grantProbe.counts == (entitlement: 1, purchase: 0, dual: 1))
        #expect(sharedAuthority.has(.pro))
        #expect(!sharedAuthority.hasActivePurchase(of: .yearly))

        shared.revocationDate = .now
        let revokeProbe = SplitObservationProbe()
        revokeProbe.track(on: sharedAuthority)
        await sharedAuthority.processTransactionEvent(.verified(shared, mappedTo: .pro), refreshingWith: transactionResults([]))
        #expect(revokeProbe.counts == (entitlement: 1, purchase: 0, dual: 1))
        #expect(!sharedAuthority.has(.pro))
        #expect(!sharedAuthority.hasActivePurchase(of: .yearly))
        #expect(sharedRecorder.values == [[.pro], []])
    }

    @Test("Simultaneous entitlement and purchase changes fire dual observers once with coherent snapshots before cache writes")
    func simultaneousChangesPreserveCoherentSnapshotsSingleDualNotificationAndCacheTiming() async {
        let context = PurchaseCacheTimingContext()
        let configuration = EntitlementAuthority<TestEntitlement>.Configuration.cached(
            loadEntitlements: { nil },
            storeEntitlements: { _ in
                context.events.append("store-cache")
                if let authority = context.authority {
                    context.cacheSnapshot = AccessSnapshot(
                        hasAccess: authority.has(.pro),
                        hasPurchased: authority.hasActivePurchase(of: .yearly)
                    )
                }
            },
            shouldLoadCurrentEntitlementsFromStoreKit: { false },
            logDebug: { _ in },
            syncPurchasesWithAppStore: {}
        )
        let authority = EntitlementAuthority(configuration: configuration)
        context.authority = authority

        let grantProbe = SplitObservationProbe()
        grantProbe.track(on: authority) { context.events.append($0.rawValue) }

        let yearly = TransactionFixture(id: 1, productID: TestProductIdentifier.yearly.id)
        authority.resolve(yearly, mappedTo: .pro)

        let preGrant = AccessSnapshot(hasAccess: false, hasPurchased: false)
        let postGrant = AccessSnapshot(hasAccess: true, hasPurchased: true)
        #expect(grantProbe.counts == (entitlement: 1, purchase: 1, dual: 1))
        #expect(grantProbe.entitlement.preChangeSnapshot == preGrant)
        #expect(grantProbe.purchase.preChangeSnapshot == preGrant)
        #expect(grantProbe.dual.preChangeSnapshot == preGrant)
        #expect(context.cacheSnapshot == postGrant)
        #expect(context.events.last == "store-cache")
        #expect(context.events.count == 4)

        context.events.removeAll()
        context.cacheSnapshot = nil

        let revokeProbe = SplitObservationProbe()
        revokeProbe.track(on: authority) { context.events.append($0.rawValue) }

        var revoked = yearly
        revoked.revocationDate = .now
        await authority.processTransactionEvent(.verified(revoked, mappedTo: .pro), refreshingWith: transactionResults([]))

        #expect(revokeProbe.counts == (entitlement: 1, purchase: 1, dual: 1))
        #expect(revokeProbe.entitlement.preChangeSnapshot == postGrant)
        #expect(revokeProbe.purchase.preChangeSnapshot == postGrant)
        #expect(revokeProbe.dual.preChangeSnapshot == postGrant)
        #expect(context.cacheSnapshot == preGrant)
        #expect(context.events.last == "store-cache")
        #expect(context.events.count == 4)
    }

    @Test("No-op publishes suppress all observers and cache writes")
    func noOpPublishesSuppressAllObserversAndCacheWrites() async {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: nil,
            recorder: recorder
        ))
        let yearly = TransactionFixture(id: 1, productID: TestProductIdentifier.yearly.id)
        authority.resolve(yearly, mappedTo: .pro)
        let writesAfterGrant = recorder.values.count

        let probe = SplitObservationProbe()
        probe.track(on: authority)
        await authority.processCurrentEntitlements(transactionResults([.verified(yearly, mappedTo: .pro)]))
        authority.resolve(yearly, mappedTo: .pro)

        #expect(probe.counts == (entitlement: 0, purchase: 0, dual: 0))
        #expect(recorder.values.count == writesAfterGrant)
    }

    @Test("Cancelled reconciliation notifies no observers, while a cancelled deferred withdrawal publishes coherently")
    func cancelledReconciliationAndCancelledDeferredWithdrawalNotificationContracts() async throws {
        let checkpoint = TestSignal()
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: nil,
            recorder: recorder,
            logDebug: { if $0.contains("transaction-checkpoint") { checkpoint.signal() } }
        ))
        let (stream, continuation) = AsyncStream<TestTransactionResult>.makeStream()
        let cancelledProbe = SplitObservationProbe()
        cancelledProbe.track(on: authority)
        let pass = Task { await authority.processCurrentEntitlements(stream) }
        defer {
            pass.cancel()
            continuation.finish()
        }
        continuation.yield(.verified(TransactionFixture(id: 1, productID: TestProductIdentifier.yearly.id), mappedTo: .pro))
        continuation.yield(.unverified(TransactionFixture(), mappedTo: nil, error: TransactionCheckpoint()))
        try #require(await checkpoint.wait())
        pass.cancel()
        continuation.finish()
        _ = await pass.value

        #expect(cancelledProbe.counts == (entitlement: 0, purchase: 0, dual: 0))
        #expect(recorder.values.isEmpty)

        let withdrawCheckpoint = TestSignal()
        let withdrawRecorder = EntitlementStateRecorder()
        let withdrawAuthority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: nil,
            recorder: withdrawRecorder,
            logDebug: { if $0.contains("transaction-checkpoint") { withdrawCheckpoint.signal() } }
        ))
        let yearly = TransactionFixture(id: 1, productID: TestProductIdentifier.yearly.id)
        await withdrawAuthority.processCurrentEntitlements(transactionResults([.verified(yearly, mappedTo: .pro)]))

        var revoked = yearly
        revoked.revocationDate = .now
        let (withdrawStream, withdrawContinuation) = AsyncStream<TestTransactionResult>.makeStream()
        let withdrawProbe = SplitObservationProbe()
        withdrawProbe.track(on: withdrawAuthority)

        let withdrawOp = Task {
            await withdrawAuthority.processTransactionEvent(.verified(revoked, mappedTo: .pro), refreshingWith: withdrawStream)
        }
        defer {
            withdrawOp.cancel()
            withdrawContinuation.finish()
        }
        withdrawContinuation.yield(.unverified(TransactionFixture(), mappedTo: nil, error: TransactionCheckpoint()))
        try #require(await withdrawCheckpoint.wait())
        #expect(withdrawProbe.counts == (entitlement: 0, purchase: 0, dual: 0))

        withdrawOp.cancel()
        withdrawContinuation.finish()
        _ = await withdrawOp.value

        let preWithdraw = AccessSnapshot(hasAccess: true, hasPurchased: true)
        #expect(withdrawProbe.counts == (entitlement: 1, purchase: 1, dual: 1))
        #expect(withdrawProbe.entitlement.preChangeSnapshot == preWithdraw)
        #expect(withdrawProbe.purchase.preChangeSnapshot == preWithdraw)
        #expect(withdrawProbe.dual.preChangeSnapshot == preWithdraw)
        #expect(!withdrawAuthority.has(.pro))
        #expect(!withdrawAuthority.hasActivePurchase(of: .yearly))
        #expect(withdrawRecorder.values == [[.pro], []])
    }

    @Test("Simultaneous Observations streams split entitlement and purchase invalidation while seeing coherent snapshots")
    func simultaneousObservationsRespectSplitTracking() async throws {
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: [.pro],
            shouldLoadCurrentEntitlementsFromStoreKit: { false }
        ))
        var entitlementSnapshots: [Bool] = []
        var purchaseSnapshots: [Bool] = []
        var dualSnapshots: [AccessSnapshot] = []
        let initialReady = [TestSignal(), TestSignal(), TestSignal()]
        let purchaseAttributed = TestSignal()
        let dualAttributed = TestSignal()
        let entitlementRevoked = TestSignal()
        let purchaseRevoked = TestSignal()
        let dualRevoked = TestSignal()

        let entitlementTask = Task { @MainActor in
            for await hasPro in Observations({ authority.has(.pro) }) {
                entitlementSnapshots.append(hasPro)
                if entitlementSnapshots.count == 1 {
                    initialReady[0].signal()
                } else if !hasPro {
                    entitlementRevoked.signal()
                }
            }
        }
        let purchaseTask = Task { @MainActor in
            for await hasYearly in Observations({ authority.hasActivePurchase(of: .yearly) }) {
                purchaseSnapshots.append(hasYearly)
                if purchaseSnapshots.count == 1 {
                    initialReady[1].signal()
                } else if hasYearly {
                    purchaseAttributed.signal()
                } else if purchaseSnapshots.count >= 3 {
                    purchaseRevoked.signal()
                }
            }
        }
        let dualTask = Task { @MainActor in
            for await snapshot in Observations({
                AccessSnapshot(hasAccess: authority.has(.pro), hasPurchased: authority.hasActivePurchase(of: .yearly))
            }) {
                dualSnapshots.append(snapshot)
                if dualSnapshots.count == 1 {
                    initialReady[2].signal()
                } else if snapshot == AccessSnapshot(hasAccess: true, hasPurchased: true) {
                    dualAttributed.signal()
                } else if snapshot == AccessSnapshot(hasAccess: false, hasPurchased: false) {
                    dualRevoked.signal()
                }
            }
        }
        defer {
            entitlementTask.cancel()
            purchaseTask.cancel()
            dualTask.cancel()
        }

        for signal in initialReady {
            try #require(await signal.wait())
        }

        // During cold-launch attribution, only purchase and dual observers rerun.
        let yearly = TransactionFixture(id: 1, productID: TestProductIdentifier.yearly.id)
        await authority.processCurrentEntitlements(transactionResults([.verified(yearly, mappedTo: .pro)]))
        try #require(await purchaseAttributed.wait())
        try #require(await dualAttributed.wait())

        #expect(entitlementSnapshots == [true])
        #expect(purchaseSnapshots == [false, true])
        #expect(dualSnapshots == [
            AccessSnapshot(hasAccess: true, hasPurchased: false),
            AccessSnapshot(hasAccess: true, hasPurchased: true),
        ])

        // During simultaneous revocation, all three rerun once and see coherent post-mutation state.
        var revoked = yearly
        revoked.revocationDate = .now
        await authority.processTransactionEvent(.verified(revoked, mappedTo: .pro), refreshingWith: transactionResults([]))
        try #require(await entitlementRevoked.wait())
        try #require(await purchaseRevoked.wait())
        try #require(await dualRevoked.wait())

        #expect(entitlementSnapshots == [true, false])
        #expect(purchaseSnapshots == [false, true, false])
        #expect(dualSnapshots == [
            AccessSnapshot(hasAccess: true, hasPurchased: false),
            AccessSnapshot(hasAccess: true, hasPurchased: true),
            AccessSnapshot(hasAccess: false, hasPurchased: false),
        ])
    }

    #if DEBUG
    @Test("Preview authorities without purchases report no active purchases")
    func previewAuthoritiesWithoutPurchasesReportNoActivePurchases() {
        let preview = EntitlementAuthority<TestEntitlement>.preview(entitlements: [.pro, .lifetime])

        #expect(preview.has(.pro))
        for product in TestProductIdentifier.allCases {
            #expect(!preview.hasActivePurchase(of: product))
        }
    }
    #endif
}

private struct AccessSnapshot: Equatable, Sendable {
    let hasAccess: Bool
    let hasPurchased: Bool
}

@MainActor
private final class PurchaseCacheTimingContext {
    weak var authority: EntitlementAuthority<TestEntitlement>?
    var cacheSnapshot: AccessSnapshot?
    var events: [String] = []
}

@MainActor
private final class SplitObservationProbe {
    enum Channel: String {
        case dual
        case entitlement
        case purchase
    }

    struct ChannelRecord: Equatable {
        var count = 0
        var preChangeSnapshot: AccessSnapshot?
    }

    private(set) var dual = ChannelRecord()
    private(set) var entitlement = ChannelRecord()
    private(set) var purchase = ChannelRecord()

    var counts: (entitlement: Int, purchase: Int, dual: Int) {
        (entitlement.count, purchase.count, dual.count)
    }

    func track(
        on authority: EntitlementAuthority<TestEntitlement>,
        entitlement: TestEntitlement = .pro,
        product: TestProductIdentifier = .yearly,
        onNotify: (@MainActor @Sendable (Channel) -> Void)? = nil
    ) {
        register(.entitlement, on: authority, entitlement: entitlement, product: product, onNotify: onNotify) {
            _ = authority.entitlements
            _ = authority.has(entitlement)
        }
        register(.purchase, on: authority, entitlement: entitlement, product: product, onNotify: onNotify) {
            _ = authority.hasActivePurchase(of: product)
        }
        register(.dual, on: authority, entitlement: entitlement, product: product, onNotify: onNotify) {
            _ = authority.entitlements
            _ = authority.has(entitlement)
            _ = authority.hasActivePurchase(of: product)
        }
    }

    private func register(
        _ channel: Channel,
        on authority: EntitlementAuthority<TestEntitlement>,
        entitlement: TestEntitlement,
        product: TestProductIdentifier,
        onNotify: (@MainActor @Sendable (Channel) -> Void)?,
        read: () -> Void
    ) {
        withObservationTracking(read) {
            MainActor.assumeIsolated {
                let snapshot = AccessSnapshot(
                    hasAccess: authority.has(entitlement),
                    hasPurchased: authority.hasActivePurchase(of: product)
                )
                switch channel {
                case .dual:
                    self.dual.count += 1
                    self.dual.preChangeSnapshot = snapshot
                case .entitlement:
                    self.entitlement.count += 1
                    self.entitlement.preChangeSnapshot = snapshot
                case .purchase:
                    self.purchase.count += 1
                    self.purchase.preChangeSnapshot = snapshot
                }
                onNotify?(channel)
            }
        }
    }
}
