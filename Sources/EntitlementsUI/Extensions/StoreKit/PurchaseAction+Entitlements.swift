//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import StoreKit
import SwiftUI

extension PurchaseAction {
    /// Purchases the preferred product for a feature resolver's preferred entitlement and returns the outcome as a
    /// result.
    ///
    /// Processes the purchase result through the resolver's authority before returning, updating local state and
    /// writing the app-owned cache when the active entitlement set changes. User cancellation returns
    /// `.success(.userCancelled)`.
    ///
    /// - Parameter resolver: The feature resolver whose preferred entitlement determines the product.
    @_disfavoredOverload
    public func callAsFunction<Value, Entitlement>(
        _ resolver: Entitled<Value, Entitlement>.Resolver
    ) async -> EntitlementPurchaseResult where Value: EntitlementFeature<Entitlement> {
        await entitlementPurchaseResult { () async throws(EntitlementPurchaseError) -> Product.PurchaseResult in
            try await self(resolver.value, with: resolver.entitlementAuthority)
        }
    }

    /// Purchases the preferred product for a feature resolver's preferred entitlement and returns the purchase result.
    ///
    /// Processes the purchase result through the resolver's authority before returning, updating local state and
    /// writing the app-owned cache when the active entitlement set changes. User cancellation returns `.userCancelled`
    /// instead of throwing.
    ///
    /// - Parameter resolver: The feature resolver whose preferred entitlement determines the product.
    /// - Throws: An `EntitlementPurchaseError` when the product is unavailable or StoreKit reports a failure.
    public func callAsFunction<Value, Entitlement>(
        _ resolver: Entitled<Value, Entitlement>.Resolver
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Value: EntitlementFeature<Entitlement> {
        try await self(resolver.value, with: resolver.entitlementAuthority)
    }

    /// Purchases the preferred product for an entitlement resolver and returns the outcome as a result.
    ///
    /// Processes the purchase result through the resolver's authority before returning, updating local state and
    /// writing the app-owned cache when the active entitlement set changes. User cancellation returns
    /// `.success(.userCancelled)`.
    ///
    /// - Parameter resolver: The entitlement resolver whose preferred product is purchased.
    @_disfavoredOverload
    public func callAsFunction<Entitlement>(
        _ resolver: Entitled<Entitlement, Entitlement>.Resolver
    ) async -> EntitlementPurchaseResult where Entitlement: StoreEntitlement {
        await entitlementPurchaseResult { () async throws(EntitlementPurchaseError) -> Product.PurchaseResult in
            try await self(resolver.value, with: resolver.entitlementAuthority)
        }
    }

    /// Purchases the preferred product for an entitlement resolver and returns the purchase result.
    ///
    /// Processes the purchase result through the resolver's authority before returning, updating local state and
    /// writing the app-owned cache when the active entitlement set changes. User cancellation returns `.userCancelled`
    /// instead of throwing.
    ///
    /// - Parameter resolver: The entitlement resolver whose preferred product is purchased.
    /// - Throws: An `EntitlementPurchaseError` when the product is unavailable or StoreKit reports a failure.
    public func callAsFunction<Entitlement>(
        _ resolver: Entitled<Entitlement, Entitlement>.Resolver
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Entitlement: StoreEntitlement {
        try await self(resolver.value, with: resolver.entitlementAuthority)
    }

    /// Purchases the preferred product for a feature's preferred entitlement and returns the outcome as a result.
    ///
    /// Processes the purchase result through `entitlementAuthority` before returning, updating local state and writing
    /// the app-owned cache when the active entitlement set changes. User cancellation returns
    /// `.success(.userCancelled)`.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` to use for product lookup and purchase result
    ///   processing.
    @_disfavoredOverload
    @inlinable
    public func callAsFunction<Entitlement>(
        _ feature: some EntitlementFeature<Entitlement>,
        with entitlementAuthority: EntitlementAuthority<Entitlement>
    ) async -> EntitlementPurchaseResult {
        await entitlementPurchaseResult { () async throws(EntitlementPurchaseError) -> Product.PurchaseResult in
            try await self(feature, with: entitlementAuthority)
        }
    }

    /// Purchases the preferred product for a feature's preferred entitlement and returns the purchase result.
    ///
    /// Processes the purchase result through `entitlementAuthority` before returning, updating local state and writing
    /// the app-owned cache when the active entitlement set changes. User cancellation returns `.userCancelled` instead
    /// of throwing.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` to use for product lookup and purchase result
    ///   processing.
    /// - Throws: An `EntitlementPurchaseError` when the product is unavailable or StoreKit reports a failure.
    @inlinable
    public func callAsFunction<Entitlement>(
        _ feature: some EntitlementFeature<Entitlement>,
        with entitlementAuthority: EntitlementAuthority<Entitlement>
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await self(feature.entitlementRequirement.preferredEntitlement, with: entitlementAuthority)
    }

    /// Purchases the preferred product for an entitlement and returns the outcome as a result.
    ///
    /// Processes the purchase result through `entitlementAuthority` before returning, updating local state and writing
    /// the app-owned cache when the active entitlement set changes. User cancellation returns
    /// `.success(.userCancelled)`.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is purchased.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` to use for product lookup and purchase result
    ///   processing.
    @_disfavoredOverload
    @inlinable
    public func callAsFunction<Entitlement>(
        _ entitlement: Entitlement,
        with entitlementAuthority: EntitlementAuthority<Entitlement>
    ) async -> EntitlementPurchaseResult where Entitlement: StoreEntitlement {
        await entitlementPurchaseResult { () async throws(EntitlementPurchaseError) -> Product.PurchaseResult in
            try await self(entitlement, with: entitlementAuthority)
        }
    }

    /// Purchases the preferred product for an entitlement and returns the purchase result.
    ///
    /// Processes the purchase result through `entitlementAuthority` before returning, updating local state and writing
    /// the app-owned cache when the active entitlement set changes. User cancellation returns `.userCancelled` instead
    /// of throwing.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is purchased.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` to use for product lookup and purchase result
    ///   processing.
    /// - Throws: An `EntitlementPurchaseError` when the product is unavailable or StoreKit reports a failure.
    @inlinable
    public func callAsFunction<Entitlement>(
        _ entitlement: Entitlement,
        with entitlementAuthority: EntitlementAuthority<Entitlement>
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Entitlement: StoreEntitlement {
        try await purchaseProduct(
            entitlement.preferredProductIdentifier,
            with: entitlementAuthority,
            productName: entitlement.title
        )
    }

    /// Purchases a specific product identifier and returns the outcome as a result.
    ///
    /// Processes the purchase result through `entitlementAuthority` before returning, updating local state and writing
    /// the app-owned cache when the active entitlement set changes. User cancellation returns
    /// `.success(.userCancelled)`.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` to use for product lookup and purchase result
    ///   processing.
    @_disfavoredOverload
    @inlinable
    public func callAsFunction<Entitlement>(
        _ productIdentifier: Entitlement.ProductIdentifier,
        with entitlementAuthority: EntitlementAuthority<Entitlement>
    ) async -> EntitlementPurchaseResult where Entitlement: StoreEntitlement {
        await entitlementPurchaseResult { () async throws(EntitlementPurchaseError) -> Product.PurchaseResult in
            try await self(productIdentifier, with: entitlementAuthority)
        }
    }

    /// Purchases a specific product identifier and returns the purchase result.
    ///
    /// Processes the purchase result through `entitlementAuthority` before returning, updating local state and writing
    /// the app-owned cache when the active entitlement set changes. User cancellation returns `.userCancelled` instead
    /// of throwing.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` to use for product lookup and purchase result
    ///   processing.
    /// - Throws: An `EntitlementPurchaseError` when the product is unavailable or StoreKit reports a failure.
    @inlinable
    public func callAsFunction<Entitlement>(
        _ productIdentifier: Entitlement.ProductIdentifier,
        with entitlementAuthority: EntitlementAuthority<Entitlement>
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Entitlement: StoreEntitlement {
        try await purchaseProduct(
            productIdentifier,
            with: entitlementAuthority,
            productName: productIdentifier.id
        )
    }

    @usableFromInline
    func entitlementPurchaseResult(
        of purchase: () async throws(EntitlementPurchaseError) -> Product.PurchaseResult
    ) async -> EntitlementPurchaseResult {
        do {
            return .success(try await purchase())
        } catch {
            return .failure(error)
        }
    }

    @usableFromInline
    func purchaseProduct<Entitlement>(
        _ productIdentifier: Entitlement.ProductIdentifier,
        with entitlementAuthority: EntitlementAuthority<Entitlement>,
        productName: String
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Entitlement: StoreEntitlement {
        guard let product = entitlementAuthority.product(for: productIdentifier) else {
            throw .productUnavailable(productName: productName)
        }
        return try await Self.performPurchase(
            { try await self(product) },
            processingWith: { await entitlementAuthority.process($0) }
        )
    }

    static func performPurchase(
        _ purchase: () async throws -> Product.PurchaseResult,
        processingWith process: (Product.PurchaseResult) async -> Void
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        do {
            let result = try await purchase()
            await process(result)
            return result
        } catch StoreKitError.userCancelled {
            // Some platforms throw `StoreKitError.userCancelled` instead of returning
            // `Product.PurchaseResult.userCancelled` when the payment sheet is dismissed.
            return .userCancelled
        } catch let error as Product.PurchaseError {
            throw .storeKit(.purchase(error))
        } catch let error as StoreKitError {
            throw .storeKit(.store(error))
        } catch {
            throw .unknown(error)
        }
    }
}
