//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import AsyncResult
import StoreKit

/// Loads StoreKit products, observes transactions, and exposes the active entitlement set.
@MainActor
@Observable
public final class EntitlementAuthority<Entitlement> where Entitlement: StoreEntitlement {
    public typealias Configuration = EntitlementAuthorityConfiguration<Entitlement>
    public typealias EntitlementState = Configuration.EntitlementState

    /// The currently known entitlement state.
    public private(set) var entitlements: EntitlementState {
        didSet { configuration.storeCachedEntitlements(entitlements) }
    }

    /// The currently loaded StoreKit products.
    public private(set) var products: AsyncResult<[Product], any Swift.Error>

    private let configuration: Configuration
    private var observationTask: Task<Void, Never>?

    /// Creates an authority with app-specific persistence and logging.
    /// - Parameter configuration: The configuration used for persistence, logging, and StoreKit behavior.
    public init(configuration: Configuration) {
        self.configuration = configuration
        products = .inProgress
        entitlements = configuration.loadCachedEntitlements()
    }

    fileprivate init(
        entitlements: EntitlementState,
        products: AsyncResult<[Product], any Swift.Error>,
        configuration: Configuration
    ) {
        self.configuration = configuration
        self.entitlements = entitlements
        self.products = products
    }

    @inlinable
    public func doesNotHave(_ entitlement: Entitlement) -> Bool {
        !has(entitlement)
    }

    @inlinable
    public func doesNotHave(anyOf entitlements: Set<Entitlement>) -> Bool {
        !has(anyOf: entitlements)
    }

    public func has(_ entitlement: Entitlement) -> Bool {
        _$observationRegistrar.access(self, keyPath: \.entitlements)
        switch entitlements {
        case let .completed(result):
            switch result {
            case .failure: return false
            case let .success(entitlements): return entitlements.contains(entitlement)
            }
        case .inProgress: return false
        }
    }

    public func has(anyOf entitlements: Set<Entitlement>) -> Bool {
        _$observationRegistrar.access(self, keyPath: \.entitlements)
        switch self.entitlements {
        case let .completed(result):
            switch result {
            case .failure: return false
            case let .success(existing): return !existing.isDisjoint(with: entitlements)
            }
        case .inProgress: return false
        }
    }

    @inlinable
    public func isEntitled(to feature: some EntitledFeature<Entitlement>) -> Bool {
        has(anyOf: feature.entitlements)
    }

    @inlinable
    public func isNotEntitled(to feature: some EntitledFeature<Entitlement>) -> Bool {
        !isEntitled(to: feature)
    }

    public func process(_ purchaseResult: Product.PurchaseResult) {
        switch purchaseResult {
        case .pending: break
        case let .success(result): resolve(result)
        case .userCancelled: break
        @unknown default: break
        }
    }

    @inlinable
    public func product(for entitlement: Entitlement) -> Product? {
        product(for: entitlement.idealProductIdentifier)
    }

    @inlinable
    public func product(for feature: some EntitledFeature<Entitlement>) -> Product? {
        product(for: feature.idealEntitlement)
    }

    public func product(for productIdentifier: Entitlement.ProductIdentifier) -> Product? {
        switch products {
        case let .completed(result):
            switch result {
            case .failure: nil
            case let .success(products):
                switch products.first(where: { $0.id == productIdentifier.id }) {
                case .none: nil
                case let .some(product): product
                }
            }
        case .inProgress: nil
        }
    }

    public func start() async {
        await withTaskGroup(of: Void.self) {
            $0.addTask {
                [self] in await loadProducts()
            }
            $0.addTask {
                [self] in
                // StoreKit does not surface transactions deleted during development through Xcode. In that case, a
                // cached entitlement tied to a deleted transaction may remain until the cache is reset.
                await resolveCurrentEntitlements()
                await observeTransactionUpdates()
            }
        }
    }

    private func addEntitlement(basedOn transaction: Transaction) {
        defer {
            Task {
                await transaction.finish()
            }
        }
        switch entitlements {
        case let .completed(result):
            switch result {
            case .failure:
                let entitlements: EntitlementState =
                    switch Entitlement(transaction: transaction) {
                    case .none: .completed(.failure(Error.unknownTransactionProduct))
                    case let .some(entitlement): .completed(.success([entitlement]))
                    }
                updateEntitlements(to: entitlements)
            case var .success(existing):
                switch Entitlement(transaction: transaction) {
                case .none: break
                case let .some(entitlement):
                    existing.insert(entitlement)
                    updateEntitlements(to: .completed(.success(existing)))
                }
            }
        case .inProgress:
            let entitlements: EntitlementState =
                switch Entitlement(transaction: transaction) {
                case .none: .completed(.failure(Error.unknownTransactionProduct))
                case let .some(entitlement): .completed(.success([entitlement]))
                }
            updateEntitlements(to: entitlements)
        }
    }

    private func hasSameSuccessfulEntitlements(as entitlements: EntitlementState) -> Bool {
        switch (self.entitlements, entitlements) {
        case let (.completed(.success(current)), .completed(.success(updated))): current == updated
        default: false
        }
    }

    private func loadProducts() async {
        configuration.logDebug("Loading products...")
        do {
            let products = try await Product.products(for: Entitlement.ProductIdentifier.allIDs)
            configuration.logDebug("Finished loading \(products.count) product(s).")
            self.products = .completed(.success(products))
        } catch {
            configuration.logDebug("Failed to load products: \(error)")
            products = .completed(.failure(error))
        }
    }

    private func logDebug(_ message: String) {
        configuration.logDebug(message)
    }

    private func observeTransactionUpdates() {
        observationTask?.cancel()
        observationTask = Task(priority: .background) {
            [weak self] in
            self?.logDebug("Observing transaction updates...")
            for await transaction in Transaction.updates {
                guard !Task.isCancelled else {
                    return
                }
                guard let self else {
                    return
                }
                self.resolve(transaction)
            }
        }
    }

    private func removeEntitlement(basedOn transaction: Transaction) {
        defer {
            Task {
                await transaction.finish()
            }
        }
        switch entitlements {
        case let .completed(result):
            switch result {
            case .failure: updateEntitlements(to: .completed(.success([])))
            case var .success(existing):
                switch Entitlement(transaction: transaction) {
                case .none: break
                case let .some(entitlement):
                    existing.remove(entitlement)
                    updateEntitlements(to: .completed(.success(existing)))
                }
            }
        case .inProgress:
            let entitlements: EntitlementState =
                switch Entitlement(transaction: transaction) {
                case .none: .completed(.failure(Error.unknownTransactionProduct))
                case .some: .completed(.success([]))
                }
            updateEntitlements(to: entitlements)
        }
    }

    private func resolve(_ verificationResult: VerificationResult<Transaction>) {
        switch verificationResult {
        case let .unverified(transaction, error):
            switch entitlements {
            case let .completed(result):
                switch result {
                case .failure: updateEntitlements(to: .completed(.failure(error)))
                case var .success(existing):
                    switch Entitlement(transaction: transaction) {
                    case .none: break
                    case let .some(entitlement):
                        existing.remove(entitlement)
                        updateEntitlements(to: .completed(.success(existing)))
                    }
                }
            case .inProgress: updateEntitlements(to: .completed(.failure(error)))
            }
        case let .verified(transaction): resolve(transaction)
        }
    }

    private func resolve(_ transaction: Transaction) {
        switch transaction.revocationDate {
        case .none: addEntitlement(basedOn: transaction)
        case .some: removeEntitlement(basedOn: transaction)
        }
    }

    private func resolveCurrentEntitlements() async {
        guard configuration.shouldLoadCurrentEntitlementsFromStoreKit() else {
            configuration.logDebug("Skipped loading entitlements from StoreKit.")
            return
        }

        configuration.logDebug("Loading and resolving current entitlements...")

        var doesNotHaveAnyEntitlements = true

        for await result in Transaction.currentEntitlements {
            doesNotHaveAnyEntitlements = false
            resolve(result)
        }

        if doesNotHaveAnyEntitlements {
            updateEntitlements(to: .completed(.success([])))
        }

        configuration.logDebug("Finished loading and resolving current entitlements.")
    }

    private func updateEntitlements(to entitlements: EntitlementState) {
        guard !hasSameSuccessfulEntitlements(as: entitlements) else {
            return
        }
        self.entitlements = entitlements
    }
}

extension EntitlementAuthority {
    public enum Error: Swift.Error {
        case unknownTransactionProduct
    }
}

#if DEBUG

extension EntitlementAuthority {
    /// Creates a debug authority with no active entitlements.
    /// - Parameter configuration: The app-specific configuration to retain on the authority.
    public static func locked(configuration: Configuration) -> EntitlementAuthority {
        EntitlementAuthority(
            entitlements: .completed(.success([])),
            products: .completed(.success([])),
            configuration: configuration
        )
    }

    /// Creates a debug authority with the supplied entitlements active.
    /// - Parameters:
    ///   - entitlements: The entitlements that should be active.
    ///   - configuration: The app-specific configuration to retain on the authority.
    public static func unlocked(
        with entitlements: Set<Entitlement>,
        configuration: Configuration
    ) -> EntitlementAuthority {
        EntitlementAuthority(
            entitlements: .completed(.success(entitlements)),
            products: .completed(.success([])),
            configuration: configuration
        )
    }
}

#endif
