//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import SwiftUI

/// Resolves entitlement state from SwiftUI environment for a feature or entitlement value.
@propertyWrapper
public struct Entitled<Value, Entitlement>: DynamicProperty where Entitlement: StoreEntitlement {
    @usableFromInline
    let value: Value

    @Environment(EntitlementAuthority<Entitlement>.self)
    private var entitlementAuthority: EntitlementAuthority<Entitlement>

    @inlinable
    public init(_ value: Value) {
        self.value = value
    }

    public var wrappedValue: Resolver {
        Resolver(entitlementAuthority: entitlementAuthority, value: value)
    }
}

extension Entitled: Sendable where Value: Sendable {
}

extension Entitled where Value: EntitledFeature<Entitlement> {
    @inlinable
    public init(feature: Value) {
        self.init(feature)
    }
}

extension Entitled where Value == Entitlement {
    @inlinable
    public init(entitlement: Value) {
        self.init(entitlement)
    }
}

extension Entitled {
    public struct Resolver {
        public let value: Value

        @usableFromInline
        package let entitlementAuthority: EntitlementAuthority<Entitlement>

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
    @MainActor
    @inlinable
    public func isEntitled(including alternativeCondition: Value.AlternativeCondition) -> Bool {
        entitlementAuthority.isEntitled(to: value) || value.isAlternativelyEntitled(basedOn: alternativeCondition)
    }

    @MainActor
    @inlinable
    public func isNotEntitled(including alternativeCondition: Value.AlternativeCondition) -> Bool {
        !isEntitled(including: alternativeCondition)
    }
}

extension Entitled.Resolver where Value: EntitledFeature<Entitlement>, Value.AlternativeCondition == Never {
    @MainActor
    @inlinable
    public func isEntitled() -> Bool {
        entitlementAuthority.isEntitled(to: value)
    }

    @MainActor
    @inlinable
    public func isNotEntitled() -> Bool {
        !isEntitled()
    }
}

extension Entitled.Resolver where Value == Entitlement {
    @MainActor
    @inlinable
    public func isEntitled() -> Bool {
        entitlementAuthority.has(value)
    }

    @MainActor
    @inlinable
    public func isNotEntitled() -> Bool {
        !isEntitled()
    }
}
