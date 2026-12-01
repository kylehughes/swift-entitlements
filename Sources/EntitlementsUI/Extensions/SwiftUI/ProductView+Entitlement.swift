//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

public import Entitlements
public import StoreKit
public import SwiftUI

extension ProductView where Icon == EmptyView, PlaceholderIcon == EmptyView {
    /// Creates a product view for an entitlement's preferred product.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is displayed.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    @inlinable
    public nonisolated init<Entitlement>(
        for entitlement: Entitlement,
        prefersPromotionalIcon: Bool = false
    ) where Entitlement: StoreEntitlement {
        self.init(id: entitlement.preferredProductIdentifier.rawValue, prefersPromotionalIcon: prefersPromotionalIcon)
    }

    /// Creates a product view for a feature's preferred entitlement product.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the displayed product.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    @inlinable
    public nonisolated init<Feature, Entitlement>(
        for feature: Feature,
        prefersPromotionalIcon: Bool = false
    ) where Feature: EntitlementFeature<Entitlement> {
        self.init(
            for: feature.entitlementRequirement.preferredEntitlement,
            prefersPromotionalIcon: prefersPromotionalIcon
        )
    }

    /// Creates a product view for a typed product identifier.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter productIdentifier: The product identifier to display.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    @inlinable
    public nonisolated init(
        for productIdentifier: some StoreProductIdentifier,
        prefersPromotionalIcon: Bool = false
    ) {
        self.init(id: productIdentifier.rawValue, prefersPromotionalIcon: prefersPromotionalIcon)
    }

    /// Creates a product view for an entitlement resolver's preferred product.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter resolver: The entitlement resolver whose preferred product is displayed.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    @inlinable
    public nonisolated init<Entitlement>(
        for resolver: Entitled<Entitlement>.Resolver,
        prefersPromotionalIcon: Bool = false
    ) where Entitlement: StoreEntitlement {
        self.init(for: resolver.entitlement, prefersPromotionalIcon: prefersPromotionalIcon)
    }

    /// Creates a product view for a feature resolver's preferred entitlement product.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter resolver: The feature resolver whose preferred entitlement determines the displayed product.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    @inlinable
    public nonisolated init<Feature>(
        for resolver: EntitledFeature<Feature>.Resolver,
        prefersPromotionalIcon: Bool = false
    ) where Feature: EntitlementFeature {
        self.init(for: resolver.feature, prefersPromotionalIcon: prefersPromotionalIcon)
    }
}

extension ProductView where PlaceholderIcon == AutomaticProductPlaceholderIcon {
    /// Creates a product view for an entitlement's preferred product with a custom icon.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is displayed.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    @inlinable
    public nonisolated init<Entitlement>(
        for entitlement: Entitlement,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon
    ) where Entitlement: StoreEntitlement {
        self.init(
            id: entitlement.preferredProductIdentifier.rawValue,
            prefersPromotionalIcon: prefersPromotionalIcon,
            icon: icon
        )
    }

    /// Creates a product view for a feature's preferred entitlement product with a custom icon.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the displayed product.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    @inlinable
    public nonisolated init<Feature, Entitlement>(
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
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter productIdentifier: The product identifier to display.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    @inlinable
    public nonisolated init(
        for productIdentifier: some StoreProductIdentifier,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon
    ) {
        self.init(
            id: productIdentifier.rawValue,
            prefersPromotionalIcon: prefersPromotionalIcon,
            icon: icon
        )
    }

    /// Creates a product view for an entitlement resolver's preferred product with a custom icon.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter resolver: The entitlement resolver whose preferred product is displayed.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    @inlinable
    public nonisolated init<Entitlement>(
        for resolver: Entitled<Entitlement>.Resolver,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon
    ) where Entitlement: StoreEntitlement {
        self.init(
            for: resolver.entitlement,
            prefersPromotionalIcon: prefersPromotionalIcon,
            icon: icon
        )
    }

    /// Creates a product view for a feature resolver's preferred entitlement product with a custom icon.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter resolver: The feature resolver whose preferred entitlement determines the displayed product.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    @inlinable
    public nonisolated init<Feature>(
        for resolver: EntitledFeature<Feature>.Resolver,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon
    ) where Feature: EntitlementFeature {
        self.init(
            for: resolver.feature,
            prefersPromotionalIcon: prefersPromotionalIcon,
            icon: icon
        )
    }
}

extension ProductView {
    /// Creates a product view for an entitlement's preferred product with a phase-based icon and custom placeholder.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is displayed.
    /// - Parameter icon: The icon builder called for each StoreKit product icon loading phase.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public nonisolated init<Entitlement>(
        for entitlement: Entitlement,
        @ViewBuilder icon: @escaping (ProductIconPhase) -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Entitlement: StoreEntitlement {
        self.init(
            id: entitlement.preferredProductIdentifier.rawValue,
            icon: icon,
            placeholderIcon: placeholderIcon
        )
    }

    /// Creates a product view for an entitlement's preferred product with custom icon and placeholder views.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product is displayed.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public nonisolated init<Entitlement>(
        for entitlement: Entitlement,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Entitlement: StoreEntitlement {
        self.init(
            id: entitlement.preferredProductIdentifier.rawValue,
            prefersPromotionalIcon: prefersPromotionalIcon,
            icon: icon,
            placeholderIcon: placeholderIcon
        )
    }

    /// Creates a product view for a feature's preferred entitlement product with a phase-based icon and custom
    /// placeholder.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the displayed product.
    /// - Parameter icon: The icon builder called for each StoreKit product icon loading phase.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public nonisolated init<Feature, Entitlement>(
        for feature: Feature,
        @ViewBuilder icon: @escaping (ProductIconPhase) -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Feature: EntitlementFeature<Entitlement> {
        self.init(
            for: feature.entitlementRequirement.preferredEntitlement,
            icon: icon,
            placeholderIcon: placeholderIcon
        )
    }

    /// Creates a product view for a feature's preferred entitlement product with custom icon and placeholder views.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the displayed product.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public nonisolated init<Feature, Entitlement>(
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
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter productIdentifier: The product identifier to display.
    /// - Parameter icon: The icon builder called for each StoreKit product icon loading phase.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public nonisolated init(
        for productIdentifier: some StoreProductIdentifier,
        @ViewBuilder icon: @escaping (ProductIconPhase) -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) {
        self.init(
            id: productIdentifier.rawValue,
            icon: icon,
            placeholderIcon: placeholderIcon
        )
    }

    /// Creates a product view for a typed product identifier with custom icon and placeholder views.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter productIdentifier: The product identifier to display.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public nonisolated init(
        for productIdentifier: some StoreProductIdentifier,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) {
        self.init(
            id: productIdentifier.rawValue,
            prefersPromotionalIcon: prefersPromotionalIcon,
            icon: icon,
            placeholderIcon: placeholderIcon
        )
    }

    /// Creates a product view for an entitlement resolver's preferred product with a phase-based icon and custom
    /// placeholder.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter resolver: The entitlement resolver whose preferred product is displayed.
    /// - Parameter icon: The icon builder called for each StoreKit product icon loading phase.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public nonisolated init<Entitlement>(
        for resolver: Entitled<Entitlement>.Resolver,
        @ViewBuilder icon: @escaping (ProductIconPhase) -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Entitlement: StoreEntitlement {
        self.init(
            for: resolver.entitlement,
            icon: icon,
            placeholderIcon: placeholderIcon
        )
    }

    /// Creates a product view for an entitlement resolver's preferred product with custom icon and placeholder views.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter resolver: The entitlement resolver whose preferred product is displayed.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public nonisolated init<Entitlement>(
        for resolver: Entitled<Entitlement>.Resolver,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Entitlement: StoreEntitlement {
        self.init(
            for: resolver.entitlement,
            prefersPromotionalIcon: prefersPromotionalIcon,
            icon: icon,
            placeholderIcon: placeholderIcon
        )
    }

    /// Creates a product view for a feature resolver's preferred entitlement product with a phase-based icon and custom
    /// placeholder.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter resolver: The feature resolver whose preferred entitlement determines the displayed product.
    /// - Parameter icon: The icon builder called for each StoreKit product icon loading phase.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public nonisolated init<Feature>(
        for resolver: EntitledFeature<Feature>.Resolver,
        @ViewBuilder icon: @escaping (ProductIconPhase) -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Feature: EntitlementFeature {
        self.init(
            for: resolver.feature,
            icon: icon,
            placeholderIcon: placeholderIcon
        )
    }

    /// Creates a product view for a feature resolver's preferred entitlement product with custom icon and placeholder
    /// views.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter resolver: The feature resolver whose preferred entitlement determines the displayed product.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon to display for the product.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public nonisolated init<Feature>(
        for resolver: EntitledFeature<Feature>.Resolver,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Feature: EntitlementFeature {
        self.init(
            for: resolver.feature,
            prefersPromotionalIcon: prefersPromotionalIcon,
            icon: icon,
            placeholderIcon: placeholderIcon
        )
    }
}
