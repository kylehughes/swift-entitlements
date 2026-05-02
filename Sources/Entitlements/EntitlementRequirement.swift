//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

/// Describes the StoreKit entitlements that unlock a feature.
///
/// The ideal entitlement is always included in `entitlements`, so feature purchase and feature access cannot drift into
/// separate entitlement sets.
public struct EntitlementRequirement<Entitlement>: Codable, Hashable, Sendable where Entitlement: StoreEntitlement {
    /// The entitlements that unlock the feature.
    public let entitlements: Set<Entitlement>

    /// The preferred entitlement to display or purchase for the feature.
    public let idealEntitlement: Entitlement

    /// Creates a requirement unlocked by one entitlement.
    ///
    /// - Parameter entitlement: The entitlement that unlocks the feature and acts as the preferred purchase option.
    @inlinable
    public init(_ entitlement: Entitlement) {
        entitlements = [entitlement]
        idealEntitlement = entitlement
    }

    /// Creates a requirement unlocked by the supplied entitlements.
    ///
    /// `idealEntitlement` is inserted into `entitlements` when the supplied set does not already contain it.
    ///
    /// - Parameter idealEntitlement: The preferred entitlement to display or purchase for the feature.
    /// - Parameter entitlements: The entitlements that unlock the feature.
    @inlinable
    public init(idealEntitlement: Entitlement, entitlements: Set<Entitlement>) {
        var entitlements = entitlements
        entitlements.insert(idealEntitlement)
        self.entitlements = entitlements
        self.idealEntitlement = idealEntitlement
    }

    /// Returns whether this requirement includes the entitlement.
    ///
    /// - Parameter entitlement: The entitlement to evaluate.
    @inlinable
    public func contains(_ entitlement: Entitlement) -> Bool {
        entitlements.contains(entitlement)
    }
}
