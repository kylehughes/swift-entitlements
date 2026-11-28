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
@Suite("Entitlement Authority Provenance and Confirmation", .timeLimit(.minutes(1)))
struct EntitlementAuthorityProvenanceTests {
    @Test("Confirmation starts false for cached, in-progress, and failed initial states")
    func confirmationStartsFalseAcrossInitialStates() {
        let cached = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])))
        )
        let inProgress = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .inProgress)
        )
        let failed = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.failure(TestFailure())))
        )

        #expect(!cached.hasConfirmedEntitlements)
        #expect(!inProgress.hasConfirmedEntitlements)
        #expect(!failed.hasConfirmedEntitlements)

        #expect(cached.ownershipTypes(for: TestProductIdentifier.yearly).isEmpty)
        #expect(cached.ownershipTypes(for: TestEntitlement.pro).isEmpty)
        #expect(!cached.hasAccess(from: TestProductIdentifier.yearly, ownership: .purchased))
        #expect(!cached.isFamilyShared(.pro))
        #expect(cached.expirationDate(for: TestProductIdentifier.yearly) == nil)
    }

    #if DEBUG
    @Test("Debug locked and unlocked authorities start unconfirmed with no provenance")
    func debugAuthoritiesStartUnconfirmedWithoutProvenance() {
        let locked = EntitlementAuthority<TestEntitlement>.locked(configuration: makeConfiguration())
        let unlocked = EntitlementAuthority<TestEntitlement>.unlocked(with: [.pro], configuration: makeConfiguration())

        #expect(!locked.hasConfirmedEntitlements)
        #expect(!unlocked.hasConfirmedEntitlements)
        #expect(unlocked.ownershipTypes(for: TestProductIdentifier.yearly).isEmpty)
        #expect(unlocked.ownershipTypes(for: TestEntitlement.pro).isEmpty)
        #expect(!unlocked.hasAccess(from: TestProductIdentifier.yearly, ownership: .purchased))
        #expect(!unlocked.isFamilyShared(.pro))
        #expect(unlocked.expirationDate(for: TestProductIdentifier.yearly) == nil)
    }
    #endif

    @Test("Direct delivery and skipped refresh never set hasConfirmedEntitlements")
    func directDeliveryAndSkippedRefreshLeaveUnconfirmed() async {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(
                cachedEntitlements: .inProgress,
                shouldLoadCurrentEntitlementsFromStoreKit: { false }
            )
        )
        let yearly = TransactionFixture(
            expirationDate: .distantFuture,
            id: 1,
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable
        )

        authority.resolve(yearly, mappedTo: .pro)
        #expect(authority.has(.pro))
        #expect(authority.hasPurchased(.yearly))
        #expect(!authority.hasConfirmedEntitlements)

        await authority.refreshEntitlements()
        #expect(!authority.hasConfirmedEntitlements)

        await authority.processTransactionEvent(
            .verified(TransactionFixture(id: 2, productID: TestProductIdentifier.lifetime.id), mappedTo: .lifetime),
            refreshingWith: transactionResults([])
        )
        #expect(authority.has(.lifetime))
        #expect(!authority.hasConfirmedEntitlements)
    }

    @Test("Cancelled or superseded reconciliations never confirm entitlements")
    func cancelledOrSupersededReconciliationNeverConfirms() async throws {
        let firstWaiting = TestSignal()
        let secondWaiting = TestSignal()
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.success([.pro])))
        )

        let firstStream = GatedAsyncSequence<TestTransactionResult>(onConsumerWaiting: { firstWaiting.signal() })
        let firstPass = Task { await authority.processCurrentEntitlements(firstStream) }
        defer {
            firstPass.cancel()
            firstStream.finish()
        }
        try #require(await firstWaiting.wait())

        let secondStream = GatedAsyncSequence<TestTransactionResult>(onConsumerWaiting: { secondWaiting.signal() })
        let secondPass = Task { await authority.processCurrentEntitlements(secondStream) }
        defer {
            secondPass.cancel()
            secondStream.finish()
        }
        try #require(await secondWaiting.wait())

        // First pass is superseded; finishing it must not confirm.
        firstStream.finish()
        _ = await firstPass.value
        #expect(!authority.hasConfirmedEntitlements)

        // Second pass is cancelled before completion; it must not confirm.
        secondPass.cancel()
        secondStream.finish()
        _ = await secondPass.value
        #expect(!authority.hasConfirmedEntitlements)

        // A completed pass finally confirms entitlements.
        await authority.processCurrentEntitlements(transactionResults([]))
        #expect(authority.hasConfirmedEntitlements)
    }

    @Test("Confirming unchanged cached entitlements notifies confirmation observers without entitlement observers or cache writes")
    func confirmationOnlyUpdateSkipsEntitlementObserversAndCacheWrites() async {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(
                cachedEntitlements: .completed(.success([.pro])),
                recorder: recorder
            )
        )
        let unverified = TransactionFixture(id: 1, productID: TestProductIdentifier.yearly.id)

        let confirmationChanged = Mutex(0)
        withObservationTracking {
            _ = authority.hasConfirmedEntitlements
        } onChange: {
            confirmationChanged.withLock { $0 += 1 }
        }

        let entitlementChanged = Mutex(0)
        withObservationTracking {
            _ = authority.entitlements
        } onChange: {
            entitlementChanged.withLock { $0 += 1 }
        }

        let purchaseChanged = Mutex(0)
        withObservationTracking {
            _ = authority.hasPurchased(.yearly)
        } onChange: {
            purchaseChanged.withLock { $0 += 1 }
        }

        let ownershipChanged = Mutex(0)
        withObservationTracking {
            _ = authority.ownershipTypes(for: TestEntitlement.pro)
        } onChange: {
            ownershipChanged.withLock { $0 += 1 }
        }

        let expirationChanged = Mutex(0)
        withObservationTracking {
            _ = authority.expirationDate(for: TestProductIdentifier.yearly)
        } onChange: {
            expirationChanged.withLock { $0 += 1 }
        }

        await authority.processCurrentEntitlements(transactionResults([
            .unverified(unverified, mappedTo: .pro, error: TestFailure()),
        ]))

        #expect(authority.hasConfirmedEntitlements)
        #expect(authority.has(.pro))
        #expect(confirmationChanged.withLock { $0 } == 1)
        #expect(entitlementChanged.withLock { $0 } == 0)
        #expect(purchaseChanged.withLock { $0 } == 0)
        #expect(ownershipChanged.withLock { $0 } == 0)
        #expect(expirationChanged.withLock { $0 } == 0)
        #expect(recorder.values.isEmpty)

        // A second identical reconciliation must not re-fire confirmation observers.
        let secondConfirmationChanged = Mutex(0)
        withObservationTracking {
            _ = authority.hasConfirmedEntitlements
        } onChange: {
            secondConfirmationChanged.withLock { $0 += 1 }
        }

        await authority.processCurrentEntitlements(transactionResults([
            .unverified(unverified, mappedTo: .pro, error: TestFailure()),
        ]))
        #expect(secondConfirmationChanged.withLock { $0 } == 0)
    }

    @Test("Ownership queries report personal, family-shared, and other ownership types accurately")
    func ownershipQueriesReportAllOwnershipTypes() async {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(
                cachedEntitlements: .inProgress,
                shouldLoadCurrentEntitlementsFromStoreKit: { false }
            )
        )

        var familySharedYearly = TransactionFixture(
            id: 1,
            ownershipType: .familyShared,
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable
        )
        authority.resolve(familySharedYearly, mappedTo: .pro)

        #expect(authority.ownershipTypes(for: TestProductIdentifier.yearly) == [.familyShared])
        #expect(authority.ownershipTypes(for: TestEntitlement.pro) == [.familyShared])
        #expect(authority.hasAccess(from: TestProductIdentifier.yearly, ownership: .familyShared))
        #expect(!authority.hasAccess(from: TestProductIdentifier.yearly, ownership: .purchased))
        #expect(authority.isFamilyShared(.pro))
        #expect(!authority.hasPurchased(.yearly))

        // Adding a non-purchased, non-family-shared ownership keeps isFamilyShared true.
        let assignedMonthly = TransactionFixture(
            id: 2,
            ownershipType: .assigned,
            productID: TestProductIdentifier.monthly.id,
            productType: .autoRenewable
        )
        authority.resolve(assignedMonthly, mappedTo: .pro)

        #expect(authority.ownershipTypes(for: TestProductIdentifier.monthly) == [.assigned])
        #expect(authority.ownershipTypes(for: TestEntitlement.pro) == [.familyShared, .assigned])
        #expect(authority.hasAccess(from: TestProductIdentifier.monthly, ownership: .assigned))
        #expect(authority.isFamilyShared(.pro))

        // Adding a personal purchase on another product for the same entitlement makes isFamilyShared false.
        var purchasedMonthly = TransactionFixture(
            id: 3,
            ownershipType: .purchased,
            productID: TestProductIdentifier.monthly.id,
            productType: .autoRenewable
        )
        authority.resolve(purchasedMonthly, mappedTo: .pro)

        #expect(authority.ownershipTypes(for: TestProductIdentifier.monthly) == [.assigned, .purchased])
        #expect(authority.ownershipTypes(for: TestEntitlement.pro) == [.familyShared, .assigned, .purchased])
        #expect(!authority.isFamilyShared(.pro))
        #expect(authority.hasPurchased(.monthly))

        // Revoking the personal purchase restores isFamilyShared to true while preserving access.
        purchasedMonthly.revocationDate = Date(timeIntervalSince1970: 500)
        authority.resolve(purchasedMonthly, mappedTo: .pro)

        #expect(authority.has(.pro))
        #expect(!authority.hasPurchased(.monthly))
        #expect(authority.ownershipTypes(for: TestProductIdentifier.monthly) == [.assigned])
        #expect(authority.isFamilyShared(.pro))

        // Revoking the family-shared purchase leaves only assigned ownership, so isFamilyShared becomes false.
        familySharedYearly.revocationDate = Date(timeIntervalSince1970: 600)
        authority.resolve(familySharedYearly, mappedTo: .pro)

        #expect(authority.has(.pro))
        #expect(authority.ownershipTypes(for: TestProductIdentifier.yearly).isEmpty)
        #expect(authority.ownershipTypes(for: TestEntitlement.pro) == [.assigned])
        #expect(!authority.isFamilyShared(.pro))
    }

    @Test("Auto-renewable subscriptions in billing grace keep access even when reported expiration date is in the past")
    func billingGraceSubscriptionPreservesAccessWhileReportingPastExpirationDate() async {
        let baseDate = Date(timeIntervalSince1970: 10_000)
        let pastExpiration = baseDate.addingTimeInterval(-300)
        let clock = Mutex(baseDate)
        let store = EntitlementAuthority<TestEntitlement>.StoreBoundary(
            currentEntitlements: { AsyncStream { $0.finish() } },
            loadProducts: { _ in [] },
            now: { clock.withLock { $0 } },
            statusUpdates: { AsyncStream { $0.finish() } },
            transactionUpdates: { AsyncStream { $0.finish() } }
        )
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(
                cachedEntitlements: .inProgress,
                shouldLoadCurrentEntitlementsFromStoreKit: { false }
            ),
            store: store
        )

        let graceSubscription = TransactionFixture(
            expirationDate: pastExpiration,
            id: 1,
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable,
            purchaseDate: baseDate.addingTimeInterval(-3_600)
        )
        await authority.processCurrentEntitlements(transactionResults([
            .verified(graceSubscription, mappedTo: .pro),
        ]))

        #expect(authority.hasConfirmedEntitlements)
        #expect(authority.has(.pro))
        #expect(authority.hasPurchased(.yearly))
        #expect(authority.ownershipTypes(for: TestProductIdentifier.yearly) == [.purchased])
        #expect(authority.expirationDate(for: TestProductIdentifier.yearly) == pastExpiration)

        // Advance clock far past expiration and trigger another publication; auto-renewable grace access MUST remain.
        clock.withLock { $0 = baseDate.addingTimeInterval(86_400) }
        authority.resolve(
            TransactionFixture(id: 2, productID: TestProductIdentifier.lifetime.id, purchaseDate: baseDate),
            mappedTo: .lifetime
        )

        #expect(authority.has(.pro))
        #expect(authority.hasPurchased(.yearly))
        #expect(authority.expirationDate(for: TestProductIdentifier.yearly) == pastExpiration)
        #expect(authority.has(.lifetime))
        #expect(authority.expirationDate(for: TestProductIdentifier.lifetime) == nil)
    }

    @Test("Non-renewing subscription reports its cutoff until elapsed and drops expiration when lapsed")
    func nonRenewingSubscriptionReportsCutoffUntilElapsed() {
        let start = Date(timeIntervalSince1970: 1_000)
        let cutoff = start.addingTimeInterval(120)
        let clock = Mutex(start)
        let store = EntitlementAuthority<TestEntitlement>.StoreBoundary(
            currentEntitlements: { AsyncStream { $0.finish() } },
            loadProducts: { _ in [] },
            now: { clock.withLock { $0 } },
            statusUpdates: { AsyncStream { $0.finish() } },
            transactionUpdates: { AsyncStream { $0.finish() } }
        )
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(
                cachedEntitlements: .inProgress,
                shouldLoadCurrentEntitlementsFromStoreKit: { false }
            ),
            store: store
        )

        let pass = TransactionFixture(
            expirationDate: cutoff,
            id: 1,
            productID: TestProductIdentifier.monthly.id,
            productType: .nonRenewable,
            purchaseDate: start
        )
        authority.resolve(pass, mappedTo: .pro)

        #expect(authority.has(.pro))
        #expect(authority.expirationDate(for: TestProductIdentifier.monthly) == cutoff)
        #expect(authority.ownershipTypes(for: TestProductIdentifier.monthly) == [.purchased])

        clock.withLock { $0 = cutoff }
        authority.resolve(
            TransactionFixture(id: 2, productID: TestProductIdentifier.lifetime.id, purchaseDate: cutoff),
            mappedTo: .lifetime
        )

        #expect(!authority.has(.pro))
        #expect(authority.expirationDate(for: TestProductIdentifier.monthly) == nil)
        #expect(authority.ownershipTypes(for: TestProductIdentifier.monthly).isEmpty)
        #expect(authority.ownershipTypes(for: TestEntitlement.pro).isEmpty)
    }

    @Test("Multiple active ownership records aggregate expiration using latest date or nil when any is non-expiring")
    func multipleOwnershipRecordsAggregateExpirationDeterministically() async {
        let earlier = Date(timeIntervalSince1970: 10_000_000_000)
        let later = Date(timeIntervalSince1970: 20_000_000_000)
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(
                cachedEntitlements: .inProgress,
                shouldLoadCurrentEntitlementsFromStoreKit: { false }
            )
        )

        let purchasedEarlier = TransactionFixture(
            expirationDate: earlier,
            id: 1,
            ownershipType: .purchased,
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable
        )
        var familyLater = TransactionFixture(
            expirationDate: later,
            id: 2,
            ownershipType: .familyShared,
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable
        )

        authority.resolve(purchasedEarlier, mappedTo: .pro)
        authority.resolve(familyLater, mappedTo: .pro)
        #expect(authority.expirationDate(for: TestProductIdentifier.yearly) == later)

        // Adding a non-expiring active record for the same product overrides any expiring record with nil.
        var assignedNonExpiring = TransactionFixture(
            expirationDate: nil,
            id: 3,
            ownershipType: .assigned,
            productID: TestProductIdentifier.yearly.id,
            productType: .nonConsumable
        )
        authority.resolve(assignedNonExpiring, mappedTo: .pro)
        #expect(authority.expirationDate(for: TestProductIdentifier.yearly) == nil)

        // Revoking the non-expiring record restores the latest expiring date among remaining records.
        assignedNonExpiring.revocationDate = Date(timeIntervalSince1970: 200)
        authority.resolve(assignedNonExpiring, mappedTo: .pro)
        #expect(authority.expirationDate(for: TestProductIdentifier.yearly) == later)

        // Revoking the later expiring record falls back to the earlier record's expiration date.
        familyLater.revocationDate = Date(timeIntervalSince1970: 300)
        authority.resolve(familyLater, mappedTo: .pro)
        #expect(authority.expirationDate(for: TestProductIdentifier.yearly) == earlier)
    }

    @Test("Simultaneous access changes fire multi-key-path observers once with coherent pre- and post-change snapshots")
    func simultaneousAccessChangesFireMultiKeyPathObserverOnceWithCoherentSnapshot() async {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .inProgress)
        )
        let expiration = Date(timeIntervalSince1970: 15_000_000_000)

        struct FullSnapshot: Equatable {
            let confirmed: Bool
            let expiration: Date?
            let hasPro: Bool
            let hasPurchasedYearly: Bool
            let isFamilyShared: Bool
            let productOwnerships: Set<Transaction.OwnershipType>
        }

        var onChangeCount = 0
        var preChangeSnapshot: FullSnapshot?
        withObservationTracking {
            _ = authority.has(.pro)
            _ = authority.hasConfirmedEntitlements
            _ = authority.hasPurchased(.yearly)
            _ = authority.ownershipTypes(for: TestProductIdentifier.yearly)
            _ = authority.isFamilyShared(.pro)
            _ = authority.expirationDate(for: TestProductIdentifier.yearly)
        } onChange: {
            MainActor.assumeIsolated {
                onChangeCount += 1
                preChangeSnapshot = FullSnapshot(
                    confirmed: authority.hasConfirmedEntitlements,
                    expiration: authority.expirationDate(for: TestProductIdentifier.yearly),
                    hasPro: authority.has(.pro),
                    hasPurchasedYearly: authority.hasPurchased(.yearly),
                    isFamilyShared: authority.isFamilyShared(.pro),
                    productOwnerships: authority.ownershipTypes(for: TestProductIdentifier.yearly)
                )
            }
        }

        let yearly = TransactionFixture(
            expirationDate: expiration,
            id: 1,
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable
        )
        await authority.processCurrentEntitlements(transactionResults([.verified(yearly, mappedTo: .pro)]))

        #expect(onChangeCount == 1)
        #expect(
            preChangeSnapshot == FullSnapshot(
                confirmed: false,
                expiration: nil,
                hasPro: false,
                hasPurchasedYearly: false,
                isFamilyShared: false,
                productOwnerships: []
            )
        )
        #expect(authority.has(.pro))
        #expect(authority.hasConfirmedEntitlements)
        #expect(authority.hasPurchased(.yearly))
        #expect(authority.ownershipTypes(for: TestProductIdentifier.yearly) == [.purchased])
        #expect(!authority.isFamilyShared(.pro))
        #expect(authority.expirationDate(for: TestProductIdentifier.yearly) == expiration)
    }

    @Test("Expiration-only renewal updates notify expiration observers without notifying other access observers or writing cache")
    func expirationOnlyUpdateIsolatesObserversAndSkipsCache() async {
        let recorder = EntitlementStateRecorder()
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(
                cachedEntitlements: .inProgress,
                recorder: recorder,
                shouldLoadCurrentEntitlementsFromStoreKit: { false }
            )
        )
        let firstExpiration = Date(timeIntervalSince1970: 10_000_000_000)
        let secondExpiration = Date(timeIntervalSince1970: 20_000_000_000)

        let initial = TransactionFixture(
            expirationDate: firstExpiration,
            id: 1,
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable,
            purchaseDate: Date(timeIntervalSince1970: 100)
        )
        await authority.processCurrentEntitlements(transactionResults([.verified(initial, mappedTo: .pro)]))
        #expect(recorder.values.count == 1)

        let entitlementsCount = Mutex(0)
        let confirmationCount = Mutex(0)
        let purchasesCount = Mutex(0)
        let productOwnershipCount = Mutex(0)
        let entitlementOwnershipCount = Mutex(0)
        let expirationCount = Mutex(0)

        withObservationTracking { _ = authority.entitlements } onChange: { entitlementsCount.withLock { $0 += 1 } }
        withObservationTracking { _ = authority.hasConfirmedEntitlements } onChange: { confirmationCount.withLock { $0 += 1 } }
        withObservationTracking { _ = authority.hasPurchased(.yearly) } onChange: { purchasesCount.withLock { $0 += 1 } }
        withObservationTracking { _ = authority.ownershipTypes(for: TestProductIdentifier.yearly) } onChange: {
            productOwnershipCount.withLock { $0 += 1 }
        }
        withObservationTracking { _ = authority.ownershipTypes(for: TestEntitlement.pro) } onChange: {
            entitlementOwnershipCount.withLock { $0 += 1 }
        }
        withObservationTracking { _ = authority.expirationDate(for: TestProductIdentifier.yearly) } onChange: {
            expirationCount.withLock { $0 += 1 }
        }

        let renewal = TransactionFixture(
            expirationDate: secondExpiration,
            id: 2,
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )
        authority.resolve(renewal, mappedTo: .pro)

        #expect(authority.expirationDate(for: TestProductIdentifier.yearly) == secondExpiration)
        #expect(expirationCount.withLock { $0 } == 1)
        #expect(entitlementsCount.withLock { $0 } == 0)
        #expect(confirmationCount.withLock { $0 } == 0)
        #expect(purchasesCount.withLock { $0 } == 0)
        #expect(productOwnershipCount.withLock { $0 } == 0)
        #expect(entitlementOwnershipCount.withLock { $0 } == 0)
        #expect(recorder.values.count == 1)
    }
}
