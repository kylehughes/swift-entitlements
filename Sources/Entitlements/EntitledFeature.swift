//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

/// Describes a feature whose availability is controlled by one or more StoreKit entitlements.
public protocol EntitledFeature<Entitlement>: Sendable {
    /// The app-defined entitlement type used by this feature.
    associatedtype Entitlement: StoreEntitlement

    /// The condition to evaluate for feature entitlement if the associated store entitlements are not present.
    associatedtype AlternativeCondition

    /// The entitlements that unlock this feature.
    var entitlements: Set<Entitlement> { get }

    /// The preferred entitlement to display or purchase for this feature.
    var idealEntitlement: Entitlement { get }

    /// Returns whether the feature is available through non-StoreKit state.
    /// - Parameter alternativeCondition: The app-defined condition to evaluate.
    func isAlternativelyEntitled(basedOn alternativeCondition: AlternativeCondition) -> Bool
}

extension EntitledFeature where AlternativeCondition == Never {
    @inlinable
    public func isAlternativelyEntitled(basedOn _: Never) -> Bool {
    }

    @inlinable
    public func isAlternativelyEntitled() -> Bool {
        false
    }
}
