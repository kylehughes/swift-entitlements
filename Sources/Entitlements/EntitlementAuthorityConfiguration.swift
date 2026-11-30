//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import AsyncResult
import Foundation
import StoreKit

/// Configures app-owned persistence, logging, and StoreKit policy for an `EntitlementAuthority`.
///
/// The authority resolves entitlements. The app owns cached state storage, diagnostic logging, whether current StoreKit
/// entitlements load, App Store purchase sync, and non-renewing subscription expiration dates. Create configurations
/// with `.cached(loadEntitlements:storeEntitlements:...)` or `.ephemeral(...)`.
public struct EntitlementAuthorityConfiguration<Entitlement>: Sendable where Entitlement: StoreEntitlement {
    let loadCachedEntitlements: @MainActor () -> AsyncResult<Set<Entitlement>, Never>
    let logDebug: @MainActor (String) -> Void
    let nonRenewingSubscriptionExpirationDate: @Sendable (Transaction) -> Date?
    let shouldLoadCurrentEntitlementsFromStoreKit: @MainActor () -> Bool
    let storeCachedEntitlements: @MainActor (Set<Entitlement>) -> Void
    let syncPurchasesWithAppStore: @MainActor () async throws -> Void

    init(
        loadCachedEntitlements: @escaping @MainActor () -> AsyncResult<Set<Entitlement>, Never>,
        storeCachedEntitlements: @escaping @MainActor (Set<Entitlement>) -> Void,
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
