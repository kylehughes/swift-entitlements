//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import StoreKit

/// A transaction verification result whose app-defined entitlement has already been mapped.
package enum EntitlementTransactionResult<Entitlement>: Sendable where Entitlement: StoreEntitlement {
    /// A verified transaction, including transactions outside the app's entitlement domain.
    case verified(any EntitlementTransaction, mappedTo: Entitlement?)

    /// An unverified transaction whose mapping can only preserve previously held access.
    case unverified(mappedTo: Entitlement?, error: any Error)

    init(_ result: VerificationResult<Transaction>) {
        switch result {
        case let .verified(transaction):
            self = .verified(transaction, mappedTo: Entitlement(transaction: transaction))
        case let .unverified(transaction, error):
            self = .unverified(mappedTo: Entitlement(transaction: transaction), error: error)
        }
    }
}
