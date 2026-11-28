//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import StoreKit
import SwiftUI

extension StoreView where Icon == EmptyView, PlaceholderIcon == EmptyView {
    /// Creates a store view for a collection of typed product identifiers.
    ///
    /// Displays the StoreKit products identified by `productIdentifiers`. StoreKit runs purchases from `StoreView`
    /// natively, so a started `EntitlementAuthority` picks them up through `Transaction.updates` unless a custom
    /// `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter productIdentifiers: The product identifiers to display.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    @inlinable
    public nonisolated init<ProductIdentifiers>(
        for productIdentifiers: ProductIdentifiers,
        prefersPromotionalIcon: Bool = false
    ) where ProductIdentifiers: Collection, ProductIdentifiers.Element: StoreProductIdentifier {
        self.init(ids: productIdentifiers.map(\.id), prefersPromotionalIcon: prefersPromotionalIcon)
    }
}

extension StoreView where PlaceholderIcon == AutomaticProductPlaceholderIcon {
    /// Creates a store view for a collection of typed product identifiers with a custom product icon.
    ///
    /// Displays the StoreKit products identified by `productIdentifiers` with StoreKit's automatic placeholder icon
    /// while loading. StoreKit runs purchases from `StoreView` natively, so a started `EntitlementAuthority` picks
    /// them up through `Transaction.updates` unless a custom `.onInAppPurchaseCompletion(perform:)` handler intercepts
    /// completion.
    ///
    /// - Parameter productIdentifiers: The product identifiers to display.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon view builder called for each loaded product.
    @inlinable
    public nonisolated init<ProductIdentifiers>(
        for productIdentifiers: ProductIdentifiers,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: @escaping (Product) -> Icon
    ) where ProductIdentifiers: Collection, ProductIdentifiers.Element: StoreProductIdentifier {
        self.init(ids: productIdentifiers.map(\.id), prefersPromotionalIcon: prefersPromotionalIcon, icon: icon)
    }
}

extension StoreView {
    /// Creates a store view for a collection of typed product identifiers with a phase-based icon and custom
    /// placeholder.
    ///
    /// Displays the StoreKit products identified by `productIdentifiers`. StoreKit runs purchases from `StoreView`
    /// natively, so a started `EntitlementAuthority` picks them up through `Transaction.updates` unless a custom
    /// `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter productIdentifiers: The product identifiers to display.
    /// - Parameter icon: The icon view builder called for each loaded product and StoreKit product icon loading phase.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public nonisolated init<ProductIdentifiers>(
        for productIdentifiers: ProductIdentifiers,
        @ViewBuilder icon: @escaping (Product, ProductIconPhase) -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where ProductIdentifiers: Collection, ProductIdentifiers.Element: StoreProductIdentifier {
        self.init(ids: productIdentifiers.map(\.id), icon: icon, placeholderIcon: placeholderIcon)
    }

    /// Creates a store view for a collection of typed product identifiers with custom icon and placeholder views.
    ///
    /// Displays the StoreKit products identified by `productIdentifiers`. StoreKit runs purchases from `StoreView`
    /// natively, so a started `EntitlementAuthority` picks them up through `Transaction.updates` unless a custom
    /// `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter productIdentifiers: The product identifiers to display.
    /// - Parameter prefersPromotionalIcon: Whether StoreKit should prefer promotional artwork when available. Defaults
    ///   to `false`.
    /// - Parameter icon: The icon view builder called for each loaded product.
    /// - Parameter placeholderIcon: The icon to display while product information loads.
    @inlinable
    public nonisolated init<ProductIdentifiers>(
        for productIdentifiers: ProductIdentifiers,
        prefersPromotionalIcon: Bool = false,
        @ViewBuilder icon: @escaping (Product) -> Icon,
        @ViewBuilder placeholderIcon: () -> PlaceholderIcon
    ) where ProductIdentifiers: Collection, ProductIdentifiers.Element: StoreProductIdentifier {
        self.init(
            ids: productIdentifiers.map(\.id),
            prefersPromotionalIcon: prefersPromotionalIcon,
            icon: icon,
            placeholderIcon: placeholderIcon
        )
    }
}
