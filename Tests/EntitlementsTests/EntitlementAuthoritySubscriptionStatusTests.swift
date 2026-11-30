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
            subscriptionGroupID: "group.pro",
            renewalInfo: .init(
                willAutoRenew: true,
                autoRenewPreferenceProductID: TestProductIdentifier.yearly.id,
                renewalDate: renewalDate
            )
        )
        #expect(!pendingUpgrade.isInBillingGracePeriod)
        #expect(pendingUpgrade.isPendingRenewalChange)
        #expect(pendingUpgrade.renewalInfo?.autoRenewPreference == .yearly)
        #expect(pendingUpgrade.renewalInfo?.autoRenewPreferenceProductID == TestProductIdentifier.yearly.id)

        let renewingSameProduct = TestSubscriptionStatus(
            productIdentifier: .yearly,
            entitlement: .pro,
            state: .inGracePeriod,
            subscriptionGroupID: "group.pro",
            renewalInfo: .init(
                willAutoRenew: true,
                autoRenewPreferenceProductID: TestProductIdentifier.yearly.id,
                renewalDate: renewalDate,
                gracePeriodExpirationDate: graceDate,
                isInBillingRetry: true
            )
        )
        #expect(renewingSameProduct.isInBillingGracePeriod)
        #expect(!renewingSameProduct.isPendingRenewalChange)
        #expect(renewingSameProduct.renewalInfo?.autoRenewPreference == .yearly)

        let cancelledWithDifferentPreference = TestSubscriptionStatus(
            productIdentifier: .monthly,
            entitlement: .pro,
            state: .subscribed,
            subscriptionGroupID: "group.pro",
            renewalInfo: .init(
                willAutoRenew: false,
                autoRenewPreferenceProductID: TestProductIdentifier.yearly.id
            )
        )
        #expect(!cancelledWithDifferentPreference.isPendingRenewalChange)

        let unverifiedRenewal = TestSubscriptionStatus(
            productIdentifier: .monthly,
            entitlement: .pro,
            state: .subscribed,
            subscriptionGroupID: "group.pro",
            renewalInfo: nil
        )
        #expect(!unverifiedRenewal.isPendingRenewalChange)
        #expect(unverifiedRenewal.renewalInfo == nil)

        let unknownProductPreference = TestSubscriptionStatus(
            productIdentifier: .monthly,
            entitlement: .pro,
            state: .subscribed,
            subscriptionGroupID: "group.pro",
            renewalInfo: .init(
                willAutoRenew: true,
                autoRenewPreferenceProductID: "com.example.entitlements.unknown"
            )
        )
        #expect(unknownProductPreference.isPendingRenewalChange)
        #expect(unknownProductPreference.renewalInfo?.autoRenewPreference == nil)

        let expired = TestSubscriptionStatus(
            productIdentifier: .monthly,
            entitlement: .pro,
            state: .expired,
            subscriptionGroupID: "group.pro",
            renewalInfo: .init(
                willAutoRenew: false,
                expirationReason: .autoRenewDisabled
            )
        )
        #expect(expired.renewalInfo?.expirationReason == .autoRenewDisabled)
        #expect(expired != pendingUpgrade)
        #expect(Set([pendingUpgrade, pendingUpgrade, expired]).count == 2)
    }

    @Test("Status update mapper handles verified, unverified, missing group, and unmapped transactions and renewal info")
    func statusUpdateMapperHandlesVerificationAndMappingCases() throws {
        let transaction = TransactionFixture(
            id: 10,
            productID: TestProductIdentifier.monthly.id,
            productType: .autoRenewable,
            subscriptionGroupID: "group.pro"
        )
        let renewalDate = Date(timeIntervalSince1970: 50_000)
        let graceDate = Date(timeIntervalSince1970: 60_000)
        let renewalInfo = TestSubscriptionStatus.RenewalInfo(
            willAutoRenew: true,
            autoRenewPreferenceProductID: TestProductIdentifier.yearly.id,
            renewalDate: renewalDate,
            gracePeriodExpirationDate: graceDate,
            isInBillingRetry: true,
            expirationReason: .billingError
        )

        let verifiedBoth = TestSubscriptionStatus(
            state: .inGracePeriod,
            transaction: .verified(transaction),
            renewalInfo: renewalInfo,
            mapEntitlement: { _ in .pro },
            mapProductIdentifier: { TestProductIdentifier(rawValue: $0.productID) }
        )
        let mapped = try #require(verifiedBoth)
        #expect(mapped.productIdentifier == .monthly)
        #expect(mapped.entitlement == .pro)
        #expect(mapped.state == .inGracePeriod)
        #expect(mapped.subscriptionGroupID == "group.pro")
        #expect(mapped.renewalInfo == renewalInfo)
        #expect(mapped.renewalInfo?.autoRenewPreference == .yearly)

        // Verified transaction with unverified renewal info records state, ownership, and group with nil renewalInfo.
        let unverifiedRenewal = TestSubscriptionStatus(
            state: .inBillingRetryPeriod,
            transaction: .verified(transaction),
            renewalInfo: nil,
            mapEntitlement: { _ in .pro },
            mapProductIdentifier: { TestProductIdentifier(rawValue: $0.productID) }
        )
        let partial = try #require(unverifiedRenewal)
        #expect(partial.productIdentifier == .monthly)
        #expect(partial.entitlement == .pro)
        #expect(partial.state == .inBillingRetryPeriod)
        #expect(partial.ownershipType == .purchased)
        #expect(partial.subscriptionGroupID == "group.pro")
        #expect(partial.renewalInfo == nil)

        // Missing subscriptionGroupID produces nil status.
        var noGroupTransaction = transaction
        noGroupTransaction.subscriptionGroupID = nil
        let missingGroup = TestSubscriptionStatus(
            state: .subscribed,
            transaction: .verified(noGroupTransaction),
            renewalInfo: renewalInfo,
            mapEntitlement: { _ in .pro },
            mapProductIdentifier: { TestProductIdentifier(rawValue: $0.productID) }
        )
        #expect(missingGroup == nil)

        // Unverified transaction produces nil status.
        let unverifiedTransaction = TestSubscriptionStatus(
            state: .subscribed,
            transaction: .unverified(transaction, .invalidSignature),
            renewalInfo: renewalInfo,
            mapEntitlement: { _ in .pro },
            mapProductIdentifier: { TestProductIdentifier(rawValue: $0.productID) }
        )
        #expect(unverifiedTransaction == nil)

        // Unmapped entitlement or unmapped product identifier produces nil status.
        let unmappedEntitlement = TestSubscriptionStatus(
            state: .subscribed,
            transaction: .verified(transaction),
            renewalInfo: renewalInfo,
            mapEntitlement: { _ in nil },
            mapProductIdentifier: { TestProductIdentifier(rawValue: $0.productID) }
        )
        #expect(unmappedEntitlement == nil)

        let unmappedProduct = TestSubscriptionStatus(
            state: .subscribed,
            transaction: .verified(transaction),
            renewalInfo: renewalInfo,
            mapEntitlement: { _ in .pro },
            mapProductIdentifier: { _ in nil }
        )
        #expect(unmappedProduct == nil)
    }

    @Test("Startup seeds subscription statuses from Status.all without triggering an extra reconciliation")
    func startupSeedsSubscriptionStatusesWithoutExtraReconciliation() async {
        let refreshCalls = Mutex(0)
        let initialStatus = TestSubscriptionStatus(
            productIdentifier: .yearly,
            entitlement: .pro,
            state: .subscribed,
            subscriptionGroupID: "group.pro",
            renewalInfo: .init(willAutoRenew: true, autoRenewPreferenceProductID: TestProductIdentifier.yearly.id)
        )

        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: []),
            store: makeStoreBoundary(
                currentEntitlements: {
                    refreshCalls.withLock { $0 += 1 }
                    return transactionResults([])
                },
                currentSubscriptionStatuses: {
                    AsyncStream { continuation in
                        continuation.yield([.verified(initialStatus)])
                        continuation.finish()
                    }
                }
            )
        )
        defer { authority.stop() }

        await authority.start()

        #expect(authority.subscriptionStatus(for: TestProductIdentifier.yearly) == initialStatus)
        #expect(authority.subscriptionStatus(for: TestEntitlement.pro) == initialStatus)
        #expect(refreshCalls.withLock { $0 } == 1)
    }

    @Test("Restart reseeding prunes omitted subscription lanes while preserving unverified lanes")
    func restartReseedingPrunesOmittedLanesAndPreservesUnverifiedLanes() async {
        let personalStatus = TestSubscriptionStatus(
            productIdentifier: .yearly,
            entitlement: .pro,
            state: .subscribed,
            ownershipType: .purchased,
            subscriptionGroupID: "group.pro",
            renewalInfo: .init(willAutoRenew: true, autoRenewPreferenceProductID: TestProductIdentifier.yearly.rawValue)
        )
        let familyStatus = TestSubscriptionStatus(
            productIdentifier: .monthly,
            entitlement: .pro,
            state: .subscribed,
            ownershipType: .familyShared,
            subscriptionGroupID: "group.pro",
            renewalInfo: .init(willAutoRenew: true)
        )
        let seedCall = Mutex(0)

        let authority = EntitlementAuthority(
            configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }),
            store: makeStoreBoundary(
                currentSubscriptionStatuses: {
                    let attempt = seedCall.withLock { count -> Int in
                        count += 1
                        return count
                    }
                    return AsyncStream { continuation in
                        if attempt == 1 {
                            continuation.yield([.verified(personalStatus), .verified(familyStatus)])
                        } else {
                            // Personal lane vanished on restart; family lane is transiently unverified.
                            continuation.yield([
                                .unverified(subscriptionGroupID: "group.pro", ownershipType: .familyShared),
                            ])
                        }
                        continuation.finish()
                    }
                }
            )
        )
        defer { authority.stop() }

        await authority.start()
        #expect(authority.subscriptionStatus(for: TestProductIdentifier.yearly) == personalStatus)
        #expect(authority.subscriptionStatus(for: TestProductIdentifier.monthly) == familyStatus)

        authority.stop()
        await authority.start()

        #expect(authority.subscriptionStatus(for: TestProductIdentifier.yearly) == nil)
        #expect(authority.subscriptionStatus(for: TestProductIdentifier.monthly) == familyStatus)
        #expect(authority.subscriptionStatus(for: TestEntitlement.pro) == familyStatus)
    }

    @Test("Empty autoRenewPreferenceProductID is not reported as a pending renewal change")
    func emptyAutoRenewPreferenceIsNotPendingRenewalChange() {
        let status = TestSubscriptionStatus(
            productIdentifier: .yearly,
            entitlement: .pro,
            state: .subscribed,
            subscriptionGroupID: "group.pro",
            renewalInfo: .init(willAutoRenew: true, autoRenewPreferenceProductID: "")
        )

        #expect(status.renewalInfo?.autoRenewPreference == nil)
        #expect(!status.isPendingRenewalChange)
    }

    @Test("Live status updates delivered during startup are never overwritten by a lagging Status.all seed")
    func liveStatusUpdateOutranksLaggingSeed() async throws {
        let seedReady = TestSignal()
        let liveReady = TestSignal()
        let liveSettled = TestSignal()
        let liveWaitCount = Mutex(0)

        let seedSequence = GatedAsyncSequence<[EntitlementAuthority<TestEntitlement>.StoreBoundary.StatusSeedEntry]>(
            onConsumerWaiting: { seedReady.signal() }
        )
        let statusSequence = GatedAsyncSequence<TestSubscriptionStatus?>(
            onConsumerWaiting: {
                let count = liveWaitCount.withLock { value -> Int in
                    value += 1
                    return value
                }
                if count == 1 {
                    liveReady.signal()
                } else if count == 2 {
                    liveSettled.signal()
                }
            }
        )

        let authority = EntitlementAuthority(
            configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }),
            store: makeStoreBoundary(
                currentSubscriptionStatuses: { seedSequence },
                statusUpdates: { statusSequence }
            )
        )
        let startTask = Task { await authority.start() }
        do {
            try #require(await seedReady.wait())
            try #require(await liveReady.wait())

            let liveGrace = TestSubscriptionStatus(
                productIdentifier: .yearly,
                entitlement: .pro,
                state: .inGracePeriod,
                subscriptionGroupID: "group.pro",
                renewalInfo: .init(willAutoRenew: true, isInBillingRetry: true)
            )
            statusSequence.yield(liveGrace)
            try #require(await liveSettled.wait())
            #expect(authority.subscriptionStatus(for: TestProductIdentifier.yearly) == liveGrace)

            let staleSeed = TestSubscriptionStatus(
                productIdentifier: .yearly,
                entitlement: .pro,
                state: .subscribed,
                subscriptionGroupID: "group.pro",
                renewalInfo: .init(willAutoRenew: true)
            )
            seedSequence.yield([.verified(staleSeed)])
            seedSequence.finish()
            await startTask.value

            #expect(authority.subscriptionStatus(for: TestProductIdentifier.yearly) == liveGrace)
            authority.stop()
            statusSequence.finish()
        } catch {
            startTask.cancel()
            authority.stop()
            seedSequence.finish()
            statusSequence.finish()
            await startTask.value
            throw error
        }
    }

    @Test("Status updates record snapshots, trigger reconciliation, and isolate observation")
    func statusUpdatesRecordSnapshotsTriggerReconciliationAndIsolateObservation() async throws {
        let statusReady = TestSignal()
        let secondWait = TestSignal()
        let thirdWait = TestSignal()
        let statusWaitCount = Mutex(0)
        let refreshCalls = Mutex(0)

        let statusSequence = GatedAsyncSequence<TestSubscriptionStatus?>(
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
            configuration: makeConfiguration(cachedEntitlements: []),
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
        withObservationTracking { _ = authority.hasActivePurchase(of: .monthly) } onChange: {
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
            subscriptionGroupID: "group.pro",
            renewalInfo: .init(
                willAutoRenew: true,
                gracePeriodExpirationDate: Date(timeIntervalSince1970: 99_999),
                isInBillingRetry: true
            )
        )
        statusSequence.yield(graceStatus)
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

        statusSequence.yield(graceStatus)
        try #require(await thirdWait.wait())

        #expect(duplicateNotification.withLock { $0 } == 0)
        #expect(refreshCalls.withLock { $0 } == refreshesAfterStart + 2)
    }

    @Test("Status updates still record snapshots when StoreKit entitlement loading is disabled")
    func statusUpdatesRecordSnapshotsWhenStoreKitLoadingDisabled() async throws {
        let ready = TestSignal()
        let settled = TestSignal()
        let waits = Mutex(0)
        let statusSequence = GatedAsyncSequence<TestSubscriptionStatus?>(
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
            subscriptionGroupID: "group.pro",
            renewalInfo: .init(willAutoRenew: true)
        )
        statusSequence.yield(subscribed)
        try #require(await settled.wait())

        #expect(authority.subscriptionStatus(for: TestProductIdentifier.yearly) == subscribed)
        #expect(authority.subscriptionStatus(for: TestEntitlement.pro) == subscribed)
        #expect(!authority.hasConfirmedEntitlements)
    }

    @Test("Stopping an authority ignores late subscription status snapshots")
    func stoppingAuthorityIgnoresLateStatusSnapshots() async throws {
        let ready = TestSignal()
        let exited = TestSignal()
        let statusSequence = GatedAsyncSequence<TestSubscriptionStatus?>(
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
        statusSequence.yield(
            TestSubscriptionStatus(
                productIdentifier: .yearly,
                entitlement: .pro,
                state: .subscribed,
                subscriptionGroupID: "group.pro"
            )
        )
        try #require(await exited.wait())

        #expect(authority.subscriptionStatuses.isEmpty)
    }

    @Test("Entitlement status lookup orders by state priority, breaking ties by preferred product, ownership, and ID")
    func entitlementStatusLookupPriorityAndTieBreaking() async throws {
        let waitCounter = Mutex(0)
        let signals = (0..<9).map { _ in TestSignal() }
        let statusSequence = GatedAsyncSequence<EntitlementSubscriptionStatus<MultiTierEntitlement>?>(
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
            configuration: .ephemeral(
                shouldLoadCurrentEntitlementsFromStoreKit: { false },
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
            state: .revoked,
            subscriptionGroupID: "group.b"
        )
        let revokedA = EntitlementSubscriptionStatus<MultiTierEntitlement>(
            productIdentifier: .planA,
            entitlement: .pro,
            state: .revoked,
            subscriptionGroupID: "group.a"
        )
        statusSequence.yield(revokedB)
        try #require(await signals[1].wait())
        statusSequence.yield(revokedA)
        try #require(await signals[2].wait())
        #expect(authority.subscriptionStatus(for: .pro) == revokedA)

        // 2. Expired outranks revoked even with a lexicographically larger ID.
        let expiredB = EntitlementSubscriptionStatus<MultiTierEntitlement>(
            productIdentifier: .planB,
            entitlement: .pro,
            state: .expired,
            subscriptionGroupID: "group.b"
        )
        statusSequence.yield(expiredB)
        try #require(await signals[3].wait())
        #expect(authority.subscriptionStatus(for: .pro) == expiredB)

        // 3. Billing retry outranks expired.
        let retryC = EntitlementSubscriptionStatus<MultiTierEntitlement>(
            productIdentifier: .planC,
            entitlement: .pro,
            state: .inBillingRetryPeriod,
            subscriptionGroupID: "group.c"
        )
        statusSequence.yield(retryC)
        try #require(await signals[4].wait())
        #expect(authority.subscriptionStatus(for: .pro) == retryC)

        // 4. Grace period outranks billing retry.
        let graceB = EntitlementSubscriptionStatus<MultiTierEntitlement>(
            productIdentifier: .planB,
            entitlement: .pro,
            state: .inGracePeriod,
            subscriptionGroupID: "group.b"
        )
        statusSequence.yield(graceB)
        try #require(await signals[5].wait())
        #expect(authority.subscriptionStatus(for: .pro) == graceB)

        // 5. Subscribed outranks grace period.
        let subscribedC = EntitlementSubscriptionStatus<MultiTierEntitlement>(
            productIdentifier: .planC,
            entitlement: .pro,
            state: .subscribed,
            subscriptionGroupID: "group.c"
        )
        statusSequence.yield(subscribedC)
        try #require(await signals[6].wait())
        #expect(authority.subscriptionStatus(for: .pro) == subscribedC)

        // 6. An expired preferred product does not outrank an active subscribed product for the same entitlement.
        let preferredExpired = EntitlementSubscriptionStatus<MultiTierEntitlement>(
            productIdentifier: .preferred,
            entitlement: .pro,
            state: .expired,
            subscriptionGroupID: "group.preferred"
        )
        statusSequence.yield(preferredExpired)
        try #require(await signals[7].wait())
        #expect(authority.subscriptionStatus(for: .pro) == subscribedC)
        #expect(authority.subscriptionStatus(for: .preferred) == preferredExpired)

        // 7. At equal state priority, the preferred product wins the tie-break.
        let preferredSubscribed = EntitlementSubscriptionStatus<MultiTierEntitlement>(
            productIdentifier: .preferred,
            entitlement: .pro,
            state: .subscribed,
            subscriptionGroupID: "group.preferred"
        )
        statusSequence.yield(preferredSubscribed)
        try #require(await signals[8].wait())
        #expect(authority.subscriptionStatus(for: .pro) == preferredSubscribed)
    }

    @Test("In-group plan changes supersede the previous product so grace and billing-retry states are never masked")
    func inGroupPlanChangesSupersedePreviousProductStatus() async throws {
        let waitCounter = Mutex(0)
        let signals = (0..<4).map { _ in TestSignal() }
        let statusSequence = GatedAsyncSequence<TestSubscriptionStatus?>(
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
            renewalInfo: .init(willAutoRenew: true, autoRenewPreferenceProductID: TestProductIdentifier.yearly.id)
        )
        statusSequence.yield(monthlySubscribed)
        try #require(await signals[1].wait())
        #expect(authority.subscriptionStatuses == [.monthly: monthlySubscribed])
        #expect(authority.subscriptionStatus(for: .pro) == monthlySubscribed)

        let yearlySubscribed = TestSubscriptionStatus(
            productIdentifier: .yearly,
            entitlement: .pro,
            state: .subscribed,
            subscriptionGroupID: "group.pro",
            renewalInfo: .init(willAutoRenew: true, autoRenewPreferenceProductID: TestProductIdentifier.yearly.id)
        )
        statusSequence.yield(yearlySubscribed)
        try #require(await signals[2].wait())
        #expect(authority.subscriptionStatus(for: TestProductIdentifier.monthly) == nil)
        #expect(authority.subscriptionStatuses == [.yearly: yearlySubscribed])
        #expect(authority.subscriptionStatus(for: .pro) == yearlySubscribed)

        let yearlyGrace = TestSubscriptionStatus(
            productIdentifier: .yearly,
            entitlement: .pro,
            state: .inGracePeriod,
            subscriptionGroupID: "group.pro",
            renewalInfo: .init(willAutoRenew: true, isInBillingRetry: true)
        )
        statusSequence.yield(yearlyGrace)
        try #require(await signals[3].wait())
        #expect(authority.subscriptionStatuses == [.yearly: yearlyGrace])
        #expect(authority.subscriptionStatus(for: .pro) == yearlyGrace)
        #expect(authority.subscriptionStatus(for: .pro)?.isInBillingGracePeriod == true)
    }

    @Test("Personal and Family Sharing subscription statuses coexist without overwriting each other")
    func personalAndFamilySharingSubscriptionStatusesCoexist() async throws {
        let waitCounter = Mutex(0)
        let signals = (0..<4).map { _ in TestSignal() }
        let statusSequence = GatedAsyncSequence<TestSubscriptionStatus?>(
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
            renewalInfo: .init(willAutoRenew: true)
        )
        statusSequence.yield(familySubscribed)
        try #require(await signals[1].wait())
        #expect(authority.subscriptionStatus(for: TestProductIdentifier.yearly) == familySubscribed)

        let personalExpired = TestSubscriptionStatus(
            productIdentifier: .yearly,
            entitlement: .pro,
            state: .expired,
            ownershipType: .purchased,
            subscriptionGroupID: "group.pro",
            renewalInfo: .init(willAutoRenew: false, expirationReason: .autoRenewDisabled)
        )
        statusSequence.yield(personalExpired)
        try #require(await signals[2].wait())
        #expect(authority.subscriptionStatus(for: TestProductIdentifier.yearly) == familySubscribed)
        #expect(authority.subscriptionStatus(for: .pro) == familySubscribed)

        let familyExpired = TestSubscriptionStatus(
            productIdentifier: .yearly,
            entitlement: .pro,
            state: .expired,
            ownershipType: .familyShared,
            subscriptionGroupID: "group.pro",
            renewalInfo: .init(willAutoRenew: false, expirationReason: .autoRenewDisabled)
        )
        statusSequence.yield(familyExpired)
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
}
