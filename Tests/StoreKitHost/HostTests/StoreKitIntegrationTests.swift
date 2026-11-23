//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import EntitlementsUI
import Foundation
@testable import HostApp
import StoreKit
import StoreKitTest
import SwiftUI
import Testing

@Suite("StoreKit Integration", .serialized)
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

    @Test("Typed PurchaseAction publishes access and writes cache before returning with observation off")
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

            guard case let .success(.verified(transaction)) = purchaseResult else {
                Issue.record("Expected verified lifetime purchase, got \(purchaseResult).")
                return
            }
            #expect(transaction.environment == .xcode)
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

            let productAuthority = makeHostAuthority()
            await productAuthority.refreshProducts()
            let throwingProductResult = try await purchase(HostProductIdentifier.lifetime, with: productAuthority)
            try #require(await verifiedAndFinished(throwingProductResult, productID: HostProductIdentifier.lifetime.id))
            #expect(productAuthority.has(.lifetime))

            session.clearTransactions()
            let resultProductAuthority = makeHostAuthority()
            await resultProductAuthority.refreshProducts()
            let nonThrowingProductResult: EntitlementPurchaseResult = await purchase(
                HostProductIdentifier.lifetime,
                with: resultProductAuthority
            )
            try #require(await verifiedAndFinished(nonThrowingProductResult, productID: HostProductIdentifier.lifetime.id))
            #expect(resultProductAuthority.has(.lifetime))

            session.clearTransactions()
            let entitlementResultAuthority = makeHostAuthority()
            await entitlementResultAuthority.refreshProducts()
            let nonThrowingEntitlementResult: EntitlementPurchaseResult = await purchase(
                HostEntitlement.lifetime,
                with: entitlementResultAuthority
            )
            try #require(await verifiedAndFinished(nonThrowingEntitlementResult, productID: HostProductIdentifier.lifetime.id))
            #expect(entitlementResultAuthority.has(.lifetime))

            session.clearTransactions()
            let featureAuthority = makeHostAuthority()
            await featureAuthority.refreshProducts()
            let throwingFeatureResult = try await purchase(HostFeature.export, with: featureAuthority)
            try #require(await verifiedAndFinished(throwingFeatureResult, productID: HostProductIdentifier.lifetime.id))
            #expect(featureAuthority.isEntitled(to: HostFeature.export))

            session.clearTransactions()
            let featureResultAuthority = makeHostAuthority()
            await featureResultAuthority.refreshProducts()
            let nonThrowingFeatureResult: EntitlementPurchaseResult = await purchase(
                HostFeature.export,
                with: featureResultAuthority
            )
            try #require(await verifiedAndFinished(nonThrowingFeatureResult, productID: HostProductIdentifier.lifetime.id))
            #expect(featureResultAuthority.isEntitled(to: HostFeature.export))

            session.clearTransactions()
            let entitlementResolverAuthority = makeHostAuthority()
            await entitlementResolverAuthority.refreshProducts()
            let entitlementResolver = Entitled<HostEntitlement, HostEntitlement>.Resolver(
                entitlementAuthority: entitlementResolverAuthority,
                value: .lifetime
            )
            let throwingEntitlementResolverResult = try await purchase(entitlementResolver)
            try #require(await verifiedAndFinished(throwingEntitlementResolverResult, productID: HostProductIdentifier.lifetime.id))
            #expect(entitlementResolverAuthority.has(.lifetime))

            session.clearTransactions()
            let entitlementResolverResultAuthority = makeHostAuthority()
            await entitlementResolverResultAuthority.refreshProducts()
            let entitlementResultResolver = Entitled<HostEntitlement, HostEntitlement>.Resolver(
                entitlementAuthority: entitlementResolverResultAuthority,
                value: .lifetime
            )
            let nonThrowingEntitlementResolverResult: EntitlementPurchaseResult = await purchase(
                entitlementResultResolver
            )
            try #require(
                await verifiedAndFinished(nonThrowingEntitlementResolverResult, productID: HostProductIdentifier.lifetime.id)
            )
            #expect(entitlementResolverResultAuthority.has(.lifetime))

            session.clearTransactions()
            let featureResolverAuthority = makeHostAuthority()
            await featureResolverAuthority.refreshProducts()
            let featureResolver = Entitled<HostFeature, HostEntitlement>.Resolver(
                entitlementAuthority: featureResolverAuthority,
                value: .export
            )
            let throwingFeatureResolverResult = try await purchase(featureResolver)
            try #require(await verifiedAndFinished(throwingFeatureResolverResult, productID: HostProductIdentifier.lifetime.id))
            #expect(featureResolverAuthority.isEntitled(to: HostFeature.export))

            session.clearTransactions()
            let featureResolverResultAuthority = makeHostAuthority()
            await featureResolverResultAuthority.refreshProducts()
            let featureResultResolver = Entitled<HostFeature, HostEntitlement>.Resolver(
                entitlementAuthority: featureResolverResultAuthority,
                value: .export
            )
            let nonThrowingFeatureResolverResult: EntitlementPurchaseResult = await purchase(featureResultResolver)
            try #require(await verifiedAndFinished(nonThrowingFeatureResolverResult, productID: HostProductIdentifier.lifetime.id))
            #expect(featureResolverResultAuthority.isEntitled(to: HostFeature.export))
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
                    Issue.record("Expected userCancelled, got \(throwingResult).")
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
            await authority.process(lifetimePurchase)
            #expect(authority.has(.lifetime))
            #expect(authority.hasPurchased(.lifetime))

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

    @Test("Started authority removes subscription access after expiration")
    @MainActor
    func startedAuthorityRemovesAccessAfterSubscriptionExpiration() async throws {
        try await withStoreKitSession { session in
            let purchase = try await capturePurchaseAction()
            let authority = makeHostAuthority()
            await authority.start()
            defer { authority.stop() }

            let purchaseResult = try await purchase(HostProductIdentifier.monthly, with: authority)
            guard case let .success(.verified(transaction)) = purchaseResult else {
                Issue.record("Expected verified monthly subscription purchase, got \(purchaseResult).")
                return
            }
            #expect(transaction.environment == .xcode)
            #expect(authority.has(.pro))
            #expect(authority.hasPurchased(.monthly))

            let productID = HostProductIdentifier.monthly.id
            try #require(await waitForStoreEntitlement(productID, present: true))
            let expiryWaiter = ObservationWaiter(authority: authority) { !$0.has(.pro) && !$0.hasPurchased(.monthly) }
            try session.disableAutoRenewForTransaction(identifier: UInt(transaction.id))
            try session.expireSubscription(productIdentifier: productID)

            try #require(await waitForStoreEntitlement(productID, present: false))
            await authority.refreshEntitlements()
            try #require(await expiryWaiter.wait())
            #expect(!authority.has(.pro))
            #expect(!authority.hasPurchased(.monthly))
        }
    }
}

private let unmappedHostProductID = "com.example.entitlements.host.unmapped"

private enum HostProductIdentifier: String, CaseIterable, StoreProductIdentifier {
    case lifetime = "com.example.entitlements.host.lifetime"
    case monthly = "com.example.entitlements.host.monthly"
    case season = "com.example.entitlements.host.season"
    case yearly = "com.example.entitlements.host.yearly"
}

private enum HostEntitlement: String, StoreEntitlement {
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

private enum HostFeature: EntitlementFeature {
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

extension EntitlementAuthority<HostEntitlement>.EntitlementState {
    fileprivate var hostEntitlements: Set<HostEntitlement>? {
        switch self {
        case let .completed(.success(entitlements)): entitlements
        case .completed(.failure), .inProgress: nil
        }
    }
}

@MainActor
private func makeHostAuthority(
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
private enum StoreKitSessionHolder {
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
private func withStoreKitSession(_ body: (SKTestSession) async throws -> Void) async throws {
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
private func withSimulatedError<API: FailableStoreKitAPI>(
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
private func capturePurchaseAction() async throws -> PurchaseAction {
    try #require(await waitForState(true) { StoreKitHostApp.purchaseAction != nil })
    return try #require(StoreKitHostApp.purchaseAction)
}

@MainActor
private final class ObservationWaiter<Entitlement: StoreEntitlement> {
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
        await withCheckedContinuation { continuation in
            if let result {
                continuation.resume(returning: result)
                return
            }
            precondition(self.continuation == nil)
            self.continuation = continuation
            timeoutTask = Task { [weak self] in
                do {
                    try await Task.sleep(for: timeout)
                } catch {
                    return
                }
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

@MainActor
private func verifiedAndFinished(_ result: Product.PurchaseResult, productID: String) async throws -> Bool {
    guard case let .success(.verified(transaction)) = result,
          transaction.productID == productID, transaction.environment == .xcode else {
        return false
    }
    return try await waitForFinishedTransaction(transaction.id)
}

@MainActor
private func verifiedAndFinished(_ result: EntitlementPurchaseResult, productID: String) async throws -> Bool {
    guard case let .success(purchaseResult) = result else {
        return false
    }
    return try await verifiedAndFinished(purchaseResult, productID: productID)
}

@MainActor
private func waitForFinishedTransaction(_ id: UInt64) async throws -> Bool {
    try await waitForState(false) {
        try await StoreKit.Transaction.unfinished.contains { @Sendable in try $0.payloadValue.id == id }
    }
}

private final class BundleToken {}

@MainActor
private func waitForStoreEntitlement(_ productID: String, present: Bool) async throws -> Bool {
    try await waitForState(present) {
        try await StoreKit.Transaction.currentEntitlements.contains { @Sendable in try $0.payloadValue.productID == productID }
    }
}

@MainActor
private func waitForState(_ expected: Bool, read: () async throws -> Bool) async throws -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: .seconds(30))
    repeat {
        if try await read() == expected {
            return true
        }
        try await clock.sleep(for: .milliseconds(100))
    } while clock.now < deadline
    return false
}
