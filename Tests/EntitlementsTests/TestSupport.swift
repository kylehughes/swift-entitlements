//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import AsyncResult
import Entitlements
import StoreKit

enum TestProductIdentifier: String, CaseIterable, StoreProductIdentifier {
    case lifetime = "com.example.entitlements.lifetime"
    case monthly = "com.example.entitlements.monthly"
    case yearly = "com.example.entitlements.yearly"

    init?(transaction: Transaction) {
        self.init(rawValue: transaction.productID)
    }

    static var allIDs: Set<String> {
        Set(allCases.map(\.id))
    }

    var id: String {
        rawValue
    }
}

enum TestEntitlement: String, StoreEntitlement {
    case lifetime
    case pro

    init?(transaction: Transaction) {
        switch TestProductIdentifier(transaction: transaction) {
        case .some(.lifetime):
            self = .lifetime
        case .some(.monthly), .some(.yearly):
            self = .pro
        case .none:
            return nil
        }
    }

    var id: Self {
        self
    }

    var idealProductIdentifier: TestProductIdentifier {
        switch self {
        case .lifetime: .lifetime
        case .pro: .yearly
        }
    }

    var title: String {
        switch self {
        case .lifetime: "Lifetime"
        case .pro: "Pro"
        }
    }
}

enum TestFeature: EntitledFeature {
    typealias AlternativeCondition = Bool
    typealias Entitlement = TestEntitlement

    case export
    case sync

    var entitlements: Set<TestEntitlement> {
        switch self {
        case .export: [.pro, .lifetime]
        case .sync: [.pro]
        }
    }

    var idealEntitlement: TestEntitlement {
        switch self {
        case .export: .lifetime
        case .sync: .pro
        }
    }

    func isAlternativelyEntitled(basedOn alternativeCondition: Bool) -> Bool {
        alternativeCondition
    }
}

enum StoreOnlyFeature: EntitledFeature {
    typealias AlternativeCondition = Never
    typealias Entitlement = TestEntitlement

    case archive

    var entitlements: Set<TestEntitlement> {
        [.lifetime]
    }

    var idealEntitlement: TestEntitlement {
        .lifetime
    }
}

@MainActor
final class EntitlementStateRecorder {
    private(set) var values: [EntitlementAuthority<TestEntitlement>.EntitlementState] = []

    func append(_ value: EntitlementAuthority<TestEntitlement>.EntitlementState) {
        values.append(value)
    }
}

extension EntitlementAuthority<TestEntitlement>.EntitlementState {
    var completedEntitlements: Set<TestEntitlement>? {
        switch self {
        case let .completed(.success(entitlements)): entitlements
        case .completed(.failure), .inProgress: nil
        }
    }
}

@MainActor
func makeConfiguration(
    cachedEntitlements: EntitlementAuthority<TestEntitlement>.EntitlementState = .completed(.success([])),
    recorder: EntitlementStateRecorder = EntitlementStateRecorder(),
    shouldLoadCurrentEntitlementsFromStoreKit: @escaping @MainActor () -> Bool = { true },
    logDebug: @escaping @MainActor (String) -> Void = { _ in }
) -> EntitlementAuthority<TestEntitlement>.Configuration {
    .init(
        loadCachedEntitlements: { cachedEntitlements },
        storeCachedEntitlements: { recorder.append($0) },
        shouldLoadCurrentEntitlementsFromStoreKit: shouldLoadCurrentEntitlementsFromStoreKit,
        logDebug: logDebug
    )
}
