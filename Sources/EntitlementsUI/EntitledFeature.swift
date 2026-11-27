//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import SwiftUI

/// Resolves an entitlement-backed feature from the SwiftUI environment.
///
/// Use this wrapper instead of `@Entitled` for `EntitlementFeature` values so Swift infers the entitlement type
/// from `Feature.Entitlement`. Install a matching `EntitlementAuthority` in the environment with
/// `View.entitlementAuthority(_:)`, `.environment(_:)`, or `View.previewEntitlementAuthority(_:)` before reading
/// this property wrapper.
@propertyWrapper
public struct EntitledFeature<Feature>: DynamicProperty where Feature: EntitlementFeature {
    @Entitled<Feature, Feature.Entitlement>
    private var feature: Entitled<Feature, Feature.Entitlement>.Resolver

    /// Creates a property wrapper for an entitlement-backed feature.
    ///
    /// - Parameter feature: The feature to resolve from the environment.
    public init(_ feature: Feature) {
        self.init(feature: feature)
    }

    /// Creates a property wrapper for an entitlement-backed feature.
    ///
    /// - Parameter feature: The feature to resolve from the environment.
    public init(feature: Feature) {
        _feature = Entitled(feature: feature)
    }

    /// A resolver that evaluates the feature against the environment's current `EntitlementAuthority`.
    ///
    /// Each read captures the authority currently in the environment. Storing the returned resolver or capturing it in
    /// an async task keeps using that instance if the environment authority changes later.
    public var wrappedValue: Entitled<Feature, Feature.Entitlement>.Resolver {
        feature
    }
}

extension EntitledFeature: Sendable {
}
