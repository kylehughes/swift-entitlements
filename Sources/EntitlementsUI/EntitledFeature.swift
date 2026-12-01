//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

public import Entitlements
public import SwiftUI

/// Resolves an entitlement-backed feature from the SwiftUI environment.
///
/// Install a matching `EntitlementAuthority` in the environment with `View.entitlementAuthority(_:)` or
/// `.environment(_:)` before reading this property wrapper.
@propertyWrapper
public struct EntitledFeature<Feature>: DynamicProperty, Sendable where Feature: EntitlementFeature {
    @usableFromInline
    let feature: Feature

    @Environment(EntitlementAuthority<Feature.Entitlement>.self)
    private var entitlementAuthority: EntitlementAuthority<Feature.Entitlement>

    /// Creates a property wrapper for an entitlement-backed feature.
    ///
    /// - Parameter feature: The feature to resolve from the environment.
    @inlinable
    public init(_ feature: Feature) {
        self.init(feature: feature)
    }

    /// Creates a property wrapper for an entitlement-backed feature using an explicit parameter label.
    ///
    /// Prefer `init(_:)` at call sites. This labeled initializer gives constrained app extensions that define a
    /// concrete `init(_:)` convenience a non-recursive delegation target.
    ///
    /// - Parameter feature: The feature to resolve from the environment.
    @inlinable
    public init(feature: Feature) {
        self.feature = feature
    }

    /// A resolver that evaluates the feature against the environment's current `EntitlementAuthority`.
    public var wrappedValue: Resolver {
        Resolver(entitlementAuthority: entitlementAuthority, feature: feature)
    }
}

extension EntitledFeature {
    /// Evaluates a feature against an entitlement authority.
    ///
    /// A resolver retains the `EntitlementAuthority` it was created with. A resolver read from `@EntitledFeature`
    /// captures the authority currently in the environment, so storing it or capturing it in an async task keeps using
    /// that instance if the environment authority changes later.
    public struct Resolver: Sendable {
        /// The feature being resolved.
        public let feature: Feature

        @usableFromInline
        let entitlementAuthority: EntitlementAuthority<Feature.Entitlement>

        /// Creates a resolver.
        ///
        /// - Parameter entitlementAuthority: The authority used to resolve entitlement state.
        /// - Parameter feature: The feature to resolve.
        @inlinable
        public init(entitlementAuthority: EntitlementAuthority<Feature.Entitlement>, feature: Feature) {
            self.entitlementAuthority = entitlementAuthority
            self.feature = feature
        }

        /// Returns whether the feature is available through StoreKit entitlements or the alternative condition.
        ///
        /// An in-progress StoreKit entitlement state does not grant StoreKit access, so evaluation falls back to
        /// `alternativeCondition`.
        ///
        /// - Parameter alternativeCondition: The app-defined condition to evaluate when StoreKit entitlements are
        ///   absent.
        @MainActor
        @inlinable
        public func isEntitled(given alternativeCondition: Feature.AlternativeCondition) -> Bool {
            entitlementAuthority.isEntitled(to: feature, given: alternativeCondition)
        }
    }
}

extension EntitledFeature.Resolver where Feature.AlternativeCondition == Never {
    /// Whether the feature is available through its StoreKit entitlements.
    ///
    /// An in-progress entitlement state is treated as not entitled.
    @MainActor
    @inlinable
    public var isEntitled: Bool {
        entitlementAuthority.isEntitled(to: feature)
    }
}
