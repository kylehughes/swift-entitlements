//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import StoreKit

/// Identifies a StoreKit product that can grant an entitlement.
public protocol StoreProductIdentifier: Hashable, Identifiable, Sendable where ID == String {
    /// All product identifier strings that should be loaded from StoreKit.
    static var allIDs: Set<String> { get }

    /// Creates an identifier from a StoreKit transaction.
    /// - Parameter transaction: The transaction whose product identifier should be decoded.
    init?(transaction: Transaction)
}
