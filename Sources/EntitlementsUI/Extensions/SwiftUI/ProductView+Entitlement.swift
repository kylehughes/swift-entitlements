//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import StoreKit
import SwiftUI

extension ProductView where Icon == EmptyView, PlaceholderIcon == EmptyView {
    /// Creates a product view for an entitlement resolver's preferred product.
    ///
    /// Displays the StoreKit product identified by `entitlement.value.preferredProductIdentifier`. StoreKit runs
    /// purchases from `ProductView` natively, so a started `EntitlementAuthority` picks them up through
    /// `Transaction.updates` unless a custom `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter entitlement: The entitlement resolver whose preferred product is displayed.
    @inlinable
    public init<Entitlement>(for entitlement: Entitled<Entitlement, Entitlement>.Resolver)
    where Entitlement: StoreEntitlement {
        self.init(for: entitlement.value)
    }

    /// Creates a product view for a feature resolver's preferred entitlement product.
    ///
    /// Displays the preferred StoreKit product for `feature.value.entitlementRequirement.preferredEntitlement`.
    /// StoreKit runs purchases from `ProductView` natively, so a started `EntitlementAuthority` picks them up through
    /// `Transaction.updates` unless a custom `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter feature: The feature resolver whose preferred entitlement determines the displayed product.
    @inlinable
    public init<Feature, Entitlement>(for feature: Entitled<Feature, Entitlement>.Resolver)
    where Feature: EntitlementFeature<Entitlement> {
        self.init(for: feature.value)
    }

    /// Creates a product view for an entitlement's preferred product.
    ///
    /// Displays the StoreKit product identified by `entitlement.preferredProductIdentifier`. StoreKit runs purchases
    /// from `ProductView` natively, so a started `EntitlementAuthority` picks them up through `Transaction.updates`
    /// unless a custom `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is displayed.
    @inlinable
    public init<Entitlement>(for entitlement: Entitlement) where Entitlement: StoreEntitlement {
        self.init(id: entitlement.preferredProductIdentifier.id)
    }

    /// Creates a product view for a feature's preferred entitlement product.
    ///
    /// Displays the preferred StoreKit product for `feature.entitlementRequirement.preferredEntitlement`. StoreKit
    /// runs purchases from `ProductView` natively, so a started `EntitlementAuthority` picks them up through
    /// `Transaction.updates` unless a custom `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the displayed product.
    @inlinable
    public init<Feature, Entitlement>(for feature: Feature) where Feature: EntitlementFeature<Entitlement> {
        self.init(for: feature.entitlementRequirement.preferredEntitlement)
    }

    /// Creates a product view for a typed product identifier.
    ///
    /// Displays the StoreKit product identified by `productIdentifier`. StoreKit runs purchases from `ProductView`
    /// natively, so a started `EntitlementAuthority` picks them up through `Transaction.updates` unless a custom
    /// `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter productIdentifier: The product identifier to display.
    @inlinable
    public init(for productIdentifier: some StoreProductIdentifier) {
        self.init(id: productIdentifier.id)
    }
}

extension ProductView where PlaceholderIcon == AutomaticProductPlaceholderIcon {
    /// Creates a product view for an entitlement resolver's preferred product with a custom icon.
    ///
    /// Displays the StoreKit product identified by `entitlement.value.preferredProductIdentifier` with StoreKit's
    /// automatic placeholder icon while loading. StoreKit runs purchases from `ProductView` natively, so a started
    /// `EntitlementAuthority` picks them up through `Transaction.updates` unless a custom
    /// `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter entitlement: The entitlement resolver whose preferred product is displayed.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    @inlinable
    public init<Entitlement>(
        for entitlement: Entitled<Entitlement, Entitlement>.Resolver,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon
    ) where Entitlement: StoreEntitlement {
        self.init(for: entitlement.value, prefersPromotionalIcon: prefersPromotionalIcon, icon: icon)
    }

    /// Creates a product view for a feature resolver's preferred entitlement product with a custom icon.
    ///
    /// Displays the preferred StoreKit product for `feature.value.entitlementRequirement.preferredEntitlement` with
    /// StoreKit's automatic placeholder icon while loading. StoreKit runs purchases from `ProductView` natively, so a
    /// started `EntitlementAuthority` picks them up through `Transaction.updates` unless a custom
    /// `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter feature: The feature resolver whose preferred entitlement determines the displayed product.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    @inlinable
    public init<Feature, Entitlement>(
        for feature: Entitled<Feature, Entitlement>.Resolver,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon
    ) where Feature: EntitlementFeature<Entitlement> {
        self.init(for: feature.value, prefersPromotionalIcon: prefersPromotionalIcon, icon: icon)
    }

    /// Creates a product view for an entitlement's preferred product with a custom icon.
    ///
    /// Displays the StoreKit product identified by `entitlement.preferredProductIdentifier` with StoreKit's automatic
    /// placeholder icon while loading. StoreKit runs purchases from `ProductView` natively, so a started
    /// `EntitlementAuthority` picks them up through `Transaction.updates` unless a custom
    /// `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is displayed.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    @inlinable
    public init<Entitlement>(
        for entitlement: Entitlement,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon
    ) where Entitlement: StoreEntitlement {
        self.init(id: entitlement.preferredProductIdentifier.id, prefersPromotionalIcon: prefersPromotionalIcon, icon: icon)
    }

    /// Creates a product view for a feature's preferred entitlement product with a custom icon.
    ///
    /// Displays the preferred StoreKit product for `feature.entitlementRequirement.preferredEntitlement` with
    /// StoreKit's automatic placeholder icon while loading. StoreKit runs purchases from `ProductView` natively, so a
    /// started `EntitlementAuthority` picks them up through `Transaction.updates` unless a custom
    /// `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the displayed product.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    @inlinable
    public init<Feature, Entitlement>(
        for feature: Feature,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon
    ) where Feature: EntitlementFeature<Entitlement> {
        self.init(
            for: feature.entitlementRequirement.preferredEntitlement,
            prefersPromotionalIcon: prefersPromotionalIcon,
            icon: icon
        )
    }

    /// Creates a product view for a typed product identifier with a custom icon.
    ///
    /// Displays the StoreKit product identified by `productIdentifier` with StoreKit's automatic placeholder icon
    /// while loading. StoreKit runs purchases from `ProductView` natively, so a started `EntitlementAuthority` picks
    /// them up through `Transaction.updates` unless a custom `.onInAppPurchaseCompletion(perform:)` handler intercepts
    /// completion.
    ///
    /// - Parameter productIdentifier: The product identifier to display.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    @inlinable
    public init(
        for productIdentifier: some StoreProductIdentifier,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon
    ) {
        self.init(id: productIdentifier.id, prefersPromotionalIcon: prefersPromotionalIcon, icon: icon)
    }
}

extension ProductView {
    /// Creates a product view for an entitlement resolver's preferred product with a phase-based icon and custom
    /// placeholder.
    ///
    /// Displays the StoreKit product identified by `entitlement.value.preferredProductIdentifier`. StoreKit runs
    /// purchases from `ProductView` natively, so a started `EntitlementAuthority` picks them up through
    /// `Transaction.updates` unless a custom `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter entitlement: The entitlement resolver whose preferred product is displayed.
    /// - Parameter icon: The icon view builder called for each StoreKit product icon loading phase.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public init<Entitlement>(
        for entitlement: Entitled<Entitlement, Entitlement>.Resolver,
        @ViewBuilder icon: @escaping (ProductIconPhase) -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Entitlement: StoreEntitlement {
        self.init(for: entitlement.value, icon: icon, placeholderIcon: placeholderIcon)
    }

    /// Creates a product view for an entitlement resolver's preferred product with custom icon and placeholder views.
    ///
    /// Displays the StoreKit product identified by `entitlement.value.preferredProductIdentifier`. StoreKit runs
    /// purchases from `ProductView` natively, so a started `EntitlementAuthority` picks them up through
    /// `Transaction.updates` unless a custom `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter entitlement: The entitlement resolver whose preferred product is displayed.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public init<Entitlement>(
        for entitlement: Entitled<Entitlement, Entitlement>.Resolver,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Entitlement: StoreEntitlement {
        self.init(
            for: entitlement.value,
            prefersPromotionalIcon: prefersPromotionalIcon,
            icon: icon,
            placeholderIcon: placeholderIcon
        )
    }

    /// Creates a product view for a feature resolver's preferred entitlement product with a phase-based icon and custom
    /// placeholder.
    ///
    /// Displays the preferred StoreKit product for `feature.value.entitlementRequirement.preferredEntitlement`.
    /// StoreKit runs purchases from `ProductView` natively, so a started `EntitlementAuthority` picks them up through
    /// `Transaction.updates` unless a custom `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter feature: The feature resolver whose preferred entitlement determines the displayed product.
    /// - Parameter icon: The icon view builder called for each StoreKit product icon loading phase.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public init<Feature, Entitlement>(
        for feature: Entitled<Feature, Entitlement>.Resolver,
        @ViewBuilder icon: @escaping (ProductIconPhase) -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Feature: EntitlementFeature<Entitlement> {
        self.init(for: feature.value, icon: icon, placeholderIcon: placeholderIcon)
    }

    /// Creates a product view for a feature resolver's preferred entitlement product with custom icon and placeholder
    /// views.
    ///
    /// Displays the preferred StoreKit product for `feature.value.entitlementRequirement.preferredEntitlement`.
    /// StoreKit runs purchases from `ProductView` natively, so a started `EntitlementAuthority` picks them up through
    /// `Transaction.updates` unless a custom `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter feature: The feature resolver whose preferred entitlement determines the displayed product.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public init<Feature, Entitlement>(
        for feature: Entitled<Feature, Entitlement>.Resolver,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Feature: EntitlementFeature<Entitlement> {
        self.init(
            for: feature.value,
            prefersPromotionalIcon: prefersPromotionalIcon,
            icon: icon,
            placeholderIcon: placeholderIcon
        )
    }

    /// Creates a product view for an entitlement's preferred product with a phase-based icon and custom placeholder.
    ///
    /// Displays the StoreKit product identified by `entitlement.preferredProductIdentifier`. StoreKit runs purchases
    /// from `ProductView` natively, so a started `EntitlementAuthority` picks them up through `Transaction.updates`
    /// unless a custom `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is displayed.
    /// - Parameter icon: The icon view builder called for each StoreKit product icon loading phase.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public init<Entitlement>(
        for entitlement: Entitlement,
        @ViewBuilder icon: @escaping (ProductIconPhase) -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Entitlement: StoreEntitlement {
        self.init(id: entitlement.preferredProductIdentifier.id, icon: icon, placeholderIcon: placeholderIcon)
    }

    /// Creates a product view for an entitlement's preferred product with custom icon and placeholder views.
    ///
    /// Displays the StoreKit product identified by `entitlement.preferredProductIdentifier`. StoreKit runs purchases
    /// from `ProductView` natively, so a started `EntitlementAuthority` picks them up through `Transaction.updates`
    /// unless a custom `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is displayed.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public init<Entitlement>(
        for entitlement: Entitlement,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Entitlement: StoreEntitlement {
        self.init(
            id: entitlement.preferredProductIdentifier.id,
            prefersPromotionalIcon: prefersPromotionalIcon,
            icon: icon,
            placeholderIcon: placeholderIcon
        )
    }

    /// Creates a product view for a feature's preferred entitlement product with a phase-based icon and custom
    /// placeholder.
    ///
    /// Displays the preferred StoreKit product for `feature.entitlementRequirement.preferredEntitlement`. StoreKit
    /// runs purchases from `ProductView` natively, so a started `EntitlementAuthority` picks them up through
    /// `Transaction.updates` unless a custom `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the displayed product.
    /// - Parameter icon: The icon view builder called for each StoreKit product icon loading phase.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public init<Feature, Entitlement>(
        for feature: Feature,
        @ViewBuilder icon: @escaping (ProductIconPhase) -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Feature: EntitlementFeature<Entitlement> {
        self.init(for: feature.entitlementRequirement.preferredEntitlement, icon: icon, placeholderIcon: placeholderIcon)
    }

    /// Creates a product view for a feature's preferred entitlement product with custom icon and placeholder views.
    ///
    /// Displays the preferred StoreKit product for `feature.entitlementRequirement.preferredEntitlement`. StoreKit
    /// runs purchases from `ProductView` natively, so a started `EntitlementAuthority` picks them up through
    /// `Transaction.updates` unless a custom `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the displayed product.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public init<Feature, Entitlement>(
        for feature: Feature,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Feature: EntitlementFeature<Entitlement> {
        self.init(
            for: feature.entitlementRequirement.preferredEntitlement,
            prefersPromotionalIcon: prefersPromotionalIcon,
            icon: icon,
            placeholderIcon: placeholderIcon
        )
    }

    /// Creates a product view for a typed product identifier with a phase-based icon and custom placeholder.
    ///
    /// Displays the StoreKit product identified by `productIdentifier`. StoreKit runs purchases from `ProductView`
    /// natively, so a started `EntitlementAuthority` picks them up through `Transaction.updates` unless a custom
    /// `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter productIdentifier: The product identifier to display.
    /// - Parameter icon: The icon view builder called for each StoreKit product icon loading phase.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public init(
        for productIdentifier: some StoreProductIdentifier,
        @ViewBuilder icon: @escaping (ProductIconPhase) -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) {
        self.init(id: productIdentifier.id, icon: icon, placeholderIcon: placeholderIcon)
    }

    /// Creates a product view for a typed product identifier with custom icon and placeholder views.
    ///
    /// Displays the StoreKit product identified by `productIdentifier`. StoreKit runs purchases from `ProductView`
    /// natively, so a started `EntitlementAuthority` picks them up through `Transaction.updates` unless a custom
    /// `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter productIdentifier: The product identifier to display.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public init(
        for productIdentifier: some StoreProductIdentifier,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) {
        self.init(
            id: productIdentifier.id,
            prefersPromotionalIcon: prefersPromotionalIcon,
            icon: icon,
            placeholderIcon: placeholderIcon
        )
    }
}
