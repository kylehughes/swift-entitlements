//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(iOS) && !targetEnvironment(macCatalyst)

import Entitlements
import StoreKit
import UIKit

extension EntitlementAuthority {
    /// Purchases the preferred product for a feature's preferred entitlement in a view controller and returns
    /// StoreKit's purchase result.
    ///
    /// Available on iOS and iPadOS 26.0+ (excluding Mac Catalyst). Looks up the preferred product for
    /// `feature.entitlementRequirement.preferredEntitlement` in this authority. When StoreKit returns a result, awaits
    /// `process(_:)` before returning. A verified, eligible purchase updates access immediately and writes the
    /// app-owned cache when the active entitlement set changes, even while observation is stopped. User cancellation
    /// (including a thrown `StoreKitError.userCancelled`) returns `.userCancelled` instead of throwing. Missing
    /// products (using the preferred entitlement's `title`) and purchase failures throw without updating authority
    /// state.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter viewController: The view controller in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in this authority or the purchase fails.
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

    /// Purchases the preferred product for a feature's preferred entitlement in a view controller and returns the
    /// outcome as an `EntitlementPurchaseResult`.
    ///
    /// Available on iOS and iPadOS 26.0+ (excluding Mac Catalyst). Looks up the preferred product for
    /// `feature.entitlementRequirement.preferredEntitlement` in this authority. When StoreKit returns a result, awaits
    /// `process(_:)` before returning. A verified, eligible purchase updates access immediately and writes the
    /// app-owned cache when the active entitlement set changes, even while observation is stopped. User cancellation
    /// (including a thrown `StoreKitError.userCancelled`) returns `.success(.userCancelled)`. Missing products (using
    /// the preferred entitlement's `title`) and purchase failures return `.failure` without updating authority state.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter viewController: The view controller in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including `.pending` and `.userCancelled`), or
    ///   `.failure` with the mapped `EntitlementPurchaseError`.
    @_disfavoredOverload
    public func purchase(
        _ feature: some EntitlementFeature<Entitlement>,
        confirmIn viewController: UIViewController,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult {
        do {
            return .success(try await purchase(feature, confirmIn: viewController, options: options))
        } catch {
            return .failure(error)
        }
    }

    /// Purchases the preferred product for an entitlement in a view controller and returns StoreKit's purchase result.
    ///
    /// Available on iOS and iPadOS 26.0+ (excluding Mac Catalyst). Looks up `entitlement.preferredProductIdentifier`
    /// in this authority. When StoreKit returns a result, awaits `process(_:)` before returning. A verified, eligible
    /// purchase updates access immediately and writes the app-owned cache when the active entitlement set changes,
    /// even while observation is stopped. User cancellation (including a thrown `StoreKitError.userCancelled`) returns
    /// `.userCancelled` instead of throwing. Missing products (using `entitlement.title`) and purchase failures throw
    /// without updating authority state.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is purchased.
    /// - Parameter viewController: The view controller in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in this authority or the purchase fails.
    public func purchase(
        _ entitlement: Entitlement,
        confirmIn viewController: UIViewController,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await purchaseProduct(
            entitlement.preferredProductIdentifier,
            productName: entitlement.title,
            confirmIn: viewController,
            options: options
        )
    }

    /// Purchases the preferred product for an entitlement in a view controller and returns the outcome as an
    /// `EntitlementPurchaseResult`.
    ///
    /// Available on iOS and iPadOS 26.0+ (excluding Mac Catalyst). Looks up `entitlement.preferredProductIdentifier`
    /// in this authority. When StoreKit returns a result, awaits `process(_:)` before returning. A verified, eligible
    /// purchase updates access immediately and writes the app-owned cache when the active entitlement set changes,
    /// even while observation is stopped. User cancellation (including a thrown `StoreKitError.userCancelled`) returns
    /// `.success(.userCancelled)`. Missing products (using `entitlement.title`) and purchase failures return
    /// `.failure` without updating authority state.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is purchased.
    /// - Parameter viewController: The view controller in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including `.pending` and `.userCancelled`), or
    ///   `.failure` with the mapped `EntitlementPurchaseError`.
    @_disfavoredOverload
    public func purchase(
        _ entitlement: Entitlement,
        confirmIn viewController: UIViewController,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult {
        do {
            return .success(try await purchase(entitlement, confirmIn: viewController, options: options))
        } catch {
            return .failure(error)
        }
    }

    /// Purchases a specific product identifier in a view controller and returns StoreKit's purchase result.
    ///
    /// Available on iOS and iPadOS 26.0+ (excluding Mac Catalyst). Looks up `productIdentifier` in this authority.
    /// When StoreKit returns a result, awaits `process(_:)` before returning. A verified, eligible purchase updates
    /// access immediately and writes the app-owned cache when the active entitlement set changes, even while
    /// observation is stopped. User cancellation (including a thrown `StoreKitError.userCancelled`) returns
    /// `.userCancelled` instead of throwing. Missing products (using `productIdentifier.id` as `productName`) and
    /// purchase failures throw without updating authority state.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter viewController: The view controller in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in this authority or the purchase fails.
    public func purchase(
        _ productIdentifier: Entitlement.ProductIdentifier,
        confirmIn viewController: UIViewController,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await purchaseProduct(
            productIdentifier,
            productName: productIdentifier.id,
            confirmIn: viewController,
            options: options
        )
    }

    /// Purchases a specific product identifier in a view controller and returns the outcome as an
    /// `EntitlementPurchaseResult`.
    ///
    /// Available on iOS and iPadOS 26.0+ (excluding Mac Catalyst). Looks up `productIdentifier` in this authority.
    /// When StoreKit returns a result, awaits `process(_:)` before returning. A verified, eligible purchase updates
    /// access immediately and writes the app-owned cache when the active entitlement set changes, even while
    /// observation is stopped. User cancellation (including a thrown `StoreKitError.userCancelled`) returns
    /// `.success(.userCancelled)`. Missing products (using `productIdentifier.id` as `productName`) and purchase
    /// failures return `.failure` without updating authority state.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter viewController: The view controller in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including `.pending` and `.userCancelled`), or
    ///   `.failure` with the mapped `EntitlementPurchaseError`.
    @_disfavoredOverload
    public func purchase(
        _ productIdentifier: Entitlement.ProductIdentifier,
        confirmIn viewController: UIViewController,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult {
        do {
            return .success(try await purchase(productIdentifier, confirmIn: viewController, options: options))
        } catch {
            return .failure(error)
        }
    }

    /// Purchases the preferred product for a feature's preferred entitlement in a UIKit scene and returns StoreKit's
    /// purchase result.
    ///
    /// Available on iOS and iPadOS 26.0+ (excluding Mac Catalyst). Looks up the preferred product for
    /// `feature.entitlementRequirement.preferredEntitlement` in this authority. When StoreKit returns a result, awaits
    /// `process(_:)` before returning. A verified, eligible purchase updates access immediately and writes the
    /// app-owned cache when the active entitlement set changes, even while observation is stopped. User cancellation
    /// (including a thrown `StoreKitError.userCancelled`) returns `.userCancelled` instead of throwing. Missing
    /// products (using the preferred entitlement's `title`) and purchase failures throw without updating authority
    /// state.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter scene: The UIKit scene in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in this authority or the purchase fails.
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

    /// Purchases the preferred product for a feature's preferred entitlement in a UIKit scene and returns the outcome
    /// as an `EntitlementPurchaseResult`.
    ///
    /// Available on iOS and iPadOS 26.0+ (excluding Mac Catalyst). Looks up the preferred product for
    /// `feature.entitlementRequirement.preferredEntitlement` in this authority. When StoreKit returns a result, awaits
    /// `process(_:)` before returning. A verified, eligible purchase updates access immediately and writes the
    /// app-owned cache when the active entitlement set changes, even while observation is stopped. User cancellation
    /// (including a thrown `StoreKitError.userCancelled`) returns `.success(.userCancelled)`. Missing products (using
    /// the preferred entitlement's `title`) and purchase failures return `.failure` without updating authority state.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter scene: The UIKit scene in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including `.pending` and `.userCancelled`), or
    ///   `.failure` with the mapped `EntitlementPurchaseError`.
    @_disfavoredOverload
    public func purchase(
        _ feature: some EntitlementFeature<Entitlement>,
        confirmIn scene: some UIScene,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult {
        do {
            return .success(try await purchase(feature, confirmIn: scene, options: options))
        } catch {
            return .failure(error)
        }
    }

    /// Purchases the preferred product for an entitlement in a UIKit scene and returns StoreKit's purchase result.
    ///
    /// Available on iOS and iPadOS 26.0+ (excluding Mac Catalyst). Looks up `entitlement.preferredProductIdentifier`
    /// in this authority. When StoreKit returns a result, awaits `process(_:)` before returning. A verified, eligible
    /// purchase updates access immediately and writes the app-owned cache when the active entitlement set changes,
    /// even while observation is stopped. User cancellation (including a thrown `StoreKitError.userCancelled`) returns
    /// `.userCancelled` instead of throwing. Missing products (using `entitlement.title`) and purchase failures throw
    /// without updating authority state.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is purchased.
    /// - Parameter scene: The UIKit scene in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in this authority or the purchase fails.
    public func purchase(
        _ entitlement: Entitlement,
        confirmIn scene: some UIScene,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await purchaseProduct(
            entitlement.preferredProductIdentifier,
            productName: entitlement.title,
            confirmIn: scene,
            options: options
        )
    }

    /// Purchases the preferred product for an entitlement in a UIKit scene and returns the outcome as an
    /// `EntitlementPurchaseResult`.
    ///
    /// Available on iOS and iPadOS 26.0+ (excluding Mac Catalyst). Looks up `entitlement.preferredProductIdentifier`
    /// in this authority. When StoreKit returns a result, awaits `process(_:)` before returning. A verified, eligible
    /// purchase updates access immediately and writes the app-owned cache when the active entitlement set changes,
    /// even while observation is stopped. User cancellation (including a thrown `StoreKitError.userCancelled`) returns
    /// `.success(.userCancelled)`. Missing products (using `entitlement.title`) and purchase failures return
    /// `.failure` without updating authority state.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is purchased.
    /// - Parameter scene: The UIKit scene in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including `.pending` and `.userCancelled`), or
    ///   `.failure` with the mapped `EntitlementPurchaseError`.
    @_disfavoredOverload
    public func purchase(
        _ entitlement: Entitlement,
        confirmIn scene: some UIScene,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult {
        do {
            return .success(try await purchase(entitlement, confirmIn: scene, options: options))
        } catch {
            return .failure(error)
        }
    }

    /// Purchases a specific product identifier in a UIKit scene and returns StoreKit's purchase result.
    ///
    /// Available on iOS and iPadOS 26.0+ (excluding Mac Catalyst). Looks up `productIdentifier` in this authority.
    /// When StoreKit returns a result, awaits `process(_:)` before returning. A verified, eligible purchase updates
    /// access immediately and writes the app-owned cache when the active entitlement set changes, even while
    /// observation is stopped. User cancellation (including a thrown `StoreKitError.userCancelled`) returns
    /// `.userCancelled` instead of throwing. Missing products (using `productIdentifier.id` as `productName`) and
    /// purchase failures throw without updating authority state.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter scene: The UIKit scene in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: The `Product.PurchaseResult` returned by StoreKit, or `.userCancelled` when StoreKit throws
    ///   `StoreKitError.userCancelled`.
    /// - Throws: An `EntitlementPurchaseError` if the product is not loaded in this authority or the purchase fails.
    public func purchase(
        _ productIdentifier: Entitlement.ProductIdentifier,
        confirmIn scene: some UIScene,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await purchaseProduct(
            productIdentifier,
            productName: productIdentifier.id,
            confirmIn: scene,
            options: options
        )
    }

    /// Purchases a specific product identifier in a UIKit scene and returns the outcome as an
    /// `EntitlementPurchaseResult`.
    ///
    /// Available on iOS and iPadOS 26.0+ (excluding Mac Catalyst). Looks up `productIdentifier` in this authority.
    /// When StoreKit returns a result, awaits `process(_:)` before returning. A verified, eligible purchase updates
    /// access immediately and writes the app-owned cache when the active entitlement set changes, even while
    /// observation is stopped. User cancellation (including a thrown `StoreKitError.userCancelled`) returns
    /// `.success(.userCancelled)`. Missing products (using `productIdentifier.id` as `productName`) and purchase
    /// failures return `.failure` without updating authority state.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter scene: The UIKit scene in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: `.success` with StoreKit's `Product.PurchaseResult` (including `.pending` and `.userCancelled`), or
    ///   `.failure` with the mapped `EntitlementPurchaseError`.
    @_disfavoredOverload
    public func purchase(
        _ productIdentifier: Entitlement.ProductIdentifier,
        confirmIn scene: some UIScene,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult {
        do {
            return .success(try await purchase(productIdentifier, confirmIn: scene, options: options))
        } catch {
            return .failure(error)
        }
    }

    private func purchaseProduct(
        _ productIdentifier: Entitlement.ProductIdentifier,
        productName: String,
        confirmIn viewController: UIViewController,
        options: Set<Product.PurchaseOption>
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await EntitlementPurchase.purchase(
            productIdentifier,
            with: self,
            productName: productName
        ) { product in
            try await product.purchase(confirmIn: viewController, options: options)
        }
    }

    private func purchaseProduct(
        _ productIdentifier: Entitlement.ProductIdentifier,
        productName: String,
        confirmIn scene: UIScene,
        options: Set<Product.PurchaseOption>
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await EntitlementPurchase.purchase(
            productIdentifier,
            with: self,
            productName: productName
        ) { product in
            try await product.purchase(confirmIn: scene, options: options)
        }
    }
}

#endif
