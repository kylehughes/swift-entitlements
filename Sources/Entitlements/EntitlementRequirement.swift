//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

/// Describes the StoreKit entitlements that unlock a feature.
///
/// Any active entitlement in `entitlements` unlocks the feature. `entitlements` always includes `preferredEntitlement`,
/// so feature purchase and feature access cannot drift into separate entitlement sets.
public struct EntitlementRequirement<Entitlement>: Codable, Hashable, Sendable where Entitlement: StoreEntitlement {
    // Stored as `nil` for single-entitlement requirements so common singleton features avoid allocating a `Set`.
    @usableFromInline
    let allEntitlements: Set<Entitlement>?

    /// The preferred entitlement to display or purchase for the feature.
    public let preferredEntitlement: Entitlement

    /// The entitlements that unlock the feature.
    ///
    /// Any active entitlement in this set satisfies the requirement.
    @inlinable
    public var entitlements: Set<Entitlement> {
        allEntitlements ?? [preferredEntitlement]
    }

    /// Creates a requirement unlocked by one entitlement.
    ///
    /// - Parameter entitlement: The entitlement that unlocks the feature and acts as the preferred purchase option.
    @inlinable
    public init(_ entitlement: Entitlement) {
        allEntitlements = nil
        preferredEntitlement = entitlement
    }

    /// Creates a requirement by decoding its preferred entitlement and unlocking entitlements.
    ///
    /// If the decoded `entitlements` set omits `preferredEntitlement`, decoding inserts `preferredEntitlement` to
    /// preserve the invariant.
    ///
    /// - Parameter decoder: The decoder to read data from.
    /// - Throws: An error from the decoder or `Entitlement` if either required coding key is missing or cannot be
    ///   decoded.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        self.init(
            preferredEntitlement: try container.decode(Entitlement.self, forKey: .preferredEntitlement),
            entitlements: try container.decode(Set<Entitlement>.self, forKey: .entitlements)
        )
    }

    /// Creates a requirement unlocked by the supplied entitlements.
    ///
    /// Inserts `preferredEntitlement` into `entitlements` when the supplied set does not already contain it.
    ///
    /// - Parameter preferredEntitlement: The preferred entitlement to display or purchase for the feature.
    /// - Parameter entitlements: The entitlements that unlock the feature.
    @inlinable
    public init(preferredEntitlement: Entitlement, entitlements: Set<Entitlement>) {
        if entitlements.isEmpty || (entitlements.count == 1 && entitlements.contains(preferredEntitlement)) {
            allEntitlements = nil
        } else {
            var entitlements = entitlements
            entitlements.insert(preferredEntitlement)
            allEntitlements = entitlements
        }
        self.preferredEntitlement = preferredEntitlement
    }

    /// Returns whether this requirement includes the entitlement.
    ///
    /// - Parameter entitlement: The entitlement to evaluate.
    @inlinable
    public func contains(_ entitlement: Entitlement) -> Bool {
        if let allEntitlements {
            return allEntitlements.contains(entitlement)
        }
        return entitlement == preferredEntitlement
    }

    /// Encodes this requirement's unlocking entitlements and preferred entitlement.
    ///
    /// - Parameter encoder: The encoder to write data to.
    /// - Throws: An error from the encoder or `Entitlement` if either value cannot be encoded.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(entitlements, forKey: .entitlements)
        try container.encode(preferredEntitlement, forKey: .preferredEntitlement)
    }

    private enum CodingKeys: String, CodingKey {
        case entitlements
        case preferredEntitlement
    }
}
