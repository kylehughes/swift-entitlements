//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import AsyncResult

/// Describes an app capability whose value is derived from the active StoreKit entitlements.
///
/// Use a capability type when UI or business logic needs a typed value—such as a quota, limit, or tier—rather than a
/// boolean access check. A capability maps the active entitlement set to `Value`. When a capability also depends on
/// app-specific inputs, store those inputs as properties on the capability value itself so callers supply them at
/// construction time.
public protocol EntitlementCapability<Entitlement, Value>: Sendable {
    /// The app-defined entitlement type evaluated by this capability.
    associatedtype Entitlement: StoreEntitlement

    /// The value produced when resolving this capability.
    associatedtype Value

    /// Returns the capability's value for the active StoreKit entitlements.
    ///
    /// - Parameter entitlements: The currently active StoreKit entitlements, or an empty set while entitlements are in
    ///   progress.
    func value(for entitlements: Set<Entitlement>) -> Value
}

extension EntitlementAuthority {
    /// Returns the capability's value for the currently active StoreKit entitlements.
    ///
    /// An in-progress entitlement state is treated as an empty entitlement set. Reads participate in Observation
    /// tracking on `entitlements`.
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
}
