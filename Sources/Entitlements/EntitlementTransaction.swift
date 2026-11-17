//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Foundation
import StoreKit

/// The transaction surface an authority reads while resolving entitlement grants and removals.
///
/// `StoreKit.Transaction` is the only conformance used in production. The protocol exists so the authority's
/// resolution logic can be exercised in tests, where StoreKit transactions cannot be constructed directly.
package protocol EntitlementTransaction: Sendable {
    /// The date the subscription transaction expires, if it is a subscription.
    var expirationDate: Date? { get }

    /// The unique transaction identifier, without any chronological ordering guarantee.
    var id: UInt64 { get }

    /// Whether a family member's purchase supplies the transaction through Family Sharing.
    var isFamilyShared: Bool { get }

    /// Whether the transaction was superseded by a higher-tier subscription purchase.
    var isUpgraded: Bool { get }

    /// The product whose access this transaction supplies.
    var productID: String { get }

    /// The kind of product the transaction is for.
    ///
    /// Consumable transactions never appear in `Transaction.currentEntitlements`, so the authority refuses to resolve
    /// them into entitlements.
    var productType: Product.ProductType { get }

    /// The purchase or renewal date used to distinguish older evidence for the same product.
    var purchaseDate: Date { get }

    /// The date the transaction was revoked or refunded, if any.
    var revocationDate: Date? { get }

    /// Tells the App Store the transaction's content has been delivered.
    func finish() async
}

extension Transaction: EntitlementTransaction {
    package var isFamilyShared: Bool {
        ownershipType == .familyShared
    }
}
