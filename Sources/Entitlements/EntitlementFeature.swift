//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

/// Describes an app feature whose availability is controlled by one or more StoreKit entitlements.
///
/// Use a feature type when UI or business logic should ask about access to a feature rather than about the specific
/// product that grants it. A feature can be unlocked by any of several entitlements and can optionally define a
/// separate app-specific condition for non-StoreKit access.
public protocol EntitlementFeature<Entitlement>: Sendable {
    /// The app-defined entitlement type used by this feature.
    associatedtype Entitlement: StoreEntitlement

    /// The condition to evaluate for feature access when the required StoreKit entitlements are absent.
    ///
    /// Defaults to `Never` when a feature has no alternative access path.
    associatedtype AlternativeCondition = Never

    /// The StoreKit-backed requirement that unlocks this feature.
    var entitlementRequirement: EntitlementRequirement<Entitlement> { get }

    /// Returns whether the feature is unlocked by non-StoreKit state.
    ///
    /// - Parameter alternativeCondition: The app-defined condition to evaluate.
    func isUnlocked(by alternativeCondition: AlternativeCondition) -> Bool
}

extension EntitlementFeature {
    /// The entitlements that unlock this feature.
    ///
    /// Any active entitlement in this set grants StoreKit-backed access.
    @inlinable
    public var entitlements: Set<Entitlement> {
        entitlementRequirement.entitlements
    }

    /// The preferred entitlement to display or purchase for this feature.
    @inlinable
    public var preferredEntitlement: Entitlement {
        entitlementRequirement.preferredEntitlement
    }
}

extension EntitlementFeature where AlternativeCondition == Never {
    /// Provides alternative access evaluation for features with no alternative condition.
    ///
    /// No caller can produce a `Never` value.
    @inlinable
    public func isUnlocked(by _: Never) -> Bool {
    }
}
