//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import SwiftUI

extension View {
    public func animation<Entitlement>(
        forPurchaseOf resolver: Entitled<Entitlement, Entitlement>.Resolver
    ) -> some View where Entitlement: StoreEntitlement {
        animation(.default, value: resolver.entitlementAuthority.has(resolver.value))
    }

    public func animation<Value, Entitlement>(
        forPurchaseOf resolver: Entitled<Value, Entitlement>.Resolver
    ) -> some View where Value: EntitledFeature<Entitlement> {
        animation(.default, value: resolver.entitlementAuthority.isEntitled(to: resolver.value))
    }
}
