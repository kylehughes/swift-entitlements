//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Foundation
import StoreKit

/// A transaction verification result whose app-defined entitlement has already been mapped.
package enum EntitlementTransactionResult<Entitlement>: Sendable where Entitlement: StoreEntitlement {
    /// A verified transaction, including transactions outside the app's entitlement domain.
    case verified(any EntitlementTransaction, mappedTo: Entitlement?)

    /// An unverified transaction, which never grants or revokes access.
    ///
    /// During reconciliation, it preserves previously verified support for the same product and ownership source as
    /// well as any already-held unattributed cached entitlement it maps to.
    case unverified(any EntitlementTransaction, mappedTo: Entitlement?, error: any Error)

    /// Maps a StoreKit verification result, applying the app's cutoff to non-renewing subscriptions.
    ///
    /// - Parameter result: The StoreKit verification result to map.
    /// - Parameter nonRenewingSubscriptionExpirationDate: The app's cutoff calculation for non-renewing subscriptions.
    init(
        _ result: VerificationResult<Transaction>,
        nonRenewingSubscriptionExpirationDate: @Sendable (Transaction) -> Date?
    ) {
        switch result {
        case let .verified(transaction):
            self = .verified(
                Self.normalized(transaction, nonRenewingSubscriptionExpirationDate: nonRenewingSubscriptionExpirationDate),
                mappedTo: Entitlement(transaction: transaction)
            )
        case let .unverified(transaction, error):
            self = .unverified(transaction, mappedTo: Entitlement(transaction: transaction), error: error)
        }
    }

    private static func normalized(
        _ transaction: Transaction,
        nonRenewingSubscriptionExpirationDate: @Sendable (Transaction) -> Date?
    ) -> any EntitlementTransaction {
        guard transaction.productType == .nonRenewable else {
            return transaction
        }
        return NonRenewingSubscriptionTransaction(
            base: transaction,
            expirationDate: nonRenewingSubscriptionExpirationDate(transaction)
        )
    }
}

/// A non-renewing subscription transaction whose expiration date is the app-supplied cutoff.
private struct NonRenewingSubscriptionTransaction: EntitlementTransaction {
    let base: Transaction
    let expirationDate: Date?

    var id: UInt64 { base.id }
    var isUpgraded: Bool { base.isUpgraded }
    var ownershipType: Transaction.OwnershipType { base.ownershipType }
    var productID: String { base.productID }
    var productType: Product.ProductType { base.productType }
    var purchaseDate: Date { base.purchaseDate }
    var revocationDate: Date? { base.revocationDate }
    var signedDate: Date { base.signedDate }

    func finish() async {
        await base.finish()
    }
}
