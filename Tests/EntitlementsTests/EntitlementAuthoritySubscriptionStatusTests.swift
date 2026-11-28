//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import Foundation
import Observation
import StoreKit
import Synchronization
import Testing

@MainActor
@Suite("Entitlement Authority Subscription Status", .timeLimit(.minutes(1)))
struct EntitlementAuthoritySubscriptionStatusTests {
    @Test("Subscription status computed helpers reflect billing grace, auto-renew preference, and renewal changes")
    func subscriptionStatusComputedHelpers() {
        let renewalDate = Date(timeIntervalSince1970: 10_000)
        let graceDate = Date(timeIntervalSince1970: 20_000)

        let pendingUpgrade = TestSubscriptionStatus(
            productIdentifier: .monthly,
            entitlement: .pro,
            state: .subscribed,
            willAutoRenew: true,
            autoRenewPreference: .yearly,
            renewalDate: renewalDate,
            gracePeriodExpirationDate: nil,
            isInBillingRetry: false,
            expirationReason: nil
        )
        #expect(!pendingUpgrade.isInBillingGracePeriod)
        #expect(pendingUpgrade.isPendingRenewalChange)
        #expect(pendingUpgrade.autoRenewPreference == .yearly)
        #expect(pendingUpgrade.autoRenewPreferenceProductID == TestProductIdentifier.yearly.id)

        let renewingSameProduct = TestSubscriptionStatus(
            productIdentifier: .yearly,
            entitlement: .pro,
            state: .inGracePeriod,
            willAutoRenew: true,
            autoRenewPreferenceProductID: TestProductIdentifier.yearly.id,
            renewalDate: renewalDate,
            gracePeriodExpirationDate: graceDate,
            isInBillingRetry: true,
            expirationReason: nil
        )
        #expect(renewingSameProduct.isInBillingGracePeriod)
        #expect(!renewingSameProduct.isPendingRenewalChange)
        #expect(renewingSameProduct.autoRenewPreference == .yearly)

        let cancelledWithDifferentPreference = TestSubscriptionStatus(
            productIdentifier: .monthly,
            entitlement: .pro,
            state: .subscribed,
            willAutoRenew: false,
            autoRenewPreference: .yearly
        )
        #expect(!cancelledWithDifferentPreference.isPendingRenewalChange)

        let unknownAutoRenew = TestSubscriptionStatus(
            productIdentifier: .monthly,
            entitlement: .pro,
            state: .subscribed,
            willAutoRenew: nil,
            autoRenewPreferenceProductID: TestProductIdentifier.yearly.id
        )
        #expect(!unknownAutoRenew.isPendingRenewalChange)

        let unknownProductPreference = TestSubscriptionStatus(
            productIdentifier: .monthly,
            entitlement: .pro,
            state: .subscribed,
            willAutoRenew: true,
            autoRenewPreferenceProductID: "com.example.entitlements.unknown"
        )
        #expect(unknownProductPreference.isPendingRenewalChange)
        #expect(unknownProductPreference.autoRenewPreference == nil)

        let expired = TestSubscriptionStatus(
            productIdentifier: .monthly,
            entitlement: .pro,
            state: .expired,
            willAutoRenew: false,
            expirationReason: .autoRenewDisabled
        )
        #expect(expired.expirationReason == .autoRenewDisabled)
        #expect(expired != pendingUpgrade)
        #expect(Set([pendingUpgrade, pendingUpgrade, expired]).count == 2)
    }

    @Test("Status update mapper handles verified, unverified, and unmapped transactions and renewal info")
    func statusUpdateMapperHandlesVerificationAndMappingCases() throws {
        let transaction = TransactionFixture(
            id: 10,
            productID: TestProductIdentifier.monthly.id,
            productType: .autoRenewable
        )
        let renewalDate = Date(timeIntervalSince1970: 50_000)
        let graceDate = Date(timeIntervalSince1970: 60_000)
        let renewalSnapshot = TestSubscriptionStatusUpdate.RenewalInfoSnapshot(
            willAutoRenew: true,
            autoRenewPreference: TestProductIdentifier.yearly.id,
            renewalDate: renewalDate,
            gracePeriodExpirationDate: graceDate,
            isInBillingRetry: true,
            expirationReason: .billingError
        )

        let verifiedBoth = TestSubscriptionStatusUpdate(
            state: .inGracePeriod,
            transaction: .verified(transaction),
            verifiedRenewalInfo: renewalSnapshot,
            mapEntitlement: { _ in .pro },
            mapProductIdentifier: { TestProductIdentifier(rawValue: $0.productID) }
        )
        let mapped = try #require(verifiedBoth.status)
        #expect(mapped.productIdentifier == .monthly)
        #expect(mapped.entitlement == .pro)
        #expect(mapped.state == .inGracePeriod)
        #expect(mapped.willAutoRenew == true)
        #expect(mapped.autoRenewPreference == .yearly)
        #expect(mapped.renewalDate == renewalDate)
        #expect(mapped.gracePeriodExpirationDate == graceDate)
        #expect(mapped.isInBillingRetry)
        #expect(mapped.expirationReason == .billingError)

        // Verified transaction with unverified renewal info still records state, ownership, and group, falling back
        // to state == .inBillingRetryPeriod for isInBillingRetry.
        let unverifiedRenewal = TestSubscriptionStatusUpdate(
            state: .inBillingRetryPeriod,
            transaction: .verified(transaction),
            verifiedRenewalInfo: nil,
            mapEntitlement: { _ in .pro },
            mapProductIdentifier: { TestProductIdentifier(rawValue: $0.productID) }
        )
        let partial = try #require(unverifiedRenewal.status)
        #expect(partial.productIdentifier == .monthly)
        #expect(partial.entitlement == .pro)
        #expect(partial.state == .inBillingRetryPeriod)
        #expect(partial.ownershipType == .purchased)
        #expect(partial.subscriptionGroupID == nil)
        #expect(partial.willAutoRenew == nil)
        #expect(partial.autoRenewPreferenceProductID == nil)
        #expect(partial.renewalDate == nil)
        #expect(partial.gracePeriodExpirationDate == nil)
        #expect(partial.isInBillingRetry)
        #expect(partial.expirationReason == nil)

        let unverifiedSubscribed = TestSubscriptionStatusUpdate(
            state: .subscribed,
            transaction: .verified(transaction),
            verifiedRenewalInfo: nil,
            mapEntitlement: { _ in .pro },
            mapProductIdentifier: { TestProductIdentifier(rawValue: $0.productID) }
        )
        #expect(try #require(unverifiedSubscribed.status).isInBillingRetry == false)

        // Unverified transaction produces nil status.
        let unverifiedTransaction = TestSubscriptionStatusUpdate(
            state: .subscribed,
            transaction: .unverified(transaction, .invalidSignature),
            verifiedRenewalInfo: renewalSnapshot,
            mapEntitlement: { _ in .pro },
            mapProductIdentifier: { TestProductIdentifier(rawValue: $0.productID) }
        )
        #expect(unverifiedTransaction.status == nil)

        // Unmapped entitlement or unmapped product identifier produces nil status.
        let unmappedEntitlement = TestSubscriptionStatusUpdate(
            state: .subscribed,
            transaction: .verified(transaction),
            verifiedRenewalInfo: renewalSnapshot,
            mapEntitlement: { _ in nil },
            mapProductIdentifier: { TestProductIdentifier(rawValue: $0.productID) }
        )
        #expect(unmappedEntitlement.status == nil)

        let unmappedProduct = TestSubscriptionStatusUpdate(
            state: .subscribed,
            transaction: .verified(transaction),
            verifiedRenewalInfo: renewalSnapshot,
            mapEntitlement: { _ in .pro },
            mapProductIdentifier: { _ in nil }
        )
        #expect(unmappedProduct.status == nil)
    }

    @Test("Passive status updates record snapshots, trigger reconciliation, and isolate observation")
    func passiveStatusUpdatesRecordSnapshotsTriggerReconciliationAndIsolateObservation() async throws {
        let statusReady = TestSignal()
        let secondWait = TestSignal()
        let thirdWait = TestSignal()
        let statusWaitCount = Mutex(0)
        let refreshCalls = Mutex(0)

        let statusSequence = GatedAsyncSequence<TestSubscriptionStatusUpdate>(
            onConsumerWaiting: {
                let count = statusWaitCount.withLock { value -> Int in
                    value += 1
                    return value
                }
                if count == 1 {
                    statusReady.signal()
                } else if count == 2 {
                    secondWait.signal()
                } else if count == 3 {
                    thirdWait.signal()
                }
            }
        )
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([]))),
            store: makeStoreBoundary(
                currentEntitlements: {
                    refreshCalls.withLock { $0 += 1 }
                    return transactionResults([])
                },
                statusUpdates: { statusSequence }
            )
        )
        defer {
            authority.stop()
            statusSequence.finish()
        }

        #expect(authority.subscriptionStatuses.isEmpty)
        #expect(authority.subscriptionStatus(for: TestProductIdentifier.monthly) == nil)
        #expect(authority.subscriptionStatus(for: TestEntitlement.pro) == nil)

        await authority.start()
        try #require(await statusReady.wait())
        let refreshesAfterStart = refreshCalls.withLock { $0 }

        let statusNotifications = Mutex(0)
        let entitlementNotifications = Mutex(0)
        let purchaseNotifications = Mutex(0)
        let confirmationNotifications = Mutex(0)
        let purchasingNotifications = Mutex(0)

        withObservationTracking { _ = authority.subscriptionStatuses } onChange: {
            statusNotifications.withLock { $0 += 1 }
        }
        withObservationTracking { _ = authority.entitlements } onChange: {
            entitlementNotifications.withLock { $0 += 1 }
        }
        withObservationTracking { _ = authority.hasPurchased(.monthly) } onChange: {
            purchaseNotifications.withLock { $0 += 1 }
        }
        withObservationTracking { _ = authority.hasConfirmedEntitlements } onChange: {
            confirmationNotifications.withLock { $0 += 1 }
        }
        withObservationTracking { _ = authority.isPurchasing } onChange: {
            purchasingNotifications.withLock { $0 += 1 }
        }

        let graceStatus = TestSubscriptionStatus(
            productIdentifier: .monthly,
            entitlement: .pro,
            state: .inGracePeriod,
            willAutoRenew: true,
            gracePeriodExpirationDate: Date(timeIntervalSince1970: 99_999),
            isInBillingRetry: true
        )
        statusSequence.yield(TestSubscriptionStatusUpdate(status: graceStatus))
        try #require(await secondWait.wait())

        #expect(authority.subscriptionStatus(for: TestProductIdentifier.monthly) == graceStatus)
        #expect(authority.subscriptionStatus(for: TestEntitlement.pro) == graceStatus)
        #expect(authority.subscriptionStatuses == [.monthly: graceStatus])
        #expect(refreshCalls.withLock { $0 } == refreshesAfterStart + 1)
        #expect(statusNotifications.withLock { $0 } == 1)
        #expect(entitlementNotifications.withLock { $0 } == 0)
        #expect(purchaseNotifications.withLock { $0 } == 0)
        #expect(confirmationNotifications.withLock { $0 } == 0)
        #expect(purchasingNotifications.withLock { $0 } == 0)

        // Identical status update must not fire spurious Observation notifications, but still refreshes entitlements.
        let duplicateNotification = Mutex(0)
        withObservationTracking { _ = authority.subscriptionStatuses } onChange: {
            duplicateNotification.withLock { $0 += 1 }
        }

        statusSequence.yield(TestSubscriptionStatusUpdate(status: graceStatus))
        try #require(await thirdWait.wait())

        #expect(duplicateNotification.withLock { $0 } == 0)
        #expect(refreshCalls.withLock { $0 } == refreshesAfterStart + 2)
    }

    @Test("Passive status updates still record snapshots when StoreKit entitlement loading is disabled")
    func passiveStatusUpdatesRecordSnapshotsWhenStoreKitLoadingDisabled() async throws {
        let ready = TestSignal()
        let settled = TestSignal()
        let waits = Mutex(0)
        let statusSequence = GatedAsyncSequence<TestSubscriptionStatusUpdate>(
            onConsumerWaiting: {
                let count = waits.withLock { value -> Int in
                    value += 1
                    return value
                }
                if count == 1 {
                    ready.signal()
                } else if count == 2 {
                    settled.signal()
                }
            }
        )
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }),
            store: makeStoreBoundary(statusUpdates: { statusSequence })
        )
        defer {
            authority.stop()
            statusSequence.finish()
        }

        await authority.start()
        try #require(await ready.wait())

        let subscribed = TestSubscriptionStatus(
            productIdentifier: .yearly,
            entitlement: .pro,
            state: .subscribed,
            willAutoRenew: true
        )
        statusSequence.yield(TestSubscriptionStatusUpdate(status: subscribed))
        try #require(await settled.wait())

        #expect(authority.subscriptionStatus(for: TestProductIdentifier.yearly) == subscribed)
        #expect(authority.subscriptionStatus(for: TestEntitlement.pro) == subscribed)
        #expect(!authority.hasConfirmedEntitlements)
    }

    @Test("Stopping an authority ignores late subscription status snapshots")
    func stoppingAuthorityIgnoresLateStatusSnapshots() async throws {
        let ready = TestSignal()
        let exited = TestSignal()
        let statusSequence = GatedAsyncSequence<TestSubscriptionStatusUpdate>(
            onConsumerWaiting: { ready.signal() },
            onIteratorDeinit: { exited.signal() }
        )
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }),
            store: makeStoreBoundary(statusUpdates: { statusSequence })
        )
        defer {
            authority.stop()
            statusSequence.finish()
        }

        await authority.start()
        try #require(await ready.wait())

        authority.stop()
        statusSequence.yield(TestSubscriptionStatusUpdate(
            status: TestSubscriptionStatus(productIdentifier: .yearly, entitlement: .pro, state: .subscribed)
        ))
        try #require(await exited.wait())

        #expect(authority.subscriptionStatuses.isEmpty)
    }

    @Test("Entitlement status lookup orders by state priority, breaking ties by preferred product, ownership, and ID")
    func entitlementStatusLookupPriorityAndTieBreaking() async throws {
        let waitCounter = Mutex(0)
        let signals = (0..<9).map { _ in TestSignal() }
        let statusSequence = GatedAsyncSequence<EntitlementSubscriptionStatusUpdate<MultiTierEntitlement>>(
            onConsumerWaiting: {
                let index = waitCounter.withLock { value -> Int in
                    let current = value
                    value += 1
                    return current
                }
                if index < signals.count {
                    signals[index].signal()
                }
            }
        )
        let authority = EntitlementAuthority<MultiTierEntitlement>(
            configuration: .init(
                loadCachedEntitlements: { .completed(.success([])) },
                storeCachedEntitlements: { _ in },
                shouldLoadCurrentEntitlementsFromStoreKit: { false },
                logDebug: { _ in },
                syncPurchasesWithAppStore: {}
            ),
            store: makeStoreBoundary(statusUpdates: { statusSequence })
        )
        defer {
            authority.stop()
            statusSequence.finish()
        }

        await authority.start()
        try #require(await signals[0].wait())

        // 1. Two revoked non-preferred products tie-break deterministically by ascending product ID ("a" < "b").
        let revokedB = EntitlementSubscriptionStatus<MultiTierEntitlement>(
            productIdentifier: .planB,
            entitlement: .pro,
            state: .revoked
        )
        let revokedA = EntitlementSubscriptionStatus<MultiTierEntitlement>(
            productIdentifier: .planA,
            entitlement: .pro,
            state: .revoked
        )
        statusSequence.yield(.init(status: revokedB))
        try #require(await signals[1].wait())
        statusSequence.yield(.init(status: revokedA))
        try #require(await signals[2].wait())
        #expect(authority.subscriptionStatus(for: .pro) == revokedA)

        // 2. Expired outranks revoked even with a lexicographically larger ID.
        let expiredB = EntitlementSubscriptionStatus<MultiTierEntitlement>(
            productIdentifier: .planB,
            entitlement: .pro,
            state: .expired
        )
        statusSequence.yield(.init(status: expiredB))
        try #require(await signals[3].wait())
        #expect(authority.subscriptionStatus(for: .pro) == expiredB)

        // 3. Billing retry outranks expired.
        let retryC = EntitlementSubscriptionStatus<MultiTierEntitlement>(
            productIdentifier: .planC,
            entitlement: .pro,
            state: .inBillingRetryPeriod
        )
        statusSequence.yield(.init(status: retryC))
        try #require(await signals[4].wait())
        #expect(authority.subscriptionStatus(for: .pro) == retryC)

        // 4. Grace period outranks billing retry.
        let graceB = EntitlementSubscriptionStatus<MultiTierEntitlement>(
            productIdentifier: .planB,
            entitlement: .pro,
            state: .inGracePeriod
        )
        statusSequence.yield(.init(status: graceB))
        try #require(await signals[5].wait())
        #expect(authority.subscriptionStatus(for: .pro) == graceB)

        // 5. Subscribed outranks grace period.
        let subscribedC = EntitlementSubscriptionStatus<MultiTierEntitlement>(
            productIdentifier: .planC,
            entitlement: .pro,
            state: .subscribed
        )
        statusSequence.yield(.init(status: subscribedC))
        try #require(await signals[6].wait())
        #expect(authority.subscriptionStatus(for: .pro) == subscribedC)

        // 6. An expired preferred product does not outrank an active subscribed product for the same entitlement.
        let preferredExpired = EntitlementSubscriptionStatus<MultiTierEntitlement>(
            productIdentifier: .preferred,
            entitlement: .pro,
            state: .expired
        )
        statusSequence.yield(.init(status: preferredExpired))
        try #require(await signals[7].wait())
        #expect(authority.subscriptionStatus(for: .pro) == subscribedC)
        #expect(authority.subscriptionStatus(for: .preferred) == preferredExpired)

        // 7. At equal state priority, the preferred product wins the tie-break.
        let preferredSubscribed = EntitlementSubscriptionStatus<MultiTierEntitlement>(
            productIdentifier: .preferred,
            entitlement: .pro,
            state: .subscribed
        )
        statusSequence.yield(.init(status: preferredSubscribed))
        try #require(await signals[8].wait())
        #expect(authority.subscriptionStatus(for: .pro) == preferredSubscribed)
    }

    @Test("In-group plan changes supersede the previous product so grace and billing-retry states are never masked")
    func inGroupPlanChangesSupersedePreviousProductStatus() async throws {
        let waitCounter = Mutex(0)
        let signals = (0..<4).map { _ in TestSignal() }
        let statusSequence = GatedAsyncSequence<TestSubscriptionStatusUpdate>(
            onConsumerWaiting: {
                let index = waitCounter.withLock { value -> Int in
                    let current = value
                    value += 1
                    return current
                }
                if index < signals.count {
                    signals[index].signal()
                }
            }
        )
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }),
            store: makeStoreBoundary(statusUpdates: { statusSequence })
        )
        defer {
            authority.stop()
            statusSequence.finish()
        }

        await authority.start()
        try #require(await signals[0].wait())

        let monthlySubscribed = TestSubscriptionStatus(
            productIdentifier: .monthly,
            entitlement: .pro,
            state: .subscribed,
            subscriptionGroupID: "group.pro",
            willAutoRenew: true,
            autoRenewPreference: .yearly
        )
        statusSequence.yield(.init(status: monthlySubscribed))
        try #require(await signals[1].wait())
        #expect(authority.subscriptionStatuses == [.monthly: monthlySubscribed])
        #expect(authority.subscriptionStatus(for: .pro) == monthlySubscribed)

        let yearlySubscribed = TestSubscriptionStatus(
            productIdentifier: .yearly,
            entitlement: .pro,
            state: .subscribed,
            subscriptionGroupID: "group.pro",
            willAutoRenew: true,
            autoRenewPreference: .yearly
        )
        statusSequence.yield(.init(status: yearlySubscribed))
        try #require(await signals[2].wait())
        #expect(authority.subscriptionStatus(for: TestProductIdentifier.monthly) == nil)
        #expect(authority.subscriptionStatuses == [.yearly: yearlySubscribed])
        #expect(authority.subscriptionStatus(for: .pro) == yearlySubscribed)

        let yearlyGrace = TestSubscriptionStatus(
            productIdentifier: .yearly,
            entitlement: .pro,
            state: .inGracePeriod,
            subscriptionGroupID: "group.pro",
            willAutoRenew: true,
            isInBillingRetry: true
        )
        statusSequence.yield(.init(status: yearlyGrace))
        try #require(await signals[3].wait())
        #expect(authority.subscriptionStatuses == [.yearly: yearlyGrace])
        #expect(authority.subscriptionStatus(for: .pro) == yearlyGrace)
        #expect(authority.subscriptionStatus(for: .pro)?.isInBillingGracePeriod == true)
    }

    @Test("Personal and Family Sharing subscription statuses coexist without overwriting each other")
    func personalAndFamilySharingSubscriptionStatusesCoexist() async throws {
        let waitCounter = Mutex(0)
        let signals = (0..<4).map { _ in TestSignal() }
        let statusSequence = GatedAsyncSequence<TestSubscriptionStatusUpdate>(
            onConsumerWaiting: {
                let index = waitCounter.withLock { value -> Int in
                    let current = value
                    value += 1
                    return current
                }
                if index < signals.count {
                    signals[index].signal()
                }
            }
        )
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }),
            store: makeStoreBoundary(statusUpdates: { statusSequence })
        )
        defer {
            authority.stop()
            statusSequence.finish()
        }

        await authority.start()
        try #require(await signals[0].wait())

        let familySubscribed = TestSubscriptionStatus(
            productIdentifier: .yearly,
            entitlement: .pro,
            state: .subscribed,
            ownershipType: .familyShared,
            subscriptionGroupID: "group.pro",
            willAutoRenew: true
        )
        statusSequence.yield(.init(status: familySubscribed))
        try #require(await signals[1].wait())
        #expect(authority.subscriptionStatus(for: TestProductIdentifier.yearly) == familySubscribed)

        let personalExpired = TestSubscriptionStatus(
            productIdentifier: .yearly,
            entitlement: .pro,
            state: .expired,
            ownershipType: .purchased,
            subscriptionGroupID: "group.pro",
            willAutoRenew: false,
            expirationReason: .autoRenewDisabled
        )
        statusSequence.yield(.init(status: personalExpired))
        try #require(await signals[2].wait())
        #expect(authority.subscriptionStatus(for: TestProductIdentifier.yearly) == familySubscribed)
        #expect(authority.subscriptionStatus(for: .pro) == familySubscribed)

        let familyExpired = TestSubscriptionStatus(
            productIdentifier: .yearly,
            entitlement: .pro,
            state: .expired,
            ownershipType: .familyShared,
            subscriptionGroupID: "group.pro",
            willAutoRenew: false,
            expirationReason: .autoRenewDisabled
        )
        statusSequence.yield(.init(status: familyExpired))
        try #require(await signals[3].wait())
        // Both lanes are now expired; personal ownership breaks the tie deterministically.
        #expect(authority.subscriptionStatus(for: TestProductIdentifier.yearly) == personalExpired)
    }
}

private enum MultiTierProductIdentifier: String, CaseIterable, StoreProductIdentifier {
    case planA = "com.example.multi.a"
    case planB = "com.example.multi.b"
    case planC = "com.example.multi.c"
    case preferred = "com.example.multi.preferred"
}

private enum MultiTierEntitlement: String, StoreEntitlement {
    case pro

    init?(transaction: Transaction) {
        guard MultiTierProductIdentifier(transaction: transaction) != nil else {
            return nil
        }
        self = .pro
    }

    var preferredProductIdentifier: MultiTierProductIdentifier {
        .preferred
    }

    var title: String {
        "Pro"
    }
}
