//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import AsyncResult
import StoreKit

/// Configures app-owned persistence, logging, and StoreKit policy for an `EntitlementAuthority`.
///
/// The authority resolves entitlements. The app owns cached state storage, diagnostic logging, whether current StoreKit
/// entitlements load, App Store purchase sync, and non-renewing subscription expiration dates.
public struct EntitlementAuthorityConfiguration<Entitlement>: Sendable where Entitlement: StoreEntitlement {
    /// The observable entitlement-loading state stored by an authority.
    public typealias EntitlementState = AsyncResult<Set<Entitlement>, any Error>

    let loadCachedEntitlements: @MainActor () -> EntitlementState
    let logDebug: @MainActor (String) -> Void
    let nonRenewingSubscriptionExpirationDate: @Sendable (Transaction) -> Date?
    let shouldLoadCurrentEntitlementsFromStoreKit: @MainActor () -> Bool
    let storeCachedEntitlements: @MainActor (EntitlementState) -> Void
    let syncPurchasesWithAppStore: @MainActor () async throws -> Void

    /// Creates a configuration with app-provided storage and policy closures.
    ///
    /// All closures except `nonRenewingSubscriptionExpirationDate` are `@MainActor` because `EntitlementAuthority` is
    /// main-actor isolated.
    ///
    /// - Parameter loadCachedEntitlements: The closure called synchronously during `EntitlementAuthority`
    ///   initialization to load cached entitlements for launch-time UI state. Loaded values are not written back to
    ///   storage on initialization.
    /// - Parameter storeCachedEntitlements: The closure called synchronously on the main actor after the authority
    ///   publishes a changed entitlement state, including transitioning from `.inProgress` or a failure to
    ///   `.completed(.success(_))`. Confirmation and provenance updates that leave entitlement state unchanged do not
    ///   call this closure.
    /// - Parameter shouldLoadCurrentEntitlementsFromStoreKit: The closure sampled once per refresh or transaction
    ///   event to decide whether to load `Transaction.currentEntitlements`. Defaults to `{ true }`. Returning `false`
    ///   skips StoreKit reconciliation while keeping cached access intact and still letting direct verified deliveries
    ///   and withdrawals update attributed product support.
    /// - Parameter logDebug: The closure that records debug-level diagnostic messages synchronously on the main actor.
    ///   Defaults to ignoring messages.
    /// - Parameter syncPurchasesWithAppStore: The closure that asks the App Store to sync purchases during
    ///   `syncPurchases()` and `restorePurchases()`. Defaults to calling `AppStore.sync()`.
    /// - Parameter nonRenewingSubscriptionExpirationDate: The closure that returns when a verified, mapped
    ///   non-renewing subscription transaction stops granting access. Called only for verified non-renewing
    ///   subscriptions that map to an `Entitlement`, never for unverified, unmapped, or other product types. StoreKit
    ///   supplies no expiration date for non-renewing subscriptions, so the app owns this calculation. Verified support
    ///   expires at or after the returned date and is rechecked whenever access publishes. Because the authority runs
    ///   no internal timer, published access reflects the last publication until an allowed `refreshEntitlements()`
    ///   completes or another publication rechecks the clock (unattributed cached access remains until an allowed
    ///   reconciliation completes). `refreshEntitlements()` does nothing when StoreKit loading is disabled and may be
    ///   cancelled or superseded before committing, so enforce exact wall-clock expiry in app logic when immediate
    ///   gating cannot wait for a refresh. Returning `nil` leaves an otherwise active purchase undelivered, so it
    ///   grants nothing and stays unfinished (revoked or upgraded transactions still settle and are scheduled to
    ///   finish). Defaults to `{ _ in nil }`, so apps that sell non-renewing subscriptions must supply this closure.
    ///   The closure is synchronous and may run off the main actor.
    public init(
        loadCachedEntitlements: @escaping @MainActor () -> EntitlementState,
        storeCachedEntitlements: @escaping @MainActor (EntitlementState) -> Void,
        shouldLoadCurrentEntitlementsFromStoreKit: @escaping @MainActor () -> Bool = { true },
        logDebug: @escaping @MainActor (String) -> Void = { _ in },
        syncPurchasesWithAppStore: @escaping @MainActor () async throws -> Void = { try await AppStore.sync() },
        nonRenewingSubscriptionExpirationDate: @escaping @Sendable (Transaction) -> Date? = { _ in nil }
    ) {
        self.loadCachedEntitlements = loadCachedEntitlements
        self.logDebug = logDebug
        self.nonRenewingSubscriptionExpirationDate = nonRenewingSubscriptionExpirationDate
        self.shouldLoadCurrentEntitlementsFromStoreKit = shouldLoadCurrentEntitlementsFromStoreKit
        self.storeCachedEntitlements = storeCachedEntitlements
        self.syncPurchasesWithAppStore = syncPurchasesWithAppStore
    }
}
