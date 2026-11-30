//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

public import Entitlements
public import StoreKit
public import SwiftUI

extension SubscriptionStoreView where Content == AutomaticSubscriptionStoreMarketingContent {
    /// Creates a subscription store view for a typed subscription group identifier.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter groupID: The typed subscription group identifier.
    /// - Parameter visibleRelationships: The subscription relationships to display relative to the person's current
    ///   subscription. Defaults to `.all`.
    @inlinable
    public nonisolated init<SubscriptionGroupID>(
        groupID: SubscriptionGroupID,
        visibleRelationships: Product.SubscriptionRelationship = .all
    ) where SubscriptionGroupID: StoreSubscriptionGroupIdentifier {
        self.init(groupID: groupID.rawValue, visibleRelationships: visibleRelationships)
    }

    /// Creates a subscription store view for a collection of typed product identifiers.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter productIdentifiers: The subscription product identifiers to display.
    @inlinable
    public nonisolated init<ProductIdentifiers>(
        for productIdentifiers: ProductIdentifiers
    ) where ProductIdentifiers: Collection, ProductIdentifiers.Element: StoreProductIdentifier {
        self.init(productIDs: productIdentifiers.map(\.rawValue))
    }
}

extension SubscriptionStoreView {
    /// Creates a subscription store view for a typed subscription group identifier with custom marketing content.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter groupID: The typed subscription group identifier.
    /// - Parameter visibleRelationships: The subscription relationships to display relative to the person's current
    ///   subscription. Defaults to `.all`.
    /// - Parameter marketingContent: The marketing content to display above the subscription options.
    @inlinable
    public nonisolated init<SubscriptionGroupID>(
        groupID: SubscriptionGroupID,
        visibleRelationships: Product.SubscriptionRelationship = .all,
        @ViewBuilder marketingContent: () -> Content
    ) where SubscriptionGroupID: StoreSubscriptionGroupIdentifier {
        self.init(
            groupID: groupID.rawValue,
            visibleRelationships: visibleRelationships,
            marketingContent: marketingContent
        )
    }

    /// Creates a subscription store view for a collection of typed product identifiers with custom marketing content.
    ///
    /// Attach `View.onInAppPurchaseCompletion(for:)` or `View.onInAppPurchaseCompletion(with:)` on an ancestor
    /// container to process completed purchases immediately through your `EntitlementAuthority`.
    ///
    /// - Parameter productIdentifiers: The subscription product identifiers to display.
    /// - Parameter marketingContent: The marketing content to display above the subscription options.
    @inlinable
    public nonisolated init<ProductIdentifiers>(
        for productIdentifiers: ProductIdentifiers,
        @ViewBuilder marketingContent: () -> Content
    ) where ProductIdentifiers: Collection, ProductIdentifiers.Element: StoreProductIdentifier {
        self.init(productIDs: productIdentifiers.map(\.rawValue), marketingContent: marketingContent)
    }
}
