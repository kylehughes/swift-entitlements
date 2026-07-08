//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import AsyncResult
import StoreKit

/// Loads StoreKit products, observes transactions, and exposes the active entitlement set.
///
/// `EntitlementAuthority` is the runtime access point for entitlement-backed features. Apps create one authority for
/// their `StoreEntitlement` type, place it in the SwiftUI environment when needed, and start it during app launch or
/// another appropriate lifecycle boundary.
@MainActor
@Observable
public final class EntitlementAuthority<Entitlement> where Entitlement: StoreEntitlement {
    /// The configuration type used by this authority.
    public typealias Configuration = EntitlementAuthorityConfiguration<Entitlement>

    /// The loading state for the active entitlement set.
    public typealias EntitlementState = Configuration.EntitlementState

    private let configuration: Configuration

    /// The currently known entitlement state.
    ///
    /// This value starts with the app's cached state and updates as StoreKit transactions are resolved.
    public private(set) var entitlements: EntitlementState {
        didSet { configuration.storeCachedEntitlements(entitlements) }
    }

    /// Whether the authority is observing StoreKit transaction updates.
    public private(set) var isStarted = false

    /// The currently loaded StoreKit products.
    ///
    /// Product lookup returns `nil` while this value is in progress or failed.
    public private(set) var products: AsyncResult<[Product], any Swift.Error>

    @ObservationIgnored
    private var entitlementRefreshGeneration = 0

    @ObservationIgnored
    private var observationTask: Task<Void, Never>?

    /// Creates an authority with app-specific persistence, logging, and StoreKit policy.
    ///
    /// - Parameter configuration: The configuration to use for persistence, logging, and StoreKit behavior.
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

    @MainActor
    deinit {
        observationTask?.cancel()
    }

    /// Returns whether the entitlement is not active.
    ///
    /// - Parameter entitlement: The entitlement to evaluate.
    @inlinable
    public func doesNotHave(_ entitlement: Entitlement) -> Bool {
        !has(entitlement)
    }

    /// Returns whether none of the supplied entitlements are active.
    ///
    /// - Parameter entitlements: The entitlements to evaluate.
    @inlinable
    public func doesNotHave(anyOf entitlements: Set<Entitlement>) -> Bool {
        !has(anyOf: entitlements)
    }

    /// Returns whether the entitlement is active.
    ///
    /// A failed or in-progress entitlement state is treated as not entitled.
    ///
    /// - Parameter entitlement: The entitlement to evaluate.
    public func has(_ entitlement: Entitlement) -> Bool {
        activeEntitlements.contains(entitlement)
    }

    /// Returns whether at least one of the supplied entitlements is active.
    ///
    /// A failed or in-progress entitlement state is treated as not entitled.
    ///
    /// - Parameter entitlements: The entitlements to evaluate.
    public func has(anyOf entitlements: Set<Entitlement>) -> Bool {
        !activeEntitlements.isDisjoint(with: entitlements)
    }

    /// Returns whether the feature is available through its StoreKit entitlements.
    ///
    /// Evaluation uses only StoreKit-backed entitlements. Use the feature's alternative-condition API when access also
    /// comes from app-specific state.
    ///
    /// - Parameter feature: The feature to evaluate.
    @inlinable
    public func isEntitled(to feature: some EntitlementFeature<Entitlement>) -> Bool {
        has(anyOf: feature.entitlementRequirement.entitlements)
    }

    /// Returns whether the feature is available through StoreKit entitlements or the alternative condition.
    ///
    /// - Parameter feature: The feature to evaluate.
    /// - Parameter alternativeCondition: The app-defined condition to evaluate when StoreKit entitlements are absent.
    @inlinable
    public func isEntitled<Feature>(
        to feature: Feature,
        given alternativeCondition: Feature.AlternativeCondition
    ) -> Bool where Feature: EntitlementFeature<Entitlement> {
        isEntitled(to: feature) || feature.isAlternativelyEntitled(basedOn: alternativeCondition)
    }

    /// Returns whether the feature is unavailable through its StoreKit entitlements.
    ///
    /// - Parameter feature: The feature to evaluate.
    @inlinable
    public func isNotEntitled(to feature: some EntitlementFeature<Entitlement>) -> Bool {
        !isEntitled(to: feature)
    }

    /// Returns whether the feature is unavailable through both StoreKit entitlements and the alternative condition.
    ///
    /// - Parameter feature: The feature to evaluate.
    /// - Parameter alternativeCondition: The app-defined condition to evaluate when StoreKit entitlements are absent.
    @inlinable
    public func isNotEntitled<Feature>(
        to feature: Feature,
        given alternativeCondition: Feature.AlternativeCondition
    ) -> Bool where Feature: EntitlementFeature<Entitlement> {
        !isEntitled(to: feature, given: alternativeCondition)
    }

    /// Runs the update immediately and again when the authority state read by the update changes.
    ///
    /// Retain the returned observation for as long as updates should be delivered. Call `cancel()` when the observer
    /// should stop receiving changes.
    ///
    /// - Parameter update: The update to run from observable authority state.
    /// - Returns: A cancellable observation token.
    public func observeState(
        _ update: @escaping EntitlementAuthorityObservation<Entitlement>.Update
    ) -> EntitlementAuthorityObservation<Entitlement> {
        EntitlementAuthorityObservation(entitlementAuthority: self, update: update)
    }

    /// Applies a StoreKit purchase result to the current entitlement state when the purchase completes successfully.
    ///
    /// A successful purchase also reconciles against the App Store's current entitlements, so a tier change (such as
    /// an upgrade or downgrade) prunes any entitlement the new purchase supersedes. Reconciliation respects the
    /// configuration's `shouldLoadCurrentEntitlementsFromStoreKit` policy. Pending and cancelled purchases do not
    /// change entitlement state.
    ///
    /// - Parameter purchaseResult: The purchase result returned by StoreKit.
    public func process(_ purchaseResult: Product.PurchaseResult) async {
        switch purchaseResult {
        case .pending: break
        case let .success(result):
            resolve(result)
            await refreshEntitlements()
        case .userCancelled: break
        @unknown default: break
        }
    }

    /// Returns the loaded StoreKit product for the entitlement's preferred product identifier.
    ///
    /// - Parameter entitlement: The entitlement to get a loaded StoreKit product for.
    @inlinable
    public func product(for entitlement: Entitlement) -> Product? {
        product(for: entitlement.preferredProductIdentifier)
    }

    /// Returns the loaded StoreKit product for the feature's preferred entitlement.
    ///
    /// - Parameter feature: The feature to get a loaded StoreKit product for.
    @inlinable
    public func product(for feature: some EntitlementFeature<Entitlement>) -> Product? {
        product(for: feature.entitlementRequirement.preferredEntitlement)
    }

    /// Returns the loaded StoreKit product for the product identifier.
    ///
    /// Returns `nil` if products are still loading, product loading failed, or the identifier is not among the loaded
    /// products.
    ///
    /// - Parameter productIdentifier: The product identifier to match.
    public func product(for productIdentifier: Entitlement.ProductIdentifier) -> Product? {
        guard case let .completed(.success(products)) = products else {
            return nil
        }
        return products.first { $0.id == productIdentifier.id }
    }

    /// Reloads current StoreKit entitlements.
    public func refreshEntitlements() async {
        guard configuration.shouldLoadCurrentEntitlementsFromStoreKit() else {
            configuration.logDebug("Skipped loading entitlements from StoreKit.")
            return
        }

        configuration.logDebug("Loading and resolving current entitlements...")

        // Reconciliation passes suspend at every iteration, so a stale pass finishing after a newer one started must
        // not settle over the newer pass's result.
        entitlementRefreshGeneration += 1
        let generation = entitlementRefreshGeneration

        var granted: Set<Entitlement> = []
        var unverified: Set<Entitlement> = []

        // The loop below reuses the streaming resolver, so grants apply incrementally before the settle at the end of
        // the pass; that is deliberate, so entitlements unlock as soon as they resolve during launch. A stale pass's
        // mutations are additive-only and safe because `Transaction.currentEntitlements` only emits active
        // entitlements, so removals are effectively unreachable in this path.
        for await result in Transaction.currentEntitlements {
            guard generation == entitlementRefreshGeneration, !Task.isCancelled else {
                configuration.logDebug("Stopped a superseded entitlement refresh.")
                return
            }

            switch result {
            case let .unverified(transaction, error):
                let entitlement = Entitlement(transaction: transaction)
                resolveUnverified(error: error)
                if let entitlement {
                    unverified.insert(entitlement)
                }
            case let .verified(transaction):
                if let entitlement = resolve(transaction, mappedTo: Entitlement(transaction: transaction)) {
                    granted.insert(entitlement)
                }
            }
        }

        guard !Task.isCancelled else {
            configuration.logDebug("Skipped settling entitlements because loading was cancelled.")
            return
        }

        guard generation == entitlementRefreshGeneration else {
            configuration.logDebug("Skipped settling entitlements because a newer refresh started.")
            return
        }

        settleCurrentEntitlements(granting: granted, preserving: unverified)

        configuration.logDebug("Finished loading and resolving current entitlements.")
    }

    /// Reloads StoreKit products for this authority's product identifiers.
    ///
    /// A failed refresh does not overwrite products already loaded during this session; the previously loaded
    /// products remain available so in-progress purchases are not interrupted by a transient network failure.
    public func refreshProducts() async {
        configuration.logDebug("Loading products...")
        do {
            let loadedProducts = try await Product.products(for: Entitlement.ProductIdentifier.allIDs)
            configuration.logDebug("Finished loading \(loadedProducts.count) product(s).")
            products = .completed(.success(loadedProducts))
        } catch {
            guard !Task.isCancelled else {
                configuration.logDebug("Skipped applying a cancelled product load.")
                return
            }

            guard case .completed(.success) = products else {
                configuration.logDebug("Failed to load products: \(error)")
                products = .completed(.failure(error))
                return
            }

            // A transient refresh failure must not break purchases for products already loaded this session.
            configuration.logDebug("Failed to refresh products, keeping previously loaded products: \(error)")
        }
    }

    /// Asks the App Store to sync purchases, then reloads current StoreKit entitlements.
    ///
    /// Use this for explicit restore-purchases UI.
    ///
    /// - Throws: A StoreKit sync error.
    public func restorePurchases() async throws {
        try await syncPurchases()
    }

    /// Starts product loading and transaction observation.
    ///
    /// Call from an app lifecycle task. The authority remains usable before `start()` completes, but its product and
    /// entitlement state may still be in progress. Observation of transaction updates begins before products and
    /// entitlements refresh, so purchases completing during startup are not missed. Calling `start()` while already
    /// started has no effect; use `refreshProducts()` or `refreshEntitlements()` to reload state instead.
    public func start() async {
        guard !isStarted else {
            return
        }

        isStarted = true
        observeTransactionUpdates()

        await withTaskGroup(of: Void.self) {
            $0.addTask {
                [self] in await refreshProducts()
            }
            $0.addTask {
                [self] in
                // StoreKit does not surface transactions deleted during development through Xcode. In that case, a
                // cached entitlement tied to a deleted transaction may remain until the cache is reset.
                await refreshEntitlements()
            }
        }
    }

    /// Stops observing StoreKit transaction updates.
    public func stop() {
        observationTask?.cancel()
        observationTask = nil
        isStarted = false
    }

    /// Asks the App Store to sync purchases, then reloads current StoreKit entitlements.
    ///
    /// - Throws: A StoreKit sync error.
    public func syncPurchases() async throws {
        configuration.logDebug("Syncing purchases with the App Store...")
        try await configuration.syncPurchasesWithAppStore()
        await refreshEntitlements()
        configuration.logDebug("Finished syncing purchases with the App Store.")
    }

    /// Resolves a transaction that already carries its mapped entitlement, updating entitlement state and finishing
    /// the transaction.
    ///
    /// Transactions that do not map to the app's entitlement type are skipped and left unfinished, since they may
    /// belong to a product domain the app handles outside this authority (such as consumables); finishing them here
    /// would permanently consume them. Consumable transactions never grant entitlements and are also left unfinished
    /// so the app's own consumable delivery code can still receive and finish them; entitlements represent durable
    /// access backed by transactions that appear in the App Store's current entitlements (auto-renewable
    /// subscriptions, non-consumables, and non-renewing subscriptions). A transaction superseded by an upgrade is
    /// finished but never changes entitlement state, since the replacement transaction is authoritative and a
    /// superseded transaction is typically also expired. Revoked and expired transactions remove the mapped
    /// entitlement from the active set. Every other transaction is currently valid and grants the mapped entitlement.
    ///
    /// This is the entry point exercised directly by tests, since `EntitlementTransaction` conformances other than
    /// `StoreKit.Transaction` cannot be mapped through `StoreEntitlement.init?(transaction:)`.
    ///
    /// - Parameter transaction: The transaction to resolve.
    /// - Parameter entitlement: The entitlement the transaction's product maps to, or `nil` when the product is
    ///   unknown to the app's entitlement type.
    /// - Returns: The entitlement that was granted, or `nil` when the transaction did not grant access.
    @discardableResult
    package func resolve(
        _ transaction: some EntitlementTransaction,
        mappedTo entitlement: Entitlement?
    ) -> Entitlement? {
        guard let entitlement else {
            configuration.logDebug("Skipped a transaction that does not map to an entitlement.")
            return nil
        }

        guard transaction.productType != .consumable else {
            configuration.logDebug("Skipped a consumable transaction; consumables cannot grant entitlements.")
            return nil
        }

        // StoreKit redelivers unfinished transactions on every launch, so finishing without awaiting completion is
        // safe even if entitlement state updates happen first.
        defer {
            Task {
                await transaction.finish()
            }
        }

        guard !transaction.isUpgraded else {
            return nil
        }

        guard transaction.revocationDate == nil else {
            removeEntitlement(entitlement)
            return nil
        }

        if let expirationDate = transaction.expirationDate, expirationDate <= .now {
            removeEntitlement(entitlement)
            return nil
        }

        addEntitlement(entitlement)
        return entitlement
    }

    /// Resolves an unverified transaction.
    ///
    /// Unverified transactions never grant access, and never revoke it either. Verification failures include
    /// environmental cases, such as a device restored from a backup or a corrupted receipt, that do not indicate the
    /// user lost the purchase. Apps that need stricter fraud handling own that policy outside this authority.
    ///
    /// - Parameter error: The verification failure StoreKit reported for the transaction.
    package func resolveUnverified(error: any Swift.Error) {
        configuration.logDebug("Skipped an unverified transaction: \(error)")
    }

    /// Settles entitlement state after a full current-entitlements pass.
    ///
    /// The granted set becomes the entitlement state wholesale, so stale cached entitlements and superseded
    /// subscription tiers are pruned. Entitlements that were previously held and whose transactions could not be
    /// verified during this pass are preserved rather than pruned, so a transient verification failure never revokes
    /// paid access. An empty pass settles to no entitlements.
    ///
    /// - Parameter granted: The entitlements resolved from every verified transaction in the pass.
    /// - Parameter unverified: The entitlements mapped from transactions that failed verification during the pass.
    package func settleCurrentEntitlements(granting granted: Set<Entitlement>, preserving unverified: Set<Entitlement>) {
        var settled = granted

        settled.formUnion(activeEntitlements.intersection(unverified))

        updateEntitlements(to: .completed(.success(settled)))
    }

    private var activeEntitlements: Set<Entitlement> {
        guard case let .completed(.success(entitlements)) = entitlements else {
            return []
        }
        return entitlements
    }

    private func addEntitlement(_ entitlement: Entitlement) {
        switch entitlements {
        case .completed(.success(var existing)):
            existing.insert(entitlement)
            updateEntitlements(to: .completed(.success(existing)))
        case .completed(.failure), .inProgress:
            updateEntitlements(to: .completed(.success([entitlement])))
        }
    }

    private func hasSameSuccessfulEntitlements(as entitlements: EntitlementState) -> Bool {
        switch (self.entitlements, entitlements) {
        case let (.completed(.success(current)), .completed(.success(updated))): current == updated
        default: false
        }
    }

    private func observeTransactionUpdates() {
        observationTask?.cancel()
        configuration.logDebug("Observing transaction updates...")
        observationTask = Task(priority: .background) {
            [weak self] in
            for await transaction in Transaction.updates {
                guard !Task.isCancelled else {
                    return
                }
                guard let self else {
                    return
                }
                resolve(transaction)
                await refreshEntitlements()
            }
        }
    }

    private func removeEntitlement(_ entitlement: Entitlement) {
        guard case .completed(.success(var existing)) = entitlements else {
            return
        }

        existing.remove(entitlement)
        updateEntitlements(to: .completed(.success(existing)))
    }

    private func resolve(_ transaction: Transaction) {
        resolve(transaction, mappedTo: Entitlement(transaction: transaction))
    }

    private func resolve(_ verificationResult: VerificationResult<Transaction>) {
        switch verificationResult {
        case let .unverified(_, error):
            resolveUnverified(error: error)
        case let .verified(transaction):
            resolve(transaction)
        }
    }

    private func updateEntitlements(to entitlements: EntitlementState) {
        guard !hasSameSuccessfulEntitlements(as: entitlements) else {
            return
        }
        self.entitlements = entitlements
    }
}

#if DEBUG

extension EntitlementAuthority {
    /// Creates a debug authority with no active entitlements.
    ///
    /// - Parameter configuration: The app-specific configuration to keep on the authority.
    public static func locked(configuration: Configuration) -> EntitlementAuthority {
        EntitlementAuthority(
            entitlements: .completed(.success([])),
            products: .completed(.success([])),
            configuration: configuration
        )
    }

    /// Creates a debug authority with the supplied entitlements active.
    ///
    /// - Parameter entitlements: The entitlements to make active.
    /// - Parameter configuration: The app-specific configuration to keep on the authority.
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
