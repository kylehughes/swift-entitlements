//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(macOS)

public import AppKit
public import Entitlements
public import StoreKit

@available(iOS, unavailable)
@available(macCatalyst, unavailable)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
@available(visionOS, unavailable)
extension EntitlementAuthority {
    /// Purchases the preferred product for a feature's preferred entitlement in a window.
    ///
    /// Available on native macOS 26.0+. Tracks in-flight purchase state on `isPurchasing` and `isPurchasing(_:)`,
    /// awaits `process(_:)` before returning, and normalizes `StoreKitError.userCancelled` to `.userCancelled`.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter window: The window in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: StoreKit's `Product.PurchaseResult`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded or the purchase fails.
    @discardableResult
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

    /// Purchases an entitlement's preferred product in a window.
    ///
    /// Available on native macOS 26.0+. Tracks in-flight purchase state on `isPurchasing` and `isPurchasing(_:)`,
    /// awaits `process(_:)` before returning, and normalizes `StoreKitError.userCancelled` to `.userCancelled`.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product should be purchased.
    /// - Parameter window: The window in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: StoreKit's `Product.PurchaseResult`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded or the purchase fails.
    @discardableResult
    public func purchase(
        _ entitlement: Entitlement,
        confirmIn window: NSWindow,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await purchase(
            entitlement.preferredProductIdentifier,
            confirmIn: window,
            options: options
        )
    }

    /// Purchases a specific product identifier in a window.
    ///
    /// Available on native macOS 26.0+. Tracks in-flight purchase state on `isPurchasing` and `isPurchasing(_:)`,
    /// awaits `process(_:)` before returning, and normalizes `StoreKitError.userCancelled` to `.userCancelled`.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter window: The window in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: StoreKit's `Product.PurchaseResult`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded or the purchase fails.
    @discardableResult
    public func purchase(
        _ productIdentifier: Entitlement.ProductIdentifier,
        confirmIn window: NSWindow,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await EntitlementPurchase.purchase(
            productIdentifier,
            with: self
        ) { product in
            try await product.purchase(confirmIn: window, options: options)
        }
    }
}

#endif
