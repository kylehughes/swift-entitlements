//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import AsyncResult

/// Configures app-owned persistence, logging, and StoreKit policy for an `EntitlementAuthority`.
///
/// The authority owns entitlement resolution. The app owns where cached state is stored, how diagnostics are recorded,
/// and whether current StoreKit entitlements should be loaded for a particular run.
public struct EntitlementAuthorityConfiguration<Entitlement> where Entitlement: StoreEntitlement {
    /// The observable entitlement-loading state stored by an authority.
    public typealias EntitlementState = AsyncResult<Set<Entitlement>, any Error>

    let loadCachedEntitlements: @MainActor () -> EntitlementState
    let logDebug: @MainActor (String) -> Void
    let shouldLoadCurrentEntitlementsFromStoreKit: @MainActor () -> Bool
    let storeCachedEntitlements: @MainActor (EntitlementState) -> Void

    /// Creates a configuration with app-provided storage and policy closures.
    ///
    /// All closures are `@MainActor` because `EntitlementAuthority` is main-actor isolated.
    ///
    /// - Parameter loadCachedEntitlements: The closure used to load cached entitlements for launch-time UI state.
    /// - Parameter storeCachedEntitlements: The closure used to store entitlement changes for the next launch.
    /// - Parameter shouldLoadCurrentEntitlementsFromStoreKit: The closure used to decide whether StoreKit entitlement
    ///   resolution should run.
    /// - Parameter logDebug: The closure used to record debug-level diagnostic messages.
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
