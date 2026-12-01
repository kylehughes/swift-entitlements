//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

public import Entitlements
public import SwiftUI

/// Resolves an entitlement from the SwiftUI environment.
///
/// Install a matching `EntitlementAuthority` in the environment with `View.entitlementAuthority(_:)` or
/// `.environment(_:)` before reading this property wrapper.
@propertyWrapper
public struct Entitled<Entitlement>: DynamicProperty, Sendable where Entitlement: StoreEntitlement {
    @usableFromInline
    let entitlement: Entitlement

    @Environment(EntitlementAuthority<Entitlement>.self)
    private var entitlementAuthority: EntitlementAuthority<Entitlement>

    /// Creates a property wrapper for an entitlement.
    ///
    /// - Parameter entitlement: The entitlement to resolve from the environment.
    @inlinable
    public init(_ entitlement: Entitlement) {
        self.init(entitlement: entitlement)
    }

    /// Creates a property wrapper for an entitlement using an explicit parameter label.
    ///
    /// Prefer `init(_:)` at call sites. This labeled initializer gives constrained app extensions that define a
    /// concrete `init(_:)` convenience a non-recursive delegation target.
    ///
    /// - Parameter entitlement: The entitlement to resolve from the environment.
    @inlinable
    public init(entitlement: Entitlement) {
        self.entitlement = entitlement
    }

    /// A resolver that evaluates the entitlement against the environment's current `EntitlementAuthority`.
    public var wrappedValue: Resolver {
        Resolver(entitlementAuthority: entitlementAuthority, entitlement: entitlement)
    }
}

extension Entitled {
    /// Evaluates an entitlement against an entitlement authority.
    ///
    /// A resolver retains the `EntitlementAuthority` it was created with. A resolver read from `@Entitled` captures
    /// the authority currently in the environment, so storing it or capturing it in an async task keeps using that
    /// instance if the environment authority changes later.
    public struct Resolver: Sendable {
        /// The entitlement being resolved.
        public let entitlement: Entitlement

        @usableFromInline
        let entitlementAuthority: EntitlementAuthority<Entitlement>

        /// Whether the entitlement is active.
        ///
        /// An in-progress entitlement state is treated as not entitled.
        @MainActor
        @inlinable
        public var isEntitled: Bool {
            entitlementAuthority.has(entitlement)
        }

        /// Creates a resolver.
        ///
        /// - Parameter entitlementAuthority: The authority used to resolve entitlement state.
        /// - Parameter entitlement: The entitlement to resolve.
        @inlinable
        public init(entitlementAuthority: EntitlementAuthority<Entitlement>, entitlement: Entitlement) {
            self.entitlement = entitlement
            self.entitlementAuthority = entitlementAuthority
        }
    }
}
