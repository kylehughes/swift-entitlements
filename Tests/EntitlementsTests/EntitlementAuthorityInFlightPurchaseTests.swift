//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
@testable import EntitlementsUI
import Foundation
import Observation
import StoreKit
import Synchronization
import Testing

@MainActor
@Suite("Entitlement Authority In-Flight Purchases", .timeLimit(.minutes(1)))
struct EntitlementAuthorityInFlightPurchaseTests {
    @Test("In-flight purchase queries start false and reflect product, entitlement, and feature routing")
    func inFlightPurchaseQueriesReflectProductEntitlementAndFeatureRouting() {
        let authority = makeAuthority()

        #expect(!authority.isPurchasing)
        #expect(!authority.isPurchasing(TestProductIdentifier.monthly))
        #expect(!authority.isPurchasing(TestProductIdentifier.yearly))
        #expect(!authority.isPurchasing(TestProductIdentifier.lifetime))
        #expect(!authority.isPurchasing(TestEntitlement.pro))
        #expect(!authority.isPurchasing(TestEntitlement.lifetime))
        #expect(!authority.isPurchasing(TestFeature.sync))
        #expect(!authority.isPurchasing(TestFeature.export))

        // `.yearly` is the preferred product for `.pro` (and therefore `TestFeature.sync`).
        authority.beginPurchase(for: TestProductIdentifier.yearly.id)
        #expect(authority.isPurchasing)
        #expect(authority.isPurchasing(TestProductIdentifier.yearly))
        #expect(!authority.isPurchasing(TestProductIdentifier.monthly))
        #expect(authority.isPurchasing(TestEntitlement.pro))
        #expect(!authority.isPurchasing(TestEntitlement.lifetime))
        #expect(authority.isPurchasing(TestFeature.sync))
        #expect(!authority.isPurchasing(TestFeature.export))

        // `.lifetime` is the preferred product for `.lifetime` (and therefore `TestFeature.export`).
        authority.beginPurchase(for: TestProductIdentifier.lifetime.id)
        #expect(authority.isPurchasing(TestProductIdentifier.yearly))
        #expect(authority.isPurchasing(TestProductIdentifier.lifetime))
        #expect(authority.isPurchasing(TestEntitlement.lifetime))
        #expect(authority.isPurchasing(TestFeature.export))

        authority.endPurchase(for: TestProductIdentifier.yearly.id)
        #expect(authority.isPurchasing)
        #expect(!authority.isPurchasing(TestProductIdentifier.yearly))
        #expect(!authority.isPurchasing(TestEntitlement.pro))
        #expect(!authority.isPurchasing(TestFeature.sync))
        #expect(authority.isPurchasing(TestFeature.export))

        authority.endPurchase(for: TestProductIdentifier.lifetime.id)
        #expect(!authority.isPurchasing)
        #expect(!authority.isPurchasing(TestFeature.export))
    }

    @Test("Overlapping purchases of the same product reference-count cleanly and clamp safely at zero")
    func overlappingPurchasesReferenceCountAndClampAtZero() {
        let authority = makeAuthority()

        // Extra endPurchase before any beginPurchase is a safe no-op with no Observation change.
        let strayEndNotifications = Mutex(0)
        withObservationTracking { _ = authority.isPurchasing } onChange: {
            strayEndNotifications.withLock { $0 += 1 }
        }
        authority.endPurchase(for: TestProductIdentifier.monthly.id)
        #expect(!authority.isPurchasing)
        #expect(strayEndNotifications.withLock { $0 } == 0)

        let firstBeginNotifications = Mutex(0)
        withObservationTracking { _ = authority.isPurchasing(TestProductIdentifier.monthly) } onChange: {
            firstBeginNotifications.withLock { $0 += 1 }
        }
        authority.beginPurchase(for: TestProductIdentifier.monthly.id)
        #expect(authority.isPurchasing(TestProductIdentifier.monthly))
        #expect(firstBeginNotifications.withLock { $0 } == 1)

        // Second overlapping beginPurchase does not emit a duplicate Observation change.
        let secondBeginNotifications = Mutex(0)
        withObservationTracking { _ = authority.isPurchasing(TestProductIdentifier.monthly) } onChange: {
            secondBeginNotifications.withLock { $0 += 1 }
        }
        authority.beginPurchase(for: TestProductIdentifier.monthly.id)
        #expect(authority.isPurchasing(TestProductIdentifier.monthly))
        #expect(secondBeginNotifications.withLock { $0 } == 0)

        // First endPurchase keeps product active without emitting an Observation change.
        let firstEndNotifications = Mutex(0)
        withObservationTracking { _ = authority.isPurchasing(TestProductIdentifier.monthly) } onChange: {
            firstEndNotifications.withLock { $0 += 1 }
        }
        authority.endPurchase(for: TestProductIdentifier.monthly.id)
        #expect(authority.isPurchasing(TestProductIdentifier.monthly))
        #expect(firstEndNotifications.withLock { $0 } == 0)

        // Final endPurchase clears the product and notifies observers once.
        let finalEndNotifications = Mutex(0)
        withObservationTracking { _ = authority.isPurchasing(TestProductIdentifier.monthly) } onChange: {
            finalEndNotifications.withLock { $0 += 1 }
        }
        authority.endPurchase(for: TestProductIdentifier.monthly.id)
        #expect(!authority.isPurchasing(TestProductIdentifier.monthly))
        #expect(!authority.isPurchasing)
        #expect(finalEndNotifications.withLock { $0 } == 1)

        // Further redundant endPurchase calls stay clamped at zero with no notifications.
        let extraEndNotifications = Mutex(0)
        withObservationTracking { _ = authority.isPurchasing } onChange: {
            extraEndNotifications.withLock { $0 += 1 }
        }
        authority.endPurchase(for: TestProductIdentifier.monthly.id)
        #expect(!authority.isPurchasing)
        #expect(extraEndNotifications.withLock { $0 } == 0)
    }

    @Test("In-flight purchase mutations do not notify entitlement, product, confirmation, provenance, or status observers")
    func inFlightPurchaseMutationsIsolateObservation() {
        let authority = makeAuthority(holding: [.pro])
        let entitlementsCount = Mutex(0)
        let productsCount = Mutex(0)
        let purchasesCount = Mutex(0)
        let confirmationCount = Mutex(0)
        let ownershipCount = Mutex(0)
        let expirationCount = Mutex(0)
        let statusCount = Mutex(0)
        let purchasingCount = Mutex(0)

        withObservationTracking { _ = authority.entitlements } onChange: { entitlementsCount.withLock { $0 += 1 } }
        withObservationTracking { _ = authority.products } onChange: { productsCount.withLock { $0 += 1 } }
        withObservationTracking { _ = authority.hasActivePurchase(of: .yearly) } onChange: { purchasesCount.withLock { $0 += 1 } }
        withObservationTracking { _ = authority.hasConfirmedEntitlements } onChange: {
            confirmationCount.withLock { $0 += 1 }
        }
        withObservationTracking { _ = authority.ownershipTypes(for: TestEntitlement.pro) } onChange: {
            ownershipCount.withLock { $0 += 1 }
        }
        withObservationTracking { _ = authority.expirationDate(for: TestProductIdentifier.yearly) } onChange: {
            expirationCount.withLock { $0 += 1 }
        }
        withObservationTracking { _ = authority.subscriptionStatuses } onChange: { statusCount.withLock { $0 += 1 } }
        withObservationTracking { _ = authority.isPurchasing } onChange: { purchasingCount.withLock { $0 += 1 } }

        authority.beginPurchase(for: TestProductIdentifier.yearly.id)
        authority.endPurchase(for: TestProductIdentifier.yearly.id)

        #expect(purchasingCount.withLock { $0 } == 1)
        #expect(entitlementsCount.withLock { $0 } == 0)
        #expect(productsCount.withLock { $0 } == 0)
        #expect(purchasesCount.withLock { $0 } == 0)
        #expect(confirmationCount.withLock { $0 } == 0)
        #expect(ownershipCount.withLock { $0 } == 0)
        #expect(expirationCount.withLock { $0 } == 0)
        #expect(statusCount.withLock { $0 } == 0)
    }

    @Test("Purchasing an unavailable product fails before setting in-flight purchase state")
    func purchasingUnavailableProductNeverSetsInFlightState() async {
        let authority = makeAuthority()
        let purchasingChanged = Mutex(false)
        withObservationTracking { _ = authority.isPurchasing } onChange: {
            purchasingChanged.withLock { $0 = true }
        }

        await expectThrowsProductUnavailable(productID: TestProductIdentifier.yearly.id) {
            try await EntitlementPurchase.purchase(
                TestProductIdentifier.yearly,
                with: authority
            ) { _ in
                Issue.record("The purchase closure must not run when the product is unavailable.")
                return .userCancelled
            }
        }

        #expect(!authority.isPurchasing)
        #expect(!purchasingChanged.withLock { $0 })
    }

    @Test("EntitlementPurchase tracks in-flight state across purchase execution and processing, and clears on every exit")
    func entitlementPurchaseTracksAndClearsAcrossAllOutcomes() async throws {
        let authority = makeAuthority()
        let enteredPurchase = TestSignal()
        let resumePurchase = TestSignal()
        let enteredProcessing = TestSignal()
        let resumeProcessing = TestSignal()

        // 1. Remains true throughout purchase AND result processing, then clears on return.
        let inFlightTask = Task {
            try await EntitlementPurchase.perform(
                for: TestProductIdentifier.yearly,
                with: authority,
                perform: {
                    enteredPurchase.signal()
                    _ = await resumePurchase.wait()
                    return .pending
                },
                processingWith: { _ in
                    enteredProcessing.signal()
                    _ = await resumeProcessing.wait()
                }
            )
        }
        defer {
            inFlightTask.cancel()
            resumePurchase.signal()
            resumeProcessing.signal()
        }

        try #require(await enteredPurchase.wait())
        #expect(authority.isPurchasing)
        #expect(authority.isPurchasing(TestProductIdentifier.yearly))
        #expect(authority.isPurchasing(TestEntitlement.pro))
        #expect(authority.isPurchasing(TestFeature.sync))

        resumePurchase.signal()
        try #require(await enteredProcessing.wait())
        #expect(authority.isPurchasing(TestProductIdentifier.yearly))

        resumeProcessing.signal()
        let result = try await inFlightTask.value
        if case .pending = result {
            // Expected.
        } else {
            Issue.record("Expected pending purchase result.")
        }
        #expect(!authority.isPurchasing)
        #expect(!authority.isPurchasing(TestProductIdentifier.yearly))

        // 2. Clears when StoreKitError.userCancelled is thrown and mapped to `.userCancelled`.
        let cancelledResult = try await EntitlementPurchase.perform(
            for: TestProductIdentifier.monthly,
            with: authority,
            perform: {
                #expect(authority.isPurchasing(TestProductIdentifier.monthly))
                throw StoreKitError.userCancelled
            },
            processingWith: { _ in
                Issue.record("Cancelled purchase should not invoke processing.")
            }
        )
        if case .userCancelled = cancelledResult {
            // Expected.
        } else {
            Issue.record("Expected userCancelled purchase result.")
        }
        #expect(!authority.isPurchasing)

        // 3. Clears when a purchase error is thrown.
        do {
            _ = try await EntitlementPurchase.perform(
                for: TestProductIdentifier.lifetime,
                with: authority,
                perform: {
                    #expect(authority.isPurchasing(TestProductIdentifier.lifetime))
                    throw Product.PurchaseError.purchaseNotAllowed
                },
                processingWith: { _ in }
            )
            Issue.record("Expected purchaseNotAllowed to throw.")
        } catch EntitlementPurchaseError.purchase(.purchaseNotAllowed) {
            // Expected.
        }
        #expect(!authority.isPurchasing)

        // 4. Clears when an unknown error is thrown.
        do {
            _ = try await EntitlementPurchase.perform(
                for: TestProductIdentifier.lifetime,
                with: authority,
                perform: {
                    #expect(authority.isPurchasing(TestProductIdentifier.lifetime))
                    throw TestFailure()
                },
                processingWith: { _ in }
            )
            Issue.record("Expected TestFailure to throw.")
        } catch EntitlementPurchaseError.unknown {
            // Expected.
        }
        #expect(!authority.isPurchasing)
    }
}
