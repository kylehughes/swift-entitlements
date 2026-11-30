//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

public import StoreKit

/// Describes an app-defined entitlement that can be granted by StoreKit.
///
/// Conform your app's entitlement type to this protocol to map StoreKit transactions into the domain concepts your app
/// uses for feature access.
public protocol StoreEntitlement: Hashable, Sendable {
    /// The product identifier type that can grant this entitlement.
    associatedtype ProductIdentifier: StoreProductIdentifier

    /// The preferred product to display or purchase for this entitlement.
    ///
    /// When more than one product can grant the same entitlement, this identifies the default option for product
    /// lookups and purchase UI.
    var preferredProductIdentifier: ProductIdentifier { get }

    /// Creates an entitlement from a StoreKit transaction.
    ///
    /// Return `nil` when the transaction's product does not grant this entitlement type. The authority leaves unmapped
    /// transactions unfinished so app code can handle them. Consumable products must not map to entitlements. The
    /// authority skips consumable transactions without granting entitlements or finishing them. The authority tracks
    /// one current purchase per product identifier and ownership type, so return `nil` for items sold under a shared
    /// generic product identifier, such as Advanced Commerce items, and deliver those in app code.
    ///
    /// This initializer may run off the main actor and receives both verified and unverified transactions, so map only
    /// from transaction metadata without granting access or performing side effects.
    ///
    /// - Parameter transaction: The transaction to inspect.
    init?(transaction: Transaction)
}
