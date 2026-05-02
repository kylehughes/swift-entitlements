//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

@testable import Entitlements
import Testing

@MainActor
@Suite("Entitlement Authority Configuration")
struct EntitlementAuthorityConfigurationTests {
    @Test("Configuration delegates persistence, StoreKit policy, and logging to app closures")
    func configurationDelegatesToAppClosures() async throws {
        var didLoadCachedEntitlements = false
        var didSyncPurchases = false
        var loggedMessages: [String] = []
        var storedStates: [EntitlementAuthority<TestEntitlement>.EntitlementState] = []

        let configuration = EntitlementAuthority<TestEntitlement>.Configuration(
            loadCachedEntitlements: {
                didLoadCachedEntitlements = true
                return .completed(.success([.pro]))
            },
            storeCachedEntitlements: { storedStates.append($0) },
            shouldLoadCurrentEntitlementsFromStoreKit: { false },
            logDebug: { loggedMessages.append($0) },
            syncPurchasesWithAppStore: {
                didSyncPurchases = true
            }
        )

        let cachedEntitlements = configuration.loadCachedEntitlements()
        configuration.storeCachedEntitlements(.completed(.success([.lifetime])))
        configuration.logDebug("Loaded")
        try await configuration.syncPurchasesWithAppStore()

        #expect(didLoadCachedEntitlements)
        #expect(didSyncPurchases)
        #expect(cachedEntitlements.completedEntitlements == [.pro])
        #expect(storedStates.map(\.completedEntitlements) == [[.lifetime]])
        #expect(!configuration.shouldLoadCurrentEntitlementsFromStoreKit())
        #expect(loggedMessages == ["Loaded"])
    }
}
