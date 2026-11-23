//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import SwiftUI

/// Resolves an entitlement-backed feature from the SwiftUI environment.
///
/// Use this wrapper when the feature type carries the app entitlement type through its `EntitlementFeature`
/// conformance. Add an `EntitlementAuthority` for the matching entitlement type to the environment before reading this
/// property wrapper.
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

    /// A resolver that evaluates the feature against the environment's entitlement authority.
    public var wrappedValue: Entitled<Feature, Feature.Entitlement>.Resolver {
        feature
    }
}

extension EntitledFeature: Sendable {
}
