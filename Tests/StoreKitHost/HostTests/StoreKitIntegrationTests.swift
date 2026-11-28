//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import EntitlementsUI
import Foundation
@testable import HostApp
import os
import StoreKit
import StoreKitTest
import SwiftUI
import Testing

@Suite("StoreKit Integration", .serialized, .timeLimit(.minutes(3)))
struct StoreKitIntegrationTests {
    @Test("Product loading fetches the local catalog, resolves typed lookups, and retains products on refresh failure")
    @MainActor
    func loadProductsAndLookupOverloads() async throws {
        try await withStoreKitSession { session in
            let authority = makeHostAuthority()

            await authority.refreshProducts()

            let lifetimeProduct = try #require(authority.product(for: HostProductIdentifier.lifetime))
            let seasonProduct = try #require(authority.product(for: HostProductIdentifier.season))
            let monthlyProduct = try #require(authority.product(for: HostProductIdentifier.monthly))
            let yearlyProduct = try #require(authority.product(for: HostProductIdentifier.yearly))

            #expect(lifetimeProduct.id == HostProductIdentifier.lifetime.id)
            #expect(seasonProduct.id == HostProductIdentifier.season.id)
            #expect(monthlyProduct.id == HostProductIdentifier.monthly.id)
            #expect(yearlyProduct.id == HostProductIdentifier.yearly.id)

            #expect(authority.product(for: HostEntitlement.lifetime)?.id == HostProductIdentifier.lifetime.id)
            #expect(authority.product(for: HostEntitlement.pro)?.id == HostProductIdentifier.yearly.id)
            #expect(authority.product(for: HostFeature.export)?.id == HostProductIdentifier.lifetime.id)
            #expect(authority.product(for: HostFeature.sync)?.id == HostProductIdentifier.yearly.id)

            try await withSimulatedError(
                .generic(.networkError(URLError(.notConnectedToInternet))),
                forAPI: .loadProducts,
                in: session
            ) {
                await authority.refreshProducts()
            }

            #expect(authority.product(for: HostProductIdentifier.lifetime)?.id == HostProductIdentifier.lifetime.id)
            #expect(authority.product(for: HostEntitlement.pro)?.id == HostProductIdentifier.yearly.id)
        }
    }

    @Test("Typed PurchaseAction publishes access, attributes the purchase, and writes cache before returning, then finishes, with observation off")
    @MainActor
    func typedPurchaseActionPublishesAndCachesBeforeReturn() async throws {
        try await withStoreKitSession { _ in
            let purchase = try await capturePurchaseAction()
            var cachedSnapshots: [EntitlementAuthority<HostEntitlement>.EntitlementState] = []
            let authority = makeHostAuthority(storeCachedEntitlements: { cachedSnapshots.append($0) })

            await authority.refreshProducts()
            #expect(!authority.isStarted)
            #expect(!authority.has(.lifetime))
            #expect(cachedSnapshots.isEmpty)

            let purchaseResult = try await purchase(HostEntitlement.lifetime, with: authority)

            let transaction = try requireVerifiedTransaction(
                purchaseResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(HostProductIdentifier(transaction: transaction) == .lifetime)
            #expect(HostEntitlement(transaction: transaction) == .lifetime)
            #expect(!authority.isStarted)
            #expect(authority.has(.lifetime))
            #expect(authority.hasPurchased(.lifetime))
            #expect(cachedSnapshots.count == 1)
            #expect(cachedSnapshots.last?.hostEntitlements == [.lifetime])
            try #require(await waitForFinishedTransaction(transaction.id))
        }
    }

    @Test("Loaded PurchaseAction overloads succeed for entitlements, products, features, and resolvers")
    @MainActor
    func loadedPurchaseActionOverloadsSucceed() async throws {
        try await withStoreKitSession { session in
            let purchase = try await capturePurchaseAction()

            let productAuthority = await makeLoadedHostAuthority(clearing: session)
            let throwingProductResult = try await purchase(HostProductIdentifier.lifetime, with: productAuthority)
            try await requireVerifiedAndFinished(throwingProductResult, productID: HostProductIdentifier.lifetime.id)
            #expect(productAuthority.has(.lifetime))
            #expect(productAuthority.hasPurchased(.lifetime))

            let resultProductAuthority = await makeLoadedHostAuthority(clearing: session)
            let nonThrowingProductResult: EntitlementPurchaseResult = await purchase(
                HostProductIdentifier.lifetime,
                with: resultProductAuthority
            )
            try await requireVerifiedAndFinished(nonThrowingProductResult, productID: HostProductIdentifier.lifetime.id)
            #expect(resultProductAuthority.has(.lifetime))
            #expect(resultProductAuthority.hasPurchased(.lifetime))

            let entitlementResultAuthority = await makeLoadedHostAuthority(clearing: session)
            let nonThrowingEntitlementResult: EntitlementPurchaseResult = await purchase(
                HostEntitlement.lifetime,
                with: entitlementResultAuthority
            )
            try await requireVerifiedAndFinished(
                nonThrowingEntitlementResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(entitlementResultAuthority.has(.lifetime))
            #expect(entitlementResultAuthority.hasPurchased(.lifetime))

            let featureAuthority = await makeLoadedHostAuthority(clearing: session)
            let throwingFeatureResult = try await purchase(HostFeature.export, with: featureAuthority)
            try await requireVerifiedAndFinished(throwingFeatureResult, productID: HostProductIdentifier.lifetime.id)
            #expect(featureAuthority.isEntitled(to: HostFeature.export))
            #expect(featureAuthority.hasPurchased(.lifetime))

            let featureResultAuthority = await makeLoadedHostAuthority(clearing: session)
            let nonThrowingFeatureResult: EntitlementPurchaseResult = await purchase(
                HostFeature.export,
                with: featureResultAuthority
            )
            try await requireVerifiedAndFinished(nonThrowingFeatureResult, productID: HostProductIdentifier.lifetime.id)
            #expect(featureResultAuthority.isEntitled(to: HostFeature.export))
            #expect(featureResultAuthority.hasPurchased(.lifetime))

            let entitlementResolverAuthority = await makeLoadedHostAuthority(clearing: session)
            let entitlementResolver = Entitled<HostEntitlement, HostEntitlement>.Resolver(
                entitlementAuthority: entitlementResolverAuthority,
                value: .lifetime
            )
            let throwingEntitlementResolverResult = try await purchase(entitlementResolver)
            try await requireVerifiedAndFinished(
                throwingEntitlementResolverResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(entitlementResolverAuthority.has(.lifetime))
            #expect(entitlementResolverAuthority.hasPurchased(.lifetime))

            let entitlementResolverResultAuthority = await makeLoadedHostAuthority(clearing: session)
            let entitlementResultResolver = Entitled<HostEntitlement, HostEntitlement>.Resolver(
                entitlementAuthority: entitlementResolverResultAuthority,
                value: .lifetime
            )
            let nonThrowingEntitlementResolverResult: EntitlementPurchaseResult = await purchase(
                entitlementResultResolver
            )
            try await requireVerifiedAndFinished(
                nonThrowingEntitlementResolverResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(entitlementResolverResultAuthority.has(.lifetime))
            #expect(entitlementResolverResultAuthority.hasPurchased(.lifetime))

            let featureResolverAuthority = await makeLoadedHostAuthority(clearing: session)
            let featureResolver = Entitled<HostFeature, HostEntitlement>.Resolver(
                entitlementAuthority: featureResolverAuthority,
                value: .export
            )
            let throwingFeatureResolverResult = try await purchase(featureResolver)
            try await requireVerifiedAndFinished(
                throwingFeatureResolverResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(featureResolverAuthority.isEntitled(to: HostFeature.export))
            #expect(featureResolverAuthority.hasPurchased(.lifetime))

            let featureResolverResultAuthority = await makeLoadedHostAuthority(clearing: session)
            let featureResultResolver = Entitled<HostFeature, HostEntitlement>.Resolver(
                entitlementAuthority: featureResolverResultAuthority,
                value: .export
            )
            let nonThrowingFeatureResolverResult: EntitlementPurchaseResult = await purchase(featureResultResolver)
            try await requireVerifiedAndFinished(
                nonThrowingFeatureResolverResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(featureResolverResultAuthority.isEntitled(to: HostFeature.export))
            #expect(featureResolverResultAuthority.hasPurchased(.lifetime))
        }
    }

    @Test("PurchaseAction maps simulated cancellation and StoreKit purchase errors without granting access")
    @MainActor
    func purchaseActionMapsSimulatedErrors() async throws {
        try await withStoreKitSession { session in
            let purchase = try await capturePurchaseAction()
            let authority = makeHostAuthority()
            await authority.refreshProducts()

            try await withSimulatedError(.generic(.userCancelled), forAPI: .purchase, in: session) {
                let throwingResult = try await purchase(HostEntitlement.lifetime, with: authority)
                if case .userCancelled = throwingResult {
                    // Expected
                } else {
                    Issue.record("Expected .userCancelled, got \(throwingResult).")
                }

                let nonThrowingResult: EntitlementPurchaseResult = await purchase(
                    HostEntitlement.lifetime,
                    with: authority
                )
                if case .success(.userCancelled) = nonThrowingResult {
                    // Expected
                } else {
                    Issue.record("Expected .success(.userCancelled), got \(nonThrowingResult).")
                }
            }
            #expect(!authority.has(.lifetime))

            try await withSimulatedError(.purchase(.productUnavailable), forAPI: .purchase, in: session) {
                await #expect {
                    _ = try await purchase(HostEntitlement.lifetime, with: authority)
                } throws: { error in
                    guard case .storeKit(.purchase(.productUnavailable)) = error as? EntitlementPurchaseError else {
                        return false
                    }
                    return true
                }
            }
            #expect(!authority.has(.lifetime))

            try await withSimulatedError(
                .generic(.networkError(URLError(.notConnectedToInternet))),
                forAPI: .purchase,
                in: session
            ) {
                let nonThrowingResult: EntitlementPurchaseResult = await purchase(
                    HostEntitlement.lifetime,
                    with: authority
                )
                if case .failure(.storeKit(.store)) = nonThrowingResult {
                    // Expected
                } else {
                    Issue.record("Expected StoreKit store error failure, got \(nonThrowingResult).")
                }
            }
            #expect(!authority.has(.lifetime))
        }
    }

    @Test("Non-renewing subscription applies the app cutoff across direct purchase and current-entitlements refresh")
    @MainActor
    func nonRenewingSubscriptionAppliesAppCutoff() async throws {
        try await withStoreKitSession { _ in
            let activeAuthority = makeHostAuthority(
                nonRenewingSubscriptionExpirationDate: { transaction in
                    transaction.purchaseDate.addingTimeInterval(3_600)
                }
            )
            await activeAuthority.refreshProducts()
            let seasonProduct = try #require(activeAuthority.product(for: HostProductIdentifier.season))

            let purchaseResult = try await seasonProduct.purchase()
            guard case let .success(.verified(transaction)) = purchaseResult else {
                Issue.record("Expected verified non-renewing purchase, got \(purchaseResult).")
                return
            }
            #expect(transaction.environment == .xcode)
            #expect(transaction.productType == .nonRenewable)

            await activeAuthority.process(purchaseResult)
            #expect(activeAuthority.has(.season))
            #expect(activeAuthority.hasPurchased(.season))

            await activeAuthority.refreshEntitlements()
            #expect(activeAuthority.has(.season))
            #expect(activeAuthority.hasPurchased(.season))

            let expiredAuthority = makeHostAuthority(
                nonRenewingSubscriptionExpirationDate: { transaction in
                    transaction.purchaseDate.addingTimeInterval(-60)
                }
            )
            await expiredAuthority.refreshEntitlements()
            #expect(!expiredAuthority.has(.season))
            #expect(!expiredAuthority.hasPurchased(.season))

            let missingCutoffAuthority = EntitlementAuthority<HostEntitlement>(
                configuration: .init(
                    loadCachedEntitlements: { .completed(.success([])) },
                    storeCachedEntitlements: { _ in }
                )
            )
            await missingCutoffAuthority.refreshEntitlements()
            #expect(!missingCutoffAuthority.has(.season))
            #expect(!missingCutoffAuthority.hasPurchased(.season))

            let cachedMissingCutoffAuthority = EntitlementAuthority<HostEntitlement>(
                configuration: .cached(
                    loadEntitlements: { [] },
                    storeEntitlements: { _ in }
                )
            )
            await cachedMissingCutoffAuthority.refreshEntitlements()
            #expect(!cachedMissingCutoffAuthority.has(.season))
            #expect(!cachedMissingCutoffAuthority.hasPurchased(.season))
        }
    }

    @Test("Default and cached restorePurchases propagate a local simulated App Store sync error and preserve cache")
    @MainActor
    func restorePurchasesPropagatesSimulatedAppStoreSyncError() async throws {
        try await withStoreKitSession { session in
            let probeTransaction = try await session.buyProduct(identifier: HostProductIdentifier.lifetime.id)
            try #require(probeTransaction.environment == .xcode)
            await probeTransaction.finish()
            session.clearTransactions()

            try await withSimulatedError(
                .generic(.notAvailableInStorefront),
                forAPI: .appStoreSync,
                in: session
            ) {
                let simulated = await session.simulatedError(forAPI: .appStoreSync)
                try #require(simulated == .generic(.notAvailableInStorefront))

                var defaultStored: [EntitlementAuthority<HostEntitlement>.EntitlementState] = []
                let defaultAuthority = EntitlementAuthority<HostEntitlement>(
                    configuration: .init(
                        loadCachedEntitlements: { .completed(.success([.lifetime])) },
                        storeCachedEntitlements: { defaultStored.append($0) }
                    )
                )

                await #expect {
                    try await defaultAuthority.restorePurchases()
                } throws: { error in
                    guard case .notAvailableInStorefront = error as? StoreKitError else {
                        return false
                    }
                    return true
                }
                #expect(defaultAuthority.has(.lifetime))
                #expect(defaultStored.isEmpty)

                var cachedStored: [Set<HostEntitlement>?] = []
                let cachedAuthority = EntitlementAuthority<HostEntitlement>(
                    configuration: .cached(
                        loadEntitlements: { [.lifetime] },
                        storeEntitlements: { cachedStored.append($0) }
                    )
                )

                await #expect {
                    try await cachedAuthority.restorePurchases()
                } throws: { error in
                    guard case .notAvailableInStorefront = error as? StoreKitError else {
                        return false
                    }
                    return true
                }
                #expect(cachedAuthority.has(.lifetime))
                #expect(cachedStored.isEmpty)
            }
        }
    }

    @Test("Unmapped local transaction returns nil product identifier and does not grant entitlements")
    @MainActor
    func unmappedTransactionDoesNotGrantEntitlements() async throws {
        try await withStoreKitSession { _ in
            let unmappedProducts = try await Product.products(for: [unmappedHostProductID])
            let unmappedProduct = try #require(unmappedProducts.first)
            let purchaseResult = try await unmappedProduct.purchase()

            guard case let .success(.verified(transaction)) = purchaseResult else {
                Issue.record("Expected verified unmapped purchase, got \(purchaseResult).")
                return
            }
            #expect(transaction.environment == .xcode)
            #expect(HostProductIdentifier(transaction: transaction) == nil)
            #expect(HostEntitlement(transaction: transaction) == nil)

            var cachedSnapshots: [EntitlementAuthority<HostEntitlement>.EntitlementState] = []
            let authority = makeHostAuthority(
                storeCachedEntitlements: { cachedSnapshots.append($0) },
                shouldLoadCurrentEntitlementsFromStoreKit: { false }
            )
            await authority.process(purchaseResult)

            #expect(authority.entitlements.hostEntitlements == [])
            #expect(cachedSnapshots.isEmpty)

            await transaction.finish()
        }
    }

    @Test("Unverified transactions from simulated verification failure grant nothing and preserve verified access")
    @MainActor
    func unverifiedTransactionPreservesExistingAccess() async throws {
        try await withStoreKitSession { session in
            let authority = makeHostAuthority(
                nonRenewingSubscriptionExpirationDate: { $0.purchaseDate.addingTimeInterval(3_600) }
            )
            await authority.refreshProducts()

            let lifetimeProduct = try #require(authority.product(for: HostProductIdentifier.lifetime))
            let lifetimePurchase = try await lifetimeProduct.purchase()
            _ = try requireVerifiedTransaction(lifetimePurchase, productID: HostProductIdentifier.lifetime.id)
            await authority.process(lifetimePurchase)
            #expect(authority.has(.lifetime))
            #expect(authority.hasPurchased(.lifetime))
            try #require(await waitForStoreEntitlement(HostProductIdentifier.lifetime.id, present: true))

            let seasonProduct = try #require(authority.product(for: HostProductIdentifier.season))
            try await withSimulatedError(.verification(.invalidSignature), forAPI: .verification, in: session) {
                let unverifiedPurchase = try await seasonProduct.purchase()
                guard case .success(.unverified) = unverifiedPurchase else {
                    Issue.record("Expected unverified purchase result, got \(unverifiedPurchase).")
                    return
                }

                await authority.process(unverifiedPurchase)
                #expect(authority.has(.lifetime))
                #expect(authority.hasPurchased(.lifetime))
                #expect(!authority.has(.season))

                await authority.refreshEntitlements()
                #expect(authority.has(.lifetime))
                #expect(authority.hasPurchased(.lifetime))
                #expect(!authority.has(.season))
            }
        }
    }

    @Test("Started authority observes external purchases and refunds through Transaction.updates")
    @MainActor
    func startedAuthorityObservesExternalPurchaseAndRefund() async throws {
        try await withStoreKitSession { session in
            let authority = makeHostAuthority(shouldLoadCurrentEntitlementsFromStoreKit: { !session.askToBuyEnabled })
            await authority.start()
            defer { authority.stop() }

            session.askToBuyEnabled = true
            let productID = HostProductIdentifier.lifetime.id
            let product = try #require(authority.product(for: HostProductIdentifier.lifetime))
            let result = try await product.purchase()
            let isPending = if case .pending = result { true } else { false }
            try #require(isPending)
            let pending = try #require(session.allTransactions().first {
                $0.productIdentifier == productID && $0.pendingAskToBuyConfirmation
            })
            #expect(!authority.has(.lifetime))

            let grantWaiter = ObservationWaiter(authority: authority) {
                $0.has(.lifetime) && $0.hasPurchased(.lifetime)
            }
            try session.approveAskToBuyTransaction(identifier: pending.identifier)
            try #require(await grantWaiter.wait())
            let verification = try #require(await StoreKit.Transaction.latest(for: productID))
            let transaction = try verification.payloadValue
            #expect(transaction.environment == .xcode)
            #expect(authority.has(.lifetime))
            #expect(authority.hasPurchased(.lifetime))

            let refundWaiter = ObservationWaiter(authority: authority) {
                !$0.has(.lifetime) && !$0.hasPurchased(.lifetime)
            }
            try session.refundTransaction(identifier: UInt(transaction.id))

            try #require(await refundWaiter.wait())
            #expect(!authority.has(.lifetime))
            #expect(!authority.hasPurchased(.lifetime))
        }
    }

    @Test("Current-entitlements reconciliation removes refunded access when StoreKit loading is enabled")
    @MainActor
    func reconciliationRemovesRefundedAccess() async throws {
        try await withStoreKitSession { session in
            var cachedSnapshots: [EntitlementAuthority<HostEntitlement>.EntitlementState] = []
            let authority = makeHostAuthority(
                storeCachedEntitlements: { cachedSnapshots.append($0) },
                shouldLoadCurrentEntitlementsFromStoreKit: { true }
            )
            await authority.refreshProducts()
            let lifetimeProduct = try #require(authority.product(for: HostProductIdentifier.lifetime))

            let purchaseResult = try await lifetimeProduct.purchase()
            guard case let .success(.verified(transaction)) = purchaseResult else {
                Issue.record("Expected verified lifetime purchase, got \(purchaseResult).")
                return
            }
            #expect(transaction.environment == .xcode)

            await authority.process(purchaseResult)
            #expect(authority.has(.lifetime))
            #expect(authority.hasPurchased(.lifetime))

            try #require(await waitForStoreEntitlement(transaction.productID, present: true))
            try session.refundTransaction(identifier: UInt(transaction.id))
            try #require(await waitForStoreEntitlement(transaction.productID, present: false))
            await authority.refreshEntitlements()

            #expect(!authority.has(.lifetime))
            #expect(!authority.hasPurchased(.lifetime))
            #expect(cachedSnapshots.last?.hostEntitlements == [])
        }
    }

    @Test("Explicit reconciliation removes subscription access and clears cache after expiration with observation running")
    @MainActor
    func reconciliationRemovesSubscriptionAccessAfterExpiration() async throws {
        try await withStoreKitSession { session in
            let purchase = try await capturePurchaseAction()
            var cachedSnapshots: [EntitlementAuthority<HostEntitlement>.EntitlementState] = []
            let authority = makeHostAuthority(storeCachedEntitlements: { cachedSnapshots.append($0) })
            await authority.start()
            defer { authority.stop() }

            let purchaseResult = try await purchase(HostProductIdentifier.monthly, with: authority)
            let transaction = try requireVerifiedTransaction(
                purchaseResult,
                productID: HostProductIdentifier.monthly.id
            )
            #expect(authority.has(.pro))
            #expect(authority.hasPurchased(.monthly))
            #expect(cachedSnapshots.last?.hostEntitlements == [.pro])
            try #require(await waitForFinishedTransaction(transaction.id))

            let productID = HostProductIdentifier.monthly.id
            try #require(await waitForStoreEntitlement(productID, present: true))
            try session.disableAutoRenewForTransaction(identifier: UInt(transaction.id))
            try #require(await waitForState(true) {
                session.allTransactions().first { $0.identifier == UInt(transaction.id) }?.autoRenewingEnabled == false
            })

            let expiryWaiter = ObservationWaiter(authority: authority) {
                !$0.has(.pro) && !$0.hasPurchased(.monthly)
            }
            try session.expireSubscription(productIdentifier: productID)

            // StoreKitTest's expireSubscription updates currentEntitlements without reliably pushing a passive
            // Product.SubscriptionInfo.Status.updates event across simulator SDKs. Live status-update observation is
            // proven independently in EntitlementAuthorityObservationTests. Awaiting expiryWaiter after
            // refreshEntitlements also settles when an observation-driven pass supersedes the explicit refresh.
            try #require(await waitForStoreEntitlement(productID, present: false))
            await authority.refreshEntitlements()
            try #require(await expiryWaiter.wait())
            #expect(!authority.has(.pro))
            #expect(!authority.hasPurchased(.monthly))
            #expect(cachedSnapshots.last?.hostEntitlements == [])
        }
    }

    @Test("Ordered multi-product lookup preserves caller order and retains loaded products across refresh failure")
    @MainActor
    func orderedMultiProductLookupPreservesCallerOrderAndSurvivesRefreshFailure() async throws {
        try await withStoreKitSession { session in
            let authority = makeHostAuthority()

            #expect(authority.products(for: [HostProductIdentifier.yearly, .lifetime]).isEmpty)
            #expect(authority.products(for: [HostProductIdentifier]()).isEmpty)

            await authority.refreshProducts()

            let requestedOrder: [HostProductIdentifier] = [.yearly, .season, .monthly, .lifetime]
            let orderedProducts = authority.products(for: requestedOrder)
            #expect(orderedProducts.map(\.id) == requestedOrder.map(\.id))
            for (identifier, product) in zip(requestedOrder, orderedProducts) {
                #expect(authority.product(for: identifier)?.id == product.id)
            }

            let subsetOrder: [HostProductIdentifier] = [.monthly, .yearly]
            #expect(authority.products(for: subsetOrder).map(\.id) == subsetOrder.map(\.id))

            let duplicateOrder: [HostProductIdentifier] = [.lifetime, .season, .lifetime]
            #expect(authority.products(for: duplicateOrder).map(\.id) == duplicateOrder.map(\.id))

            #expect(authority.products(for: [HostProductIdentifier]()).isEmpty)

            try await withSimulatedError(
                .generic(.networkError(URLError(.notConnectedToInternet))),
                forAPI: .loadProducts,
                in: session
            ) {
                await authority.refreshProducts()
            }

            #expect(authority.products(for: requestedOrder).map(\.id) == requestedOrder.map(\.id))
        }
    }

    @Test("SwiftUI PurchaseAction forwards purchase options unmodified across all overloads")
    @MainActor
    func purchaseActionForwardsPurchaseOptionsAcrossOverloads() async throws {
        try await withStoreKitSession { session in
            let purchase = try await capturePurchaseAction()

            let productToken = UUID()
            let productAuthority = await makeLoadedHostAuthority(clearing: session)
            let productResult = try await purchase(
                HostProductIdentifier.lifetime,
                with: productAuthority,
                options: [.appAccountToken(productToken)]
            )
            let productTransaction = try await requireVerifiedAndFinished(
                productResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(productTransaction.appAccountToken == productToken)

            let productResultToken = UUID()
            let productResultAuthority = await makeLoadedHostAuthority(clearing: session)
            let nonThrowingProductResult: EntitlementPurchaseResult = await purchase(
                HostProductIdentifier.lifetime,
                with: productResultAuthority,
                options: [.appAccountToken(productResultToken)]
            )
            let nonThrowingProductTransaction = try await requireVerifiedAndFinished(
                nonThrowingProductResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(nonThrowingProductTransaction.appAccountToken == productResultToken)

            let entitlementToken = UUID()
            let entitlementAuthority = await makeLoadedHostAuthority(clearing: session)
            let entitlementResult = try await purchase(
                HostEntitlement.lifetime,
                with: entitlementAuthority,
                options: [.appAccountToken(entitlementToken)]
            )
            let entitlementTransaction = try await requireVerifiedAndFinished(
                entitlementResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(entitlementTransaction.appAccountToken == entitlementToken)

            let entitlementResultToken = UUID()
            let entitlementResultAuthority = await makeLoadedHostAuthority(clearing: session)
            let nonThrowingEntitlementResult: EntitlementPurchaseResult = await purchase(
                HostEntitlement.lifetime,
                with: entitlementResultAuthority,
                options: [.appAccountToken(entitlementResultToken)]
            )
            let nonThrowingEntitlementTransaction = try await requireVerifiedAndFinished(
                nonThrowingEntitlementResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(nonThrowingEntitlementTransaction.appAccountToken == entitlementResultToken)

            let featureToken = UUID()
            let featureAuthority = await makeLoadedHostAuthority(clearing: session)
            let featureResult = try await purchase(
                HostFeature.export,
                with: featureAuthority,
                options: [.appAccountToken(featureToken)]
            )
            let featureTransaction = try await requireVerifiedAndFinished(
                featureResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(featureTransaction.appAccountToken == featureToken)

            let featureResultToken = UUID()
            let featureResultAuthority = await makeLoadedHostAuthority(clearing: session)
            let nonThrowingFeatureResult: EntitlementPurchaseResult = await purchase(
                HostFeature.export,
                with: featureResultAuthority,
                options: [.appAccountToken(featureResultToken)]
            )
            let nonThrowingFeatureTransaction = try await requireVerifiedAndFinished(
                nonThrowingFeatureResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(nonThrowingFeatureTransaction.appAccountToken == featureResultToken)

            let entitlementResolverToken = UUID()
            let entitlementResolverAuthority = await makeLoadedHostAuthority(clearing: session)
            let entitlementResolver = Entitled<HostEntitlement, HostEntitlement>.Resolver(
                entitlementAuthority: entitlementResolverAuthority,
                value: .lifetime
            )
            let entitlementResolverResult = try await purchase(
                entitlementResolver,
                options: [.appAccountToken(entitlementResolverToken)]
            )
            let entitlementResolverTransaction = try await requireVerifiedAndFinished(
                entitlementResolverResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(entitlementResolverTransaction.appAccountToken == entitlementResolverToken)

            let entitlementResolverResultToken = UUID()
            let entitlementResolverResultAuthority = await makeLoadedHostAuthority(clearing: session)
            let entitlementResultResolver = Entitled<HostEntitlement, HostEntitlement>.Resolver(
                entitlementAuthority: entitlementResolverResultAuthority,
                value: .lifetime
            )
            let nonThrowingEntitlementResolverResult: EntitlementPurchaseResult = await purchase(
                entitlementResultResolver,
                options: [.appAccountToken(entitlementResolverResultToken)]
            )
            let nonThrowingEntitlementResolverTransaction = try await requireVerifiedAndFinished(
                nonThrowingEntitlementResolverResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(nonThrowingEntitlementResolverTransaction.appAccountToken == entitlementResolverResultToken)

            let featureResolverToken = UUID()
            let featureResolverAuthority = await makeLoadedHostAuthority(clearing: session)
            let featureResolver = Entitled<HostFeature, HostEntitlement>.Resolver(
                entitlementAuthority: featureResolverAuthority,
                value: .export
            )
            let featureResolverResult = try await purchase(
                featureResolver,
                options: [.appAccountToken(featureResolverToken)]
            )
            let featureResolverTransaction = try await requireVerifiedAndFinished(
                featureResolverResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(featureResolverTransaction.appAccountToken == featureResolverToken)

            let featureResolverResultToken = UUID()
            let featureResolverResultAuthority = await makeLoadedHostAuthority(clearing: session)
            let featureResultResolver = Entitled<HostFeature, HostEntitlement>.Resolver(
                entitlementAuthority: featureResolverResultAuthority,
                value: .export
            )
            let nonThrowingFeatureResolverResult: EntitlementPurchaseResult = await purchase(
                featureResultResolver,
                options: [.appAccountToken(featureResolverResultToken)]
            )
            let nonThrowingFeatureResolverTransaction = try await requireVerifiedAndFinished(
                nonThrowingFeatureResolverResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(nonThrowingFeatureResolverTransaction.appAccountToken == featureResolverResultToken)
        }
    }

    @Test("hasConfirmedEntitlements starts false and transitions to true only after committed StoreKit reconciliation")
    @MainActor
    func hasConfirmedEntitlementsTransitionsOnReconciliationAcrossCachedAndEphemeralAuthorities() async throws {
        try await withStoreKitSession { session in
            let purchase = try await capturePurchaseAction()

            var staleCacheWrites: [Set<HostEntitlement>?] = []
            let cachedAuthority = EntitlementAuthority<HostEntitlement>(
                configuration: .cached(
                    loadEntitlements: { [.lifetime] },
                    storeEntitlements: { staleCacheWrites.append($0) }
                )
            )
            #expect(!cachedAuthority.hasConfirmedEntitlements)
            #expect(cachedAuthority.has(.lifetime))

            let confirmedWaiter = ObservationWaiter(authority: cachedAuthority) {
                $0.hasConfirmedEntitlements
            }
            await cachedAuthority.refreshEntitlements()
            try #require(await confirmedWaiter.wait())
            #expect(cachedAuthority.hasConfirmedEntitlements)
            #expect(!cachedAuthority.has(.lifetime))
            #expect(staleCacheWrites.last == Set<HostEntitlement>())

            var unchangedCacheWrites: [Set<HostEntitlement>?] = []
            let emptyCachedAuthority = EntitlementAuthority<HostEntitlement>(
                configuration: .cached(
                    loadEntitlements: { [] },
                    storeEntitlements: { unchangedCacheWrites.append($0) }
                )
            )
            #expect(!emptyCachedAuthority.hasConfirmedEntitlements)
            await emptyCachedAuthority.refreshEntitlements()
            #expect(emptyCachedAuthority.hasConfirmedEntitlements)
            #expect(unchangedCacheWrites.isEmpty)

            let ephemeralAuthority = EntitlementAuthority<HostEntitlement>()
            #expect(!ephemeralAuthority.hasConfirmedEntitlements)
            #expect(ephemeralAuthority.entitlements.hostEntitlements == nil)
            await ephemeralAuthority.refreshEntitlements()
            #expect(ephemeralAuthority.hasConfirmedEntitlements)
            #expect(ephemeralAuthority.entitlements.hostEntitlements == [])

            let disabledAuthority = makeHostAuthority(shouldLoadCurrentEntitlementsFromStoreKit: { false })
            await disabledAuthority.refreshProducts()
            await disabledAuthority.refreshEntitlements()
            #expect(!disabledAuthority.hasConfirmedEntitlements)
            let disabledPurchase = try await purchase(HostEntitlement.lifetime, with: disabledAuthority)
            try await requireVerifiedAndFinished(disabledPurchase, productID: HostProductIdentifier.lifetime.id)
            #expect(disabledAuthority.has(.lifetime))
            #expect(!disabledAuthority.hasConfirmedEntitlements)

            let postPurchaseAuthority = await makeLoadedHostAuthority(clearing: session)
            #expect(!postPurchaseAuthority.hasConfirmedEntitlements)
            let postPurchaseResult = try await purchase(HostEntitlement.lifetime, with: postPurchaseAuthority)
            try await requireVerifiedAndFinished(postPurchaseResult, productID: HostProductIdentifier.lifetime.id)
            #expect(postPurchaseAuthority.has(.lifetime))
            #expect(postPurchaseAuthority.hasConfirmedEntitlements)
        }
    }

    @Test("Ownership and expiration provenance reflect cached, non-consumable, auto-renewable, and non-renewing purchases")
    @MainActor
    func ownershipAndExpirationProvenanceReflectLiveStoreKitPurchases() async throws {
        try await withStoreKitSession { session in
            let purchase = try await capturePurchaseAction()

            let cachedAuthority = makeHostAuthority(cachedEntitlements: .completed(.success([.lifetime])))
            #expect(cachedAuthority.has(.lifetime))
            #expect(cachedAuthority.ownershipTypes(for: HostProductIdentifier.lifetime).isEmpty)
            #expect(cachedAuthority.ownershipTypes(for: HostEntitlement.lifetime).isEmpty)
            #expect(!cachedAuthority.hasAccess(from: .lifetime, ownership: .purchased))
            #expect(!cachedAuthority.isFamilyShared(.lifetime))
            #expect(cachedAuthority.expirationDate(for: .lifetime) == nil)

            let cutoffDuration: TimeInterval = 3_600
            let authority = makeHostAuthority(
                nonRenewingSubscriptionExpirationDate: { $0.purchaseDate.addingTimeInterval(cutoffDuration) }
            )
            await authority.refreshProducts()

            let lifetimeResult = try await purchase(HostProductIdentifier.lifetime, with: authority)
            let lifetimeTransaction = try await requireVerifiedAndFinished(
                lifetimeResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(authority.ownershipTypes(for: HostProductIdentifier.lifetime) == [.purchased])
            #expect(authority.ownershipTypes(for: HostEntitlement.lifetime) == [.purchased])
            #expect(authority.hasAccess(from: .lifetime, ownership: .purchased))
            #expect(!authority.hasAccess(from: .lifetime, ownership: .familyShared))
            #expect(!authority.isFamilyShared(.lifetime))
            #expect(authority.expirationDate(for: .lifetime) == nil)

            let monthlyResult = try await purchase(HostProductIdentifier.monthly, with: authority)
            let monthlyTransaction = try await requireVerifiedAndFinished(
                monthlyResult,
                productID: HostProductIdentifier.monthly.id
            )
            let expectedMonthlyExpiration = try #require(monthlyTransaction.expirationDate)
            let monthlyExpiration = try #require(authority.expirationDate(for: .monthly))
            #expect(authority.ownershipTypes(for: HostProductIdentifier.monthly) == [.purchased])
            #expect(authority.ownershipTypes(for: HostProductIdentifier.yearly).isEmpty)
            #expect(authority.ownershipTypes(for: HostEntitlement.pro) == [.purchased])
            #expect(authority.hasAccess(from: .monthly, ownership: .purchased))
            #expect(!authority.hasAccess(from: .monthly, ownership: .familyShared))
            #expect(!authority.hasAccess(from: .yearly, ownership: .purchased))
            #expect(!authority.isFamilyShared(.pro))
            #expect(monthlyExpiration == expectedMonthlyExpiration)
            #expect(monthlyExpiration > monthlyTransaction.purchaseDate)
            #expect(authority.expirationDate(for: .yearly) == nil)

            let seasonResult = try await purchase(HostProductIdentifier.season, with: authority)
            let seasonTransaction = try await requireVerifiedAndFinished(
                seasonResult,
                productID: HostProductIdentifier.season.id
            )
            let expectedSeasonCutoff = seasonTransaction.purchaseDate.addingTimeInterval(cutoffDuration)
            let seasonExpiration = try #require(authority.expirationDate(for: .season))
            #expect(authority.ownershipTypes(for: HostProductIdentifier.season) == [.purchased])
            #expect(authority.ownershipTypes(for: HostEntitlement.season) == [.purchased])
            #expect(authority.hasAccess(from: .season, ownership: .purchased))
            #expect(!authority.isFamilyShared(.season))
            #expect(seasonExpiration == expectedSeasonCutoff)
            #expect(seasonExpiration > seasonTransaction.purchaseDate)

            try #require(await waitForStoreEntitlement(lifetimeTransaction.productID, present: true))
            try session.refundTransaction(identifier: UInt(lifetimeTransaction.id))
            try #require(await waitForStoreEntitlement(lifetimeTransaction.productID, present: false))
            await authority.refreshEntitlements()

            #expect(authority.ownershipTypes(for: HostProductIdentifier.lifetime).isEmpty)
            #expect(authority.ownershipTypes(for: HostEntitlement.lifetime).isEmpty)
            #expect(!authority.hasAccess(from: .lifetime, ownership: .purchased))
            #expect(!authority.isFamilyShared(.lifetime))
            #expect(authority.expirationDate(for: .lifetime) == nil)
            #expect(authority.ownershipTypes(for: HostProductIdentifier.monthly) == [.purchased])
            #expect(authority.expirationDate(for: .monthly) == expectedMonthlyExpiration)
            #expect(authority.ownershipTypes(for: HostProductIdentifier.season) == [.purchased])
            #expect(authority.expirationDate(for: .season) == expectedSeasonCutoff)
        }
    }

    @Test("In-flight purchase tracking enters during live purchase, resets on all outcomes, and never flickers for missing products")
    @MainActor
    func inFlightPurchaseTrackingTransitionsAndNeverFlickersForMissingProducts() async throws {
        try await withStoreKitSession { session in
            let purchase = try await capturePurchaseAction()

            let unloadedAuthority = makeHostAuthority()
            var unloadedObservationCount = 0
            let unloadedObservation = unloadedAuthority.observeState { authority in
                _ = authority.isPurchasing
                _ = authority.isPurchasing(HostProductIdentifier.lifetime)
                unloadedObservationCount += 1
            }
            defer { unloadedObservation.cancel() }
            #expect(unloadedObservationCount == 1)

            let missingResult: EntitlementPurchaseResult = await purchase(
                HostEntitlement.lifetime,
                with: unloadedAuthority
            )
            guard case .failure(.productUnavailable(productName: "Lifetime")) = missingResult else {
                Issue.record("Expected productUnavailable for unloaded product, got \(missingResult).")
                return
            }
            await #expect {
                _ = try await purchase(HostProductIdentifier.lifetime, with: unloadedAuthority)
            } throws: { error in
                guard case .productUnavailable(productName: HostProductIdentifier.lifetime.id) = error
                    as? EntitlementPurchaseError
                else {
                    return false
                }
                return true
            }
            #expect(unloadedObservationCount == 1)
            #expect(!unloadedAuthority.isPurchasing)
            #expect(!unloadedAuthority.isPurchasing(HostProductIdentifier.lifetime))

            struct InFlightSnapshot {
                let isPurchasingAny: Bool
                let isPurchasingProduct: Bool
                let isPurchasingEntitlement: Bool
                let isPurchasingFeature: Bool
                let isPurchasingUnrelatedProduct: Bool
                let isPurchasingUnrelatedEntitlement: Bool
            }

            var capturedInFlight: InFlightSnapshot?
            let authorityReference = AuthorityReference<HostEntitlement>()
            let authority = makeHostAuthority(
                shouldLoadCurrentEntitlementsFromStoreKit: {
                    if let current = authorityReference.authority, current.isPurchasing {
                        capturedInFlight = InFlightSnapshot(
                            isPurchasingAny: current.isPurchasing,
                            isPurchasingProduct: current.isPurchasing(HostProductIdentifier.lifetime),
                            isPurchasingEntitlement: current.isPurchasing(HostEntitlement.lifetime),
                            isPurchasingFeature: current.isPurchasing(HostFeature.export),
                            isPurchasingUnrelatedProduct: current.isPurchasing(HostProductIdentifier.monthly),
                            isPurchasingUnrelatedEntitlement: current.isPurchasing(HostEntitlement.pro)
                        )
                    }
                    return true
                }
            )
            authorityReference.authority = authority
            await authority.refreshProducts()

            let didNotifyStart = OSAllocatedUnfairLock(initialState: false)
            withObservationTracking {
                _ = authority.isPurchasing
                _ = authority.isPurchasing(HostProductIdentifier.lifetime)
            } onChange: {
                didNotifyStart.withLock { $0 = true }
            }

            let successResult = try await purchase(HostEntitlement.lifetime, with: authority)
            try await requireVerifiedAndFinished(successResult, productID: HostProductIdentifier.lifetime.id)

            #expect(didNotifyStart.withLock { $0 })
            let inFlight = try #require(capturedInFlight)
            #expect(inFlight.isPurchasingAny)
            #expect(inFlight.isPurchasingProduct)
            #expect(inFlight.isPurchasingEntitlement)
            #expect(inFlight.isPurchasingFeature)
            #expect(!inFlight.isPurchasingUnrelatedProduct)
            #expect(!inFlight.isPurchasingUnrelatedEntitlement)
            #expect(!authority.isPurchasing)
            #expect(!authority.isPurchasing(HostProductIdentifier.lifetime))
            #expect(!authority.isPurchasing(HostEntitlement.lifetime))
            #expect(!authority.isPurchasing(HostFeature.export))

            session.clearTransactions()

            let didNotifyCancelStart = OSAllocatedUnfairLock(initialState: false)
            withObservationTracking {
                _ = authority.isPurchasing
            } onChange: {
                didNotifyCancelStart.withLock { $0 = true }
            }
            try await withSimulatedError(.generic(.userCancelled), forAPI: .purchase, in: session) {
                let cancelled = try await purchase(HostEntitlement.lifetime, with: authority)
                if case .userCancelled = cancelled {
                    // Expected
                } else {
                    Issue.record("Expected .userCancelled, got \(cancelled).")
                }
            }
            #expect(didNotifyCancelStart.withLock { $0 })
            #expect(!authority.isPurchasing)
            #expect(!authority.isPurchasing(HostProductIdentifier.lifetime))

            let didNotifyErrorStart = OSAllocatedUnfairLock(initialState: false)
            withObservationTracking {
                _ = authority.isPurchasing
            } onChange: {
                didNotifyErrorStart.withLock { $0 = true }
            }
            try await withSimulatedError(.purchase(.productUnavailable), forAPI: .purchase, in: session) {
                let failure: EntitlementPurchaseResult = await purchase(HostEntitlement.lifetime, with: authority)
                if case .failure(.storeKit(.purchase(.productUnavailable))) = failure {
                    // Expected
                } else {
                    Issue.record("Expected simulated productUnavailable failure, got \(failure).")
                }
            }
            #expect(didNotifyErrorStart.withLock { $0 })
            #expect(!authority.isPurchasing)
            #expect(!authority.isPurchasing(HostProductIdentifier.lifetime))

            session.askToBuyEnabled = true
            let pendingResult = try await purchase(HostEntitlement.lifetime, with: authority)
            if case .pending = pendingResult {
                // Expected
            } else {
                Issue.record("Expected .pending, got \(pendingResult).")
            }
            #expect(!authority.isPurchasing)
            #expect(!authority.isPurchasing(HostProductIdentifier.lifetime))
        }
    }

    @Test("Typed transaction lookups return verified transactions after purchase and nil before purchase or when unverified")
    @MainActor
    func typedTransactionLookupsReturnVerifiedTransactionsAfterPurchase() async throws {
        try await withStoreKitSession { session in
            let purchase = try await capturePurchaseAction()
            let authority = makeHostAuthority()
            await authority.refreshProducts()

            #expect(await StoreKit.Transaction.latest(for: HostProductIdentifier.lifetime) == nil)
            #expect(await StoreKit.Transaction.verifiedLatest(for: HostProductIdentifier.lifetime) == nil)
            #expect(await authority.latestTransaction(for: HostProductIdentifier.lifetime) == nil)
            #expect(await authority.latestTransaction(for: HostEntitlement.lifetime) == nil)
            #expect(await authority.latestTransaction(for: HostEntitlement.pro) == nil)

            let lifetimeResult = try await purchase(HostProductIdentifier.lifetime, with: authority)
            let lifetimeTransaction = try await requireVerifiedAndFinished(
                lifetimeResult,
                productID: HostProductIdentifier.lifetime.id
            )
            try #require(await waitForStoreEntitlement(HostProductIdentifier.lifetime.id, present: true))

            let verifiedLatestLifetime = try #require(
                await StoreKit.Transaction.verifiedLatest(for: HostProductIdentifier.lifetime)
            )
            #expect(verifiedLatestLifetime.id == lifetimeTransaction.id)
            #expect(verifiedLatestLifetime.productID == HostProductIdentifier.lifetime.id)

            let authorityLatestLifetime = try #require(
                await authority.latestTransaction(for: HostProductIdentifier.lifetime)
            )
            #expect(authorityLatestLifetime.id == lifetimeTransaction.id)

            let authorityEntitlementLifetime = try #require(
                await authority.latestTransaction(for: HostEntitlement.lifetime)
            )
            #expect(authorityEntitlementLifetime.id == lifetimeTransaction.id)

            var allLifetimeIDs: [UInt64] = []
            for await result in StoreKit.Transaction.all(for: HostProductIdentifier.lifetime) {
                if case let .verified(transaction) = result {
                    allLifetimeIDs.append(transaction.id)
                }
            }
            #expect(allLifetimeIDs.contains(lifetimeTransaction.id))

            var currentLifetimeIDs: [UInt64] = []
            for await result in StoreKit.Transaction.currentEntitlements(for: HostProductIdentifier.lifetime) {
                if case let .verified(transaction) = result {
                    currentLifetimeIDs.append(transaction.id)
                }
            }
            #expect(currentLifetimeIDs.contains(lifetimeTransaction.id))

            let monthlyResult = try await purchase(HostProductIdentifier.monthly, with: authority)
            let monthlyTransaction = try await requireVerifiedAndFinished(
                monthlyResult,
                productID: HostProductIdentifier.monthly.id
            )
            let authorityLatestMonthly = try #require(
                await authority.latestTransaction(for: HostProductIdentifier.monthly)
            )
            #expect(authorityLatestMonthly.id == monthlyTransaction.id)
            #expect(await authority.latestTransaction(for: HostEntitlement.pro) == nil)

            let yearlyResult = try await purchase(HostProductIdentifier.yearly, with: authority)
            let yearlyTransaction = try await requireVerifiedAndFinished(
                yearlyResult,
                productID: HostProductIdentifier.yearly.id
            )
            let authorityLatestPro = try #require(await authority.latestTransaction(for: HostEntitlement.pro))
            #expect(authorityLatestPro.id == yearlyTransaction.id)

            try await withSimulatedError(.verification(.invalidSignature), forAPI: .verification, in: session) {
                let seasonPurchase = try await purchase(HostProductIdentifier.season, with: authority)
                if case .success(.unverified) = seasonPurchase {
                    // Expected
                } else {
                    Issue.record("Expected unverified season purchase under simulated error, got \(seasonPurchase).")
                }
                let rawLatest = try #require(await StoreKit.Transaction.latest(for: HostProductIdentifier.season))
                if case .unverified = rawLatest {
                    // Expected
                } else {
                    Issue.record("Expected unverified latest transaction under simulated error, got \(rawLatest).")
                }
                #expect(await StoreKit.Transaction.verifiedLatest(for: HostProductIdentifier.season) == nil)
                #expect(await authority.latestTransaction(for: HostProductIdentifier.season) == nil)
                #expect(await authority.latestTransaction(for: HostEntitlement.season) == nil)
            }
        }
    }

    @Test("EntitlementCapability evaluation and ephemeral authorities work end-to-end against live StoreKit")
    @MainActor
    func capabilityEvaluationAndEphemeralAuthoritiesWorkEndToEnd() async throws {
        try await withStoreKitSession { session in
            let purchase = try await capturePurchaseAction()

            let defaultAuthority = EntitlementAuthority<HostEntitlement>()
            #expect(defaultAuthority.entitlements.hostEntitlements == nil)
            #expect(!defaultAuthority.hasConfirmedEntitlements)
            #expect(defaultAuthority.value(for: HostQuotaCapability.exportLimit) == 10)
            #expect(defaultAuthority.value(for: HostBetaQuotaCapability.exportLimit) == 10)
            #expect(defaultAuthority.value(for: HostBetaQuotaCapability.exportLimit, given: true) == 500)

            await defaultAuthority.start()
            defer { defaultAuthority.stop() }
            #expect(defaultAuthority.isStarted)
            #expect(defaultAuthority.hasConfirmedEntitlements)
            #expect(defaultAuthority.entitlements.hostEntitlements == [])
            #expect(defaultAuthority.product(for: HostProductIdentifier.lifetime)?.id == HostProductIdentifier.lifetime.id)
            #expect(defaultAuthority.value(for: HostQuotaCapability.exportLimit) == 10)

            let monthlyResult = try await purchase(HostProductIdentifier.monthly, with: defaultAuthority)
            try await requireVerifiedAndFinished(monthlyResult, productID: HostProductIdentifier.monthly.id)
            #expect(defaultAuthority.has(.pro))
            #expect(defaultAuthority.value(for: HostQuotaCapability.exportLimit) == 1_000)

            let lifetimeResult = try await purchase(HostProductIdentifier.lifetime, with: defaultAuthority)
            let lifetimeTransaction = try await requireVerifiedAndFinished(
                lifetimeResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(defaultAuthority.has(.lifetime))
            #expect(defaultAuthority.value(for: HostQuotaCapability.exportLimit) == 10_000)
            #expect(defaultAuthority.value(for: HostBetaQuotaCapability.exportLimit, given: false) == 10_000)
            #expect(defaultAuthority.value(for: HostBetaQuotaCapability.exportLimit, given: true) == 10_000)

            try #require(await waitForStoreEntitlement(lifetimeTransaction.productID, present: true))
            let refundWaiter = ObservationWaiter(authority: defaultAuthority) {
                $0.value(for: HostQuotaCapability.exportLimit) == 1_000
            }
            try session.refundTransaction(identifier: UInt(lifetimeTransaction.id))
            try #require(await waitForStoreEntitlement(lifetimeTransaction.productID, present: false))
            await defaultAuthority.refreshEntitlements()
            try #require(await refundWaiter.wait())
            #expect(defaultAuthority.value(for: HostQuotaCapability.exportLimit) == 1_000)

            defaultAuthority.stop()
            session.clearTransactions()

            let ephemeralAuthority = EntitlementAuthority<HostEntitlement>(
                configuration: .ephemeral(
                    nonRenewingSubscriptionExpirationDate: { $0.purchaseDate.addingTimeInterval(3_600) }
                )
            )
            #expect(ephemeralAuthority.entitlements.hostEntitlements == nil)
            #expect(!ephemeralAuthority.hasConfirmedEntitlements)
            #expect(ephemeralAuthority.value(for: HostQuotaCapability.exportLimit) == 10)

            await ephemeralAuthority.refreshProducts()
            let seasonResult = try await purchase(HostProductIdentifier.season, with: ephemeralAuthority)
            try await requireVerifiedAndFinished(seasonResult, productID: HostProductIdentifier.season.id)
            #expect(ephemeralAuthority.has(.season))
            #expect(ephemeralAuthority.hasConfirmedEntitlements)
            #expect(ephemeralAuthority.value(for: HostQuotaCapability.exportLimit) == 100)
            #expect(ephemeralAuthority.expirationDate(for: .season) != nil)
        }
    }

    @Test("Started authority passively records live subscription status updates when StoreKit emits them")
    @MainActor
    func startedAuthorityObservesLiveSubscriptionStatusUpdates() async throws {
        try await withStoreKitSession { session in
            let purchase = try await capturePurchaseAction()
            let authority = makeHostAuthority()
            #expect(authority.subscriptionStatuses.isEmpty)
            #expect(authority.subscriptionStatus(for: HostProductIdentifier.monthly) == nil)
            #expect(authority.subscriptionStatus(for: HostEntitlement.pro) == nil)

            await authority.start()
            defer { authority.stop() }

            let subscribedStatusWaiter = ObservationWaiter(authority: authority) {
                $0.subscriptionStatus(for: HostProductIdentifier.monthly) != nil
            }
            let purchaseResult = try await purchase(HostProductIdentifier.monthly, with: authority)
            let transaction = try await requireVerifiedAndFinished(
                purchaseResult,
                productID: HostProductIdentifier.monthly.id
            )
            try #require(await waitForStoreEntitlement(HostProductIdentifier.monthly.id, present: true))

            try #require(await subscribedStatusWaiter.wait())
            let status = try #require(authority.subscriptionStatus(for: HostProductIdentifier.monthly))
            #expect(status.productIdentifier == .monthly)
            #expect(status.entitlement == .pro)
            #expect(status.state == .subscribed)
            #expect(status.willAutoRenew == true)
            #expect(status.autoRenewPreference == .monthly)
            #expect(!status.isInBillingGracePeriod)
            #expect(!status.isPendingRenewalChange)
            #expect(authority.subscriptionStatus(for: HostEntitlement.pro) == status)

            let autoRenewOffWaiter = ObservationWaiter(authority: authority) {
                $0.subscriptionStatus(for: HostProductIdentifier.monthly)?.willAutoRenew == false
            }
            try session.disableAutoRenewForTransaction(identifier: UInt(transaction.id))
            try #require(await autoRenewOffWaiter.wait())
            let updatedStatus = try #require(authority.subscriptionStatus(for: HostProductIdentifier.monthly))
            #expect(updatedStatus.willAutoRenew == false)
            #expect(updatedStatus.state == .subscribed)
            #expect(!updatedStatus.isInBillingGracePeriod)
            #expect(!updatedStatus.isPendingRenewalChange)
            #expect(authority.subscriptionStatus(for: HostEntitlement.pro) == updatedStatus)
        }
    }
}

let unmappedHostProductID = "com.example.entitlements.host.unmapped"

enum HostProductIdentifier: String, CaseIterable, StoreProductIdentifier {
    case lifetime = "com.example.entitlements.host.lifetime"
    case monthly = "com.example.entitlements.host.monthly"
    case season = "com.example.entitlements.host.season"
    case yearly = "com.example.entitlements.host.yearly"
}

enum HostEntitlement: String, StoreEntitlement {
    case lifetime
    case pro
    case season

    init?(transaction: StoreKit.Transaction) {
        switch HostProductIdentifier(transaction: transaction) {
        case .some(.lifetime):
            self = .lifetime
        case .some(.monthly), .some(.yearly):
            self = .pro
        case .some(.season):
            self = .season
        case .none:
            return nil
        }
    }

    var preferredProductIdentifier: HostProductIdentifier {
        switch self {
        case .lifetime: .lifetime
        case .pro: .yearly
        case .season: .season
        }
    }

    var title: String {
        switch self {
        case .lifetime: "Lifetime"
        case .pro: "Pro"
        case .season: "Season Pass"
        }
    }
}

enum HostFeature: EntitlementFeature {
    typealias Entitlement = HostEntitlement

    case export
    case sync

    var entitlementRequirement: EntitlementRequirement<HostEntitlement> {
        switch self {
        case .export: .init(preferredEntitlement: .lifetime, entitlements: [.pro])
        case .sync: .init(.pro)
        }
    }
}

enum HostQuotaCapability: EntitlementCapability {
    typealias Entitlement = HostEntitlement

    case exportLimit

    func value(for entitlements: Set<HostEntitlement>) -> Int {
        if entitlements.contains(.lifetime) {
            return 10_000
        }
        if entitlements.contains(.pro) {
            return 1_000
        }
        if entitlements.contains(.season) {
            return 100
        }
        return 10
    }
}

enum HostBetaQuotaCapability: EntitlementCapability {
    typealias Entitlement = HostEntitlement

    case exportLimit

    func value(for entitlements: Set<HostEntitlement>) -> Int {
        value(for: entitlements, given: false)
    }

    func value(for entitlements: Set<HostEntitlement>, given isBetaTester: Bool) -> Int {
        if entitlements.contains(.lifetime) {
            return 10_000
        }
        return isBetaTester ? 500 : 10
    }
}

extension EntitlementAuthority<HostEntitlement>.EntitlementState {
    var hostEntitlements: Set<HostEntitlement>? {
        switch self {
        case let .completed(.success(entitlements)): entitlements
        case .completed(.failure), .inProgress: nil
        }
    }
}

@MainActor
func makeHostAuthority(
    cachedEntitlements: EntitlementAuthority<HostEntitlement>.EntitlementState = .completed(.success([])),
    storeCachedEntitlements: @escaping @MainActor (EntitlementAuthority<HostEntitlement>.EntitlementState) -> Void = { _ in },
    shouldLoadCurrentEntitlementsFromStoreKit: @escaping @MainActor () -> Bool = { true },
    nonRenewingSubscriptionExpirationDate: @escaping @Sendable (StoreKit.Transaction) -> Date? = { _ in nil }
) -> EntitlementAuthority<HostEntitlement> {
    EntitlementAuthority(
        configuration: .init(
            loadCachedEntitlements: { cachedEntitlements },
            storeCachedEntitlements: storeCachedEntitlements,
            shouldLoadCurrentEntitlementsFromStoreKit: shouldLoadCurrentEntitlementsFromStoreKit,
            syncPurchasesWithAppStore: {},
            nonRenewingSubscriptionExpirationDate: nonRenewingSubscriptionExpirationDate
        )
    )
}

@MainActor
func makeLoadedHostAuthority(
    clearing session: SKTestSession,
    storeCachedEntitlements: @escaping @MainActor (EntitlementAuthority<HostEntitlement>.EntitlementState) -> Void = { _ in }
) async -> EntitlementAuthority<HostEntitlement> {
    session.clearTransactions()
    let authority = makeHostAuthority(storeCachedEntitlements: storeCachedEntitlements)
    await authority.refreshProducts()
    return authority
}

@MainActor
enum StoreKitSessionHolder {
    private static var cachedSession: SKTestSession?

    static func session() throws -> SKTestSession {
        if let cachedSession {
            return cachedSession
        }
        let bundle = Bundle(for: BundleToken.self)
        let url = try #require(bundle.url(forResource: "StoreKitHostCatalog", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: url)
        cachedSession = session
        return session
    }
}

@MainActor
func withStoreKitSession(_ body: (SKTestSession) async throws -> Void) async throws {
    let session = try StoreKitSessionHolder.session()
    session.resetToDefaultState()
    session.disableDialogs = true
    session.clearTransactions()
    defer {
        session.clearTransactions()
        session.resetToDefaultState()
    }
    try await body(session)
}

@MainActor
func withSimulatedError<API: FailableStoreKitAPI>(
    _ error: API.Failure,
    forAPI api: API,
    in session: SKTestSession,
    body: () async throws -> Void
) async throws {
    try await session.setSimulatedError(error, forAPI: api)
    do {
        try await body()
    } catch {
        try? await session.setSimulatedError(nil, forAPI: api)
        throw error
    }
    try await session.setSimulatedError(nil, forAPI: api)
}

@MainActor
func capturePurchaseAction() async throws -> PurchaseAction {
    try #require(await waitForState(true) { StoreKitHostApp.purchaseAction != nil })
    return try #require(StoreKitHostApp.purchaseAction)
}

@MainActor
final class AuthorityReference<Entitlement: StoreEntitlement> {
    weak var authority: EntitlementAuthority<Entitlement>?
}

@MainActor
final class ObservationWaiter<Entitlement: StoreEntitlement> {
    private var continuation: CheckedContinuation<Bool, Never>?
    private var observation: EntitlementAuthorityObservation<Entitlement>?
    private var result: Bool?
    private var timeoutTask: Task<Void, Never>?

    init(
        authority: EntitlementAuthority<Entitlement>,
        predicate: @escaping @MainActor (EntitlementAuthority<Entitlement>) -> Bool
    ) {
        observation = authority.observeState { [weak self] authority in
            guard let self, result == nil, predicate(authority) else {
                return
            }
            resolve(matched: true)
        }
    }

    @MainActor
    deinit {
        timeoutTask?.cancel()
        observation?.cancel()
    }

    func wait(timeout: Duration = .seconds(30)) async -> Bool {
        if let result {
            return result
        }
        if Task.isCancelled {
            resolve(matched: false)
            return false
        }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if let result {
                    continuation.resume(returning: result)
                    return
                }
                if Task.isCancelled {
                    resolve(matched: false)
                    continuation.resume(returning: false)
                    return
                }
                precondition(self.continuation == nil)
                self.continuation = continuation
                timeoutTask = Task { @MainActor [weak self] in
                    do {
                        try await Task.sleep(for: timeout)
                    } catch {
                        return
                    }
                    self?.resolve(matched: false)
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.resolve(matched: false)
            }
        }
    }

    private func resolve(matched: Bool) {
        guard result == nil else {
            return
        }
        result = matched
        timeoutTask?.cancel()
        timeoutTask = nil
        observation?.cancel()
        observation = nil
        let pending = continuation
        continuation = nil
        pending?.resume(returning: matched)
    }
}

enum HostTestFailure: Error {
    case unexpectedPurchaseResult
}

@MainActor
func requireVerifiedTransaction(
    _ result: Product.PurchaseResult,
    productID: String,
    sourceLocation: SourceLocation = #_sourceLocation
) throws -> StoreKit.Transaction {
    guard case let .success(.verified(transaction)) = result else {
        Issue.record("Expected verified purchase for \(productID), got \(result).", sourceLocation: sourceLocation)
        throw HostTestFailure.unexpectedPurchaseResult
    }
    #expect(transaction.productID == productID, sourceLocation: sourceLocation)
    #expect(transaction.environment == .xcode, sourceLocation: sourceLocation)
    return transaction
}

@MainActor
func requireVerifiedTransaction(
    _ result: EntitlementPurchaseResult,
    productID: String,
    sourceLocation: SourceLocation = #_sourceLocation
) throws -> StoreKit.Transaction {
    guard case let .success(purchaseResult) = result else {
        Issue.record(
            "Expected successful purchase result for \(productID), got \(result).",
            sourceLocation: sourceLocation
        )
        throw HostTestFailure.unexpectedPurchaseResult
    }
    return try requireVerifiedTransaction(purchaseResult, productID: productID, sourceLocation: sourceLocation)
}

@MainActor
@discardableResult
func requireVerifiedAndFinished(
    _ result: Product.PurchaseResult,
    productID: String,
    sourceLocation: SourceLocation = #_sourceLocation
) async throws -> StoreKit.Transaction {
    let transaction = try requireVerifiedTransaction(result, productID: productID, sourceLocation: sourceLocation)
    try #require(await waitForFinishedTransaction(transaction.id), sourceLocation: sourceLocation)
    return transaction
}

@MainActor
@discardableResult
func requireVerifiedAndFinished(
    _ result: EntitlementPurchaseResult,
    productID: String,
    sourceLocation: SourceLocation = #_sourceLocation
) async throws -> StoreKit.Transaction {
    let transaction = try requireVerifiedTransaction(result, productID: productID, sourceLocation: sourceLocation)
    try #require(await waitForFinishedTransaction(transaction.id), sourceLocation: sourceLocation)
    return transaction
}

@MainActor
func waitForFinishedTransaction(_ id: UInt64) async throws -> Bool {
    try await waitForState(false) {
        try await StoreKit.Transaction.unfinished.contains { @Sendable in try $0.payloadValue.id == id }
    }
}

private final class BundleToken {}

@MainActor
func waitForStoreEntitlement(_ productID: String, present: Bool) async throws -> Bool {
    try await waitForState(present) {
        try await StoreKit.Transaction.currentEntitlements.contains { @Sendable in try $0.payloadValue.productID == productID }
    }
}

@MainActor
func waitForState(
    _ expected: Bool,
    timeout: Duration = .seconds(30),
    pollInterval: Duration = .milliseconds(100),
    read: () async throws -> Bool
) async throws -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: timeout)
    repeat {
        try Task.checkCancellation()
        if try await read() == expected {
            return true
        }
        try await clock.sleep(for: pollInterval)
    } while clock.now < deadline
    return try await read() == expected
}
