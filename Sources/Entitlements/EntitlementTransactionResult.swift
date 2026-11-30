//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

package import Foundation
package import StoreKit

/// A transaction verification result whose app-defined entitlement has already been mapped.
package enum EntitlementTransactionResult<Entitlement>: Sendable where Entitlement: StoreEntitlement {
    /// A verified transaction, including transactions outside the app's entitlement domain.
    case verified(any EntitlementTransaction, mappedTo: Entitlement?)

    /// An unverified transaction, which never grants or revokes access.
    ///
    /// During reconciliation, it preserves active previously verified support for the same product and ownership
    /// source as well as any already-held unattributed cached entitlement it maps to.
    case unverified(any EntitlementTransaction, mappedTo: Entitlement?, error: any Error)

    /// Maps a verification result over an entitlement transaction, applying the cutoff to verified, mapped
    /// non-renewing subscriptions.
    ///
    /// Unverified transactions, unmapped transactions, and other product types do not invoke
    /// `nonRenewingSubscriptionExpirationDate`.
    ///
    /// - Parameter result: The verification result to map.
    /// - Parameter nonRenewingSubscriptionExpirationDate: The cutoff calculation for verified, mapped non-renewing
    ///   subscriptions.
    /// - Parameter mapEntitlement: Maps the transaction into an app-defined entitlement.
    package init<Base: EntitlementTransaction>(
        _ result: VerificationResult<Base>,
        nonRenewingSubscriptionExpirationDate: (Base) -> Date?,
        mapEntitlement: (Base) -> Entitlement?
    ) {
        switch result {
        case let .verified(transaction):
            let entitlement = mapEntitlement(transaction)
            self = .verified(
                entitlement == nil
                    ? transaction
                    : Self.normalized(
                        transaction,
                        nonRenewingSubscriptionExpirationDate: nonRenewingSubscriptionExpirationDate
                    ),
                mappedTo: entitlement
            )
        case let .unverified(transaction, error):
            self = .unverified(transaction, mappedTo: mapEntitlement(transaction), error: error)
        }
    }

    /// Maps a StoreKit verification result, applying the app's cutoff to verified, mapped non-renewing subscriptions.
    ///
    /// Unverified transactions, unmapped transactions, and other product types do not invoke
    /// `nonRenewingSubscriptionExpirationDate`.
    ///
    /// - Parameter result: The StoreKit verification result to map.
    /// - Parameter nonRenewingSubscriptionExpirationDate: The app's cutoff calculation for verified, mapped
    ///   non-renewing subscriptions.
    init(
        _ result: VerificationResult<Transaction>,
        nonRenewingSubscriptionExpirationDate: @Sendable (Transaction) -> Date?
    ) {
        self.init(
            result,
            nonRenewingSubscriptionExpirationDate: nonRenewingSubscriptionExpirationDate,
            mapEntitlement: Entitlement.init(transaction:)
        )
    }

    private static func normalized<Base: EntitlementTransaction>(
        _ transaction: Base,
        nonRenewingSubscriptionExpirationDate: (Base) -> Date?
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
private struct NonRenewingSubscriptionTransaction<Base: EntitlementTransaction>: EntitlementTransaction {
    let base: Base
    let expirationDate: Date?

    var id: UInt64 { base.id }
    var isUpgraded: Bool { base.isUpgraded }
    var ownershipType: Transaction.OwnershipType { base.ownershipType }
    var productID: String { base.productID }
    var productType: Product.ProductType { base.productType }
    var purchaseDate: Date { base.purchaseDate }
    var revocationDate: Date? { base.revocationDate }
    var signedDate: Date { base.signedDate }
    var subscriptionGroupID: String? { base.subscriptionGroupID }

    func finish() async {
        await base.finish()
    }
}
