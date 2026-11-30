//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

public import Entitlements
public import StoreKit
public import SwiftUI

extension PurchaseAction {
    /// Purchases the preferred product for a feature resolver's preferred entitlement and processes the result through
    /// its authority.
    ///
    /// Tracks in-flight purchase state on `isPurchasing` and `isPurchasing(_:)`, awaits
    /// `EntitlementAuthority.process(_:)` before returning, and normalizes `StoreKitError.userCancelled` to
    /// `.userCancelled`.
    ///
    /// - Parameter resolver: The feature resolver whose preferred entitlement and authority back the purchase.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: StoreKit's `Product.PurchaseResult`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded or the purchase fails.
    @discardableResult
    public func callAsFunction<Feature>(
        _ resolver: EntitledFeature<Feature>.Resolver,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Feature: EntitlementFeature {
        try await self(resolver.feature, with: resolver.entitlementAuthority, options: options)
    }

    /// Purchases the preferred product for an entitlement resolver and processes the result through its authority.
    ///
    /// Tracks in-flight purchase state on `isPurchasing` and `isPurchasing(_:)`, awaits
    /// `EntitlementAuthority.process(_:)` before returning, and normalizes `StoreKitError.userCancelled` to
    /// `.userCancelled`.
    ///
    /// - Parameter resolver: The entitlement resolver whose preferred product and authority back the purchase.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: StoreKit's `Product.PurchaseResult`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded or the purchase fails.
    @discardableResult
    public func callAsFunction<Entitlement>(
        _ resolver: Entitled<Entitlement>.Resolver,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Entitlement: StoreEntitlement {
        try await self(resolver.entitlement, with: resolver.entitlementAuthority, options: options)
    }

    /// Purchases the preferred product for a feature's preferred entitlement and processes the result through the
    /// supplied authority.
    ///
    /// Tracks in-flight purchase state on `isPurchasing` and `isPurchasing(_:)`, awaits
    /// `EntitlementAuthority.process(_:)` before returning, and normalizes `StoreKitError.userCancelled` to
    /// `.userCancelled`.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter entitlementAuthority: The authority used for product lookup and transaction processing.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: StoreKit's `Product.PurchaseResult`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded or the purchase fails.
    @discardableResult
    @inlinable
    public func callAsFunction<Entitlement>(
        _ feature: some EntitlementFeature<Entitlement>,
        with entitlementAuthority: EntitlementAuthority<Entitlement>,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Entitlement: StoreEntitlement {
        try await self(
            feature.entitlementRequirement.preferredEntitlement,
            with: entitlementAuthority,
            options: options
        )
    }

    /// Purchases an entitlement's preferred product and processes the result through the supplied authority.
    ///
    /// Tracks in-flight purchase state on `isPurchasing` and `isPurchasing(_:)`, awaits
    /// `EntitlementAuthority.process(_:)` before returning, and normalizes `StoreKitError.userCancelled` to
    /// `.userCancelled`.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product should be purchased.
    /// - Parameter entitlementAuthority: The authority used for product lookup and transaction processing.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: StoreKit's `Product.PurchaseResult`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded or the purchase fails.
    @discardableResult
    @inlinable
    public func callAsFunction<Entitlement>(
        _ entitlement: Entitlement,
        with entitlementAuthority: EntitlementAuthority<Entitlement>,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Entitlement: StoreEntitlement {
        try await self(
            entitlement.preferredProductIdentifier,
            with: entitlementAuthority,
            options: options
        )
    }

    /// Purchases a specific product identifier and processes the result through the supplied authority.
    ///
    /// Tracks in-flight purchase state on `isPurchasing` and `isPurchasing(_:)`, awaits
    /// `EntitlementAuthority.process(_:)` before returning, and normalizes `StoreKitError.userCancelled` to
    /// `.userCancelled`.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter entitlementAuthority: The authority used for product lookup and transaction processing.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: StoreKit's `Product.PurchaseResult`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded or the purchase fails.
    @discardableResult
    @inlinable
    public func callAsFunction<Entitlement>(
        _ productIdentifier: Entitlement.ProductIdentifier,
        with entitlementAuthority: EntitlementAuthority<Entitlement>,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Entitlement: StoreEntitlement {
        try await purchaseProduct(
            productIdentifier,
            with: entitlementAuthority,
            options: options
        )
    }

    @usableFromInline
    func purchaseProduct<Entitlement>(
        _ productIdentifier: Entitlement.ProductIdentifier,
        with entitlementAuthority: EntitlementAuthority<Entitlement>,
        options: Set<Product.PurchaseOption>
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Entitlement: StoreEntitlement {
        try await EntitlementPurchase.purchase(
            productIdentifier,
            with: entitlementAuthority
        ) { product in
            try await self(product, options: options)
        }
    }
}
