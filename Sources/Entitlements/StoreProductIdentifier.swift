//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

public import StoreKit

/// Identifies a StoreKit product that can grant an entitlement.
///
/// Conform your app's product identifier type to this protocol to keep raw StoreKit product identifiers at the StoreKit
/// boundary. Each value's `rawValue` must match its StoreKit product identifier string.
public protocol StoreProductIdentifier: Hashable, Identifiable, RawRepresentable, Sendable
where RawValue == String, ID == String {
    /// All product identifier strings that should be loaded from StoreKit.
    static var allIDs: Set<String> { get }
}

extension StoreProductIdentifier {
    /// The raw StoreKit product identifier string.
    @inlinable
    public var id: String {
        rawValue
    }

    /// Creates an identifier from a StoreKit transaction.
    ///
    /// Returns `nil` when `transaction.productID` does not match a raw value of this type.
    ///
    /// - Parameter transaction: The transaction to inspect.
    @inlinable
    public init?(transaction: Transaction) {
        self.init(rawValue: transaction.productID)
    }
}

extension StoreProductIdentifier where Self: CaseIterable, AllCases: Collection, AllCases.Element == Self {
    /// All product identifier strings that should be loaded from StoreKit.
    @inlinable
    public static var allIDs: Set<String> {
        Set(allCases.map(\.id))
    }
}
