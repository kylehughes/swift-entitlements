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
    /// the active entitlement set changes, even while observation is stopped. Unverified transactions, `.pending`, and
    /// user cancellation (including a thrown `StoreKitError.userCancelled`) return `.success` without granting access.
    /// Unloaded products return `.failure(.productUnavailable(productName:))` with the preferred entitlement's `title`,
    /// and thrown errors (other than `StoreKitError.userCancelled`) return `.failure`. Marks the product as in flight
    /// on `isPurchasing` and `isPurchasing(_:)` while awaiting StoreKit and processing the result; unloaded products
    /// fail without toggling in-flight state, and neither failure path updates entitlement state.
    ///
    /// - Parameter resolver: The feature resolver whose preferred entitlement and authority back the purchase.
    /// - Parameter options: StoreKit purchase options to forward to `PurchaseAction`. Defaults to an empty set.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including unverified transactions, `.pending`,
    ///   and `.userCancelled`), or `.failure` with the mapped `EntitlementPurchaseError`.
    @_disfavoredOverload
    public func callAsFunction<Value, Entitlement>(
        _ resolver: Entitled<Value, Entitlement>.Resolver,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult where Value: EntitlementFeature<Entitlement> {
        do {
            return .success(try await self(resolver.value, with: resolver.entitlementAuthority, options: options))
        } catch {
            return .failure(error)
        }
    }

    /// Purchases the preferred product for a feature resolver's preferred entitlement and returns StoreKit's purchase
    /// result.
    ///
    /// Looks up the preferred product for `resolver.value.entitlementRequirement.preferredEntitlement` in the
    /// resolver's `EntitlementAuthority`. When StoreKit returns a result, awaits `EntitlementAuthority.process(_:)`
    /// before returning. A verified, eligible purchase updates access immediately and writes the app-owned cache when
    /// the active entitlement set changes, even while observation is stopped. Unverified transactions, `.pending`, and
    /// user cancellation (including a thrown `StoreKitError.userCancelled`) return their `Product.PurchaseResult`
    /// without granting access or throwing. Unloaded products throw
    /// `EntitlementPurchaseError.productUnavailable(productName:)` with the preferred entitlement's `title`, and thrown
    /// errors (other than `StoreKitError.userCancelled`) map to `EntitlementPurchaseError`. Marks the product as in
    /// flight on `isPurchasing` and `isPurchasing(_:)` while awaiting StoreKit and processing the result; unloaded
    /// products fail without toggling in-flight state, and neither failure path updates entitlement state.
    ///
    /// - Parameter resolver: The feature resolver whose preferred entitlement and authority back the purchase.
    /// - Parameter options: StoreKit purchase options to forward to `PurchaseAction`. Defaults to an empty set.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in the authority or the purchase throws an
    ///   error other than `StoreKitError.userCancelled`.
    public func callAsFunction<Value, Entitlement>(
        _ resolver: Entitled<Value, Entitlement>.Resolver,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Value: EntitlementFeature<Entitlement> {
        try await self(resolver.value, with: resolver.entitlementAuthority, options: options)
    }

    /// Purchases the preferred product for an entitlement resolver and returns the outcome as an
    /// `EntitlementPurchaseResult`.
    ///
    /// Looks up `resolver.value.preferredProductIdentifier` in the resolver's `EntitlementAuthority`. When StoreKit
    /// returns a result, awaits `EntitlementAuthority.process(_:)` before returning. A verified, eligible purchase
    /// updates access immediately and writes the app-owned cache when the active entitlement set changes, even while
    /// observation is stopped. Unverified transactions, `.pending`, and user cancellation (including a thrown
    /// `StoreKitError.userCancelled`) return `.success` without granting access. Unloaded products return
    /// `.failure(.productUnavailable(productName:))` with the entitlement's `title`, and thrown errors (other than
    /// `StoreKitError.userCancelled`) return `.failure`. Marks the product as in flight on `isPurchasing` and
    /// `isPurchasing(_:)` while awaiting StoreKit and processing the result; unloaded products fail without toggling
    /// in-flight state, and neither failure path updates entitlement state.
    ///
    /// - Parameter resolver: The entitlement resolver whose preferred product and authority back the purchase.
    /// - Parameter options: StoreKit purchase options to forward to `PurchaseAction`. Defaults to an empty set.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including unverified transactions, `.pending`,
    ///   and `.userCancelled`), or `.failure` with the mapped `EntitlementPurchaseError`.
    @_disfavoredOverload
    public func callAsFunction<Entitlement>(
        _ resolver: Entitled<Entitlement, Entitlement>.Resolver,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult where Entitlement: StoreEntitlement {
        do {
            return .success(try await self(resolver.value, with: resolver.entitlementAuthority, options: options))
        } catch {
            return .failure(error)
        }
    }

    /// Purchases the preferred product for an entitlement resolver and returns StoreKit's purchase result.
    ///
    /// Looks up `resolver.value.preferredProductIdentifier` in the resolver's `EntitlementAuthority`. When StoreKit
    /// returns a result, awaits `EntitlementAuthority.process(_:)` before returning. A verified, eligible purchase
    /// updates access immediately and writes the app-owned cache when the active entitlement set changes, even while
    /// observation is stopped. Unverified transactions, `.pending`, and user cancellation (including a thrown
    /// `StoreKitError.userCancelled`) return their `Product.PurchaseResult` without granting access or throwing.
    /// Unloaded products throw `EntitlementPurchaseError.productUnavailable(productName:)` with the entitlement's
    /// `title`, and thrown errors (other than `StoreKitError.userCancelled`) map to `EntitlementPurchaseError`. Marks
    /// the product as in flight on `isPurchasing` and `isPurchasing(_:)` while awaiting StoreKit and processing the
    /// result; unloaded products fail without toggling in-flight state, and neither failure path updates entitlement
    /// state.
    ///
    /// - Parameter resolver: The entitlement resolver whose preferred product and authority back the purchase.
    /// - Parameter options: StoreKit purchase options to forward to `PurchaseAction`. Defaults to an empty set.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in the authority or the purchase throws an
    ///   error other than `StoreKitError.userCancelled`.
    public func callAsFunction<Entitlement>(
        _ resolver: Entitled<Entitlement, Entitlement>.Resolver,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Entitlement: StoreEntitlement {
        try await self(resolver.value, with: resolver.entitlementAuthority, options: options)
    }

    /// Purchases the preferred product for a feature's preferred entitlement and returns the outcome as an
    /// `EntitlementPurchaseResult`.
    ///
    /// Looks up the preferred product for `feature.entitlementRequirement.preferredEntitlement` in
    /// `entitlementAuthority`. When StoreKit returns a result, awaits `entitlementAuthority.process(_:)` before
    /// returning. A verified, eligible purchase updates access immediately and writes the app-owned cache when the
    /// active entitlement set changes, even while observation is stopped. Unverified transactions, `.pending`, and user
    /// cancellation (including a thrown `StoreKitError.userCancelled`) return `.success` without granting access.
    /// Unloaded products return `.failure(.productUnavailable(productName:))` with the preferred entitlement's `title`,
    /// and thrown errors (other than `StoreKitError.userCancelled`) return `.failure`. Marks the product as in flight
    /// on `isPurchasing` and `isPurchasing(_:)` while awaiting StoreKit and processing the result; unloaded products
    /// fail without toggling in-flight state, and neither failure path updates entitlement state.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` to use for product lookup and purchase result
    ///   processing.
    /// - Parameter options: StoreKit purchase options to forward to `PurchaseAction`. Defaults to an empty set.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including unverified transactions, `.pending`,
    ///   and `.userCancelled`), or `.failure` with the mapped `EntitlementPurchaseError`.
    @_disfavoredOverload
    @inlinable
    public func callAsFunction<Entitlement>(
        _ feature: some EntitlementFeature<Entitlement>,
        with entitlementAuthority: EntitlementAuthority<Entitlement>,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult {
        do {
            return .success(try await self(feature, with: entitlementAuthority, options: options))
        } catch {
            return .failure(error)
        }
    }

    /// Purchases the preferred product for a feature's preferred entitlement and returns StoreKit's purchase result.
    ///
    /// Looks up the preferred product for `feature.entitlementRequirement.preferredEntitlement` in
    /// `entitlementAuthority`. When StoreKit returns a result, awaits `entitlementAuthority.process(_:)` before
    /// returning. A verified, eligible purchase updates access immediately and writes the app-owned cache when the
    /// active entitlement set changes, even while observation is stopped. Unverified transactions, `.pending`, and user
    /// cancellation (including a thrown `StoreKitError.userCancelled`) return their `Product.PurchaseResult` without
    /// granting access or throwing. Unloaded products throw `EntitlementPurchaseError.productUnavailable(productName:)`
    /// with the preferred entitlement's `title`, and thrown errors (other than `StoreKitError.userCancelled`) map to
    /// `EntitlementPurchaseError`. Marks the product as in flight on `isPurchasing` and `isPurchasing(_:)` while
    /// awaiting StoreKit and processing the result; unloaded products fail without toggling in-flight state, and
    /// neither failure path updates entitlement state.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` to use for product lookup and purchase result
    ///   processing.
    /// - Parameter options: StoreKit purchase options to forward to `PurchaseAction`. Defaults to an empty set.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in `entitlementAuthority` or the purchase
    ///   throws an error other than `StoreKitError.userCancelled`.
    @inlinable
    public func callAsFunction<Entitlement>(
        _ feature: some EntitlementFeature<Entitlement>,
        with entitlementAuthority: EntitlementAuthority<Entitlement>,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await self(
            feature.entitlementRequirement.preferredEntitlement,
            with: entitlementAuthority,
            options: options
        )
    }

    /// Purchases the preferred product for an entitlement and returns the outcome as an `EntitlementPurchaseResult`.
    ///
    /// Looks up `entitlement.preferredProductIdentifier` in `entitlementAuthority`. When StoreKit returns a result,
    /// awaits `entitlementAuthority.process(_:)` before returning. A verified, eligible purchase updates access
    /// immediately and writes the app-owned cache when the active entitlement set changes, even while observation is
    /// stopped. Unverified transactions, `.pending`, and user cancellation (including a thrown
    /// `StoreKitError.userCancelled`) return `.success` without granting access. Unloaded products return
    /// `.failure(.productUnavailable(productName:))` with `entitlement.title`, and thrown errors (other than
    /// `StoreKitError.userCancelled`) return `.failure`. Marks the product as in flight on `isPurchasing` and
    /// `isPurchasing(_:)` while awaiting StoreKit and processing the result; unloaded products fail without toggling
    /// in-flight state, and neither failure path updates entitlement state.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is purchased.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` to use for product lookup and purchase result
    ///   processing.
    /// - Parameter options: StoreKit purchase options to forward to `PurchaseAction`. Defaults to an empty set.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including unverified transactions, `.pending`,
    ///   and `.userCancelled`), or `.failure` with the mapped `EntitlementPurchaseError`.
    @_disfavoredOverload
    @inlinable
    public func callAsFunction<Entitlement>(
        _ entitlement: Entitlement,
        with entitlementAuthority: EntitlementAuthority<Entitlement>,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult where Entitlement: StoreEntitlement {
        do {
            return .success(try await self(entitlement, with: entitlementAuthority, options: options))
        } catch {
            return .failure(error)
        }
    }

    /// Purchases the preferred product for an entitlement and returns StoreKit's purchase result.
    ///
    /// Looks up `entitlement.preferredProductIdentifier` in `entitlementAuthority`. When StoreKit returns a result,
    /// awaits `entitlementAuthority.process(_:)` before returning. A verified, eligible purchase updates access
    /// immediately and writes the app-owned cache when the active entitlement set changes, even while observation is
    /// stopped. Unverified transactions, `.pending`, and user cancellation (including a thrown
    /// `StoreKitError.userCancelled`) return their `Product.PurchaseResult` without granting access or throwing.
    /// Unloaded products throw `EntitlementPurchaseError.productUnavailable(productName:)` with `entitlement.title`,
    /// and thrown errors (other than `StoreKitError.userCancelled`) map to `EntitlementPurchaseError`. Marks the
    /// product as in flight on `isPurchasing` and `isPurchasing(_:)` while awaiting StoreKit and processing the result;
    /// unloaded products fail without toggling in-flight state, and neither failure path updates entitlement state.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is purchased.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` to use for product lookup and purchase result
    ///   processing.
    /// - Parameter options: StoreKit purchase options to forward to `PurchaseAction`. Defaults to an empty set.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in `entitlementAuthority` or the purchase
    ///   throws an error other than `StoreKitError.userCancelled`.
    @inlinable
    public func callAsFunction<Entitlement>(
        _ entitlement: Entitlement,
        with entitlementAuthority: EntitlementAuthority<Entitlement>,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Entitlement: StoreEntitlement {
        try await purchaseProduct(
            entitlement.preferredProductIdentifier,
            with: entitlementAuthority,
            productName: entitlement.title,
            options: options
        )
    }

    /// Purchases a specific product identifier and returns the outcome as an `EntitlementPurchaseResult`.
    ///
    /// Looks up `productIdentifier` in `entitlementAuthority`. When StoreKit returns a result, awaits
    /// `entitlementAuthority.process(_:)` before returning. A verified, eligible purchase updates access immediately
    /// and writes the app-owned cache when the active entitlement set changes, even while observation is stopped.
    /// Unverified transactions, `.pending`, and user cancellation (including a thrown `StoreKitError.userCancelled`)
    /// return `.success` without granting access. Unloaded products return
    /// `.failure(.productUnavailable(productName:))` with `productIdentifier.id`, and thrown errors (other than
    /// `StoreKitError.userCancelled`) return `.failure`. Marks the product as in flight on `isPurchasing` and
    /// `isPurchasing(_:)` while awaiting StoreKit and processing the result; unloaded products fail without toggling
    /// in-flight state, and neither failure path updates entitlement state.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` to use for product lookup and purchase result
    ///   processing.
    /// - Parameter options: StoreKit purchase options to forward to `PurchaseAction`. Defaults to an empty set.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including unverified transactions, `.pending`,
    ///   and `.userCancelled`), or `.failure` with the mapped `EntitlementPurchaseError`.
    @_disfavoredOverload
    @inlinable
    public func callAsFunction<Entitlement>(
        _ productIdentifier: Entitlement.ProductIdentifier,
        with entitlementAuthority: EntitlementAuthority<Entitlement>,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult where Entitlement: StoreEntitlement {
        do {
            return .success(try await self(productIdentifier, with: entitlementAuthority, options: options))
        } catch {
            return .failure(error)
        }
    }

    /// Purchases a specific product identifier and returns StoreKit's purchase result.
    ///
    /// Looks up `productIdentifier` in `entitlementAuthority`. When StoreKit returns a result, awaits
    /// `entitlementAuthority.process(_:)` before returning. A verified, eligible purchase updates access immediately
    /// and writes the app-owned cache when the active entitlement set changes, even while observation is stopped.
    /// Unverified transactions, `.pending`, and user cancellation (including a thrown `StoreKitError.userCancelled`)
    /// return their `Product.PurchaseResult` without granting access or throwing. Unloaded products throw
    /// `EntitlementPurchaseError.productUnavailable(productName:)` with `productIdentifier.id`, and thrown errors
    /// (other than `StoreKitError.userCancelled`) map to `EntitlementPurchaseError`. Marks the product as in flight on
    /// `isPurchasing` and `isPurchasing(_:)` while awaiting StoreKit and processing the result; unloaded products fail
    /// without toggling in-flight state, and neither failure path updates entitlement state.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` to use for product lookup and purchase result
    ///   processing.
    /// - Parameter options: StoreKit purchase options to forward to `PurchaseAction`. Defaults to an empty set.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in `entitlementAuthority` or the purchase
    ///   throws an error other than `StoreKitError.userCancelled`.
    @inlinable
    public func callAsFunction<Entitlement>(
        _ productIdentifier: Entitlement.ProductIdentifier,
        with entitlementAuthority: EntitlementAuthority<Entitlement>,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Entitlement: StoreEntitlement {
        try await purchaseProduct(
            productIdentifier,
            with: entitlementAuthority,
            productName: productIdentifier.id,
            options: options
        )
    }

    @usableFromInline
    func purchaseProduct<Entitlement>(
        _ productIdentifier: Entitlement.ProductIdentifier,
        with entitlementAuthority: EntitlementAuthority<Entitlement>,
        productName: String,
        options: Set<Product.PurchaseOption>
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Entitlement: StoreEntitlement {
        try await EntitlementPurchase.purchase(
            productIdentifier,
            with: entitlementAuthority,
            productName: productName
        ) { product in
            try await self(product, options: options)
        }
    }
}
