//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import Foundation
import Testing

/// A purchase delivered by `Transaction.updates` can reach the authority before `Transaction.currentEntitlements`
/// includes it, for example while the App Store is returning errors. The reconciliation that the delivery
/// triggers must not erase the product the delivery just granted.
@MainActor
@Suite("Entitlement Authority Stale Reconciliation", .timeLimit(.minutes(1)))
struct EntitlementAuthorityStaleReconciliationTests {
    @Test("A delivered purchase survives a reconciliation snapshot that does not include it yet")
    func deliveredPurchaseSurvivesStaleSnapshot() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        let yearly = TransactionFixture(
            expirationDate: .distantFuture,
            id: 1,
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable
        )
        let lifetime = TransactionFixture(
            id: 2,
            productID: TestProductIdentifier.lifetime.id,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )
        await authority.processCurrentEntitlements(transactionResults([.verified(yearly, mappedTo: .pro)]))

        await authority.processTransactionEvent(
            .verified(lifetime, mappedTo: .lifetime),
            refreshingWith: transactionResults([.verified(yearly, mappedTo: .pro)])
        )

        #expect(authority.hasPurchased(.lifetime))
        #expect(authority.hasPurchased(.yearly))
        #expect(authority.has(.lifetime))
    }

    @Test("A delivered subscription change still prunes the subscription it supersedes")
    func deliveredSubscriptionChangeStillPrunesSupersededProduct() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        let monthly = TransactionFixture(
            expirationDate: .distantFuture,
            id: 1,
            productID: TestProductIdentifier.monthly.id,
            productType: .autoRenewable
        )
        let yearly = TransactionFixture(
            expirationDate: .distantFuture,
            id: 2,
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable,
            purchaseDate: Date(timeIntervalSince1970: 200)
        )
        await authority.processCurrentEntitlements(transactionResults([.verified(monthly, mappedTo: .pro)]))

        await authority.processTransactionEvent(
            .verified(yearly, mappedTo: .pro),
            refreshingWith: transactionResults([.verified(yearly, mappedTo: .pro)])
        )

        #expect(authority.hasPurchased(.yearly))
        #expect(!authority.hasPurchased(.monthly))
    }

    @Test("A delivered revocation is not retained by the reconciliation it triggers")
    func deliveredRevocationIsNotRetained() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        var lifetime = TransactionFixture(id: 1, productID: TestProductIdentifier.lifetime.id)
        await authority.processCurrentEntitlements(transactionResults([.verified(lifetime, mappedTo: .lifetime)]))
        lifetime.revocationDate = .now

        await authority.processTransactionEvent(.verified(lifetime, mappedTo: .lifetime), refreshingWith: transactionResults([]))

        #expect(!authority.hasPurchased(.lifetime))
        #expect(!authority.has(.lifetime))
    }
}
