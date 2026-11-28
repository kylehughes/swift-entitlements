//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(macOS)

import AppKit
import Entitlements
import StoreKit

extension EntitlementAuthority {
    /// Purchases the preferred product for a feature's preferred entitlement in a window and returns StoreKit's purchase
    /// result.
    ///
    /// Available on macOS 26.0+. Looks up the preferred product for
    /// `feature.entitlementRequirement.preferredEntitlement` in this authority. When StoreKit returns a result, awaits
    /// `process(_:)` before returning. A verified, eligible purchase updates access immediately and writes the
    /// app-owned cache when the active entitlement set changes, even while observation is stopped. Unverified
    /// transactions, `.pending`, and user cancellation (including a thrown `StoreKitError.userCancelled`) return their
    /// `Product.PurchaseResult` without granting access or throwing. Unloaded products throw
    /// `EntitlementPurchaseError.productUnavailable(productName:)` with the preferred entitlement's `title`, and thrown
    /// errors (other than `StoreKitError.userCancelled`) map to `EntitlementPurchaseError`. Marks the product as in
    /// flight on `isPurchasing` and `isPurchasing(_:)` while awaiting StoreKit and processing the result; unloaded
    /// products fail without toggling in-flight state, and neither failure path updates entitlement state.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter window: The window in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in this authority or the purchase throws an
    ///   error other than `StoreKitError.userCancelled`.
    public func purchase(
        _ feature: some EntitlementFeature<Entitlement>,
        confirmIn window: NSWindow,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await purchase(
            feature.entitlementRequirement.preferredEntitlement,
            confirmIn: window,
            options: options
        )
    }

    /// Purchases the preferred product for a feature's preferred entitlement in a window and returns the outcome as an
    /// `EntitlementPurchaseResult`.
    ///
    /// Available on macOS 26.0+. Looks up the preferred product for
    /// `feature.entitlementRequirement.preferredEntitlement` in this authority. When StoreKit returns a result, awaits
    /// `process(_:)` before returning. A verified, eligible purchase updates access immediately and writes the
    /// app-owned cache when the active entitlement set changes, even while observation is stopped. Unverified
    /// transactions, `.pending`, and user cancellation (including a thrown `StoreKitError.userCancelled`) return
    /// `.success` without granting access. Unloaded products return `.failure(.productUnavailable(productName:))` with
    /// the preferred entitlement's `title`, and thrown errors (other than `StoreKitError.userCancelled`) return
    /// `.failure`. Marks the product as in flight on `isPurchasing` and `isPurchasing(_:)` while awaiting StoreKit and
    /// processing the result; unloaded products fail without toggling in-flight state, and neither failure path updates
    /// entitlement state.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter window: The window in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including unverified transactions, `.pending`,
    ///   and `.userCancelled`), or `.failure` with the mapped `EntitlementPurchaseError`.
    @_disfavoredOverload
    public func purchase(
        _ feature: some EntitlementFeature<Entitlement>,
        confirmIn window: NSWindow,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult {
        do {
            return .success(try await purchase(feature, confirmIn: window, options: options))
        } catch {
            return .failure(error)
        }
    }

    /// Purchases the preferred product for an entitlement in a window and returns StoreKit's purchase result.
    ///
    /// Available on macOS 26.0+. Looks up `entitlement.preferredProductIdentifier` in this authority. When StoreKit
    /// returns a result, awaits `process(_:)` before returning. A verified, eligible purchase updates access
    /// immediately and writes the app-owned cache when the active entitlement set changes, even while observation is
    /// stopped. Unverified transactions, `.pending`, and user cancellation (including a thrown
    /// `StoreKitError.userCancelled`) return their `Product.PurchaseResult` without granting access or throwing.
    /// Unloaded products throw `EntitlementPurchaseError.productUnavailable(productName:)` with `entitlement.title`,
    /// and thrown errors (other than `StoreKitError.userCancelled`) map to `EntitlementPurchaseError`. Marks the
    /// product as in flight on `isPurchasing` and `isPurchasing(_:)` while awaiting StoreKit and processing the result;
    /// unloaded products fail without toggling in-flight state, and neither failure path updates entitlement state.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is purchased.
    /// - Parameter window: The window in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in this authority or the purchase throws an
    ///   error other than `StoreKitError.userCancelled`.
    public func purchase(
        _ entitlement: Entitlement,
        confirmIn window: NSWindow,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await purchaseProduct(
            entitlement.preferredProductIdentifier,
            productName: entitlement.title,
            confirmIn: window,
            options: options
        )
    }

    /// Purchases the preferred product for an entitlement in a window and returns the outcome as an
    /// `EntitlementPurchaseResult`.
    ///
    /// Available on macOS 26.0+. Looks up `entitlement.preferredProductIdentifier` in this authority. When StoreKit
    /// returns a result, awaits `process(_:)` before returning. A verified, eligible purchase updates access
    /// immediately and writes the app-owned cache when the active entitlement set changes, even while observation is
    /// stopped. Unverified transactions, `.pending`, and user cancellation (including a thrown
    /// `StoreKitError.userCancelled`) return `.success` without granting access. Unloaded products return
    /// `.failure(.productUnavailable(productName:))` with `entitlement.title`, and thrown errors (other than
    /// `StoreKitError.userCancelled`) return `.failure`. Marks the product as in flight on `isPurchasing` and
    /// `isPurchasing(_:)` while awaiting StoreKit and processing the result; unloaded products fail without toggling
    /// in-flight state, and neither failure path updates entitlement state.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is purchased.
    /// - Parameter window: The window in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including unverified transactions, `.pending`,
    ///   and `.userCancelled`), or `.failure` with the mapped `EntitlementPurchaseError`.
    @_disfavoredOverload
    public func purchase(
        _ entitlement: Entitlement,
        confirmIn window: NSWindow,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult {
        do {
            return .success(try await purchase(entitlement, confirmIn: window, options: options))
        } catch {
            return .failure(error)
        }
    }

    /// Purchases a specific product identifier in a window and returns StoreKit's purchase result.
    ///
    /// Available on macOS 26.0+. Looks up `productIdentifier` in this authority. When StoreKit returns a result, awaits
    /// `process(_:)` before returning. A verified, eligible purchase updates access immediately and writes the
    /// app-owned cache when the active entitlement set changes, even while observation is stopped. Unverified
    /// transactions, `.pending`, and user cancellation (including a thrown `StoreKitError.userCancelled`) return their
    /// `Product.PurchaseResult` without granting access or throwing. Unloaded products throw
    /// `EntitlementPurchaseError.productUnavailable(productName:)` with `productIdentifier.id`, and thrown errors
    /// (other than `StoreKitError.userCancelled`) map to `EntitlementPurchaseError`. Marks the product as in flight on
    /// `isPurchasing` and `isPurchasing(_:)` while awaiting StoreKit and processing the result; unloaded products fail
    /// without toggling in-flight state, and neither failure path updates entitlement state.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter window: The window in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in this authority or the purchase throws an
    ///   error other than `StoreKitError.userCancelled`.
    public func purchase(
        _ productIdentifier: Entitlement.ProductIdentifier,
        confirmIn window: NSWindow,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await purchaseProduct(
            productIdentifier,
            productName: productIdentifier.id,
            confirmIn: window,
            options: options
        )
    }

    /// Purchases a specific product identifier in a window and returns the outcome as an `EntitlementPurchaseResult`.
    ///
    /// Available on macOS 26.0+. Looks up `productIdentifier` in this authority. When StoreKit returns a result, awaits
    /// `process(_:)` before returning. A verified, eligible purchase updates access immediately and writes the
    /// app-owned cache when the active entitlement set changes, even while observation is stopped. Unverified
    /// transactions, `.pending`, and user cancellation (including a thrown `StoreKitError.userCancelled`) return
    /// `.success` without granting access. Unloaded products return `.failure(.productUnavailable(productName:))` with
    /// `productIdentifier.id`, and thrown errors (other than `StoreKitError.userCancelled`) return `.failure`. Marks
    /// the product as in flight on `isPurchasing` and `isPurchasing(_:)` while awaiting StoreKit and processing the
    /// result; unloaded products fail without toggling in-flight state, and neither failure path updates entitlement
    /// state.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter window: The window in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including unverified transactions, `.pending`,
    ///   and `.userCancelled`), or `.failure` with the mapped `EntitlementPurchaseError`.
    @_disfavoredOverload
    public func purchase(
        _ productIdentifier: Entitlement.ProductIdentifier,
        confirmIn window: NSWindow,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult {
        do {
            return .success(try await purchase(productIdentifier, confirmIn: window, options: options))
        } catch {
            return .failure(error)
        }
    }

    private func purchaseProduct(
        _ productIdentifier: Entitlement.ProductIdentifier,
        productName: String,
        confirmIn window: NSWindow,
        options: Set<Product.PurchaseOption>
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await EntitlementPurchase.purchase(
            productIdentifier,
            with: self,
            productName: productName
        ) { product in
            try await product.purchase(confirmIn: window, options: options)
        }
    }
}

#endif
