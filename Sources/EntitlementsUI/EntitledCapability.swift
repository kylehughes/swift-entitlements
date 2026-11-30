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
