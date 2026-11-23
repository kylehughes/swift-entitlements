//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import StoreKit

/// Identifies a StoreKit product that can grant an entitlement.
///
/// Conform your app's product identifier type to this protocol to keep raw StoreKit product identifiers at the StoreKit
/// boundary. Each value's `id` must match its StoreKit product identifier string.
public protocol StoreProductIdentifier: Hashable, Identifiable, Sendable where ID == String {
    /// All product identifier strings that should be loaded from StoreKit.
    static var allIDs: Set<String> { get }

    /// Creates an identifier from a StoreKit transaction.
    ///
    /// Return `nil` when the transaction's product identifier is not represented by this type.
    ///
    /// - Parameter transaction: The transaction to inspect.
    init?(transaction: Transaction)
}

extension StoreProductIdentifier where Self: CaseIterable, AllCases: Collection, AllCases.Element == Self {
    /// All product identifier strings that should be loaded from StoreKit.
    @inlinable
    public static var allIDs: Set<String> {
        Set(allCases.map(\.id))
    }
}

extension StoreProductIdentifier where Self: RawRepresentable, RawValue == String {
    /// Creates an identifier from a StoreKit transaction.
    ///
    /// Returns `nil` when `transaction.productID` does not match a raw value of this type.
    ///
    /// - Parameter transaction: The transaction to inspect.
    @inlinable
    public init?(transaction: Transaction) {
        self.init(rawValue: transaction.productID)
    }

    /// The raw StoreKit product identifier string.
    @inlinable
    public var id: String {
        rawValue
    }
}
