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

    @ObservationIgnored
    private var opaqueEntitlements: Set<Entitlement>

    @ObservationIgnored
    private var productSupports: [PurchaseKey: ProductState] = [:]

    private var purchasedProductIDs: Set<String> = []

    /// Creates an authority with app-specific persistence, logging, and StoreKit policy.
    ///
    /// - Parameter configuration: The configuration to use for persistence, logging, and StoreKit behavior.
    public convenience init(configuration: Configuration) {
        self.init(
            entitlements: configuration.loadCachedEntitlements(),
            products: .inProgress,
            configuration: configuration
        )
    }

    fileprivate init(
        entitlements: EntitlementState,
        products: AsyncResult<[Product], any Swift.Error>,
        configuration: Configuration
    ) {
        self.configuration = configuration
        self.entitlements = entitlements
        self.products = products
        if case let .completed(.success(cached)) = entitlements {
            opaqueEntitlements = cached
        } else {
            opaqueEntitlements = []
        }
    }

    @MainActor
    deinit {
        observationTask?.cancel()
    }

    /// Returns whether the entitlement is inactive.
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

    /// Returns whether the person's own current purchase of the product grants access.
    ///
    /// Use this to tell apart products that grant the same entitlement, such as a subscription and a lifetime purchase.
    /// A revoked, expired, or superseded purchase is not current. A purchase shared by a family member through Family
    /// Sharing grants its entitlement but is not the person's own, so it is not reported. Access restored from the app's cache is attributed to
    /// no product until the authority reconciles with StoreKit, and debug authorities report no purchases.
    ///
    /// - Parameter productIdentifier: The product to evaluate.
    public func hasPurchased(_ productIdentifier: Entitlement.ProductIdentifier) -> Bool {
        purchasedProductIDs.contains(productIdentifier.id)
    }

    /// Returns whether the feature is available through its StoreKit entitlements.
    ///
    /// Evaluation uses only StoreKit-backed entitlements. Use `isEntitled(to:given:)` when access also comes from
    /// app-specific state.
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
    /// Retain the returned observation for as long as updates should run. Call `cancel()` when the observer should
    /// stop receiving changes.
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
            await processTransactionEvent(
                EntitlementTransactionResult(result),
                refreshingWith: Transaction.currentEntitlements.map { EntitlementTransactionResult<Entitlement>($0) }
            )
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

    /// Reloads current StoreKit entitlements and publishes a completed pass atomically.
    ///
    /// A cancelled or superseded pass leaves entitlement state and cached access unchanged. Subscriptions in billing
    /// grace remain entitled when StoreKit includes them among current entitlements.
    public func refreshEntitlements() async {
        entitlementRefreshGeneration += 1
        guard configuration.shouldLoadCurrentEntitlementsFromStoreKit() else {
            configuration.logDebug("Skipped loading entitlements from StoreKit.")
            return
        }
        await processCurrentEntitlements(Transaction.currentEntitlements.map { EntitlementTransactionResult<Entitlement>($0) })
    }

    /// Reloads StoreKit products for this authority's product identifiers.
    ///
    /// A failed refresh does not overwrite products already loaded during this session; previously loaded products
    /// remain available so a transient network failure does not interrupt in-progress purchases.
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
    /// entitlement state may still be in progress. Startup schedules transaction observation and refreshes products
    /// and current entitlements. Calling `start()` while already started has no effect; use `refreshProducts()` or
    /// `refreshEntitlements()` to reload state instead.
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

    /// Processes a mapped current-entitlements sequence without publishing partial results.
    ///
    /// Only a complete, uncancelled, current pass replaces product support and opaque cached access. Verified
    /// auto-renewable members remain eligible during billing grace despite their ordinary expiration dates.
    ///
    /// - Parameter transactions: The mapped verification results from one current-entitlements pass.
    /// - Returns: The finishing tasks scheduled after a successful commit, or none if the pass was discarded.
    @discardableResult
    package func processCurrentEntitlements<Transactions>(
        _ transactions: Transactions
    ) async -> [Task<Void, Never>] where Transactions: AsyncSequence & Sendable,
        Transactions.Element == EntitlementTransactionResult<Entitlement>, Transactions.Failure == Never {
        await processCurrentEntitlements(transactions, retaining: nil)
    }

    /// Processes a current-entitlements pass, keeping a grant that the triggering delivery just applied.
    ///
    /// `Transaction.updates` can deliver a purchase before `Transaction.currentEntitlements` includes it, so a pass
    /// triggered by that delivery may not know about it yet. The delivered grant is recorded into the snapshot, where
    /// it yields to any newer transaction the snapshot holds for the same product.
    private func processCurrentEntitlements<Transactions>(
        _ transactions: Transactions,
        retaining delivered: (transaction: any EntitlementTransaction, entitlement: Entitlement)?
    ) async -> [Task<Void, Never>] where Transactions: AsyncSequence & Sendable,
        Transactions.Element == EntitlementTransactionResult<Entitlement>, Transactions.Failure == Never {
        entitlementRefreshGeneration += 1
        let generation = entitlementRefreshGeneration
        let heldAtStart = activeEntitlements
        var snapshot: [PurchaseKey: ProductState] = [:]
        var unverified: Set<Entitlement> = []
        var transactionsToFinish: [any EntitlementTransaction] = []

        configuration.logDebug("Loading and resolving current entitlements...")
        for await result in transactions {
            guard generation == entitlementRefreshGeneration, !Task.isCancelled else {
                return []
            }
            switch result {
            case let .unverified(entitlement, error):
                logUnverified(error: error)
                if let entitlement {
                    unverified.insert(entitlement)
                }
            case let .verified(transaction, entitlement):
                guard let entitlement, transaction.productType != .consumable else {
                    continue
                }
                transactionsToFinish.append(transaction)
                let granted = resolution(of: transaction, source: .currentEntitlements) == .grant ? entitlement : nil
                record(transaction, granting: granted, in: &snapshot)
            }
        }
        guard generation == entitlementRefreshGeneration, !Task.isCancelled else {
            return []
        }

        if let delivered {
            record(delivered.transaction, granting: delivered.entitlement, in: &snapshot)
        }
        productSupports = snapshot
        opaqueEntitlements = heldAtStart.intersection(unverified)
        publishSupportedEntitlements()
        let finishTasks = transactionsToFinish.map(finish)
        configuration.logDebug("Finished loading and resolving current entitlements.")
        return finishTasks
    }

    /// Handles one purchase or update delivery and samples the app's reconciliation policy once.
    ///
    /// Direct grants publish immediately. Negative evidence retains existing access while an allowed authoritative
    /// pass is pending. Disabled reconciliation permits removal of known product support, but never opaque cache.
    ///
    /// - Parameter result: The mapped verification result delivered by a purchase or transaction update.
    /// - Parameter transactions: The current-entitlements sequence used if reconciliation is allowed.
    /// - Returns: The finishing tasks scheduled for this delivery and any committed reconciliation.
    @discardableResult
    package func processTransactionEvent<Transactions>(
        _ result: EntitlementTransactionResult<Entitlement>,
        refreshingWith transactions: Transactions
    ) async -> [Task<Void, Never>] where Transactions: AsyncSequence & Sendable,
        Transactions.Element == EntitlementTransactionResult<Entitlement>, Transactions.Failure == Never {
        entitlementRefreshGeneration += 1
        let shouldReconcile = configuration.shouldLoadCurrentEntitlementsFromStoreKit()
        var finishTasks: [Task<Void, Never>] = []
        var delivered: (transaction: any EntitlementTransaction, entitlement: Entitlement)?
        switch result {
        case let .verified(transaction, entitlement):
            let (granted, finishTask) = resolveEvent(transaction, mappedTo: entitlement, reconciling: shouldReconcile)
            if let granted {
                delivered = (transaction, granted)
            }
            if let finishTask {
                finishTasks.append(finishTask)
            }
        case let .unverified(_, error):
            logUnverified(error: error)
        }
        if shouldReconcile {
            finishTasks.append(contentsOf: await processCurrentEntitlements(transactions, retaining: delivered))
        } else {
            configuration.logDebug("Skipped loading entitlements from StoreKit.")
        }
        return finishTasks
    }

    /// Resolves verified event evidence without loading StoreKit, for package-level transaction tests.
    ///
    /// Product support is independent of opaque cached access. Past-expiry auto-renewable evidence grants nothing
    /// new and preserves held support because an ordinary expiration date cannot rule out billing grace.
    /// Unknown and consumable transactions remain unfinished; other mapped verified deliveries are finished.
    ///
    /// - Parameter transaction: The verified transaction to handle.
    /// - Parameter entitlement: Its app-defined entitlement, or `nil` for an unknown product.
    /// - Returns: The entitlement directly granted by this delivery, or `nil` if no grant was applied.
    @discardableResult
    package func resolve(
        _ transaction: some EntitlementTransaction,
        mappedTo entitlement: Entitlement?
    ) -> Entitlement? {
        entitlementRefreshGeneration += 1
        return resolveEvent(transaction, mappedTo: entitlement, reconciling: false).0
    }

    /// Handles unverified event evidence without granting or withdrawing access.
    ///
    /// - Parameter error: The verification failure reported for the transaction.
    package func resolveUnverified(error: any Swift.Error) {
        entitlementRefreshGeneration += 1
        logUnverified(error: error)
    }

    private var activeEntitlements: Set<Entitlement> {
        guard case let .completed(.success(entitlements)) = entitlements else {
            return []
        }
        return entitlements
    }

    private func applyEvent(
        _ transaction: any EntitlementTransaction,
        mappedTo entitlement: Entitlement,
        reconciling: Bool
    ) -> Entitlement? {
        guard !transaction.isUpgraded else {
            return nil
        }
        let existing = productSupports[PurchaseKey(transaction)]
        if let existing,
            existing.transactionID != transaction.id,
            existing.purchaseDate > transaction.purchaseDate {
            return nil
        }
        let resolution = resolution(of: transaction, source: .transactionEvent)
        let granted: Entitlement?
        switch resolution {
        case .grant:
            granted = entitlement
        case .preserve:
            granted = existing?.grantedEntitlement
        case .withdraw:
            granted = reconciling ? existing?.grantedEntitlement : nil
        }
        record(transaction, granting: granted, in: &productSupports)
        if resolution == .grant ||
            (resolution == .withdraw && !reconciling && existing?.grantedEntitlement != nil) {
            publishSupportedEntitlements()
        }
        return resolution == .grant ? entitlement : nil
    }

    private func finish(_ transaction: any EntitlementTransaction) -> Task<Void, Never> {
        Task {
            await transaction.finish()
        }
    }

    private func hasSameSuccessfulEntitlements(as entitlements: EntitlementState) -> Bool {
        switch (self.entitlements, entitlements) {
        case let (.completed(.success(current)), .completed(.success(updated))): current == updated
        default: false
        }
    }

    private func logUnverified(error: any Swift.Error) {
        configuration.logDebug("Skipped an unverified transaction: \(error)")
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
                await processTransactionEvent(
                    EntitlementTransactionResult(transaction),
                    refreshingWith: Transaction.currentEntitlements.map { EntitlementTransactionResult<Entitlement>($0) }
                )
            }
        }
    }

    private func publishSupportedEntitlements() {
        let purchased = Set(
            productSupports.filter { !$0.key.isFamilyShared && $0.value.grantedEntitlement != nil }.map(\.key.productID)
        )
        if purchased != purchasedProductIDs {
            purchasedProductIDs = purchased
        }
        let supported = opaqueEntitlements.union(productSupports.values.compactMap(\.grantedEntitlement))
        updateEntitlements(to: .completed(.success(supported)))
    }

    private func record(
        _ transaction: any EntitlementTransaction,
        granting entitlement: Entitlement?,
        in supports: inout [PurchaseKey: ProductState]
    ) {
        if let existing = supports[PurchaseKey(transaction)],
            existing.transactionID != transaction.id,
            existing.purchaseDate > transaction.purchaseDate {
            return
        }
        supports[PurchaseKey(transaction)] = ProductState(
            transactionID: transaction.id,
            purchaseDate: transaction.purchaseDate,
            grantedEntitlement: entitlement
        )
    }

    private func resolution(
        of transaction: any EntitlementTransaction,
        source: ResolutionSource
    ) -> TransactionResolution {
        guard !transaction.isUpgraded else {
            return .preserve
        }
        guard transaction.revocationDate == nil else {
            return .withdraw
        }
        if let expiration = transaction.expirationDate, expiration <= .now {
            if transaction.productType == .autoRenewable {
                return source == .currentEntitlements ? .grant : .preserve
            }
            return .withdraw
        }
        return .grant
    }

    private func resolveEvent(
        _ transaction: any EntitlementTransaction,
        mappedTo entitlement: Entitlement?,
        reconciling: Bool
    ) -> (Entitlement?, Task<Void, Never>?) {
        guard let entitlement, transaction.productType != .consumable else {
            return (nil, nil)
        }
        let granted = applyEvent(transaction, mappedTo: entitlement, reconciling: reconciling)
        return (granted, finish(transaction))
    }

    private func updateEntitlements(to entitlements: EntitlementState) {
        guard !hasSameSuccessfulEntitlements(as: entitlements) else {
            return
        }
        self.entitlements = entitlements
    }
}

extension EntitlementAuthority {
    /// Identifies one source of a product's support: the person's own purchase, or a family member's shared purchase.
    private struct PurchaseKey: Hashable {
        let isFamilyShared: Bool
        let productID: String

        init(_ transaction: any EntitlementTransaction) {
            isFamilyShared = transaction.isFamilyShared
            productID = transaction.productID
        }
    }
}

extension EntitlementAuthority {
    private struct ProductState {
        let transactionID: UInt64
        let purchaseDate: Date
        let grantedEntitlement: Entitlement?
    }
}

extension EntitlementAuthority {
    private enum ResolutionSource: Equatable {
        case transactionEvent
        case currentEntitlements
    }
}

extension EntitlementAuthority {
    private enum TransactionResolution: Equatable {
        case grant
        case preserve
        case withdraw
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
