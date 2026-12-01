//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

public import Entitlements
public import SwiftUI

/// Resolves a valued entitlement capability from the SwiftUI environment.
///
/// Install a matching `EntitlementAuthority` in the environment with `View.entitlementAuthority(_:)` or
/// `.environment(_:)` before reading this property wrapper.
@propertyWrapper
public struct EntitledCapability<Capability>: DynamicProperty, Sendable where Capability: EntitlementCapability {
    @usableFromInline
    let capability: Capability

    @Environment(EntitlementAuthority<Capability.Entitlement>.self)
    private var entitlementAuthority: EntitlementAuthority<Capability.Entitlement>

    /// Creates a property wrapper for a valued entitlement capability.
    ///
    /// - Parameter capability: The capability to resolve from the environment.
    @inlinable
    public init(_ capability: Capability) {
        self.init(capability: capability)
    }

    /// Creates a property wrapper for a valued entitlement capability using an explicit parameter label.
    ///
    /// Prefer `init(_:)` at call sites. This labeled initializer gives constrained app extensions that define a
    /// concrete `init(_:)` convenience a non-recursive delegation target.
    ///
    /// - Parameter capability: The capability to resolve from the environment.
    @inlinable
    public init(capability: Capability) {
        self.capability = capability
    }

    /// The capability's current value for the environment authority's active StoreKit entitlements.
    ///
    /// An in-progress entitlement state is treated as an empty entitlement set.
    @MainActor
    public var wrappedValue: Capability.Value {
        entitlementAuthority.value(for: capability)
    }
}
