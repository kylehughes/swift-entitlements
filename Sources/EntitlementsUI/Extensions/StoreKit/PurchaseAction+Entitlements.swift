//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import StoreKit
import SwiftUI

extension PurchaseAction {
    /// Purchases the preferred product for a feature resolver and returns the purchase result.
    ///
    /// - Parameter resolver: The feature resolver to purchase the preferred product for.
    @_disfavoredOverload
    public func callAsFunction<Value, Entitlement>(
        _ resolver: Entitled<Value, Entitlement>.Resolver
    ) async -> EntitlementPurchaseResult where Value: EntitledFeature<Entitlement> {
        await self(resolver.value, with: resolver.entitlementAuthority)
    }

    /// Purchases the preferred product for a feature resolver.
    ///
    /// - Parameter resolver: The feature resolver to purchase the preferred product for.
    /// - Throws: A StoreKit purchase error.
    public func callAsFunction<Value, Entitlement>(
        _ resolver: Entitled<Value, Entitlement>.Resolver
    ) async throws where Value: EntitledFeature<Entitlement> {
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
        _ feature: some EntitledFeature<Entitlement>,
        with entitlementAuthority: EntitlementAuthority<Entitlement>
    ) async -> EntitlementPurchaseResult {
        await self(feature.idealEntitlement, with: entitlementAuthority)
    }

    /// Purchases the preferred product for a feature.
    ///
    /// - Parameter feature: The feature to purchase.
    /// - Parameter entitlementAuthority: The ``EntitlementAuthority`` to use for product lookup and purchase result
    ///   processing.
    /// - Throws: A StoreKit purchase error.
    @inlinable
    public func callAsFunction<Entitlement>(
        _ feature: some EntitledFeature<Entitlement>,
        with entitlementAuthority: EntitlementAuthority<Entitlement>
    ) async throws {
        try await self(feature.idealEntitlement, with: entitlementAuthority)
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
        await self(entitlement.idealProductIdentifier, with: entitlementAuthority)
    }

    /// Purchases the preferred product for an entitlement.
    ///
    /// - Parameter entitlement: The entitlement to purchase.
    /// - Parameter entitlementAuthority: The ``EntitlementAuthority`` to use for product lookup and purchase result
    ///   processing.
    /// - Throws: A StoreKit purchase error.
    @inlinable
    public func callAsFunction<Entitlement>(
        _ entitlement: Entitlement,
        with entitlementAuthority: EntitlementAuthority<Entitlement>
    ) async throws where Entitlement: StoreEntitlement {
        try await self(entitlement.idealProductIdentifier, with: entitlementAuthority)
    }

    /// Purchases a product identifier and returns the purchase result.
    ///
    /// Returns `.success(nil)` when the authority has no loaded product for the identifier.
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
        guard let product = entitlementAuthority.product(for: productIdentifier) else {
            return .success(nil)
        }
        do {
            let result = try await self(product)
            entitlementAuthority.process(result)
            return .success(result)
        } catch let error as Product.PurchaseError {
            return .failure(.storeKit(.productPurchaseError(error)))
        } catch let error as StoreKitError {
            return .failure(.storeKit(.storeKitError(error)))
        } catch {
            return .failure(.unknown)
        }
    }

    /// Purchases a product identifier.
    ///
    /// Returns without throwing when the authority has no loaded product for the identifier.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter entitlementAuthority: The ``EntitlementAuthority`` to use for product lookup and purchase result
    ///   processing.
    /// - Throws: A StoreKit purchase error.
    @inlinable
    public func callAsFunction<Entitlement>(
        _ productIdentifier: Entitlement.ProductIdentifier,
        with entitlementAuthority: EntitlementAuthority<Entitlement>
    ) async throws where Entitlement: StoreEntitlement {
        guard let product = entitlementAuthority.product(for: productIdentifier) else {
            return
        }
        try await entitlementAuthority.process(self(product))
    }
}
