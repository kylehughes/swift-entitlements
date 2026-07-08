//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import StoreKit
import SwiftUI

extension PurchaseAction {
    /// Purchases the preferred product for a feature resolver and returns the purchase result.
    ///
    /// Successful purchases are processed through the resolver's entitlement authority, updating local entitlement
    /// state and the app-owned cache.
    ///
    /// - Parameter resolver: The feature resolver to purchase the preferred product for.
    @_disfavoredOverload
    public func callAsFunction<Value, Entitlement>(
        _ resolver: Entitled<Value, Entitlement>.Resolver
    ) async -> EntitlementPurchaseResult where Value: EntitlementFeature<Entitlement> {
        await entitlementPurchaseResult { () async throws(EntitlementPurchaseError) -> Product.PurchaseResult in
            try await self(resolver.value, with: resolver.entitlementAuthority)
        }
    }

    /// Purchases the preferred product for a feature resolver and returns the purchase result.
    ///
    /// Successful purchases are processed through the resolver's entitlement authority, updating local entitlement
    /// state and the app-owned cache.
    ///
    /// - Parameter resolver: The feature resolver to purchase the preferred product for.
    /// - Throws: An entitlement purchase error.
    public func callAsFunction<Value, Entitlement>(
        _ resolver: Entitled<Value, Entitlement>.Resolver
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Value: EntitlementFeature<Entitlement> {
        try await self(resolver.value, with: resolver.entitlementAuthority)
    }

    /// Purchases the preferred product for an entitlement resolver and returns the purchase result.
    ///
    /// Successful purchases are processed through the resolver's entitlement authority, updating local entitlement
    /// state and the app-owned cache.
    ///
    /// - Parameter resolver: The entitlement resolver to purchase the preferred product for.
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
    /// Successful purchases are processed through the resolver's entitlement authority, updating local entitlement
    /// state and the app-owned cache.
    ///
    /// - Parameter resolver: The entitlement resolver to purchase the preferred product for.
    /// - Throws: An entitlement purchase error.
    public func callAsFunction<Entitlement>(
        _ resolver: Entitled<Entitlement, Entitlement>.Resolver
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Entitlement: StoreEntitlement {
        try await self(resolver.value, with: resolver.entitlementAuthority)
    }

    /// Purchases the preferred product for a feature and returns the purchase result.
    ///
    /// - Parameter feature: The feature to purchase.
    /// - Parameter entitlementAuthority: The ``EntitlementAuthority`` to use for product lookup and purchase result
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

    /// Purchases the preferred product for a feature and returns the purchase result.
    ///
    /// - Parameter feature: The feature to purchase.
    /// - Parameter entitlementAuthority: The ``EntitlementAuthority`` to use for product lookup and purchase result
    ///   processing.
    /// - Throws: An entitlement purchase error.
    @inlinable
    public func callAsFunction<Entitlement>(
        _ feature: some EntitlementFeature<Entitlement>,
        with entitlementAuthority: EntitlementAuthority<Entitlement>
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await self(feature.entitlementRequirement.preferredEntitlement, with: entitlementAuthority)
    }

    /// Purchases the preferred product for an entitlement and returns the purchase result.
    ///
    /// - Parameter entitlement: The entitlement to purchase.
    /// - Parameter entitlementAuthority: The ``EntitlementAuthority`` to use for product lookup and purchase result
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
    /// - Parameter entitlement: The entitlement to purchase.
    /// - Parameter entitlementAuthority: The ``EntitlementAuthority`` to use for product lookup and purchase result
    ///   processing.
    /// - Throws: An entitlement purchase error.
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

    /// Purchases a product identifier and returns the purchase result.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter entitlementAuthority: The ``EntitlementAuthority`` to use for product lookup and purchase result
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

    /// Purchases a product identifier and returns the purchase result.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter entitlementAuthority: The ``EntitlementAuthority`` to use for product lookup and purchase result
    ///   processing.
    /// - Throws: An entitlement purchase error.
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
        do {
            let result = try await self(product)
            await entitlementAuthority.process(result)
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
