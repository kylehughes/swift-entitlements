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
@Suite("Entitlement Authority", .timeLimit(.minutes(1)))
struct EntitlementAuthorityTests {
    @Test("In-progress entitlement state denies access")
    func inProgressStateDeniesAccess() {
        let authority = EntitlementAuthority<TestEntitlement>(configuration: .ephemeral())

        #expect(!authority.has(.pro))
        #expect(!authority.has(anyOf: [.pro]))
        #expect(!authority.isEntitled(to: StoreOnlyFeature.archive))
        #expect(!authority.isEntitled(to: TestFeature.sync, given: false))
        #expect(authority.isEntitled(to: TestFeature.sync, given: true))
    }

    @Test("The public initializer loads cached entitlements without writing them back")
    func initializerLoadsCachedEntitlementsWithoutStoring() {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: [.pro], recorder: recorder)
        )

        #expect(authority.has(.pro))
        #expect(!authority.has(.lifetime))
        #expect(recorder.values.isEmpty)
    }

    #if DEBUG
    @Test("Inert preview authority seeds entitlements, purchases, and subscription statuses and resists StoreKit operations")
    func previewAuthoritySeedsStateAndStaysInert() async throws {
        let expiration = Date(timeIntervalSince1970: 50_000)
        let status = TestSubscriptionStatus(
            productIdentifier: .yearly,
            entitlement: .pro,
            state: .inGracePeriod,
            subscriptionGroupID: TestSubscriptionGroupIdentifier.pro.rawValue,
            renewalInfo: .init(willAutoRenew: true, isInBillingRetry: true)
        )

        let emptyPreview = EntitlementAuthority<TestEntitlement>.preview()
        #expect(emptyPreview.hasConfirmedEntitlements)
        #expect(!emptyPreview.has(.pro))
        #expect(!emptyPreview.has(anyOf: [.pro, .lifetime]))
        #expect(!emptyPreview.isEntitled(to: StoreOnlyFeature.archive))
        #expect(emptyPreview.product(for: TestEntitlement.pro) == nil)
        #expect(emptyPreview.subscriptionStatuses.isEmpty)

        let seeded = EntitlementAuthority<TestEntitlement>.preview(
            entitlements: [.lifetime],
            purchases: [
                .init(.yearly, granting: .pro, ownership: .purchased, expirationDate: expiration),
                .init(.monthly, granting: .pro, ownership: .familyShared),
            ],
            subscriptionStatuses: [status]
        )

        #expect(seeded.hasConfirmedEntitlements)
        #expect(seeded.has(.lifetime))
        #expect(seeded.has(.pro))
        #expect(seeded.has(anyOf: [.lifetime, .pro]))
        #expect(!seeded.has(anyOf: []))
        #expect(seeded.isEntitled(to: StoreOnlyFeature.archive))
        #expect(seeded.hasActivePurchase(of: .yearly))
        #expect(!seeded.hasActivePurchase(of: .monthly))
        #expect(seeded.ownershipTypes(for: TestProductIdentifier.yearly) == [.purchased])
        #expect(seeded.ownershipTypes(for: TestProductIdentifier.monthly) == [.familyShared])
        #expect(seeded.ownershipTypes(for: TestEntitlement.pro) == [.purchased, .familyShared])
        #expect(!seeded.isFamilyShared(.pro))
        #expect(seeded.expirationDate(for: TestProductIdentifier.yearly) == expiration)
        #expect(seeded.subscriptionStatus(for: TestProductIdentifier.yearly) == status)
        #expect(seeded.subscriptionStatus(for: TestEntitlement.pro) == status)

        // Lifecycle, refresh, restore, and transaction processing must stay completely inert without mutating state.
        let observedMutation = Mutex(false)
        withObservationTracking {
            _ = seeded.isStarted
            _ = seeded.products
        } onChange: {
            observedMutation.withLock { $0 = true }
        }

        let didFinish = Mutex(false)
        let fixture = TransactionFixture(
            id: 42,
            onFinish: { didFinish.withLock { $0 = true } },
            productID: TestProductIdentifier.lifetime.rawValue
        )

        await seeded.start()
        await seeded.refreshProducts()
        await seeded.refreshEntitlements()
        try await seeded.restorePurchases()
        await seeded.process(.pending)
        let finishTasks = await seeded.processTransactionEvent(
            .verified(fixture, mappedTo: .lifetime),
            refreshingWith: transactionResults([])
        )
        _ = seeded.resolve(fixture, mappedTo: .lifetime)
        seeded.stop()

        #expect(!seeded.isStarted)
        #expect(!observedMutation.withLock { $0 })
        #expect(finishTasks.isEmpty)
        #expect(!didFinish.withLock { $0 })
        #expect(seeded.hasConfirmedEntitlements)
        #expect(seeded.has(.lifetime))
        #expect(seeded.has(.pro))
        #expect(seeded.hasActivePurchase(of: .yearly))
        #expect(seeded.expirationDate(for: TestProductIdentifier.yearly) == expiration)
        #expect(seeded.subscriptionStatus(for: TestEntitlement.pro) == status)
    }
    #endif

    @Test("Pending and cancelled purchase results do not change cached entitlements")
    func noOpPurchaseResultsDoNotStoreEntitlements() async {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: [.pro], recorder: recorder)
        )

        await authority.process(.pending)
        await authority.process(.userCancelled)

        #expect(authority.has(.pro))
        #expect(recorder.values.isEmpty)
    }

    @Test("Standard Observations tracks product state changes on EntitlementAuthority")
    func observationsTracksProductStateChanges() async throws {
        let authority = EntitlementAuthority<EmptyEntitlement>(
            configuration: makeEmptyConfiguration(),
            store: makeStoreBoundary()
        )
        let initialSeen = TestSignal()
        let changed = TestSignal()
        var states: [Bool] = []

        let task = Task { @MainActor in
            for await isInProgress in Observations({ authority.products.isInProgress }) {
                states.append(isInProgress)
                if states.count == 1 {
                    initialSeen.signal()
                } else if states.count == 2 {
                    changed.signal()
                    break
                }
            }
        }
        do {
            try #require(await initialSeen.wait())
            #expect(states == [true])

            await authority.refreshProducts()
            try #require(await changed.wait())
            #expect(states == [true, false])
            task.cancel()
            await task.value
        } catch {
            task.cancel()
            await task.value
            throw error
        }
    }

    @Test("Storefront updates refresh products while started and stop when stopped")
    func storefrontUpdatesRefreshProductsWhileStarted() async throws {
        let storefrontReady = TestSignal()
        let storefrontSecondWait = TestSignal()
        let storefrontExited = TestSignal()
        let waitCount = Mutex(0)
        let productLoads = Mutex(0)

        let storefrontSequence = GatedAsyncSequence<Void>(
            onConsumerWaiting: {
                let count = waitCount.withLock { value -> Int in
                    value += 1
                    return value
                }
                if count == 1 {
                    storefrontReady.signal()
                } else if count == 2 {
                    storefrontSecondWait.signal()
                }
            },
            onIteratorDeinit: { storefrontExited.signal() }
        )
        let authority = EntitlementAuthority<EmptyEntitlement>(
            configuration: makeEmptyConfiguration(),
            store: makeStoreBoundary(
                loadProducts: { _ in
                    productLoads.withLock { $0 += 1 }
                    return []
                },
                storefrontUpdates: { storefrontSequence }
            )
        )
        defer {
            authority.stop()
            storefrontSequence.finish()
        }

        await authority.start()
        try #require(await storefrontReady.wait())
        let loadsAfterStart = productLoads.withLock { $0 }

        storefrontSequence.yield(())
        try #require(await storefrontSecondWait.wait())

        #expect(productLoads.withLock { $0 } == loadsAfterStart + 1)

        authority.stop()
        storefrontSequence.yield(())
        try #require(await storefrontExited.wait())
        #expect(productLoads.withLock { $0 } == loadsAfterStart + 1)
    }

    @Test("Product lookup returns nil before products load")
    func productLookupReturnsNilBeforeProductsLoad() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: [.pro])
        )

        #expect(authority.product(for: TestProductIdentifier.yearly) == nil)
        #expect(authority.product(for: TestEntitlement.pro) == nil)
        #expect(authority.product(for: TestFeature.sync) == nil)
    }

    @Test("Refresh entitlements respects the app StoreKit loading policy")
    func refreshEntitlementsRespectsAppStoreKitLoadingPolicy() async {
        var loggedMessages: [String] = []
        let authority = EntitlementAuthority<EmptyEntitlement>(
            configuration: makeEmptyConfiguration(logDebug: { loggedMessages.append($0) })
        )

        await authority.refreshEntitlements()

        #expect(loggedMessages == ["Skipped loading entitlements from StoreKit."])
    }

    @Test("Restore purchases syncs with the App Store and refreshes entitlements")
    func restorePurchasesSyncsAndRefreshesEntitlements() async throws {
        var didSyncPurchases = false
        var loggedMessages: [String] = []
        let authority = EntitlementAuthority<EmptyEntitlement>(
            configuration: makeEmptyConfiguration(
                logDebug: { loggedMessages.append($0) },
                syncPurchasesWithAppStore: {
                    didSyncPurchases = true
                }
            )
        )

        try await authority.restorePurchases()

        #expect(didSyncPurchases)
        #expect(loggedMessages == [
            "Syncing purchases with the App Store...",
            "Skipped loading entitlements from StoreKit.",
            "Finished syncing purchases with the App Store.",
        ])
    }

    @Test("Starting and stopping controls transaction observation lifecycle")
    func startAndStopControlTransactionObservationLifecycle() async {
        let authority = EntitlementAuthority<EmptyEntitlement>(
            configuration: makeEmptyConfiguration(),
            store: makeStoreBoundary()
        )
        defer { authority.stop() }

        #expect(!authority.isStarted)

        await authority.start()

        #expect(authority.isStarted)

        await authority.start()

        #expect(authority.isStarted)

        authority.stop()
        authority.stop()

        #expect(!authority.isStarted)
    }

    @Test("Observing isStarted tracks start and stop transitions and suppresses no-op writes")
    func observingIsStartedTracksTransitionsAndSuppressesNoOps() async {
        let authority = EntitlementAuthority<EmptyEntitlement>(
            configuration: makeEmptyConfiguration(),
            store: makeStoreBoundary()
        )
        defer { authority.stop() }

        let startProbe = IsStartedObservationProbe()
        startProbe.track(on: authority)
        authority.stop()
        #expect(startProbe.count == 0)

        await authority.start()
        #expect(startProbe.count == 1)
        #expect(startProbe.preChangeValue == false)
        #expect(authority.isStarted)

        let stopProbe = IsStartedObservationProbe()
        stopProbe.track(on: authority)
        await authority.start()
        #expect(stopProbe.count == 0)

        authority.stop()
        #expect(stopProbe.count == 1)
        #expect(stopProbe.preChangeValue == true)
        #expect(!authority.isStarted)
    }

    @Test("Stopping during startup cancels transaction observation")
    func stoppingDuringStartupCancelsTransactionObservation() async {
        var authority: EntitlementAuthority<EmptyEntitlement>?
        var loggedMessages: [String] = []
        var hasStoppedOnce = false
        authority = EntitlementAuthority<EmptyEntitlement>(
            configuration: makeEmptyConfiguration(
                shouldLoadCurrentEntitlementsFromStoreKit: {
                    guard !hasStoppedOnce else {
                        return false
                    }
                    hasStoppedOnce = true
                    authority?.stop()
                    return false
                },
                logDebug: { loggedMessages.append($0) }
            ),
            store: makeStoreBoundary()
        )
        defer { authority?.stop() }

        await authority?.start()

        #expect(loggedMessages.contains("Observing transaction updates..."))
        #expect(authority?.isStarted == false)

        await authority?.start()

        #expect(authority?.isStarted == true)
    }

    @Test("Transaction observation begins before entitlement resolution")
    func transactionObservationBeginsBeforeEntitlementResolution() async {
        var loggedMessages: [String] = []
        var observationLoggedBeforeResolution = false
        let authority = EntitlementAuthority<EmptyEntitlement>(
            configuration: makeEmptyConfiguration(
                shouldLoadCurrentEntitlementsFromStoreKit: {
                    observationLoggedBeforeResolution = loggedMessages.contains("Observing transaction updates...")
                    return false
                },
                logDebug: { loggedMessages.append($0) }
            ),
            store: makeStoreBoundary()
        )
        defer { authority.stop() }

        await authority.start()

        #expect(observationLoggedBeforeResolution)
    }

    @Test("Restore purchase failures are surfaced without refreshing entitlements")
    func restorePurchaseFailuresAreSurfacedWithoutRefreshingEntitlements() async {
        var loggedMessages: [String] = []
        let authority = EntitlementAuthority<EmptyEntitlement>(
            configuration: makeEmptyConfiguration(
                logDebug: { loggedMessages.append($0) },
                syncPurchasesWithAppStore: {
                    throw TestFailure()
                }
            )
        )

        do {
            try await authority.restorePurchases()
            Issue.record("Restoring purchases should throw.")
        } catch {
            #expect(error is TestFailure)
        }

        #expect(loggedMessages == ["Syncing purchases with the App Store..."])
    }
}

@MainActor
private final class IsStartedObservationProbe {
    private(set) var count = 0
    private(set) var preChangeValue: Bool?

    func track(on authority: EntitlementAuthority<EmptyEntitlement>) {
        withObservationTracking {
            _ = authority.isStarted
        } onChange: {
            MainActor.assumeIsolated {
                self.count += 1
                self.preChangeValue = authority.isStarted
            }
        }
    }
}
