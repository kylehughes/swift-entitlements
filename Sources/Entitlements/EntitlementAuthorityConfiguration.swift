//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import AsyncResult
import StoreKit

/// Configures app-owned persistence, logging, and StoreKit policy for an `EntitlementAuthority`.
///
/// The authority owns entitlement resolution. The app owns where cached state is stored, how diagnostics are recorded,
/// whether current StoreKit entitlements should load, and how purchase sync is performed.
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
    /// - Parameter loadCachedEntitlements: The closure used to load cached entitlements for launch-time UI state.
    /// - Parameter storeCachedEntitlements: The closure used to store entitlement changes for the next launch.
    /// - Parameter shouldLoadCurrentEntitlementsFromStoreKit: The closure used to decide whether StoreKit entitlement
    ///   resolution should run.
    /// - Parameter logDebug: The closure used to record debug-level diagnostic messages.
    /// - Parameter syncPurchasesWithAppStore: The closure used to ask the App Store to sync purchases.
    /// - Parameter nonRenewingSubscriptionExpirationDate: The closure that returns when a verified non-renewing
    ///   subscription transaction stops granting access. StoreKit supplies no expiration date for non-renewing
    ///   subscriptions, so the app owns this calculation. Returning `nil` means the app cannot deliver the purchase: it
    ///   grants nothing and stays unfinished. The default returns `nil`, so apps that sell non-renewing subscriptions
    ///   must supply this closure. The closure is synchronous and may run off the main actor.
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
