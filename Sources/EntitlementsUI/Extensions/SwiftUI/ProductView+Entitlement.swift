//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import StoreKit
import SwiftUI

extension ProductView where Icon == EmptyView, PlaceholderIcon == EmptyView {
    /// Creates a product view for an entitlement resolver.
    ///
    /// - Parameter entitlement: The entitlement resolver to display a StoreKit product for.
    @inlinable
    public init<Entitlement>(for entitlement: Entitled<Entitlement, Entitlement>.Resolver)
    where Entitlement: StoreEntitlement {
        self.init(for: entitlement.value)
    }

    /// Creates a product view for a feature resolver.
    ///
    /// - Parameter feature: The feature resolver to display a StoreKit product for.
    @inlinable
    public init<Feature, Entitlement>(for feature: Entitled<Feature, Entitlement>.Resolver)
    where Feature: EntitlementFeature<Entitlement> {
        self.init(for: feature.value)
    }

    /// Creates a product view for an entitlement's preferred product.
    ///
    /// - Parameter entitlement: The entitlement to display a StoreKit product for.
    @inlinable
    public init<Entitlement>(for entitlement: Entitlement) where Entitlement: StoreEntitlement {
        self.init(id: entitlement.preferredProductIdentifier.id)
    }

    /// Creates a product view for a feature's preferred entitlement.
    ///
    /// - Parameter feature: The feature to display a StoreKit product for.
    @inlinable
    public init<Feature, Entitlement>(for feature: Feature) where Feature: EntitlementFeature<Entitlement> {
        self.init(for: feature.entitlementRequirement.preferredEntitlement)
    }
}

extension ProductView where PlaceholderIcon == AutomaticProductPlaceholderIcon {
    /// Creates a product view for an entitlement resolver with a custom icon.
    ///
    /// - Parameter entitlement: The entitlement resolver to display a StoreKit product for.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available.
    /// - Parameter icon: The icon to display for the product.
    @inlinable
    public init<Entitlement>(
        for entitlement: Entitled<Entitlement, Entitlement>.Resolver,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon
    ) where Entitlement: StoreEntitlement {
        self.init(for: entitlement.value, prefersPromotionalIcon: prefersPromotionalIcon, icon: icon)
    }

    /// Creates a product view for a feature resolver with a custom icon.
    ///
    /// - Parameter feature: The feature resolver to display a StoreKit product for.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available.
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
    /// - Parameter entitlement: The entitlement to display a StoreKit product for.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available.
    /// - Parameter icon: The icon to display for the product.
    @inlinable
    public init<Entitlement>(
        for entitlement: Entitlement,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon
    ) where Entitlement: StoreEntitlement {
        self.init(id: entitlement.preferredProductIdentifier.id, prefersPromotionalIcon: prefersPromotionalIcon, icon: icon)
    }

    /// Creates a product view for a feature's preferred entitlement with a custom icon.
    ///
    /// - Parameter feature: The feature to display a StoreKit product for.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available.
    /// - Parameter icon: The icon to display for the product.
    @inlinable
    public init<Feature, Entitlement>(
        for feature: Feature,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: () -> Icon
    ) where Feature: EntitlementFeature<Entitlement> {
        self.init(
            for: feature.entitlementRequirement.preferredEntitlement,
            prefersPromotionalIcon: prefersPromotionalIcon
        ) {
            icon()
        }
    }
}

extension ProductView {
    /// Creates a product view for an entitlement resolver with a StoreKit-provided icon phase.
    ///
    /// - Parameter entitlement: The entitlement resolver to display a StoreKit product for.
    /// - Parameter icon: The icon to display for each StoreKit product icon phase.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public init<Entitlement>(
        for entitlement: Entitled<Entitlement, Entitlement>.Resolver,
        @ViewBuilder icon: @escaping (ProductIconPhase) -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Entitlement: StoreEntitlement {
        self.init(for: entitlement.value, icon: icon, placeholderIcon: placeholderIcon)
    }

    /// Creates a product view for an entitlement resolver with custom icons.
    ///
    /// - Parameter entitlement: The entitlement resolver to display a StoreKit product for.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available.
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

    /// Creates a product view for a feature resolver with a StoreKit-provided icon phase.
    ///
    /// - Parameter feature: The feature resolver to display a StoreKit product for.
    /// - Parameter icon: The icon to display for each StoreKit product icon phase.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public init<Feature, Entitlement>(
        for feature: Entitled<Feature, Entitlement>.Resolver,
        @ViewBuilder icon: @escaping (ProductIconPhase) -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Feature: EntitlementFeature<Entitlement> {
        self.init(for: feature.value, icon: icon, placeholderIcon: placeholderIcon)
    }

    /// Creates a product view for a feature resolver with custom icons.
    ///
    /// - Parameter feature: The feature resolver to display a StoreKit product for.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available.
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

    /// Creates a product view for an entitlement's preferred product with a StoreKit-provided icon phase.
    ///
    /// - Parameter entitlement: The entitlement to display a StoreKit product for.
    /// - Parameter icon: The icon to display for each StoreKit product icon phase.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public init<Entitlement>(
        for entitlement: Entitlement,
        @ViewBuilder icon: @escaping (ProductIconPhase) -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Entitlement: StoreEntitlement {
        self.init(id: entitlement.preferredProductIdentifier.id, icon: icon, placeholderIcon: placeholderIcon)
    }

    /// Creates a product view for an entitlement's preferred product with custom icons.
    ///
    /// - Parameter entitlement: The entitlement to display a StoreKit product for.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available.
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

    /// Creates a product view for a feature's preferred entitlement with a StoreKit-provided icon phase.
    ///
    /// - Parameter feature: The feature to display a StoreKit product for.
    /// - Parameter icon: The icon to display for each StoreKit product icon phase.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public init<Feature, Entitlement>(
        for feature: Feature,
        @ViewBuilder icon: @escaping (ProductIconPhase) -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where Feature: EntitlementFeature<Entitlement> {
        self.init(for: feature.entitlementRequirement.preferredEntitlement, icon: icon, placeholderIcon: placeholderIcon)
    }

    /// Creates a product view for a feature's preferred entitlement with custom icons.
    ///
    /// - Parameter feature: The feature to display a StoreKit product for.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available.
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
}
