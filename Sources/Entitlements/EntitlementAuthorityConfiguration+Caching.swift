//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import StoreKit

/// Convenience configuration factories for common entitlement caching patterns.
extension EntitlementAuthorityConfiguration {
    /// Creates a configuration that maps app-owned optional entitlement storage into authority state.
    ///
    /// The app owns the storage mechanism. The configuration converts `nil` into `.inProgress`, preserves a stored
    /// `Set` (including an empty set) as `.completed(.success(_))`, stores successful entitlement sets, and passes
    /// `nil` to clear storage for in-progress or failed states.
    ///
    /// - Parameter loadEntitlements: The closure called synchronously during `EntitlementAuthority` initialization to
    ///   load cached entitlements from app storage. Return `nil` when no cached value exists yet.
    /// - Parameter storeEntitlements: The closure called synchronously on the main actor after the authority publishes
    ///   a changed entitlement state. Confirmation and provenance updates that leave entitlement state unchanged do not
    ///   call this closure. `nil` clears the cache.
    /// - Parameter shouldLoadCurrentEntitlementsFromStoreKit: The closure sampled once per refresh or transaction
    ///   event to decide whether to load `Transaction.currentEntitlements`. Defaults to `{ true }`. Returning `false`
    ///   skips StoreKit reconciliation while keeping cached access intact.
    /// - Parameter logDebug: The closure that records debug-level diagnostic messages synchronously on the main actor.
    ///   Defaults to ignoring messages.
    /// - Parameter syncPurchasesWithAppStore: The closure that asks the App Store to sync purchases during
    ///   `syncPurchases()` and `restorePurchases()`. Defaults to calling `AppStore.sync()`.
    /// - Parameter nonRenewingSubscriptionExpirationDate: The closure that returns when a verified, mapped
    ///   non-renewing subscription transaction stops granting access, or `nil` to leave an otherwise active purchase
    ///   undelivered and unfinished (revoked or upgraded transactions still settle and are scheduled to finish).
    ///   Called only for verified non-renewing subscriptions that map to an `Entitlement`. Verified support expires at
    ///   or after the returned date and is rechecked whenever access publishes. Because the authority runs no internal
    ///   timer, published access reflects the last publication until an allowed `refreshEntitlements()` completes or
    ///   another publication rechecks the clock (unattributed cached access remains until an allowed reconciliation
    ///   completes). `refreshEntitlements()` does nothing when StoreKit loading is disabled and may be cancelled or
    ///   superseded before committing, so enforce exact wall-clock expiry in app logic when immediate gating cannot
    ///   wait for a refresh. Defaults to `{ _ in nil }`, so apps that sell non-renewing subscriptions must supply this
    ///   closure. It is synchronous and may run off the main actor.
    public static func cached(
        loadEntitlements: @escaping @MainActor () -> Set<Entitlement>?,
        storeEntitlements: @escaping @MainActor (Set<Entitlement>?) -> Void,
        shouldLoadCurrentEntitlementsFromStoreKit: @escaping @MainActor () -> Bool = { true },
        logDebug: @escaping @MainActor (String) -> Void = { _ in },
        syncPurchasesWithAppStore: @escaping @MainActor () async throws -> Void = { try await AppStore.sync() },
        nonRenewingSubscriptionExpirationDate: @escaping @Sendable (Transaction) -> Date? = { _ in nil }
    ) -> Self {
        Self(
            loadCachedEntitlements: {
                switch loadEntitlements() {
                case let .some(entitlements):
                    logDebug("Loaded cached entitlements: \(entitlements)")
                    return .completed(.success(entitlements))
                case .none:
                    logDebug("No cached entitlements found.")
                    return .inProgress
                }
            },
            storeCachedEntitlements: {
                switch $0 {
                case let .completed(.success(entitlements)):
                    logDebug("Stored cached entitlements: \(entitlements)")
                    storeEntitlements(entitlements)
                case .completed(.failure):
                    logDebug("Cleared cached entitlements because entitlement loading failed.")
                    storeEntitlements(nil)
                case .inProgress:
                    logDebug("Cleared cached entitlements because entitlement loading reset.")
                    storeEntitlements(nil)
                }
            },
            shouldLoadCurrentEntitlementsFromStoreKit: shouldLoadCurrentEntitlementsFromStoreKit,
            logDebug: logDebug,
            syncPurchasesWithAppStore: syncPurchasesWithAppStore,
            nonRenewingSubscriptionExpirationDate: nonRenewingSubscriptionExpirationDate
        )
    }
}
