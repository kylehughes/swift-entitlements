//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

package import Foundation
package import StoreKit

/// The transaction surface an authority reads while resolving entitlement grants and removals.
///
/// `StoreKit.Transaction` is the only conformance used in production. The protocol exists so the authority's
/// resolution logic can be exercised in tests, where StoreKit transactions cannot be constructed directly.
package protocol EntitlementTransaction: Sendable {
    /// The date the transaction's access expires, if it expires.
    ///
    /// For a non-renewing subscription, this is the cutoff the app supplies, since StoreKit does not provide one. For
    /// an auto-renewable subscription, this is the ordinary period end and does not rule out billing grace.
    var expirationDate: Date? { get }

    /// The unique transaction identifier, without any chronological ordering guarantee.
    var id: UInt64 { get }

    /// Whether the transaction was superseded by a higher-tier subscription purchase.
    var isUpgraded: Bool { get }

    /// How the person came to have access to the product, such as their own purchase or Family Sharing.
    var ownershipType: Transaction.OwnershipType { get }

    /// The StoreKit product identifier for this transaction.
    var productID: String { get }

    /// The kind of product the transaction is for.
    ///
    /// Consumable transactions never appear in `Transaction.currentEntitlements`, so the authority skips them without
    /// granting entitlements or finishing them.
    var productType: Product.ProductType { get }

    /// The purchase or renewal date used to order distinct transactions for the same product and ownership type.
    var purchaseDate: Date { get }

    /// The date the transaction was revoked or refunded, if any.
    var revocationDate: Date? { get }

    /// The date the App Store signed this revision of the transaction, used to order revisions of one transaction.
    ///
    /// A refund or refund reversal re-signs a transaction without changing its identifier or purchase date.
    var signedDate: Date { get }

    /// The subscription group identifier for auto-renewable subscriptions, or `nil` for other product types.
    var subscriptionGroupID: String? { get }

    /// Tells the App Store the transaction's content has been delivered.
    func finish() async
}

extension Transaction: EntitlementTransaction {}
