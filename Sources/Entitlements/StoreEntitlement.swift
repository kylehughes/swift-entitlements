//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import StoreKit

/// Describes an app-defined entitlement that can be granted by StoreKit.
public protocol StoreEntitlement: Codable, Hashable, Identifiable, Sendable where ID == Self {
    /// The product identifier type that can grant this entitlement.
    associatedtype ProductIdentifier: StoreProductIdentifier

    /// Creates an entitlement from a StoreKit transaction.
    /// - Parameter transaction: The transaction to inspect.
    init?(transaction: Transaction)

    /// The preferred product to display or purchase for this entitlement.
    var idealProductIdentifier: ProductIdentifier { get }

    /// The localized user-facing entitlement title.
    var title: String { get }
}
