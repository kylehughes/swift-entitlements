//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

@testable import Entitlements
import Testing

@MainActor
@Suite("Entitlement Authority Configuration")
struct EntitlementAuthorityConfigurationTests {
    @Test("Cached configuration maps optional entitlement storage to authority state")
    func cachedConfigurationMapsOptionalStorageToAuthorityState() async throws {
        let cachedEntitlements: Set<TestEntitlement>? = [.pro]
        var didSyncPurchases = false
        var loggedMessages: [String] = []
        var storedEntitlements: [Set<TestEntitlement>?] = []

        let configuration = EntitlementAuthority<TestEntitlement>.Configuration.cached(
            loadEntitlements: { cachedEntitlements },
            storeEntitlements: { storedEntitlements.append($0) },
            shouldLoadCurrentEntitlementsFromStoreKit: { false },
            logDebug: { loggedMessages.append($0) },
            syncPurchasesWithAppStore: { didSyncPurchases = true }
        )

        #expect(configuration.loadCachedEntitlements().completedEntitlements == [.pro])
        #expect(!configuration.shouldLoadCurrentEntitlementsFromStoreKit())

        configuration.storeCachedEntitlements(.completed(.success([.lifetime])))
        configuration.storeCachedEntitlements(.inProgress)
        configuration.storeCachedEntitlements(.completed(.failure(TestFailure())))
        try await configuration.syncPurchasesWithAppStore()

        let emptyConfiguration = EntitlementAuthority<TestEntitlement>.Configuration.cached(
            loadEntitlements: { nil },
            storeEntitlements: { _ in },
            logDebug: { loggedMessages.append($0) }
        )

        switch emptyConfiguration.loadCachedEntitlements() {
        case .inProgress:
            break
        case .completed:
            Issue.record("Missing cached entitlements should return an in-progress state.")
        }

        #expect(didSyncPurchases)
        #expect(storedEntitlements == [[.lifetime], nil, nil])
        #expect(loggedMessages.count == 5)
        #expect(loggedMessages[0].hasPrefix("Loaded cached entitlements:"))
        #expect(loggedMessages[1].hasPrefix("Stored cached entitlements:"))
        #expect(loggedMessages[2] == "Cleared cached entitlements because entitlement loading reset.")
        #expect(loggedMessages[3] == "Cleared cached entitlements because entitlement loading failed.")
        #expect(loggedMessages[4] == "No cached entitlements found.")
    }

    @Test("Configuration delegates persistence, StoreKit policy, App Store sync, and logging to app closures")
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

    @Test("Configuration defaults enable StoreKit loading and silence debug logging")
    func configurationDefaultsEnableStoreKitLoadingAndSilenceLogging() async {
        let recorder = EntitlementStateRecorder()
        let configuration = EntitlementAuthority<TestEntitlement>.Configuration(
            loadCachedEntitlements: { .completed(.success([.pro])) },
            storeCachedEntitlements: { recorder.append($0) }
        )

        #expect(configuration.shouldLoadCurrentEntitlementsFromStoreKit())
        configuration.logDebug("Ignored by default logger")

        let authority = EntitlementAuthority(configuration: configuration)
        #expect(authority.has(.pro))

        await authority.processTransactionEvent(
            .verified(TransactionFixture(productID: TestProductIdentifier.lifetime.id), mappedTo: .lifetime),
            refreshingWith: transactionResults([
                .verified(TransactionFixture(productID: TestProductIdentifier.lifetime.id), mappedTo: .lifetime),
            ])
        )

        #expect(authority.entitlements.completedEntitlements == [.lifetime])
        #expect(authority.hasPurchased(.lifetime))
        #expect(recorder.values.map(\.completedEntitlements) == [[.pro, .lifetime], [.lifetime]])
    }

    @Test("Cached configuration defaults enable StoreKit loading and silence debug logging")
    func cachedConfigurationDefaultsEnableStoreKitLoadingAndSilenceLogging() async {
        var storedEntitlements: [Set<TestEntitlement>?] = []
        let configuration = EntitlementAuthority<TestEntitlement>.Configuration.cached(
            loadEntitlements: { [.pro] },
            storeEntitlements: { storedEntitlements.append($0) }
        )

        #expect(configuration.shouldLoadCurrentEntitlementsFromStoreKit())
        configuration.logDebug("Ignored by default cached logger")

        let authority = EntitlementAuthority(configuration: configuration)
        #expect(authority.has(.pro))

        await authority.processTransactionEvent(
            .verified(TransactionFixture(productID: TestProductIdentifier.lifetime.id), mappedTo: .lifetime),
            refreshingWith: transactionResults([
                .verified(TransactionFixture(productID: TestProductIdentifier.lifetime.id), mappedTo: .lifetime),
            ])
        )

        #expect(authority.entitlements.completedEntitlements == [.lifetime])
        #expect(storedEntitlements == [[.pro, .lifetime], [.lifetime]])
    }
}
