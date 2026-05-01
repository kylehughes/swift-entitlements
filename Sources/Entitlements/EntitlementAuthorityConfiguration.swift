//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import AsyncResult

/// Configures app-specific persistence, logging, and StoreKit behavior for an `EntitlementAuthority`.
public struct EntitlementAuthorityConfiguration<Entitlement> where Entitlement: StoreEntitlement {
    /// The observable entitlement-loading state stored by an authority.
    public typealias EntitlementState = AsyncResult<Set<Entitlement>, any Error>

    let loadCachedEntitlements: @MainActor () -> EntitlementState
    let logDebug: @MainActor (String) -> Void
    let shouldLoadCurrentEntitlementsFromStoreKit: @MainActor () -> Bool
    let storeCachedEntitlements: @MainActor (EntitlementState) -> Void

    /// Creates a configuration.
    /// - Parameters:
    ///   - loadCachedEntitlements: Loads cached entitlements synchronously for launch-time UI state.
    ///   - storeCachedEntitlements: Stores entitlement changes for the next launch.
    ///   - shouldLoadCurrentEntitlementsFromStoreKit: Returns whether StoreKit entitlement resolution should run.
    ///   - logDebug: Records debug-level diagnostic messages.
    public init(
        loadCachedEntitlements: @escaping @MainActor () -> EntitlementState,
        storeCachedEntitlements: @escaping @MainActor (EntitlementState) -> Void,
        shouldLoadCurrentEntitlementsFromStoreKit: @escaping @MainActor () -> Bool = { true },
        logDebug: @escaping @MainActor (String) -> Void = { _ in }
    ) {
        self.loadCachedEntitlements = loadCachedEntitlements
        self.logDebug = logDebug
        self.shouldLoadCurrentEntitlementsFromStoreKit = shouldLoadCurrentEntitlementsFromStoreKit
        self.storeCachedEntitlements = storeCachedEntitlements
    }
}
