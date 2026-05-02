//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import SwiftUI

/// Resolves entitlement state from SwiftUI environment for a feature or entitlement value.
///
/// Add an `EntitlementAuthority` for the matching entitlement type to the environment before reading this property
/// wrapper.
@propertyWrapper
public struct Entitled<Value, Entitlement>: DynamicProperty where Entitlement: StoreEntitlement {
    @usableFromInline
    let value: Value

    @Environment(EntitlementAuthority<Entitlement>.self)
    private var entitlementAuthority: EntitlementAuthority<Entitlement>

    /// Creates a property wrapper for the value to resolve.
    ///
    /// Prefer `init(entitlement:)` or `init(feature:)` at call sites when the label improves readability.
    ///
    /// - Parameter value: The entitlement or feature to resolve.
    @inlinable
    public init(_ value: Value) {
        self.value = value
    }

    /// A resolver that evaluates the wrapped value against the environment's entitlement authority.
    public var wrappedValue: Resolver {
        Resolver(entitlementAuthority: entitlementAuthority, value: value)
    }
}

extension Entitled: Sendable where Value: Sendable {
}

extension Entitled where Value: EntitledFeature<Entitlement> {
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
    public struct Resolver {
        /// The feature or entitlement being resolved.
        public let value: Value

        @usableFromInline
        package let entitlementAuthority: EntitlementAuthority<Entitlement>

        /// Creates a resolver.
        ///
        /// - Parameter entitlementAuthority: The authority to resolve entitlement state with.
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

extension Entitled.Resolver where Value: EntitledFeature<Entitlement> {
    /// Returns whether the feature is available through StoreKit entitlements or the alternative condition.
    ///
    /// - Parameter alternativeCondition: The app-defined condition to evaluate when StoreKit entitlements are absent.
    @MainActor
    @inlinable
    public func isEntitled(including alternativeCondition: Value.AlternativeCondition) -> Bool {
        entitlementAuthority.isEntitled(to: value) || value.isAlternativelyEntitled(basedOn: alternativeCondition)
    }

    /// Returns whether the feature is unavailable through both StoreKit entitlements and the alternative condition.
    ///
    /// - Parameter alternativeCondition: The app-defined condition to evaluate when StoreKit entitlements are absent.
    @MainActor
    @inlinable
    public func isNotEntitled(including alternativeCondition: Value.AlternativeCondition) -> Bool {
        !isEntitled(including: alternativeCondition)
    }
}

extension Entitled.Resolver where Value: EntitledFeature<Entitlement>, Value.AlternativeCondition == Never {
    /// Returns whether the feature is available through StoreKit entitlements.
    @MainActor
    @inlinable
    public func isEntitled() -> Bool {
        entitlementAuthority.isEntitled(to: value)
    }

    /// Returns whether the feature is unavailable through StoreKit entitlements.
    @MainActor
    @inlinable
    public func isNotEntitled() -> Bool {
        !isEntitled()
    }
}

extension Entitled.Resolver where Value == Entitlement {
    /// Returns whether the entitlement is active.
    @MainActor
    @inlinable
    public func isEntitled() -> Bool {
        entitlementAuthority.has(value)
    }

    /// Returns whether the entitlement is inactive.
    @MainActor
    @inlinable
    public func isNotEntitled() -> Bool {
        !isEntitled()
    }
}
