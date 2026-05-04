//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

/// Describes an app feature whose availability is controlled by one or more StoreKit entitlements.
///
/// Use a feature type when UI or business logic should ask about access to a capability rather than about the specific
/// product that grants it. A feature can be unlocked by multiple entitlements and can optionally define a separate
/// app-specific condition for non-StoreKit access.
public protocol EntitlementFeature<Entitlement>: Sendable {
    /// The app-defined entitlement type used by this feature.
    associatedtype Entitlement: StoreEntitlement

    /// The condition to evaluate for feature entitlement if the associated store entitlements are not present.
    ///
    /// Use `Never` when a feature has no alternative access path.
    associatedtype AlternativeCondition = Never

    /// The StoreKit-backed requirement that unlocks this feature.
    var entitlementRequirement: EntitlementRequirement<Entitlement> { get }

    /// Returns whether the feature is available through non-StoreKit state.
    ///
    /// - Parameter alternativeCondition: The app-defined condition to evaluate.
    func isAlternativelyEntitled(basedOn alternativeCondition: AlternativeCondition) -> Bool
}

extension EntitlementFeature {
    /// The entitlements that unlock this feature.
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
    /// Provides alternative entitlement evaluation for features with no alternative access condition.
    ///
    /// No caller can produce the required argument. Use `isAlternativelyEntitled()` when checking the default behavior.
    ///
    /// - Parameter alternativeCondition: The uninhabited condition value.
    @inlinable
    public func isAlternativelyEntitled(basedOn _: Never) -> Bool {
    }

    /// Returns whether the feature is available through non-StoreKit state.
    ///
    /// This default is always `false` for features whose `AlternativeCondition` is `Never`.
    @inlinable
    public func isAlternativelyEntitled() -> Bool {
        false
    }
}
