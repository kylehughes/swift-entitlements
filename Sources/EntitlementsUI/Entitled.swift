//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import SwiftUI

/// Resolves entitlement state from the SwiftUI environment for a feature or entitlement value.
///
/// Install a matching `EntitlementAuthority` in the environment with `View.entitlementAuthority(_:)`,
/// `.environment(_:)`, or `View.previewEntitlementAuthority(_:)` before reading this property wrapper. For features
/// conforming to `EntitlementFeature`, prefer `@EntitledFeature` so Swift infers the entitlement type with one
/// generic parameter.
@propertyWrapper
public struct Entitled<Value, Entitlement>: DynamicProperty where Entitlement: StoreEntitlement {
    @usableFromInline
    let value: Value

    @Environment(EntitlementAuthority<Entitlement>.self)
    private var entitlementAuthority: EntitlementAuthority<Entitlement>

    /// Creates a property wrapper for the value to resolve.
    ///
    /// Prefer `init(entitlement:)` or `init(feature:)` at call sites so Swift can infer `Entitlement` without
    /// explicit generic arguments.
    ///
    /// - Parameter value: The entitlement or feature to resolve.
    @inlinable
    public init(_ value: Value) {
        self.value = value
    }

    /// A resolver that evaluates the wrapped value against the environment's current `EntitlementAuthority`.
    public var wrappedValue: Resolver {
        Resolver(entitlementAuthority: entitlementAuthority, value: value)
    }
}

extension Entitled: Sendable where Value: Sendable {
}

extension Entitled where Value: EntitlementFeature<Entitlement> {
    /// Creates a property wrapper for an entitlement-backed feature.
    ///
    /// - Parameter feature: The feature to resolve from the environment.
    @inlinable
    public init(feature: Value) {
        self.init(feature)
    }
}

extension Entitled where Value == Entitlement {
    /// Creates a property wrapper for an entitlement.
    ///
    /// - Parameter entitlement: The entitlement to resolve from the environment.
    @inlinable
    public init(entitlement: Value) {
        self.init(entitlement)
    }
}

extension Entitled {
    /// Evaluates a feature or entitlement against an entitlement authority.
    ///
    /// A resolver retains the `EntitlementAuthority` it was created with. A resolver read from `@Entitled` or
    /// `@EntitledFeature` captures the authority currently in the environment, so storing it or capturing it in an
    /// async task keeps using that instance if the environment authority changes later.
    public struct Resolver {
        /// The feature or entitlement being resolved.
        public let value: Value

        @usableFromInline
        let entitlementAuthority: EntitlementAuthority<Entitlement>

        /// Creates a resolver.
        ///
        /// - Parameter entitlementAuthority: The authority used to resolve entitlement state.
        /// - Parameter value: The feature or entitlement to resolve.
        @inlinable
        public init(entitlementAuthority: EntitlementAuthority<Entitlement>, value: Value) {
            self.entitlementAuthority = entitlementAuthority
            self.value = value
        }
    }
}

extension Entitled.Resolver: Sendable where Value: Sendable {
}

extension Entitled.Resolver where Value: EntitlementFeature<Entitlement> {
    /// Returns whether the feature is available through StoreKit entitlements or the alternative condition.
    ///
    /// A failed or in-progress StoreKit entitlement state does not grant StoreKit access, so evaluation falls back to
    /// `alternativeCondition`.
    ///
    /// - Parameter alternativeCondition: The app-defined condition to evaluate when StoreKit entitlements are absent.
    @MainActor
    @inlinable
    public func isEntitled(given alternativeCondition: Value.AlternativeCondition) -> Bool {
        entitlementAuthority.isEntitled(to: value, given: alternativeCondition)
    }

    /// Returns whether the feature is unavailable through both StoreKit entitlements and the alternative condition.
    ///
    /// A failed or in-progress StoreKit entitlement state counts as absent, so availability depends on
    /// `alternativeCondition`.
    ///
    /// - Parameter alternativeCondition: The app-defined condition to evaluate when StoreKit entitlements are absent.
    @MainActor
    @inlinable
    public func isNotEntitled(given alternativeCondition: Value.AlternativeCondition) -> Bool {
        !isEntitled(given: alternativeCondition)
    }
}

extension Entitled.Resolver where Value: EntitlementFeature<Entitlement>, Value.AlternativeCondition == Never {
    /// Returns whether the feature is available through StoreKit entitlements.
    ///
    /// A failed or in-progress entitlement state is treated as not entitled.
    @MainActor
    @inlinable
    public func isEntitled() -> Bool {
        entitlementAuthority.isEntitled(to: value)
    }

    /// Returns whether the feature is unavailable through StoreKit entitlements.
    ///
    /// A failed or in-progress entitlement state counts as unavailable.
    @MainActor
    @inlinable
    public func isNotEntitled() -> Bool {
        !isEntitled()
    }
}

extension Entitled.Resolver where Value == Entitlement {
    /// Returns whether the entitlement is active.
    ///
    /// A failed or in-progress entitlement state is treated as not entitled.
    @MainActor
    @inlinable
    public func isEntitled() -> Bool {
        entitlementAuthority.has(value)
    }

    /// Returns whether the entitlement is inactive.
    ///
    /// A failed or in-progress entitlement state counts as inactive.
    @MainActor
    @inlinable
    public func isNotEntitled() -> Bool {
        !isEntitled()
    }
}
