//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import StoreKit
import SwiftUI

extension SubscriptionStoreView where Content == AutomaticSubscriptionStoreMarketingContent {
    /// Creates a subscription store view for a typed subscription group identifier.
    ///
    /// Forwards `groupID.rawValue` to StoreKit's `SubscriptionStoreView(groupID:visibleRelationships:)`. StoreKit runs
    /// purchases from `SubscriptionStoreView` natively, so a started `EntitlementAuthority` picks them up through
    /// `Transaction.updates` unless a custom `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter groupID: The string-backed subscription group identifier whose `rawValue` matches the subscription
    ///   group ID configured in App Store Connect or a local StoreKit configuration.
    /// - Parameter visibleRelationships: The subscription relationships to display relative to the person's current
    ///   subscription. Defaults to `.all`.
    @inlinable
    public nonisolated init<SubscriptionGroupID>(
        groupID: SubscriptionGroupID,
        visibleRelationships: Product.SubscriptionRelationship = .all
    ) where SubscriptionGroupID: RawRepresentable, SubscriptionGroupID.RawValue == String {
        self.init(groupID: groupID.rawValue, visibleRelationships: visibleRelationships)
    }

    /// Creates a subscription store view for a collection of typed product identifiers.
    ///
    /// Forwards `productIdentifiers.map(\.id)` to StoreKit's `SubscriptionStoreView(productIDs:)`. StoreKit runs
    /// purchases from `SubscriptionStoreView` natively, so a started `EntitlementAuthority` picks them up through
    /// `Transaction.updates` unless a custom `.onInAppPurchaseCompletion(perform:)` handler intercepts completion.
    ///
    /// - Parameter productIdentifiers: The subscription product identifiers to display.
    @inlinable
    public nonisolated init<ProductIdentifiers>(
        productIdentifiers: ProductIdentifiers
    ) where ProductIdentifiers: Collection, ProductIdentifiers.Element: StoreProductIdentifier {
        self.init(productIDs: productIdentifiers.map(\.id))
    }
}

extension SubscriptionStoreView {
    /// Creates a subscription store view for a typed subscription group identifier with custom marketing content.
    ///
    /// Forwards `groupID.rawValue` to StoreKit's `SubscriptionStoreView(groupID:visibleRelationships:marketingContent:)`.
    /// StoreKit runs purchases from `SubscriptionStoreView` natively, so a started `EntitlementAuthority` picks them
    /// up through `Transaction.updates` unless a custom `.onInAppPurchaseCompletion(perform:)` handler intercepts
    /// completion.
    ///
    /// - Parameter groupID: The string-backed subscription group identifier whose `rawValue` matches the subscription
    ///   group ID configured in App Store Connect or a local StoreKit configuration.
    /// - Parameter visibleRelationships: The subscription relationships to display relative to the person's current
    ///   subscription. Defaults to `.all`.
    /// - Parameter marketingContent: The marketing content to display above the subscription options.
    @inlinable
    public nonisolated init<SubscriptionGroupID>(
        groupID: SubscriptionGroupID,
        visibleRelationships: Product.SubscriptionRelationship = .all,
        @ViewBuilder marketingContent: () -> Content
    ) where SubscriptionGroupID: RawRepresentable, SubscriptionGroupID.RawValue == String {
        self.init(
            groupID: groupID.rawValue,
            visibleRelationships: visibleRelationships,
            marketingContent: marketingContent
        )
    }

    /// Creates a subscription store view for a collection of typed product identifiers with custom marketing content.
    ///
    /// Forwards `productIdentifiers.map(\.id)` to StoreKit's `SubscriptionStoreView(productIDs:marketingContent:)`.
    /// StoreKit runs purchases from `SubscriptionStoreView` natively, so a started `EntitlementAuthority` picks them
    /// up through `Transaction.updates` unless a custom `.onInAppPurchaseCompletion(perform:)` handler intercepts
    /// completion.
    ///
    /// - Parameter productIdentifiers: The subscription product identifiers to display.
    /// - Parameter marketingContent: The marketing content to display above the subscription options.
    @inlinable
    public nonisolated init<ProductIdentifiers>(
        productIdentifiers: ProductIdentifiers,
        @ViewBuilder marketingContent: () -> Content
    ) where ProductIdentifiers: Collection, ProductIdentifiers.Element: StoreProductIdentifier {
        self.init(productIDs: productIdentifiers.map(\.id), marketingContent: marketingContent)
    }
}
