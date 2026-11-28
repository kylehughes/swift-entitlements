//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

/// Describes an app capability whose value is derived from the active StoreKit entitlements.
///
/// Use a capability type when UI or business logic needs a typed value—such as a quota, limit, or tier—rather than a
/// boolean access check. A capability maps the active entitlement set to `Value` and can optionally define an
/// app-specific `AlternativeCondition` for non-StoreKit inputs.
public protocol EntitlementCapability<Entitlement, Value>: Sendable {
    /// The app-defined entitlement type evaluated by this capability.
    associatedtype Entitlement: StoreEntitlement

    /// The value produced when resolving this capability.
    associatedtype Value

    /// An optional app-defined input evaluated alongside StoreKit entitlements.
    ///
    /// Defaults to `Never` when a capability depends only on StoreKit entitlements.
    associatedtype AlternativeCondition = Never

    /// Returns the capability's value for the active StoreKit entitlements.
    ///
    /// - Parameter entitlements: The currently active StoreKit entitlements, or an empty set when entitlements are
    ///   in progress or failed.
    func value(for entitlements: Set<Entitlement>) -> Value

    /// Returns the capability's value for the active StoreKit entitlements and an app-defined condition.
    ///
    /// - Parameter entitlements: The currently active StoreKit entitlements, or an empty set when entitlements are
    ///   in progress or failed.
    /// - Parameter alternativeCondition: The app-defined condition to evaluate alongside StoreKit entitlements.
    func value(
        for entitlements: Set<Entitlement>,
        given alternativeCondition: AlternativeCondition
    ) -> Value
}

extension EntitlementCapability where AlternativeCondition == Never {
    /// Provides conditional evaluation for capabilities with no alternative condition.
    ///
    /// No caller can produce a `Never` value. Call `value(for:)` instead.
    @inlinable
    public func value(for _: Set<Entitlement>, given _: Never) -> Value {
    }
}

extension EntitlementAuthority {
    /// Returns the capability's value for the currently active StoreKit entitlements.
    ///
    /// A failed or in-progress entitlement state is treated as an empty entitlement set. Reads participate in
    /// Observation tracking on `entitlements`.
    ///
    /// - Parameter capability: The capability to evaluate.
    @inlinable
    public func value<Capability>(
        for capability: Capability
    ) -> Capability.Value where Capability: EntitlementCapability, Capability.Entitlement == Entitlement {
        let activeEntitlements: Set<Entitlement>
        if case let .completed(.success(entitlements)) = entitlements {
            activeEntitlements = entitlements
        } else {
            activeEntitlements = []
        }
        return capability.value(for: activeEntitlements)
    }

    /// Returns the capability's value for the currently active StoreKit entitlements and an app-defined condition.
    ///
    /// A failed or in-progress entitlement state is treated as an empty entitlement set. Reads participate in
    /// Observation tracking on `entitlements`.
    ///
    /// - Parameter capability: The capability to evaluate.
    /// - Parameter alternativeCondition: The app-defined condition to evaluate alongside StoreKit entitlements.
    @inlinable
    public func value<Capability>(
        for capability: Capability,
        given alternativeCondition: Capability.AlternativeCondition
    ) -> Capability.Value where Capability: EntitlementCapability, Capability.Entitlement == Entitlement {
        let activeEntitlements: Set<Entitlement>
        if case let .completed(.success(entitlements)) = entitlements {
            activeEntitlements = entitlements
        } else {
            activeEntitlements = []
        }
        return capability.value(for: activeEntitlements, given: alternativeCondition)
    }
}
