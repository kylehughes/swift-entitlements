//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(iOS) || os(tvOS) || os(visionOS)

public import Entitlements
public import StoreKit
public import UIKit

@available(macOS, unavailable)
@available(watchOS, unavailable)
extension EntitlementAuthority {
    /// Purchases the preferred product for a feature's preferred entitlement in a view controller.
    ///
    /// Available on iOS, iPadOS, Mac Catalyst, tvOS, and visionOS 26.0+. Tracks in-flight purchase state on
    /// `isPurchasing` and `isPurchasing(_:)`, awaits `process(_:)` before returning, and normalizes
    /// `StoreKitError.userCancelled` to `.userCancelled`.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter viewController: The view controller in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: StoreKit's `Product.PurchaseResult`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded or the purchase fails.
    @discardableResult
    public func purchase(
        _ feature: some EntitlementFeature<Entitlement>,
        confirmIn viewController: UIViewController,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await purchase(
            feature.entitlementRequirement.preferredEntitlement,
            confirmIn: viewController,
            options: options
        )
    }

    /// Purchases an entitlement's preferred product in a view controller.
    ///
    /// Available on iOS, iPadOS, Mac Catalyst, tvOS, and visionOS 26.0+. Tracks in-flight purchase state on
    /// `isPurchasing` and `isPurchasing(_:)`, awaits `process(_:)` before returning, and normalizes
    /// `StoreKitError.userCancelled` to `.userCancelled`.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product should be purchased.
    /// - Parameter viewController: The view controller in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: StoreKit's `Product.PurchaseResult`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded or the purchase fails.
    @discardableResult
    public func purchase(
        _ entitlement: Entitlement,
        confirmIn viewController: UIViewController,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await purchase(
            entitlement.preferredProductIdentifier,
            confirmIn: viewController,
            options: options
        )
    }

    /// Purchases a specific product identifier in a view controller.
    ///
    /// Available on iOS, iPadOS, Mac Catalyst, tvOS, and visionOS 26.0+. Tracks in-flight purchase state on
    /// `isPurchasing` and `isPurchasing(_:)`, awaits `process(_:)` before returning, and normalizes
    /// `StoreKitError.userCancelled` to `.userCancelled`.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter viewController: The view controller in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: StoreKit's `Product.PurchaseResult`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded or the purchase fails.
    @discardableResult
    public func purchase(
        _ productIdentifier: Entitlement.ProductIdentifier,
        confirmIn viewController: UIViewController,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await EntitlementPurchase.purchase(
            productIdentifier,
            with: self
        ) { product in
            try await product.purchase(confirmIn: viewController, options: options)
        }
    }

    /// Purchases the preferred product for a feature's preferred entitlement in a scene.
    ///
    /// Available on iOS, iPadOS, Mac Catalyst, tvOS, and visionOS 26.0+. Tracks in-flight purchase state on
    /// `isPurchasing` and `isPurchasing(_:)`, awaits `process(_:)` before returning, and normalizes
    /// `StoreKitError.userCancelled` to `.userCancelled`.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter scene: The scene in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: StoreKit's `Product.PurchaseResult`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded or the purchase fails.
    @discardableResult
    public func purchase(
        _ feature: some EntitlementFeature<Entitlement>,
        confirmIn scene: some UIScene,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await purchase(
            feature.entitlementRequirement.preferredEntitlement,
            confirmIn: scene,
            options: options
        )
    }

    /// Purchases an entitlement's preferred product in a scene.
    ///
    /// Available on iOS, iPadOS, Mac Catalyst, tvOS, and visionOS 26.0+. Tracks in-flight purchase state on
    /// `isPurchasing` and `isPurchasing(_:)`, awaits `process(_:)` before returning, and normalizes
    /// `StoreKitError.userCancelled` to `.userCancelled`.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product should be purchased.
    /// - Parameter scene: The scene in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: StoreKit's `Product.PurchaseResult`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded or the purchase fails.
    @discardableResult
    public func purchase(
        _ entitlement: Entitlement,
        confirmIn scene: some UIScene,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await purchase(
            entitlement.preferredProductIdentifier,
            confirmIn: scene,
            options: options
        )
    }

    /// Purchases a specific product identifier in a scene.
    ///
    /// Available on iOS, iPadOS, Mac Catalyst, tvOS, and visionOS 26.0+. Tracks in-flight purchase state on
    /// `isPurchasing` and `isPurchasing(_:)`, awaits `process(_:)` before returning, and normalizes
    /// `StoreKitError.userCancelled` to `.userCancelled`.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter scene: The scene in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: StoreKit's `Product.PurchaseResult`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded or the purchase fails.
    @discardableResult
    public func purchase(
        _ productIdentifier: Entitlement.ProductIdentifier,
        confirmIn scene: some UIScene,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await EntitlementPurchase.purchase(
            productIdentifier,
            with: self
        ) { product in
            try await product.purchase(confirmIn: scene, options: options)
        }
    }
}

#endif
