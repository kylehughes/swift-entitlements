//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import StoreKit

extension EntitlementAuthorityConfiguration {
    /// Creates an ephemeral configuration that stores no cached entitlements.
    ///
    /// Authorities using this configuration start with entitlements in `.inProgress` and discard state updates instead
    /// of persisting them to app storage.
    ///
    /// - Parameter shouldLoadCurrentEntitlementsFromStoreKit: The closure sampled once per refresh or transaction
    ///   event to decide whether to load `Transaction.currentEntitlements`. Defaults to `{ true }`. Returning `false`
    ///   skips StoreKit reconciliation while still letting direct verified deliveries and withdrawals update attributed
    ///   product support.
    /// - Parameter logDebug: The closure that records debug-level diagnostic messages synchronously on the main actor.
    ///   Defaults to ignoring messages.
    /// - Parameter syncPurchasesWithAppStore: The closure that asks the App Store to sync purchases during
    ///   `syncPurchases()` and `restorePurchases()`. Defaults to calling `AppStore.sync()`.
    /// - Parameter nonRenewingSubscriptionExpirationDate: The closure that returns when a verified, mapped
    ///   non-renewing subscription transaction stops granting access, or `nil` to leave an otherwise active purchase
    ///   undelivered and unfinished (revoked or upgraded transactions still settle and are scheduled to finish).
    ///   Defaults to `{ _ in nil }`, so apps that sell non-renewing subscriptions must supply this closure. It is
    ///   synchronous and may run off the main actor.
    public static func ephemeral(
        shouldLoadCurrentEntitlementsFromStoreKit: @escaping @MainActor () -> Bool = { true },
        logDebug: @escaping @MainActor (String) -> Void = { _ in },
        syncPurchasesWithAppStore: @escaping @MainActor () async throws -> Void = { try await AppStore.sync() },
        nonRenewingSubscriptionExpirationDate: @escaping @Sendable (Transaction) -> Date? = { _ in nil }
    ) -> Self {
        Self(
            loadCachedEntitlements: { .inProgress },
            storeCachedEntitlements: { _ in },
            shouldLoadCurrentEntitlementsFromStoreKit: shouldLoadCurrentEntitlementsFromStoreKit,
            logDebug: logDebug,
            syncPurchasesWithAppStore: syncPurchasesWithAppStore,
            nonRenewingSubscriptionExpirationDate: nonRenewingSubscriptionExpirationDate
        )
    }
}

extension EntitlementAuthority {
    /// Creates an authority with an ephemeral configuration that does not persist cached entitlements.
    ///
    /// Entitlements and products both start as `.inProgress`, no cached state is written, and StoreKit observation
    /// does not start until `start()` is called.
    public convenience init() {
        self.init(configuration: .ephemeral())
    }
}
