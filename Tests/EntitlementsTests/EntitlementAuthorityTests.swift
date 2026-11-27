//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import Observation
import Testing

@MainActor
@Suite("Entitlement Authority", .timeLimit(.minutes(1)))
struct EntitlementAuthorityTests {
    @Test("Failure entitlement state denies access")
    func failureStateDeniesAccess() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.failure(TestFailure())))
        )

        #expect(!authority.has(.pro))
        #expect(!authority.has(anyOf: [.pro, .lifetime]))
        #expect(!authority.isEntitled(to: TestFeature.sync, given: false))
        #expect(authority.isEntitled(to: TestFeature.sync, given: true))
        #expect(authority.isNotEntitled(to: TestFeature.sync, given: false))
        #expect(!authority.isNotEntitled(to: TestFeature.sync, given: true))
        #expect(authority.isNotEntitled(to: StoreOnlyFeature.archive))
    }

    @Test("In-progress entitlement state denies access")
    func inProgressStateDeniesAccess() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .inProgress)
        )

        #expect(!authority.has(.pro))
        #expect(!authority.has(anyOf: [.pro]))
        #expect(authority.isNotEntitled(to: TestFeature.sync))
    }

    @Test("The public initializer loads cached entitlements without writing them back")
    func initializerLoadsCachedEntitlementsWithoutStoring() {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])), recorder: recorder)
        )

        #expect(authority.has(.pro))
        #expect(!authority.has(.lifetime))
        #expect(recorder.values.isEmpty)
    }

    #if DEBUG
    @Test("Locked debug authorities report no active entitlements")
    func lockedAuthorityReportsNoActiveEntitlements() {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority<TestEntitlement>.locked(
            configuration: makeConfiguration(recorder: recorder)
        )

        #expect(!authority.has(.pro))
        #expect(authority.doesNotHave(.pro))
        #expect(!authority.has(anyOf: [.pro, .lifetime]))
        #expect(authority.doesNotHave(anyOf: [.pro, .lifetime]))
        #expect(authority.isNotEntitled(to: TestFeature.sync))
        #expect(authority.product(for: TestEntitlement.pro) == nil)
        #expect(authority.product(for: TestFeature.sync) == nil)
        #expect(recorder.values.isEmpty)
    }
    #endif

    @Test("Pending and cancelled purchase results do not change cached entitlements")
    func noOpPurchaseResultsDoNotStoreEntitlements() async {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])), recorder: recorder)
        )

        await authority.process(.pending)
        await authority.process(.userCancelled)

        #expect(authority.has(.pro))
        #expect(recorder.values.isEmpty)
    }

    @Test("Cancelled state observations stop rerunning")
    func cancelledStateObservationsStopRerunning() async {
        let authority = EntitlementAuthority<EmptyEntitlement>(
            configuration: makeEmptyConfiguration(),
            store: makeStoreBoundary()
        )
        var productLookups = 0
        let observation = authority.observeState {
            _ = $0.product(for: EmptyProductIdentifier.unused)
            productLookups += 1
        }
        let delivered = TestSignal()
        var liveLookups = 0
        let liveObservation = authority.observeState {
            _ = $0.product(for: EmptyProductIdentifier.unused)
            liveLookups += 1
            if liveLookups == 2 {
                delivered.signal()
            }
        }
        defer {
            observation.cancel()
            liveObservation.cancel()
        }
        observation.cancel()

        await authority.refreshProducts()
        #expect(await delivered.wait())
        #expect(productLookups == 1)
    }

    @Test("State observations run immediately and rerun when read product state changes")
    func stateObservationsRunImmediatelyAndRerunWhenReadProductStateChanges() async {
        let authority = EntitlementAuthority<EmptyEntitlement>(
            configuration: makeEmptyConfiguration(),
            store: makeStoreBoundary()
        )
        var productLookups = 0
        let changed = TestSignal()
        let observation = authority.observeState {
            _ = $0.product(for: EmptyProductIdentifier.unused)
            productLookups += 1
            if productLookups > 1 {
                changed.signal()
            }
        }
        defer {
            observation.cancel()
        }

        #expect(productLookups == 1)

        await authority.refreshProducts()
        #expect(await changed.wait())

        #expect(productLookups == 2)
    }

    @Test("Product lookup returns nil before products load")
    func productLookupReturnsNilBeforeProductsLoad() {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])))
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

    @Test("Deallocating a state observation before a tracked change stops future deliveries")
    func deallocatingStateObservationStopsFutureDeliveries() async throws {
        let authority = makeAuthority(holding: [])
        var observedCount = 0
        var observation: EntitlementAuthorityObservation<TestEntitlement>? = authority.observeState {
            _ = $0.has(.pro)
            observedCount += 1
        }
        weak let weakObservation = observation
        let liveDelivered = TestSignal()
        var liveCount = 0
        let liveObservation = authority.observeState {
            _ = $0.has(.pro)
            liveCount += 1
            if liveCount == 2 {
                liveDelivered.signal()
            }
        }
        defer { liveObservation.cancel() }

        #expect(observedCount == 1)
        observation = nil
        #expect(weakObservation == nil)

        authority.resolve(TransactionFixture(productID: TestProductIdentifier.yearly.id), mappedTo: .pro)
        try #require(await liveDelivered.wait())
        #expect(observedCount == 1)
    }

    @Test("Cancelling a state observation immediately after a change suppresses the pending delivery")
    func cancellingStateObservationAfterChangeSuppressesPendingDelivery() async throws {
        let authority = makeAuthority(holding: [])
        var cancelledCount = 0
        let observation = authority.observeState {
            _ = $0.has(.pro)
            cancelledCount += 1
        }
        let liveDelivered = TestSignal()
        var liveCount = 0
        let liveObservation = authority.observeState {
            _ = $0.has(.pro)
            liveCount += 1
            if liveCount == 2 {
                liveDelivered.signal()
            }
        }
        defer { liveObservation.cancel() }

        authority.resolve(TransactionFixture(productID: TestProductIdentifier.yearly.id), mappedTo: .pro)
        observation.cancel()

        try #require(await liveDelivered.wait())
        #expect(cancelledCount == 1)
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

    @Test("Sync purchase failures are surfaced without refreshing entitlements")
    func syncPurchaseFailuresAreSurfacedWithoutRefreshingEntitlements() async {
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
            try await authority.syncPurchases()
            Issue.record("Syncing purchases should throw.")
        } catch {
            #expect(error is TestFailure)
        }

        #expect(loggedMessages == ["Syncing purchases with the App Store..."])
    }

    #if DEBUG
    @Test("Unlocked debug authorities report the supplied active entitlements")
    func unlockedAuthorityReportsSuppliedEntitlements() {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority<TestEntitlement>.unlocked(
            with: [.pro],
            configuration: makeConfiguration(recorder: recorder)
        )

        #expect(authority.has(.pro))
        #expect(!authority.has(.lifetime))
        #expect(authority.has(anyOf: [.lifetime, .pro]))
        #expect(!authority.has(anyOf: []))
        #expect(authority.doesNotHave(.lifetime))
        #expect(authority.isEntitled(to: TestFeature.sync))
        #expect(authority.isNotEntitled(to: StoreOnlyFeature.archive))
        #expect(recorder.values.isEmpty)
    }
    #endif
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
