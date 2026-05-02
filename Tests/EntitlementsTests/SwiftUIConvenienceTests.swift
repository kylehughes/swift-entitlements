//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import EntitlementsUI
import StoreKit
import SwiftUI
import Testing

@MainActor
@Suite("SwiftUI Conveniences")
struct SwiftUIConvenienceTests {
    @Test("Product views can be initialized from entitlement resolvers")
    func productViewsCanBeInitializedFromEntitlementResolvers() {
        let authority = EntitlementAuthority<TestEntitlement>.unlocked(
            with: [.pro],
            configuration: makeConfiguration()
        )
        let resolver = Entitled<TestEntitlement, TestEntitlement>.Resolver(
            entitlementAuthority: authority,
            value: .pro
        )

        _ = ProductView(for: resolver)
        _ = ProductView(for: TestEntitlement.pro)
    }

    @Test("Purchase animations can be keyed to entitlement and feature resolvers")
    func purchaseAnimationsCanBeKeyedToResolvers() {
        let authority = EntitlementAuthority<TestEntitlement>.unlocked(
            with: [.pro],
            configuration: makeConfiguration()
        )
        let entitlement = Entitled<TestEntitlement, TestEntitlement>.Resolver(
            entitlementAuthority: authority,
            value: .pro
        )
        let feature = Entitled<TestFeature, TestEntitlement>.Resolver(
            entitlementAuthority: authority,
            value: .sync
        )

        _ = EmptyView().animation(forPurchaseOf: entitlement)
        _ = EmptyView().animation(forPurchaseOf: feature)
    }

    @Test("Purchase error alerts can bind to entitlement purchase results")
    func purchaseErrorAlertsCanBindToEntitlementPurchaseResults() {
        let result = Binding<EntitlementPurchaseResult?> {
            .failure(.unknown)
        } set: { _ in
        }

        _ = EmptyView().purchaseErrorAlert(for: result)
    }
}
