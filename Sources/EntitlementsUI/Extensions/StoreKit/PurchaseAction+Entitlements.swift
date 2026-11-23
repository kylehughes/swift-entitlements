//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import StoreKit
import SwiftUI

extension PurchaseAction {
    /// Purchases the preferred product for a feature resolver's preferred entitlement and returns the outcome as an
    /// `EntitlementPurchaseResult`.
    ///
    /// Looks up the preferred product for `resolver.value.entitlementRequirement.preferredEntitlement` in the
    /// resolver's `EntitlementAuthority`. When StoreKit returns a result, awaits `EntitlementAuthority.process(_:)`
    /// before returning. A verified, eligible purchase updates access immediately and writes the app-owned cache when
    /// the active entitlement set changes, even while observation is stopped. User cancellation (including a thrown
    /// `StoreKitError.userCancelled`) returns `.success(.userCancelled)`. Missing products (using the preferred
    /// entitlement's `title`) and purchase failures return `.failure` without updating authority state.
    ///
    /// - Parameter resolver: The feature resolver whose preferred entitlement and authority back the purchase.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including `.pending` and `.userCancelled`), or
    ///   `.failure` with the mapped `EntitlementPurchaseError`.
    @_disfavoredOverload
    public func callAsFunction<Value, Entitlement>(
        _ resolver: Entitled<Value, Entitlement>.Resolver
    ) async -> EntitlementPurchaseResult where Value: EntitlementFeature<Entitlement> {
        await entitlementPurchaseResult { () async throws(EntitlementPurchaseError) -> Product.PurchaseResult in
            try await self(resolver.value, with: resolver.entitlementAuthority)
        }
    }

    /// Purchases the preferred product for a feature resolver's preferred entitlement and returns StoreKit's purchase
    /// result.
    ///
    /// Looks up the preferred product for `resolver.value.entitlementRequirement.preferredEntitlement` in the
    /// resolver's `EntitlementAuthority`. When StoreKit returns a result, awaits `EntitlementAuthority.process(_:)`
    /// before returning. A verified, eligible purchase updates access immediately and writes the app-owned cache when
    /// the active entitlement set changes, even while observation is stopped. User cancellation (including a thrown
    /// `StoreKitError.userCancelled`) returns `.userCancelled` instead of throwing. Missing products (using the
    /// preferred entitlement's `title`) and purchase failures throw without updating authority state.
    ///
    /// - Parameter resolver: The feature resolver whose preferred entitlement and authority back the purchase.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in the authority or the purchase fails.
    public func callAsFunction<Value, Entitlement>(
        _ resolver: Entitled<Value, Entitlement>.Resolver
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Value: EntitlementFeature<Entitlement> {
        try await self(resolver.value, with: resolver.entitlementAuthority)
    }

    /// Purchases the preferred product for an entitlement resolver and returns the outcome as an
    /// `EntitlementPurchaseResult`.
    ///
    /// Looks up `resolver.value.preferredProductIdentifier` in the resolver's `EntitlementAuthority`. When StoreKit
    /// returns a result, awaits `EntitlementAuthority.process(_:)` before returning. A verified, eligible purchase
    /// updates access immediately and writes the app-owned cache when the active entitlement set changes, even while
    /// observation is stopped. User cancellation (including a thrown `StoreKitError.userCancelled`) returns
    /// `.success(.userCancelled)`. Missing products (using the entitlement's `title`) and purchase failures return
    /// `.failure` without updating authority state.
    ///
    /// - Parameter resolver: The entitlement resolver whose preferred product and authority back the purchase.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including `.pending` and `.userCancelled`), or
    ///   `.failure` with the mapped `EntitlementPurchaseError`.
    @_disfavoredOverload
    public func callAsFunction<Entitlement>(
        _ resolver: Entitled<Entitlement, Entitlement>.Resolver
    ) async -> EntitlementPurchaseResult where Entitlement: StoreEntitlement {
        await entitlementPurchaseResult { () async throws(EntitlementPurchaseError) -> Product.PurchaseResult in
            try await self(resolver.value, with: resolver.entitlementAuthority)
        }
    }

    /// Purchases the preferred product for an entitlement resolver and returns StoreKit's purchase result.
    ///
    /// Looks up `resolver.value.preferredProductIdentifier` in the resolver's `EntitlementAuthority`. When StoreKit
    /// returns a result, awaits `EntitlementAuthority.process(_:)` before returning. A verified, eligible purchase
    /// updates access immediately and writes the app-owned cache when the active entitlement set changes, even while
    /// observation is stopped. User cancellation (including a thrown `StoreKitError.userCancelled`) returns
    /// `.userCancelled` instead of throwing. Missing products (using the entitlement's `title`) and purchase failures
    /// throw without updating authority state.
    ///
    /// - Parameter resolver: The entitlement resolver whose preferred product and authority back the purchase.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in the authority or the purchase fails.
    public func callAsFunction<Entitlement>(
        _ resolver: Entitled<Entitlement, Entitlement>.Resolver
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Entitlement: StoreEntitlement {
        try await self(resolver.value, with: resolver.entitlementAuthority)
    }

    /// Purchases the preferred product for a feature's preferred entitlement and returns the outcome as an
    /// `EntitlementPurchaseResult`.
    ///
    /// Looks up the preferred product for `feature.entitlementRequirement.preferredEntitlement` in
    /// `entitlementAuthority`. When StoreKit returns a result, awaits `entitlementAuthority.process(_:)` before
    /// returning. A verified, eligible purchase updates access immediately and writes the app-owned cache when the
    /// active entitlement set changes, even while observation is stopped. User cancellation (including a thrown
    /// `StoreKitError.userCancelled`) returns `.success(.userCancelled)`. Missing products (using the preferred
    /// entitlement's `title`) and purchase failures return `.failure` without updating authority state.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` to use for product lookup and purchase result
    ///   processing.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including `.pending` and `.userCancelled`), or
    ///   `.failure` with the mapped `EntitlementPurchaseError`.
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

    /// Purchases the preferred product for a feature's preferred entitlement and returns StoreKit's purchase result.
    ///
    /// Looks up the preferred product for `feature.entitlementRequirement.preferredEntitlement` in
    /// `entitlementAuthority`. When StoreKit returns a result, awaits `entitlementAuthority.process(_:)` before
    /// returning. A verified, eligible purchase updates access immediately and writes the app-owned cache when the
    /// active entitlement set changes, even while observation is stopped. User cancellation (including a thrown
    /// `StoreKitError.userCancelled`) returns `.userCancelled` instead of throwing. Missing products (using the
    /// preferred entitlement's `title`) and purchase failures throw without updating authority state.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` to use for product lookup and purchase result
    ///   processing.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in `entitlementAuthority` or the purchase
    ///   fails.
    @inlinable
    public func callAsFunction<Entitlement>(
        _ feature: some EntitlementFeature<Entitlement>,
        with entitlementAuthority: EntitlementAuthority<Entitlement>
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await self(feature.entitlementRequirement.preferredEntitlement, with: entitlementAuthority)
    }

    /// Purchases the preferred product for an entitlement and returns the outcome as an `EntitlementPurchaseResult`.
    ///
    /// Looks up `entitlement.preferredProductIdentifier` in `entitlementAuthority`. When StoreKit returns a result,
    /// awaits `entitlementAuthority.process(_:)` before returning. A verified, eligible purchase updates access
    /// immediately and writes the app-owned cache when the active entitlement set changes, even while observation is
    /// stopped. User cancellation (including a thrown `StoreKitError.userCancelled`) returns
    /// `.success(.userCancelled)`. Missing products (using `entitlement.title`) and purchase failures return
    /// `.failure` without updating authority state.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is purchased.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` to use for product lookup and purchase result
    ///   processing.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including `.pending` and `.userCancelled`), or
    ///   `.failure` with the mapped `EntitlementPurchaseError`.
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

    /// Purchases the preferred product for an entitlement and returns StoreKit's purchase result.
    ///
    /// Looks up `entitlement.preferredProductIdentifier` in `entitlementAuthority`. When StoreKit returns a result,
    /// awaits `entitlementAuthority.process(_:)` before returning. A verified, eligible purchase updates access
    /// immediately and writes the app-owned cache when the active entitlement set changes, even while observation is
    /// stopped. User cancellation (including a thrown `StoreKitError.userCancelled`) returns `.userCancelled` instead
    /// of throwing. Missing products (using `entitlement.title`) and purchase failures throw without updating authority
    /// state.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is purchased.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` to use for product lookup and purchase result
    ///   processing.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in `entitlementAuthority` or the purchase
    ///   fails.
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

    /// Purchases a specific product identifier and returns the outcome as an `EntitlementPurchaseResult`.
    ///
    /// Looks up `productIdentifier` in `entitlementAuthority`. When StoreKit returns a result, awaits
    /// `entitlementAuthority.process(_:)` before returning. A verified, eligible purchase updates access immediately
    /// and writes the app-owned cache when the active entitlement set changes, even while observation is stopped. User
    /// cancellation (including a thrown `StoreKitError.userCancelled`) returns `.success(.userCancelled)`. Missing
    /// products (using `productIdentifier.id` as `productName`) and purchase failures return `.failure` without
    /// updating authority state.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` to use for product lookup and purchase result
    ///   processing.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including `.pending` and `.userCancelled`), or
    ///   `.failure` with the mapped `EntitlementPurchaseError`.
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

    /// Purchases a specific product identifier and returns StoreKit's purchase result.
    ///
    /// Looks up `productIdentifier` in `entitlementAuthority`. When StoreKit returns a result, awaits
    /// `entitlementAuthority.process(_:)` before returning. A verified, eligible purchase updates access immediately
    /// and writes the app-owned cache when the active entitlement set changes, even while observation is stopped. User
    /// cancellation (including a thrown `StoreKitError.userCancelled`) returns `.userCancelled` instead of throwing.
    /// Missing products (using `productIdentifier.id` as `productName`) and purchase failures throw without updating
    /// authority state.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` to use for product lookup and purchase result
    ///   processing.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in `entitlementAuthority` or the purchase
    ///   fails.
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
        await EntitlementPurchase.result(of: purchase)
    }

    @usableFromInline
    func purchaseProduct<Entitlement>(
        _ productIdentifier: Entitlement.ProductIdentifier,
        with entitlementAuthority: EntitlementAuthority<Entitlement>,
        productName: String
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Entitlement: StoreEntitlement {
        try await EntitlementPurchase.purchase(
            productIdentifier,
            with: entitlementAuthority,
            productName: productName
        ) { product in
            try await self(product)
        }
    }
}
