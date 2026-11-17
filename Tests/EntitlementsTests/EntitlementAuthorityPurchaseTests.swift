//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import Foundation
import Observation
import Testing

@MainActor
@Suite("Entitlement Authority Purchases", .timeLimit(.minutes(1)))
struct EntitlementAuthorityPurchaseTests {
    @Test("A granting purchase is reported for its product only")
    func grantingPurchaseIsReportedForItsProduct() {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))

        authority.resolve(TransactionFixture(productID: TestProductIdentifier.yearly.id), mappedTo: .pro)

        #expect(authority.hasPurchased(.yearly))
        #expect(!authority.hasPurchased(.monthly))
        #expect(!authority.hasPurchased(.lifetime))
    }

    @Test("Revoking one of two products keeps the entitlement and drops only that purchase", arguments: [false, true])
    func revokingOneOfTwoProductsDropsOnlyThatPurchase(shouldReconcile: Bool) async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            shouldLoadCurrentEntitlementsFromStoreKit: { shouldReconcile }
        ))
        let monthly = TransactionFixture(id: 1, productID: TestProductIdentifier.monthly.id)
        let yearly = TransactionFixture(id: 2, productID: TestProductIdentifier.yearly.id)
        authority.resolve(monthly, mappedTo: .pro)
        authority.resolve(yearly, mappedTo: .pro)
        var refunded = monthly
        refunded.revocationDate = .now

        await authority.processTransactionEvent(
            .verified(refunded, mappedTo: .pro),
            refreshingWith: transactionResults([.verified(yearly, mappedTo: .pro)])
        )

        #expect(authority.has(.pro))
        #expect(!authority.hasPurchased(.monthly))
        #expect(authority.hasPurchased(.yearly))
    }

    @Test("A current-entitlements pass replaces the reported purchases")
    func currentEntitlementsPassReplacesPurchases() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        let lifetime = TransactionFixture(id: 1, productID: TestProductIdentifier.lifetime.id)
        let yearly = TransactionFixture(
            id: 2,
            productID: TestProductIdentifier.yearly.id,
            productType: .autoRenewable
        )

        await authority.processCurrentEntitlements(transactionResults([
            .verified(lifetime, mappedTo: .lifetime),
            .verified(yearly, mappedTo: .pro),
        ]))

        #expect(authority.hasPurchased(.lifetime))
        #expect(authority.hasPurchased(.yearly))

        await authority.processCurrentEntitlements(transactionResults([.verified(lifetime, mappedTo: .lifetime)]))

        #expect(authority.hasPurchased(.lifetime))
        #expect(!authority.hasPurchased(.yearly))
    }

    @Test("Ineligible current members are not reported as purchases")
    func ineligibleCurrentMembersAreNotPurchases() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))

        await authority.processCurrentEntitlements(transactionResults([
            .verified(TransactionFixture(id: 1, productID: TestProductIdentifier.monthly.id, revocationDate: .now), mappedTo: .pro),
            .verified(TransactionFixture(id: 2, isUpgraded: true, productID: TestProductIdentifier.yearly.id), mappedTo: .pro),
            .verified(TransactionFixture(expirationDate: .distantPast, id: 3, productID: TestProductIdentifier.lifetime.id), mappedTo: .lifetime),
        ]))

        for product in TestProductIdentifier.allCases {
            #expect(!authority.hasPurchased(product))
        }
    }

    @Test("Cached access reports no purchases until reconciliation")
    func cachedAccessReportsNoPurchases() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(
            cachedEntitlements: .completed(.success([.pro]))
        ))

        #expect(authority.has(.pro))
        for product in TestProductIdentifier.allCases {
            #expect(!authority.hasPurchased(product))
        }

        await authority.processCurrentEntitlements(transactionResults([
            .verified(TransactionFixture(productID: TestProductIdentifier.yearly.id), mappedTo: .pro),
        ]))

        #expect(authority.hasPurchased(.yearly))
    }

    @Test("Buying a second product for a held entitlement notifies purchase observers")
    func secondProductForHeldEntitlementNotifiesObservers() async {
        let authority = EntitlementAuthority(configuration: makeConfiguration(cachedEntitlements: .inProgress))
        authority.resolve(TransactionFixture(id: 1, productID: TestProductIdentifier.yearly.id), mappedTo: .pro)
        let changed = ChangeFlag()

        withObservationTracking {
            _ = authority.hasPurchased(.monthly)
        } onChange: {
            changed.set()
        }
        authority.resolve(TransactionFixture(id: 2, productID: TestProductIdentifier.monthly.id), mappedTo: .pro)

        #expect(changed.isSet)
        #expect(authority.hasPurchased(.monthly))
        #expect(authority.entitlements.completedEntitlements == [.pro])
    }

    #if DEBUG
    @Test("Debug authorities report no purchases")
    func debugAuthoritiesReportNoPurchases() {
        let unlocked = EntitlementAuthority.unlocked(with: [.pro, .lifetime], configuration: makeConfiguration())

        #expect(unlocked.has(.pro))
        for product in TestProductIdentifier.allCases {
            #expect(!unlocked.hasPurchased(product))
        }
    }
    #endif
}

private final class ChangeFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false

    var isSet: Bool { lock.withLock { value } }

    func set() { lock.withLock { value = true } }
}
