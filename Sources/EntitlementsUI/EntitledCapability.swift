//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import SwiftUI

/// Resolves a valued entitlement capability from the SwiftUI environment.
///
/// Install a matching `EntitlementAuthority` in the environment with `View.entitlementAuthority(_:)`,
/// `.environment(_:)`, or `View.previewEntitlementAuthority(_:)` before reading this property wrapper.
@propertyWrapper
public struct EntitledCapability<Capability>: DynamicProperty where Capability: EntitlementCapability {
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

    /// Creates a property wrapper for a valued entitlement capability.
    ///
    /// - Parameter capability: The capability to resolve from the environment.
    @inlinable
    public init(capability: Capability) {
        self.capability = capability
    }

    /// A resolver that evaluates the capability against the environment's current `EntitlementAuthority`.
    ///
    /// Each read captures the authority currently in the environment. Storing the returned resolver or capturing it in
    /// an async task keeps using that instance if the environment authority changes later.
    public var wrappedValue: Resolver {
        Resolver(entitlementAuthority: entitlementAuthority, capability: capability)
    }
}

extension EntitledCapability: Sendable {
}

extension EntitledCapability {
    /// Evaluates a capability against an entitlement authority.
    ///
    /// A resolver retains the `EntitlementAuthority` it was created with. A resolver read from `@EntitledCapability`
    /// captures the authority currently in the environment, so storing it or capturing it in an async task keeps using
    /// that instance if the environment authority changes later.
    public struct Resolver: Sendable {
        /// The capability being resolved.
        public let capability: Capability

        @usableFromInline
        let entitlementAuthority: EntitlementAuthority<Capability.Entitlement>

        /// Creates a resolver.
        ///
        /// - Parameter entitlementAuthority: The authority used to resolve entitlement state.
        /// - Parameter capability: The capability to resolve.
        @inlinable
        public init(entitlementAuthority: EntitlementAuthority<Capability.Entitlement>, capability: Capability) {
            self.entitlementAuthority = entitlementAuthority
            self.capability = capability
        }
    }
}

extension EntitledCapability.Resolver {
    /// Returns the capability's value for the active StoreKit entitlements and an app-defined condition.
    ///
    /// A failed or in-progress StoreKit entitlement state is treated as an empty entitlement set.
    ///
    /// - Parameter alternativeCondition: The app-defined condition to evaluate alongside StoreKit entitlements.
    @MainActor
    @inlinable
    public func value(given alternativeCondition: Capability.AlternativeCondition) -> Capability.Value {
        entitlementAuthority.value(for: capability, given: alternativeCondition)
    }
}

extension EntitledCapability.Resolver where Capability.AlternativeCondition == Never {
    /// Returns the capability's value for the active StoreKit entitlements.
    ///
    /// A failed or in-progress StoreKit entitlement state is treated as an empty entitlement set.
    @MainActor
    @inlinable
    public func value() -> Capability.Value {
        entitlementAuthority.value(for: capability)
    }
}
