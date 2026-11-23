//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import SwiftUI

extension View {
    /// Animates changes in entitlement state for an entitlement resolver using the default SwiftUI animation.
    ///
    /// - Parameter resolver: The entitlement resolver to animate entitlement state changes for.
    public func animation<Entitlement>(
        onPurchaseOf resolver: Entitled<Entitlement, Entitlement>.Resolver
    ) -> some View where Entitlement: StoreEntitlement {
        animation(.default, value: resolver.entitlementAuthority.has(resolver.value))
    }

    /// Animates changes in StoreKit-backed entitlement state for a feature resolver using the default SwiftUI
    /// animation.
    ///
    /// This modifier tracks only StoreKit-backed entitlements, not a feature's alternative condition.
    ///
    /// - Parameter resolver: The feature resolver to animate entitlement state changes for.
    public func animation<Value, Entitlement>(
        onPurchaseOf resolver: Entitled<Value, Entitlement>.Resolver
    ) -> some View where Value: EntitlementFeature<Entitlement> {
        animation(.default, value: resolver.entitlementAuthority.isEntitled(to: resolver.value))
    }
}
