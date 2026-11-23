//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(iOS) && !targetEnvironment(macCatalyst)

import Entitlements
import StoreKit
import UIKit

extension EntitlementAuthority {
    /// Purchases the preferred product for a feature's preferred entitlement in a view controller and returns the
    /// purchase result.
    ///
    /// Processes the purchase result through this authority before returning, updating local state and writing the
    /// app-owned cache when the active entitlement set changes. User cancellation returns `.userCancelled` instead of
    /// throwing.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter viewController: The view controller in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit.
    /// - Throws: An `EntitlementPurchaseError` when the product is unavailable or StoreKit reports a failure.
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

    /// Purchases the preferred product for a feature's preferred entitlement in a view controller and returns the outcome
    /// as a result.
    ///
    /// Processes the purchase result through this authority before returning, updating local state and writing the
    /// app-owned cache when the active entitlement set changes. User cancellation returns `.success(.userCancelled)`.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter viewController: The view controller in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit.
    @_disfavoredOverload
    public func purchase(
        _ feature: some EntitlementFeature<Entitlement>,
        confirmIn viewController: UIViewController,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult {
        await EntitlementPurchase.result { () async throws(EntitlementPurchaseError) -> Product.PurchaseResult in
            try await purchase(feature, confirmIn: viewController, options: options)
        }
    }

    /// Purchases the preferred product for an entitlement in a view controller and returns the purchase result.
    ///
    /// Processes the purchase result through this authority before returning, updating local state and writing the
    /// app-owned cache when the active entitlement set changes. User cancellation returns `.userCancelled` instead of
    /// throwing.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is purchased.
    /// - Parameter viewController: The view controller in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit.
    /// - Throws: An `EntitlementPurchaseError` when the product is unavailable or StoreKit reports a failure.
    public func purchase(
        _ entitlement: Entitlement,
        confirmIn viewController: UIViewController,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await purchaseProduct(
            entitlement.preferredProductIdentifier,
            productName: entitlement.title
        ) { product in
            try await product.purchase(confirmIn: viewController, options: options)
        }
    }

    /// Purchases the preferred product for an entitlement in a view controller and returns the outcome as a result.
    ///
    /// Processes the purchase result through this authority before returning, updating local state and writing the
    /// app-owned cache when the active entitlement set changes. User cancellation returns `.success(.userCancelled)`.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is purchased.
    /// - Parameter viewController: The view controller in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit.
    @_disfavoredOverload
    public func purchase(
        _ entitlement: Entitlement,
        confirmIn viewController: UIViewController,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult {
        await EntitlementPurchase.result { () async throws(EntitlementPurchaseError) -> Product.PurchaseResult in
            try await purchase(entitlement, confirmIn: viewController, options: options)
        }
    }

    /// Purchases a specific product identifier in a view controller and returns the purchase result.
    ///
    /// Processes the purchase result through this authority before returning, updating local state and writing the
    /// app-owned cache when the active entitlement set changes. User cancellation returns `.userCancelled` instead of
    /// throwing.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter viewController: The view controller in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit.
    /// - Throws: An `EntitlementPurchaseError` when the product is unavailable or StoreKit reports a failure.
    public func purchase(
        _ productIdentifier: Entitlement.ProductIdentifier,
        confirmIn viewController: UIViewController,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await purchaseProduct(
            productIdentifier,
            productName: productIdentifier.id
        ) { product in
            try await product.purchase(confirmIn: viewController, options: options)
        }
    }

    /// Purchases a specific product identifier in a view controller and returns the outcome as a result.
    ///
    /// Processes the purchase result through this authority before returning, updating local state and writing the
    /// app-owned cache when the active entitlement set changes. User cancellation returns `.success(.userCancelled)`.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter viewController: The view controller in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit.
    @_disfavoredOverload
    public func purchase(
        _ productIdentifier: Entitlement.ProductIdentifier,
        confirmIn viewController: UIViewController,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult {
        await EntitlementPurchase.result { () async throws(EntitlementPurchaseError) -> Product.PurchaseResult in
            try await purchase(productIdentifier, confirmIn: viewController, options: options)
        }
    }

    /// Purchases the preferred product for a feature's preferred entitlement in a scene and returns the purchase result.
    ///
    /// Processes the purchase result through this authority before returning, updating local state and writing the
    /// app-owned cache when the active entitlement set changes. User cancellation returns `.userCancelled` instead of
    /// throwing.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter scene: The scene in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit.
    /// - Throws: An `EntitlementPurchaseError` when the product is unavailable or StoreKit reports a failure.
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

    /// Purchases the preferred product for a feature's preferred entitlement in a scene and returns the outcome as a
    /// result.
    ///
    /// Processes the purchase result through this authority before returning, updating local state and writing the
    /// app-owned cache when the active entitlement set changes. User cancellation returns `.success(.userCancelled)`.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    /// - Parameter scene: The scene in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit.
    @_disfavoredOverload
    public func purchase(
        _ feature: some EntitlementFeature<Entitlement>,
        confirmIn scene: some UIScene,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult {
        await EntitlementPurchase.result { () async throws(EntitlementPurchaseError) -> Product.PurchaseResult in
            try await purchase(feature, confirmIn: scene, options: options)
        }
    }

    /// Purchases the preferred product for an entitlement in a scene and returns the purchase result.
    ///
    /// Processes the purchase result through this authority before returning, updating local state and writing the
    /// app-owned cache when the active entitlement set changes. User cancellation returns `.userCancelled` instead of
    /// throwing.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is purchased.
    /// - Parameter scene: The scene in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit.
    /// - Throws: An `EntitlementPurchaseError` when the product is unavailable or StoreKit reports a failure.
    public func purchase(
        _ entitlement: Entitlement,
        confirmIn scene: some UIScene,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await purchaseProduct(
            entitlement.preferredProductIdentifier,
            productName: entitlement.title
        ) { product in
            try await product.purchase(confirmIn: scene, options: options)
        }
    }

    /// Purchases the preferred product for an entitlement in a scene and returns the outcome as a result.
    ///
    /// Processes the purchase result through this authority before returning, updating local state and writing the
    /// app-owned cache when the active entitlement set changes. User cancellation returns `.success(.userCancelled)`.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is purchased.
    /// - Parameter scene: The scene in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit.
    @_disfavoredOverload
    public func purchase(
        _ entitlement: Entitlement,
        confirmIn scene: some UIScene,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult {
        await EntitlementPurchase.result { () async throws(EntitlementPurchaseError) -> Product.PurchaseResult in
            try await purchase(entitlement, confirmIn: scene, options: options)
        }
    }

    /// Purchases a specific product identifier in a scene and returns the purchase result.
    ///
    /// Processes the purchase result through this authority before returning, updating local state and writing the
    /// app-owned cache when the active entitlement set changes. User cancellation returns `.userCancelled` instead of
    /// throwing.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter scene: The scene in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit.
    /// - Throws: An `EntitlementPurchaseError` when the product is unavailable or StoreKit reports a failure.
    public func purchase(
        _ productIdentifier: Entitlement.ProductIdentifier,
        confirmIn scene: some UIScene,
        options: Set<Product.PurchaseOption> = []
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        try await purchaseProduct(
            productIdentifier,
            productName: productIdentifier.id
        ) { product in
            try await product.purchase(confirmIn: scene, options: options)
        }
    }

    /// Purchases a specific product identifier in a scene and returns the outcome as a result.
    ///
    /// Processes the purchase result through this authority before returning, updating local state and writing the
    /// app-owned cache when the active entitlement set changes. User cancellation returns `.success(.userCancelled)`.
    ///
    /// - Parameter productIdentifier: The product identifier to purchase.
    /// - Parameter scene: The scene in which StoreKit presents the purchase confirmation UI.
    /// - Parameter options: Optional StoreKit purchase options forwarded unchanged to StoreKit.
    @_disfavoredOverload
    public func purchase(
        _ productIdentifier: Entitlement.ProductIdentifier,
        confirmIn scene: some UIScene,
        options: Set<Product.PurchaseOption> = []
    ) async -> EntitlementPurchaseResult {
        await EntitlementPurchase.result { () async throws(EntitlementPurchaseError) -> Product.PurchaseResult in
            try await purchase(productIdentifier, confirmIn: scene, options: options)
        }
    }

    private func purchaseProduct(
        _ productIdentifier: Entitlement.ProductIdentifier,
        productName: String,
        perform purchase: (Product) async throws -> Product.PurchaseResult
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        guard let product = product(for: productIdentifier) else {
            throw .productUnavailable(productName: productName)
        }
        return try await EntitlementPurchase.perform(
            { try await purchase(product) },
            processingWith: { await process($0) }
        )
    }
}

#endif
