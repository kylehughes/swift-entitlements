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
    where Feature: EntitledFeature<Entitlement> {
        self.init(for: feature.value)
    }

    /// Creates a product view for an entitlement's preferred product.
    ///
    /// - Parameter entitlement: The entitlement to display a StoreKit product for.
    @inlinable
    public init<Entitlement>(for entitlement: Entitlement) where Entitlement: StoreEntitlement {
        self.init(id: entitlement.idealProductIdentifier.id)
    }

    /// Creates a product view for a feature's preferred entitlement.
    ///
    /// - Parameter feature: The feature to display a StoreKit product for.
    @inlinable
    public init<Feature, Entitlement>(for feature: Feature) where Feature: EntitledFeature<Entitlement> {
        self.init(for: feature.entitlementRequirement.idealEntitlement)
    }
}
