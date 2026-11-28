//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import StoreKit

extension Transaction {
    /// Returns all transactions for a typed product identifier.
    ///
    /// Forwards `productIdentifier.id` to StoreKit's `Transaction.all(for:)`.
    ///
    /// - Parameter productIdentifier: The product identifier whose transactions should be fetched.
    /// - Returns: An asynchronous sequence of verification results for the product's transactions.
    @inlinable
    public static func all<ProductIdentifier>(
        for productIdentifier: ProductIdentifier
    ) -> Transaction.Transactions where ProductIdentifier: StoreProductIdentifier {
        all(for: productIdentifier.id)
    }

    /// Returns the current entitlement transactions for a typed product identifier.
    ///
    /// Forwards `productIdentifier.id` to StoreKit's `Transaction.currentEntitlements(for:)`.
    ///
    /// - Parameter productIdentifier: The product identifier whose current entitlements should be fetched.
    /// - Returns: An asynchronous sequence of verification results for the product's current entitlements.
    @inlinable
    public static func currentEntitlements<ProductIdentifier>(
        for productIdentifier: ProductIdentifier
    ) -> Transaction.Transactions where ProductIdentifier: StoreProductIdentifier {
        currentEntitlements(for: productIdentifier.id)
    }

    /// Returns the latest transaction verification result for a typed product identifier.
    ///
    /// Forwards `productIdentifier.id` to StoreKit's `Transaction.latest(for:)`.
    ///
    /// - Parameter productIdentifier: The product identifier whose latest transaction should be fetched.
    /// - Returns: The latest `VerificationResult<Transaction>`, or `nil` if no transaction exists for the product.
    @inlinable
    public static func latest<ProductIdentifier>(
        for productIdentifier: ProductIdentifier
    ) async -> VerificationResult<Transaction>? where ProductIdentifier: StoreProductIdentifier {
        await latest(for: productIdentifier.id)
    }

    /// Returns the latest verified transaction for a typed product identifier.
    ///
    /// Resolves `Transaction.latest(for:)` and returns the unwrapped transaction only when StoreKit reports it as
    /// `.verified`. Unverified transactions and products with no transaction history return `nil`.
    ///
    /// - Parameter productIdentifier: The product identifier whose latest verified transaction should be fetched.
    /// - Returns: The latest verified `Transaction`, or `nil` if no verified transaction exists for the product.
    @inlinable
    public static func verifiedLatest<ProductIdentifier>(
        for productIdentifier: ProductIdentifier
    ) async -> Transaction? where ProductIdentifier: StoreProductIdentifier {
        guard case let .verified(transaction) = await latest(for: productIdentifier) else {
            return nil
        }
        return transaction
    }
}

extension EntitlementAuthority {
    /// Returns the latest verified transaction for a product identifier.
    ///
    /// Forwards to `Transaction.verifiedLatest(for:)`, returning `nil` if no transaction exists or the latest
    /// transaction is unverified.
    ///
    /// - Parameter productIdentifier: The product identifier whose latest verified transaction should be fetched.
    /// - Returns: The latest verified `Transaction`, or `nil` if no verified transaction exists.
    public func latestTransaction(
        for productIdentifier: Entitlement.ProductIdentifier
    ) async -> Transaction? {
        await Transaction.verifiedLatest(for: productIdentifier)
    }

    /// Returns the latest verified transaction for an entitlement's preferred product identifier.
    ///
    /// Forwards `entitlement.preferredProductIdentifier` to `latestTransaction(for:)`, returning `nil` if no
    /// transaction exists or the latest transaction is unverified.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product's latest verified transaction should be
    ///   fetched.
    /// - Returns: The latest verified `Transaction`, or `nil` if no verified transaction exists.
    public func latestTransaction(
        for entitlement: Entitlement
    ) async -> Transaction? {
        await latestTransaction(for: entitlement.preferredProductIdentifier)
    }
}
