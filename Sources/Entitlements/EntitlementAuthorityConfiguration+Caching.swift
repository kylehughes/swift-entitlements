//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import AsyncResult
public import Foundation
public import StoreKit

extension EntitlementAuthorityConfiguration {
    /// Creates a configuration that maps app-owned entitlement storage into authority state.
    ///
    /// The app owns the storage mechanism. Returning `nil` from `loadEntitlements` starts the authority in
    /// `.inProgress`, while returning a stored `Set` (including an empty set) starts in `.completed(.success(_))`.
    /// `storeEntitlements` is called on the main actor whenever the published entitlement set changes, including the
    /// initial transition from `.inProgress` to `.completed(.success(_))`.
    ///
    /// - Parameter loadEntitlements: The closure called synchronously during `EntitlementAuthority` initialization to
    ///   load cached entitlements from app storage. Return `nil` when no cached value exists yet.
    /// - Parameter storeEntitlements: The closure called synchronously on the main actor after the authority publishes
    ///   a changed entitlement set. Confirmation and provenance updates that leave the entitlement set unchanged do not
    ///   call this closure.
    /// - Parameter shouldLoadCurrentEntitlementsFromStoreKit: The closure sampled once per refresh or transaction
    ///   event to decide whether to load `Transaction.currentEntitlements`. Defaults to `{ true }`. Returning `false`
    ///   skips StoreKit reconciliation while keeping cached access intact.
    /// - Parameter logDebug: The closure that records debug-level diagnostic messages synchronously on the main actor.
    ///   Defaults to ignoring messages.
    /// - Parameter syncPurchasesWithAppStore: The closure that asks the App Store to sync purchases during
    ///   `restorePurchases()`. Defaults to calling `AppStore.sync()`.
    /// - Parameter nonRenewingSubscriptionExpirationDate: The closure that returns when a verified, mapped
    ///   non-renewing subscription transaction stops granting access, or `nil` to leave an otherwise active purchase
    ///   undelivered and unfinished (revoked or upgraded transactions still settle and are scheduled to finish).
    ///   Defaults to `{ _ in nil }`, so apps selling non-renewing subscriptions must supply this closure. It is
    ///   synchronous and may run off the main actor.
    public static func cached(
        loadEntitlements: @escaping @MainActor () -> Set<Entitlement>?,
        storeEntitlements: @escaping @MainActor (Set<Entitlement>) -> Void,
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
            storeCachedEntitlements: { entitlements in
                logDebug("Stored cached entitlements: \(entitlements)")
                storeEntitlements(entitlements)
            },
            shouldLoadCurrentEntitlementsFromStoreKit: shouldLoadCurrentEntitlementsFromStoreKit,
            logDebug: logDebug,
            syncPurchasesWithAppStore: syncPurchasesWithAppStore,
            nonRenewingSubscriptionExpirationDate: nonRenewingSubscriptionExpirationDate
        )
    }
}
