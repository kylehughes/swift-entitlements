//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import AsyncResult
import StoreKit

/// Loads StoreKit products, observes transactions, and exposes the active entitlement set.
///
/// `EntitlementAuthority` is the `@MainActor`, `@Observable` runtime access point for entitlement-backed features.
/// Apps create one authority for their `StoreEntitlement` type, install it in the SwiftUI environment or observe it
/// from UIKit, AppKit, or `observeState(_:)`, and start it during app launch or another appropriate lifecycle
/// boundary. Deallocating the authority stops StoreKit observation automatically.
@MainActor
@Observable
public final class EntitlementAuthority<Entitlement> where Entitlement: StoreEntitlement {
    /// The configuration type used by this authority.
    public typealias Configuration = EntitlementAuthorityConfiguration<Entitlement>

    /// The loading state for the active entitlement set.
    public typealias EntitlementState = Configuration.EntitlementState

    private let configuration: Configuration
    private let store: StoreBoundary

    /// The currently known entitlement state.
    ///
    /// Starts with the app's cached state for `init(configuration:)`, and publishes atomically with
    /// `hasConfirmedEntitlements`, `hasPurchased(_:)`, ownership provenance, and expiration provenance as StoreKit
    /// transactions and reconciliations resolve, notifying entitlement observers only when entitlement state changes.
    /// Failed or in-progress states count as not entitled.
    public var entitlements: EntitlementState {
        access(keyPath: keyPaths.entitlements)
        return storedAccess.entitlements
    }

    /// Whether a StoreKit current-entitlements reconciliation has committed a completed snapshot during this session.
    ///
    /// Starts as `false` for `init(configuration:)` (regardless of whether cached entitlements were loaded) and for
    /// debug factories. Transitions to `true` only when a StoreKit reconciliation completes without being cancelled or
    /// superseded, and publishes atomically with `entitlements` and provenance state on its own Observation key path.
    public var hasConfirmedEntitlements: Bool {
        access(keyPath: keyPaths.hasConfirmedEntitlements)
        return storedAccess.hasConfirmedEntitlements
    }

    /// Whether any purchase routed through this authority is currently in flight.
    ///
    /// Participates in Observation on its own key path so purchase activity does not invalidate entitlement or product
    /// observers.
    public var isPurchasing: Bool {
        !purchasingProductIDs.isEmpty
    }

    /// Whether the authority is observing StoreKit transaction and subscription status updates.
    public private(set) var isStarted: Bool {
        get {
            access(keyPath: keyPaths.isStarted)
            return storedIsStarted
        }
        set {
            guard storedIsStarted != newValue else {
                return
            }
            withMutation(keyPath: keyPaths.isStarted) {
                storedIsStarted = newValue
            }
        }
    }

    /// The currently loaded StoreKit products.
    ///
    /// Starts as `.inProgress` for `init(configuration:)`. Once products load during a session, they remain available
    /// across later in-flight or failed refreshes. Product lookup returns `nil` before an initial load succeeds or
    /// after a failed initial load.
    public private(set) var products: AsyncResult<[Product], any Swift.Error> {
        get {
            access(keyPath: keyPaths.products)
            return storedProducts
        }
        set {
            withMutation(keyPath: keyPaths.products) {
                storedProducts = newValue
                if case let .completed(.success(loadedProducts)) = newValue {
                    productsByID = Self.indexProducts(loadedProducts)
                } else {
                    productsByID = [:]
                }
            }
        }
    }

    /// The latest subscription status snapshots passively observed from `Product.SubscriptionInfo.Status.updates`,
    /// keyed by product identifier.
    ///
    /// Populated passively while the authority is started without making extra StoreKit status queries. Internally
    /// tracked per subscription group and ownership type so in-group plan changes supersede the previous product
    /// instead of leaving stale entries, while personal and Family Sharing subscriptions for the same product coexist
    /// without overwriting each other (selecting the highest-priority state per product). Starts empty and notifies
    /// observers on its own Observation key path only when the published snapshot map changes.
    public var subscriptionStatuses: [Entitlement.ProductIdentifier: EntitlementSubscriptionStatus<Entitlement>] {
        access(keyPath: keyPaths.subscriptionStatuses)
        return storedSubscriptionStatuses
    }

    private var entitlementOwnerships: [Entitlement: Set<Transaction.OwnershipType>] {
        access(keyPath: keyPaths.entitlementOwnerships)
        return storedAccess.entitlementOwnerships
    }

    private var productExpirations: [String: Date] {
        access(keyPath: keyPaths.productExpirations)
        return storedAccess.productExpirations
    }

    private var productOwnerships: [String: Set<Transaction.OwnershipType>] {
        access(keyPath: keyPaths.productOwnerships)
        return storedAccess.productOwnerships
    }

    private var purchasedProductIDs: Set<String> {
        access(keyPath: keyPaths.purchasedProductIDs)
        return storedAccess.purchasedProductIDs
    }

    private var purchasingProductIDs: Set<String> {
        access(keyPath: keyPaths.purchasingProductIDs)
        return storedPurchasingProductIDs
    }

    @ObservationIgnored
    private let keyPaths: KeyPaths

    @ObservationIgnored
    private var activePurchaseCounts: [String: Int] = [:]

    @ObservationIgnored
    private var storedAccess: Access

    @ObservationIgnored
    private var storedIsStarted = false

    @ObservationIgnored
    private var storedProducts: AsyncResult<[Product], any Swift.Error>

    @ObservationIgnored
    private var storedPurchasingProductIDs: Set<String> = []

    @ObservationIgnored
    private var storedSubscriptionStatuses: [Entitlement.ProductIdentifier: EntitlementSubscriptionStatus<Entitlement>] = [:]

    @ObservationIgnored
    private var subscriptionStatusRecords: [SubscriptionStatusKey: EntitlementSubscriptionStatus<Entitlement>] = [:]

    @ObservationIgnored
    private var productsByID: [String: Product] = [:]

    @ObservationIgnored
    private var entitlementRefreshGeneration = 0

    @ObservationIgnored
    private var observationTask: Task<Void, Never>?

    @ObservationIgnored
    private var opaqueEntitlements: Set<Entitlement>

    @ObservationIgnored
    private var pendingRetention: [PurchaseKey: Revision] = [:]

    @ObservationIgnored
    private var lastAppliedProductGeneration = 0

    @ObservationIgnored
    private var productRefreshGeneration = 0

    @ObservationIgnored
    private var reconciliationPass: ReconciliationPass = .idle

    @ObservationIgnored
    private var records: [PurchaseKey: ProductRecord] = [:]

    @ObservationIgnored
    private var statusObservationTask: Task<Void, Never>?

    /// Creates an authority with app-specific persistence, logging, and StoreKit policy.
    ///
    /// Loads initial cached entitlements synchronously from `configuration` without writing them back to storage or
    /// starting StoreKit observation. Cached entitlements grant access immediately with no product attribution until
    /// StoreKit confirms them, and `products` starts as `.inProgress`. Call `start()` to begin loading products and
    /// observing StoreKit updates.
    ///
    /// - Parameter configuration: The configuration to use for persistence, logging, and StoreKit behavior.
    public convenience init(configuration: Configuration) {
        self.init(
            configuration: configuration,
            store: .live(nonRenewingSubscriptionExpirationDate: configuration.nonRenewingSubscriptionExpirationDate)
        )
    }

    package convenience init(configuration: Configuration, store: StoreBoundary) {
        self.init(
            entitlements: configuration.loadCachedEntitlements(),
            products: .inProgress,
            configuration: configuration,
            store: store
        )
    }

    fileprivate init(
        entitlements: EntitlementState,
        products: AsyncResult<[Product], any Swift.Error>,
        configuration: Configuration,
        store: StoreBoundary
    ) {
        self.configuration = configuration
        self.store = store
        keyPaths = KeyPaths()
        storedAccess = Access(
            entitlements: entitlements,
            entitlementOwnerships: [:],
            hasConfirmedEntitlements: false,
            productExpirations: [:],
            productOwnerships: [:],
            purchasedProductIDs: []
        )
        storedProducts = products
        if case let .completed(.success(loadedProducts)) = products {
            productsByID = Self.indexProducts(loadedProducts)
        }
        if case let .completed(.success(cached)) = entitlements {
            opaqueEntitlements = cached
        } else {
            opaqueEntitlements = []
        }
    }

    @MainActor
    deinit {
        observationTask?.cancel()
        statusObservationTask?.cancel()
    }

    /// Returns whether the entitlement is inactive.
    ///
    /// A failed or in-progress entitlement state counts as inactive.
    ///
    /// - Parameter entitlement: The entitlement to evaluate.
    @inlinable
    public func doesNotHave(_ entitlement: Entitlement) -> Bool {
        !has(entitlement)
    }

    /// Returns whether none of the supplied entitlements are active.
    ///
    /// A failed or in-progress entitlement state counts as inactive.
    ///
    /// - Parameter entitlements: The entitlements to evaluate.
    @inlinable
    public func doesNotHave(anyOf entitlements: Set<Entitlement>) -> Bool {
        !has(anyOf: entitlements)
    }

    /// Returns the expiration date of active attributed access for the product, if any.
    ///
    /// For auto-renewable subscriptions this reflects the transaction's reported `expirationDate` even during billing
    /// grace. For non-renewing subscriptions this reflects the app-supplied cutoff date. When multiple active ownership
    /// records grant access for the same product, returns `nil` if any active record is non-expiring, and otherwise
    /// returns the latest expiration date among them. Returns `nil` when access is inactive, non-expiring (such as a
    /// non-consumable purchase), backed only by unattributed cached entitlements, or from a debug authority.
    ///
    /// Reads participate in Observation on their own key path and publish atomically with `entitlements`.
    ///
    /// - Parameter productIdentifier: The product identifier to inspect.
    public func expirationDate(for productIdentifier: Entitlement.ProductIdentifier) -> Date? {
        productExpirations[productIdentifier.id]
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

    /// Returns whether active attributed access for the product includes the supplied ownership type.
    ///
    /// Access restored from the app's cache has no product attribution until StoreKit confirms it, and debug
    /// authorities start with no attributed ownership. Reads participate in Observation on product ownership state and
    /// publish atomically with `entitlements`.
    ///
    /// - Parameter productIdentifier: The product identifier to evaluate.
    /// - Parameter ownershipType: The transaction ownership type to check.
    public func hasAccess(
        from productIdentifier: Entitlement.ProductIdentifier,
        ownership ownershipType: Transaction.OwnershipType
    ) -> Bool {
        ownershipTypes(for: productIdentifier).contains(ownershipType)
    }

    /// Returns whether the person's own current purchase of the product grants access.
    ///
    /// Use this to tell apart products that grant the same entitlement, such as a subscription and a lifetime purchase.
    /// A revoked, superseded, or lapsed purchase is not current, nor is a non-renewing subscription without an
    /// app-supplied expiration date or past that cutoff. An auto-renewable subscription in billing grace remains
    /// current while StoreKit includes it in `Transaction.currentEntitlements`. Only a purchase the person made
    /// counts. A purchase shared through Family Sharing, or any other non-purchased ownership type StoreKit reports,
    /// grants its entitlement without making this method return `true`.
    ///
    /// Access restored from the app's cache has no product attribution until StoreKit confirms it, and debug
    /// authorities start with no purchases. Reads participate in Observation, publish atomically with `entitlements`,
    /// and notify purchase observers only when personal purchase attribution changes.
    ///
    /// - Parameter productIdentifier: The product to evaluate.
    public func hasPurchased(_ productIdentifier: Entitlement.ProductIdentifier) -> Bool {
        purchasedProductIDs.contains(productIdentifier.id)
    }

    /// Returns whether active attributed access for the entitlement comes from Family Sharing without a personal
    /// purchase.
    ///
    /// Returns `true` when active attributed access for `entitlement` includes `.familyShared` and does not include
    /// `.purchased`. Returns `false` when the entitlement is inactive, backed by a personal purchase (even alongside a
    /// family-shared purchase), backed only by unattributed cache, or from a debug authority. Reads participate in
    /// Observation on entitlement ownership state and publish atomically with `entitlements`.
    ///
    /// - Parameter entitlement: The entitlement to evaluate.
    public func isFamilyShared(_ entitlement: Entitlement) -> Bool {
        let ownerships = ownershipTypes(for: entitlement)
        return ownerships.contains(.familyShared) && !ownerships.contains(.purchased)
    }

    /// Returns whether a purchase of the supplied product identifier is currently in flight through this authority.
    ///
    /// Reads participate in Observation on the authority's in-flight purchase state.
    ///
    /// - Parameter productIdentifier: The product identifier to evaluate.
    public func isPurchasing(_ productIdentifier: Entitlement.ProductIdentifier) -> Bool {
        purchasingProductIDs.contains(productIdentifier.id)
    }

    /// Returns whether a purchase of the entitlement's preferred product is currently in flight through this authority.
    ///
    /// Reads participate in Observation on the authority's in-flight purchase state.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product to evaluate.
    @inlinable
    public func isPurchasing(_ entitlement: Entitlement) -> Bool {
        isPurchasing(entitlement.preferredProductIdentifier)
    }

    /// Returns whether a purchase of the feature's preferred entitlement's product is currently in flight through this
    /// authority.
    ///
    /// Reads participate in Observation on the authority's in-flight purchase state.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    @inlinable
    public func isPurchasing(_ feature: some EntitlementFeature<Entitlement>) -> Bool {
        isPurchasing(feature.entitlementRequirement.preferredEntitlement)
    }

    /// Returns the active attributed ownership types currently granting access for the product.
    ///
    /// Returns an empty set when the product does not currently grant access, when access comes only from unattributed
    /// cache, or on a debug authority. Reads participate in Observation on product ownership state and publish
    /// atomically with `entitlements`.
    ///
    /// - Parameter productIdentifier: The product identifier to inspect.
    public func ownershipTypes(
        for productIdentifier: Entitlement.ProductIdentifier
    ) -> Set<Transaction.OwnershipType> {
        productOwnerships[productIdentifier.id] ?? []
    }

    /// Returns the active attributed ownership types currently granting the entitlement across all active records.
    ///
    /// Returns an empty set when the entitlement is inactive, when access comes only from unattributed cache, or on a
    /// debug authority. Reads participate in Observation on entitlement ownership state and publish atomically with
    /// `entitlements`.
    ///
    /// - Parameter entitlement: The entitlement to inspect.
    public func ownershipTypes(for entitlement: Entitlement) -> Set<Transaction.OwnershipType> {
        entitlementOwnerships[entitlement] ?? []
    }

    /// Returns whether the feature is available through its StoreKit entitlements.
    ///
    /// Evaluation uses only StoreKit-backed entitlements. Use `isEntitled(to:given:)` when access also comes from
    /// app-specific state.
    ///
    /// - Parameter feature: The feature to evaluate.
    @inlinable
    public func isEntitled(to feature: some EntitlementFeature<Entitlement>) -> Bool {
        let requirement = feature.entitlementRequirement
        if let entitlements = requirement.allEntitlements {
            return has(anyOf: entitlements)
        }
        return has(requirement.preferredEntitlement)
    }

    /// Returns whether the feature is available through StoreKit entitlements or the alternative condition.
    ///
    /// Evaluates the alternative condition only when StoreKit entitlements do not grant access, including when
    /// entitlement state is in progress or failed.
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
    /// Runs `update` synchronously on the main actor before returning. Each run tracks only the observable state read
    /// during that run. Subsequent runs are scheduled asynchronously on the main actor when tracked state changes
    /// rather than reentering synchronously during the state write.
    ///
    /// Retain the returned observation for as long as updates should run. Capture the observation's owner weakly in
    /// `update` or call `cancel()` on teardown, because the observation retains `update` and the authority until
    /// cancelled or deallocated. Deallocating the observation stops pending and future updates, and calling `cancel()`
    /// does the same immediately while releasing `update` and the authority reference.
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
    /// Receiving `.success` from StoreKit does not publish access on its own. Any `.success` verification result
    /// delegates to `process(_:)` (`VerificationResult<Transaction>`), including unverified transactions (which log
    /// the error without granting access and still reconcile when `shouldLoadCurrentEntitlementsFromStoreKit` returns
    /// `true`). Pending and user-cancelled results return without changing state or reconciling.
    ///
    /// - Parameter purchaseResult: The purchase result returned by StoreKit.
    public func process(_ purchaseResult: Product.PurchaseResult) async {
        switch purchaseResult {
        case .pending: break
        case let .success(result):
            await process(result)
        case .userCancelled: break
        @unknown default: break
        }
    }

    /// Applies a StoreKit transaction verification result to the current entitlement state.
    ///
    /// Use this for StoreKit APIs that return a `VerificationResult<Transaction>` directly, such as offer-code
    /// redemption or custom transaction handlers. A verified, mapped transaction (other than a consumable) that is
    /// eligible to grant updates `entitlements` immediately, records `hasPurchased(_:)` only for the person's own
    /// purchase (not Family Sharing or other non-purchased ownership), updates ownership and expiration provenance
    /// atomically, and schedules `Transaction.finish()` without awaiting its completion. The authority writes the cache
    /// only when entitlement state changes (including transitioning from `.inProgress` or a failure to
    /// `.completed(.success(_))`), notifies each observation domain only when its state changes, and skips both cache
    /// writes and observable updates when none of `entitlements`, `hasConfirmedEntitlements`, `hasPurchased(_:)`,
    /// ownership provenance, or expiration provenance changes. Unmapped transactions, consumables, unverified
    /// transactions, and otherwise active non-renewing subscriptions without an app-supplied expiration date grant
    /// nothing and stay unfinished, while revoked or upgraded non-renewing transactions still settle and are scheduled
    /// to finish.
    ///
    /// When `shouldLoadCurrentEntitlementsFromStoreKit` returns `true`, the authority also reconciles against
    /// `Transaction.currentEntitlements` after handling the transaction so superseded tiers and stale cached
    /// entitlements are pruned. A direct grant stays published through that reconciliation even if
    /// `Transaction.currentEntitlements` does not include it yet. Cancelling the task during reconciliation discards
    /// partial snapshot changes while preserving any already-published grant.
    ///
    /// - Parameter verificationResult: The transaction verification result returned by StoreKit.
    public func process(_ verificationResult: VerificationResult<Transaction>) async {
        await processTransactionEvent(mapped(verificationResult), refreshingWith: store.currentEntitlements())
    }

    /// Returns the loaded StoreKit product for the entitlement's preferred product identifier.
    ///
    /// Looks up the product in the currently available product set, which remains intact across later in-flight or
    /// failed refreshes. Returns `nil` before an initial load succeeds, after a failed initial load, or if the
    /// product is not among the loaded products.
    ///
    /// - Parameter entitlement: The entitlement to get a loaded StoreKit product for.
    @inlinable
    public func product(for entitlement: Entitlement) -> Product? {
        product(for: entitlement.preferredProductIdentifier)
    }

    /// Returns the loaded StoreKit product for the feature's preferred entitlement.
    ///
    /// Looks up the product in the currently available product set, which remains intact across later in-flight or
    /// failed refreshes. Returns `nil` before an initial load succeeds, after a failed initial load, or if the
    /// preferred entitlement's product is not among the loaded products.
    ///
    /// - Parameter feature: The feature to get a loaded StoreKit product for.
    @inlinable
    public func product(for feature: some EntitlementFeature<Entitlement>) -> Product? {
        product(for: feature.entitlementRequirement.preferredEntitlement)
    }

    /// Returns the loaded StoreKit product for the product identifier.
    ///
    /// Looks up the product in the currently available product set, which remains intact across later in-flight or
    /// failed refreshes. Returns `nil` before an initial load succeeds, after a failed initial load, or if the
    /// identifier is not among the loaded products.
    ///
    /// - Parameter productIdentifier: The product identifier to match.
    public func product(for productIdentifier: Entitlement.ProductIdentifier) -> Product? {
        access(keyPath: keyPaths.products)
        return productsByID[productIdentifier.id]
    }

    /// Returns the loaded StoreKit products matching the supplied product identifiers, preserving caller order.
    ///
    /// Identifiers that are not currently loaded are omitted. Reads participate in Observation through `products`, and
    /// previously loaded products remain intact across later in-flight or failed refreshes.
    ///
    /// - Parameter productIdentifiers: The ordered product identifiers to look up.
    public func products(for productIdentifiers: some Collection<Entitlement.ProductIdentifier>) -> [Product] {
        access(keyPath: keyPaths.products)
        return productIdentifiers.compactMap { productsByID[$0.id] }
    }

    /// Returns the latest passively observed subscription status snapshot for the product identifier, if any.
    ///
    /// Reads participate in Observation through `subscriptionStatuses`.
    ///
    /// - Parameter productIdentifier: The product identifier to inspect.
    public func subscriptionStatus(
        for productIdentifier: Entitlement.ProductIdentifier
    ) -> EntitlementSubscriptionStatus<Entitlement>? {
        subscriptionStatuses[productIdentifier]
    }

    /// Returns the latest passively observed subscription status snapshot for the entitlement, if any.
    ///
    /// Searches observed statuses whose `entitlement` matches, preferring active or recovering states (`.subscribed`,
    /// `.inGracePeriod`, `.inBillingRetryPeriod`) over `.expired` and `.revoked`, and breaking ties by preferring
    /// `entitlement.preferredProductIdentifier`, then personal (`.purchased`) ownership, then ascending
    /// `productIdentifier.id`. Reads participate in Observation through `subscriptionStatuses`.
    ///
    /// - Parameter entitlement: The entitlement to inspect.
    public func subscriptionStatus(
        for entitlement: Entitlement
    ) -> EntitlementSubscriptionStatus<Entitlement>? {
        let preferredProductIdentifier = entitlement.preferredProductIdentifier
        var best: EntitlementSubscriptionStatus<Entitlement>?
        for status in subscriptionStatuses.values where status.entitlement == entitlement {
            if let currentBest = best {
                if Self.isHigherPrioritySubscriptionStatus(
                    status,
                    than: currentBest,
                    preferredProductIdentifier: preferredProductIdentifier
                ) {
                    best = status
                }
            } else {
                best = status
            }
        }
        return best
    }

    /// Reloads current StoreKit entitlements and publishes the completed snapshot in one update.
    ///
    /// Does nothing when the configuration's `shouldLoadCurrentEntitlementsFromStoreKit` closure returns `false`. A
    /// completed pass prunes stale cached entitlements, omitted purchases, and superseded subscription tiers,
    /// publishes `entitlements`, `hasConfirmedEntitlements`, `hasPurchased(_:)`, ownership provenance, and expiration
    /// provenance atomically from one snapshot when any domain changes (notifying each domain only when it changes),
    /// and writes the cache only when entitlement state changes (including transitioning from `.inProgress` or a
    /// failure to `.completed(.success(_))`).
    ///
    /// Verified auto-renewable subscriptions included in `Transaction.currentEntitlements` remain entitled during
    /// billing grace despite their ordinary expiration dates. Unverified transactions never grant or revoke access,
    /// preserving active previously verified support for the same product and ownership type as well as any
    /// already-held cached entitlement they map to. Consumables, unmapped transactions, and otherwise active
    /// non-renewing subscriptions without an app-supplied expiration date grant nothing and stay unfinished, while
    /// revoked or upgraded non-renewing transactions still settle and are scheduled to finish. Lagging snapshots with
    /// older or equal evidence do not restore a refunded product or downgrade an active newer grant such as a refund
    /// reversal, while omitting a settled product still withdraws it.
    ///
    /// Handled verified transactions are scheduled to finish after the snapshot commits, without awaiting
    /// `Transaction.finish()`. An already-cancelled call returns without disrupting an in-flight pass, and a pass
    /// cancelled or superseded before completion discards its snapshot without updating state, writing the cache, or
    /// scheduling finishes.
    public func refreshEntitlements() async {
        guard configuration.shouldLoadCurrentEntitlementsFromStoreKit() else {
            configuration.logDebug("Skipped loading entitlements from StoreKit.")
            return
        }
        await reconcile(store.currentEntitlements(), alreadyFinished: [], confirming: nil)
    }

    /// Reloads StoreKit products for all identifiers in `Entitlement.ProductIdentifier.allIDs`.
    ///
    /// An initial failure is recorded in `products`. Once products have loaded during this session, a later failed
    /// refresh keeps those products in place without rewriting `products`, so a transient network failure does not
    /// interrupt purchases.
    ///
    /// An already-cancelled call returns without querying StoreKit or displacing an in-flight load. A load cancelled
    /// after starting skips any error it throws, while still applying products if StoreKit returns them unless a newer
    /// load has already been applied. An older request completing after a newer applied result never replaces the newer
    /// state, while an unfinished or cancelled newer request does not block an older request from applying.
    public func refreshProducts() async {
        guard !Task.isCancelled else {
            configuration.logDebug("Skipped a cancelled product load.")
            return
        }
        let generation = beginProductLoad()
        configuration.logDebug("Loading products...")
        let result: Result<[Product], any Swift.Error>
        do {
            result = .success(try await store.loadProducts(Entitlement.ProductIdentifier.allIDs))
        } catch {
            guard !Task.isCancelled else {
                configuration.logDebug("Skipped applying a cancelled product load.")
                return
            }
            result = .failure(error)
        }
        applyProductLoad(result, generation: generation)
    }

    /// Asks the App Store to sync purchases, then reloads current StoreKit entitlements.
    ///
    /// Forwards to `syncPurchases()`. Use this for explicit restore-purchases UI, since the default `AppStore.sync()`
    /// may prompt for authentication. If syncing fails, the error is thrown without refreshing entitlements. Reloading
    /// still respects `shouldLoadCurrentEntitlementsFromStoreKit`.
    ///
    /// - Throws: An error thrown while syncing purchases with the App Store.
    public func restorePurchases() async throws {
        try await syncPurchases()
    }

    /// Starts product loading, transaction observation, and subscription status observation.
    ///
    /// Call from an app lifecycle task. Calling `start()` while already started or from an already-cancelled task
    /// returns immediately without starting observation or loading state. The authority remains usable before
    /// `start()` completes, though its product and entitlement state may still be in progress.
    ///
    /// Startup begins observing `Transaction.updates` and `Product.SubscriptionInfo.Status.updates`, then runs
    /// `refreshProducts()` and `refreshEntitlements()` concurrently unless `stop()` is called during startup (such as
    /// from a debug log callback). Cancelling the task awaiting `start()` cancels those initial refreshes while
    /// transaction and status observation continue until `stop()` is called or the authority is deallocated.
    ///
    /// While started, incoming transactions are processed as they arrive and subscription status changes (such as the
    /// end of a billing grace period) trigger `refreshEntitlements()` inside the observer tasks. Those observer tasks
    /// hold the authority weakly while waiting for updates (so deallocating the authority stops observation
    /// automatically) and retain it while processing an emitted update. Use `refreshProducts()` or
    /// `refreshEntitlements()` to reload state while already started.
    public func start() async {
        guard !storedIsStarted, !Task.isCancelled else {
            return
        }

        isStarted = true
        observeTransactionUpdates()
        guard storedIsStarted else {
            return
        }

        await withTaskGroup(of: Void.self) {
            $0.addTask {
                [self] in await refreshProducts()
            }
            $0.addTask {
                [self] in
                await refreshEntitlements()
            }
        }
    }

    /// Stops observing StoreKit transaction and subscription status updates.
    ///
    /// Safe to call when already stopped. Stopping does not clear loaded products, previously published entitlements,
    /// or caller-initiated refreshes (including `start()`'s initial refreshes once they have begun). Stopping cancels
    /// both observer tasks and any reconciliation currently running inside them, which discards an unfinished snapshot
    /// while preserving already-published grants and publishing any deferred withdrawal that cancelled pass owned.
    /// Calling `stop()` reentrantly during startup before those initial refreshes begin skips them. Call `start()`
    /// again later to resume observation.
    public func stop() {
        observationTask?.cancel()
        observationTask = nil
        statusObservationTask?.cancel()
        statusObservationTask = nil
        isStarted = false
    }

    /// Asks the App Store to sync purchases, then reloads current StoreKit entitlements.
    ///
    /// Runs the configuration's `syncPurchasesWithAppStore` closure, which defaults to `AppStore.sync()` and may
    /// prompt for authentication. If syncing fails, the error is thrown without refreshing entitlements. Reloading
    /// still respects `shouldLoadCurrentEntitlementsFromStoreKit`.
    ///
    /// - Throws: An error thrown while syncing purchases with the App Store.
    public func syncPurchases() async throws {
        configuration.logDebug("Syncing purchases with the App Store...")
        try await configuration.syncPurchasesWithAppStore()
        await refreshEntitlements()
        configuration.logDebug("Finished syncing purchases with the App Store.")
    }

    /// Processes a mapped current-entitlements sequence directly without checking the StoreKit loading policy or
    /// publishing partial results.
    ///
    /// Only a complete, uncancelled, current pass changes purchase records, opaque cached access, or cache. An
    /// already-cancelled call neither claims a generation nor displaces a live pass. Verified auto-renewable members
    /// remain eligible during billing grace despite their ordinary expiration dates.
    ///
    /// - Parameter transactions: The mapped verification results from one current-entitlements pass.
    /// - Returns: The finishing tasks scheduled after a successful commit, or none if the pass was discarded.
    @discardableResult
    package func processCurrentEntitlements<Transactions>(
        _ transactions: Transactions
    ) async -> [Task<Void, Never>] where Transactions: AsyncSequence & Sendable,
        Transactions.Element == EntitlementTransactionResult<Entitlement>, Transactions.Failure == Never {
        await reconcile(transactions, alreadyFinished: [], confirming: nil)
    }

    /// Handles one purchase or update delivery and samples the app's reconciliation policy once.
    ///
    /// Direct grants publish immediately and schedule finishing right away. Terminal withdrawals schedule finishing
    /// right away and defer publishing removal until an allowed reconciliation commits, its task or owning pass is
    /// cancelled, or a non-reconciling event supersedes it. Past-expiry auto-renewable updates (including
    /// equal-revision redeliveries while awaiting confirmation) schedule finishing only after a committed
    /// reconciliation settles their source without leaving it unverified. Disabled reconciliation permits immediate
    /// removal of known product support, but never opaque cache.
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
        let shouldReconcile = configuration.shouldLoadCurrentEntitlementsFromStoreKit()
        var finishTasks: [Task<Void, Never>] = []
        var finished: Set<UInt64> = []
        var unresolved: (any EntitlementTransaction)?
        switch result {
        case let .verified(transaction, entitlement):
            switch applyEvent(transaction, mappedTo: entitlement, reconciling: shouldReconcile).finishing {
            case .afterConfirmation:
                unresolved = transaction
            case .never:
                break
            case .now:
                finishTasks.append(Self.finish(transaction))
                finished.insert(transaction.id)
            }
        case let .unverified(_, _, error):
            logUnverified(error: error)
        }
        if shouldReconcile {
            finishTasks.append(contentsOf: await reconcile(transactions, alreadyFinished: finished, confirming: unresolved))
        } else {
            configuration.logDebug("Skipped loading entitlements from StoreKit.")
        }
        return finishTasks
    }

    /// Resolves verified event evidence without loading StoreKit, for package-level transaction tests.
    ///
    /// Product support is independent of opaque cached access. Past-expiry auto-renewable evidence (including
    /// equal-revision redeliveries while awaiting confirmation) grants nothing new and preserves held support because
    /// an ordinary expiration date cannot rule out billing grace. That evidence schedules finishing only after a
    /// committed reconciliation, so without one it stays unfinished. Unknown, consumable, and undeliverable
    /// non-renewing transactions also remain unfinished. Other mapped verified deliveries schedule finishing
    /// immediately.
    ///
    /// - Parameter transaction: The verified transaction to handle.
    /// - Parameter entitlement: Its app-defined entitlement, or `nil` for an unknown product.
    /// - Returns: The entitlement directly granted by this delivery, or `nil` if no grant was applied.
    @discardableResult
    package func resolve(
        _ transaction: some EntitlementTransaction,
        mappedTo entitlement: Entitlement?
    ) -> Entitlement? {
        let outcome = applyEvent(transaction, mappedTo: entitlement, reconciling: false)
        if outcome.finishing == .now {
            _ = Self.finish(transaction)
        }
        return outcome.granted
    }

    /// Handles unverified event evidence without granting or withdrawing access.
    ///
    /// - Parameter error: The verification failure reported for the transaction.
    package func resolveUnverified(error: any Swift.Error) {
        logUnverified(error: error)
    }

    /// Whether the authority currently holds a transaction observation task, for package-level lifecycle tests.
    package var isObservingTransactionUpdates: Bool {
        observationTask != nil
    }

    /// Records that a purchase for `productID` has started.
    ///
    /// Supports overlapping purchases of the same product via reference counting, publishing an Observation change only
    /// when `productID` enters the in-flight set.
    ///
    /// - Parameter productID: The raw StoreKit product identifier being purchased.
    package func beginPurchase(for productID: String) {
        activePurchaseCounts[productID, default: 0] += 1
        guard !storedPurchasingProductIDs.contains(productID) else {
            return
        }
        withMutation(keyPath: keyPaths.purchasingProductIDs) {
            _ = storedPurchasingProductIDs.insert(productID)
        }
    }

    /// Records that a purchase for `productID` has finished.
    ///
    /// Safely clamps at zero if no purchase is recorded for `productID`, and publishes an Observation change only when
    /// the last in-flight purchase for `productID` completes.
    ///
    /// - Parameter productID: The raw StoreKit product identifier whose purchase completed.
    package func endPurchase(for productID: String) {
        guard let currentCount = activePurchaseCounts[productID], currentCount > 0 else {
            return
        }
        let nextCount = currentCount - 1
        if nextCount == 0 {
            activePurchaseCounts.removeValue(forKey: productID)
            guard storedPurchasingProductIDs.contains(productID) else {
                return
            }
            withMutation(keyPath: keyPaths.purchasingProductIDs) {
                _ = storedPurchasingProductIDs.remove(productID)
            }
        } else {
            activePurchaseCounts[productID] = nextCount
        }
    }

    /// Reserves the next product-load generation, for package-level product-loading tests.
    ///
    /// - Returns: The generation a completed load must present to be applied.
    package func beginProductLoad() -> Int {
        productRefreshGeneration += 1
        return productRefreshGeneration
    }

    /// Applies a completed product load unless a newer load has already been applied.
    ///
    /// A load that never completes, such as a cancelled one, does not block an older load from applying.
    ///
    /// - Parameter result: The outcome of the product request.
    /// - Parameter generation: The generation reserved when the request started.
    package func applyProductLoad(_ result: Result<[Product], any Swift.Error>, generation: Int) {
        guard generation > lastAppliedProductGeneration else {
            configuration.logDebug("Skipped applying a superseded product load.")
            return
        }
        lastAppliedProductGeneration = generation
        switch result {
        case let .success(loadedProducts):
            configuration.logDebug("Finished loading \(loadedProducts.count) product(s).")
            products = .completed(.success(loadedProducts))
        case let .failure(error):
            guard case .completed(.success) = storedProducts else {
                configuration.logDebug("Failed to load products: \(error)")
                products = .completed(.failure(error))
                return
            }
            // A transient refresh failure must not break purchases for products already loaded this session.
            configuration.logDebug("Failed to refresh products, keeping previously loaded products: \(error)")
        }
    }

    private var activeEntitlements: Set<Entitlement> {
        guard case let .completed(.success(entitlements)) = entitlements else {
            return []
        }
        return entitlements
    }

    /// Discards a pass, and publishes its deferred withdrawal if it still owned the live reconciliation when cancelled.
    private func abandonPass(generation: Int) -> [Task<Void, Never>] {
        guard case let .active(activeGeneration, publishesDeferredWithdrawalOnCancel) = reconciliationPass,
            activeGeneration == generation else {
            return []
        }
        reconciliationPass = .idle
        if Task.isCancelled, publishesDeferredWithdrawalOnCancel {
            publishAccess()
        }
        return []
    }

    private func applyEvent(
        _ transaction: any EntitlementTransaction,
        mappedTo entitlement: Entitlement?,
        reconciling: Bool
    ) -> EventOutcome {
        guard let entitlement, transaction.productType != .consumable else {
            return EventOutcome(granted: nil, finishing: .never)
        }
        guard let resolution = resolution(of: transaction, source: .transactionEvent) else {
            logUnsupported(transaction)
            return EventOutcome(granted: nil, finishing: .never)
        }
        let key = PurchaseKey(transaction)
        let existing = records[key]
        if let existing {
            switch existing.order(of: transaction) {
            case .newer:
                break
            case .equal:
                if existing.isAwaitingConfirmation,
                    Revision(transaction) == existing.revision,
                    resolution == .preserve,
                    !transaction.isUpgraded {
                    return EventOutcome(granted: nil, finishing: reconciling ? .afterConfirmation : .never)
                }
                return EventOutcome(granted: nil, finishing: .now)
            case .older:
                return EventOutcome(granted: nil, finishing: .now)
            }
        }
        switch resolution {
        case .grant:
            let record = ProductRecord(transaction, disposition: .granting(entitlement, .settled))
            commitEvent(record, for: key)
            if reconciling {
                pendingRetention[key] = record.revision
            }
            publishAccess()
            return EventOutcome(granted: entitlement, finishing: .now)
        case .preserve:
            // Only advance granting support. A withdrawn or omitted source must stay restorable by reconciliation.
            if case let .granting(existingEntitlement, _) = existing?.disposition {
                let confirmation: Confirmation = transaction.isUpgraded ? .settled : .awaitingConfirmation
                commitEvent(ProductRecord(transaction, disposition: .granting(existingEntitlement, confirmation)), for: key)
                if !reconciling, reconciliationPass.hasDeferredWithdrawal {
                    publishAccess()
                }
            }
            if transaction.isUpgraded {
                return EventOutcome(granted: nil, finishing: .now)
            }
            return EventOutcome(granted: nil, finishing: reconciling ? .afterConfirmation : .never)
        case .withdraw:
            commitEvent(ProductRecord(transaction, disposition: .withdrawn), for: key)
            pendingRetention[key] = nil
            if existing?.isGranting == true {
                if reconciling {
                    reconciliationPass = .awaitingClaim
                } else {
                    publishAccess()
                }
            } else if !reconciling, reconciliationPass.hasDeferredWithdrawal {
                publishAccess()
            }
            return EventOutcome(granted: nil, finishing: .now)
        }
    }

    private func commitEvent(_ record: ProductRecord, for key: PurchaseKey) {
        records[key] = record
        // Changed evidence invalidates any pass that started before it.
        entitlementRefreshGeneration += 1
        reconciliationPass = reconciliationPass.hasDeferredWithdrawal ? .awaitingClaim : .idle
    }

    private nonisolated static func finish(_ transaction: any EntitlementTransaction) -> Task<Void, Never> {
        Task {
            await transaction.finish()
        }
    }

    private func logUnsupported(_ transaction: any EntitlementTransaction) {
        configuration.logDebug(
            "Skipped non-renewing subscription \(transaction.productID) without an app-supplied expiration date."
        )
    }

    private func logUnverified(error: any Swift.Error) {
        configuration.logDebug("Skipped an unverified transaction: \(error)")
    }

    private func mapped(_ result: VerificationResult<Transaction>) -> EntitlementTransactionResult<Entitlement> {
        EntitlementTransactionResult(
            result,
            nonRenewingSubscriptionExpirationDate: configuration.nonRenewingSubscriptionExpirationDate
        )
    }

    private func observeTransactionUpdates() {
        observationTask?.cancel()
        statusObservationTask?.cancel()
        observationTask = startTransactionObservation(store.transactionUpdates())
        statusObservationTask = startStatusObservation(store.statusUpdates())
        // Logging runs app code that may stop the authority, so the tasks must already be installed to be cancelled.
        configuration.logDebug("Observing transaction updates...")
    }

    private func startStatusObservation<Updates>(
        _ updates: Updates
    ) -> Task<Void, Never> where Updates: AsyncSequence & Sendable,
        Updates.Element == EntitlementSubscriptionStatus<Entitlement>?, Updates.Failure == Never {
        Task {
            [weak self] in
            // Billing grace and billing retry transitions surface as status changes, not as new transactions.
            for await status in updates {
                guard !Task.isCancelled, let self else {
                    return
                }
                if let status {
                    let key = SubscriptionStatusKey(status)
                    if subscriptionStatusRecords[key] != status {
                        subscriptionStatusRecords[key] = status
                        let updatedStatuses = Self.publishedSubscriptionStatuses(from: subscriptionStatusRecords)
                        if updatedStatuses != storedSubscriptionStatuses {
                            withMutation(keyPath: keyPaths.subscriptionStatuses) {
                                storedSubscriptionStatuses = updatedStatuses
                            }
                        }
                    }
                }
                await refreshEntitlements()
            }
        }
    }

    private func startTransactionObservation<Updates>(
        _ updates: Updates
    ) -> Task<Void, Never> where Updates: AsyncSequence & Sendable,
        Updates.Element == @Sendable () -> EntitlementTransactionResult<Entitlement>, Updates.Failure == Never {
        Task {
            [weak self] in
            for await mapTransaction in updates {
                guard !Task.isCancelled, let self else {
                    return
                }
                await processTransactionEvent(mapTransaction(), refreshingWith: store.currentEntitlements())
            }
        }
    }

    private static func indexProducts(_ products: [Product]) -> [String: Product] {
        var indexed: [String: Product] = [:]
        indexed.reserveCapacity(products.count)
        for product in products where indexed[product.id] == nil {
            indexed[product.id] = product
        }
        return indexed
    }

    private static func publishedSubscriptionStatuses(
        from records: [SubscriptionStatusKey: EntitlementSubscriptionStatus<Entitlement>]
    ) -> [Entitlement.ProductIdentifier: EntitlementSubscriptionStatus<Entitlement>] {
        var result: [Entitlement.ProductIdentifier: EntitlementSubscriptionStatus<Entitlement>] = [:]
        for status in records.values {
            if let existing = result[status.productIdentifier] {
                if isHigherPrioritySubscriptionStatus(status, than: existing, preferredProductIdentifier: nil) {
                    result[status.productIdentifier] = status
                }
            } else {
                result[status.productIdentifier] = status
            }
        }
        return result
    }

    private static func isHigherPrioritySubscriptionStatus(
        _ lhs: EntitlementSubscriptionStatus<Entitlement>,
        than rhs: EntitlementSubscriptionStatus<Entitlement>,
        preferredProductIdentifier: Entitlement.ProductIdentifier?
    ) -> Bool {
        let lhsState = subscriptionStatePriority(lhs.state)
        let rhsState = subscriptionStatePriority(rhs.state)
        if lhsState != rhsState {
            return lhsState < rhsState
        }
        if let preferredProductIdentifier {
            let lhsPreferred = lhs.productIdentifier == preferredProductIdentifier
            let rhsPreferred = rhs.productIdentifier == preferredProductIdentifier
            if lhsPreferred != rhsPreferred {
                return lhsPreferred
            }
        }
        let lhsOwnership = subscriptionOwnershipPriority(lhs.ownershipType)
        let rhsOwnership = subscriptionOwnershipPriority(rhs.ownershipType)
        if lhsOwnership != rhsOwnership {
            return lhsOwnership < rhsOwnership
        }
        if lhs.productIdentifier.id != rhs.productIdentifier.id {
            return lhs.productIdentifier.id < rhs.productIdentifier.id
        }
        return lhs.ownershipType.rawValue < rhs.ownershipType.rawValue
    }

    private static func subscriptionOwnershipPriority(_ ownershipType: Transaction.OwnershipType) -> Int {
        switch ownershipType {
        case .purchased: 0
        case .familyShared: 1
        default: 2
        }
    }

    private static func subscriptionStatePriority(_ state: Product.SubscriptionInfo.RenewalState) -> Int {
        switch state {
        case .subscribed: 0
        case .inGracePeriod: 1
        case .inBillingRetryPeriod: 2
        case .expired: 3
        case .revoked: 4
        default: 5
        }
    }

    private func publishAccess(confirming: Bool = false) {
        if case .awaitingClaim = reconciliationPass {
            reconciliationPass = .idle
        }
        let now = store.now()
        var granted = opaqueEntitlements
        var purchased: Set<String> = []
        var updatedProductOwnerships: [String: Set<Transaction.OwnershipType>] = [:]
        var updatedEntitlementOwnerships: [Entitlement: Set<Transaction.OwnershipType>] = [:]
        var updatedProductExpirations: [String: Date] = [:]
        var nonExpiringProductIDs: Set<String> = []
        for (key, record) in records {
            guard let entitlement = record.activeEntitlement(at: now) else {
                continue
            }
            granted.insert(entitlement)
            if key.ownershipType == .purchased {
                purchased.insert(key.productID)
            }
            updatedProductOwnerships[key.productID, default: []].insert(key.ownershipType)
            updatedEntitlementOwnerships[entitlement, default: []].insert(key.ownershipType)
            if let reportedExpirationDate = record.reportedExpirationDate {
                if !nonExpiringProductIDs.contains(key.productID) {
                    if let existing = updatedProductExpirations[key.productID] {
                        updatedProductExpirations[key.productID] = max(existing, reportedExpirationDate)
                    } else {
                        updatedProductExpirations[key.productID] = reportedExpirationDate
                    }
                }
            } else {
                nonExpiringProductIDs.insert(key.productID)
                updatedProductExpirations.removeValue(forKey: key.productID)
            }
        }
        let updated = Access(
            entitlements: .completed(.success(granted)),
            entitlementOwnerships: updatedEntitlementOwnerships,
            hasConfirmedEntitlements: storedAccess.hasConfirmedEntitlements || confirming,
            productExpirations: updatedProductExpirations,
            productOwnerships: updatedProductOwnerships,
            purchasedProductIDs: purchased
        )
        let entitlementsChanged = !storedAccess.hasSameSuccessfulEntitlements(as: updated)
        let confirmationChanged = storedAccess.hasConfirmedEntitlements != updated.hasConfirmedEntitlements
        let purchasesChanged = storedAccess.purchasedProductIDs != updated.purchasedProductIDs
        let productOwnershipsChanged = storedAccess.productOwnerships != updated.productOwnerships
        let entitlementOwnershipsChanged = storedAccess.entitlementOwnerships != updated.entitlementOwnerships
        let expirationsChanged = storedAccess.productExpirations != updated.productExpirations

        var mutations = AccessMutations()
        if entitlementsChanged { mutations.insert(.entitlements) }
        if confirmationChanged { mutations.insert(.hasConfirmedEntitlements) }
        if purchasesChanged { mutations.insert(.purchasedProductIDs) }
        if productOwnershipsChanged { mutations.insert(.productOwnerships) }
        if entitlementOwnershipsChanged { mutations.insert(.entitlementOwnerships) }
        if expirationsChanged { mutations.insert(.productExpirations) }
        guard !mutations.isEmpty else {
            return
        }
        withAccessMutations(mutations) {
            storedAccess = updated
        }
        if entitlementsChanged {
            configuration.storeCachedEntitlements(updated.entitlements)
        }
    }

    private func withAccessMutations(
        _ mutations: AccessMutations,
        _ body: () -> Void
    ) {
        if mutations.contains(.entitlements) {
            withMutation(keyPath: keyPaths.entitlements) {
                withAccessMutations(mutations.subtracting(.entitlements), body)
            }
        } else if mutations.contains(.hasConfirmedEntitlements) {
            withMutation(keyPath: keyPaths.hasConfirmedEntitlements) {
                withAccessMutations(mutations.subtracting(.hasConfirmedEntitlements), body)
            }
        } else if mutations.contains(.purchasedProductIDs) {
            withMutation(keyPath: keyPaths.purchasedProductIDs) {
                withAccessMutations(mutations.subtracting(.purchasedProductIDs), body)
            }
        } else if mutations.contains(.productOwnerships) {
            withMutation(keyPath: keyPaths.productOwnerships) {
                withAccessMutations(mutations.subtracting(.productOwnerships), body)
            }
        } else if mutations.contains(.entitlementOwnerships) {
            withMutation(keyPath: keyPaths.entitlementOwnerships) {
                withAccessMutations(mutations.subtracting(.entitlementOwnerships), body)
            }
        } else if mutations.contains(.productExpirations) {
            withMutation(keyPath: keyPaths.productExpirations) {
                withAccessMutations(mutations.subtracting(.productExpirations), body)
            }
        } else {
            body()
        }
    }

    @discardableResult
    private func reconcile<Transactions>(
        _ transactions: Transactions,
        alreadyFinished: Set<UInt64>,
        confirming unresolved: (any EntitlementTransaction)?
    ) async -> [Task<Void, Never>] where Transactions: AsyncSequence & Sendable,
        Transactions.Element == EntitlementTransactionResult<Entitlement>, Transactions.Failure == Never {
        // An already-cancelled pass must not claim a generation, or it would discard a live pass it cannot replace.
        guard !Task.isCancelled else {
            configuration.logDebug("Skipped a cancelled entitlement reconciliation.")
            if case .awaitingClaim = reconciliationPass {
                publishAccess()
            }
            return []
        }
        entitlementRefreshGeneration += 1
        let generation = entitlementRefreshGeneration
        reconciliationPass = .active(
            generation: generation,
            publishesDeferredWithdrawalOnCancel: reconciliationPass.hasDeferredWithdrawal
        )
        var snapshot: [PurchaseKey: ProductRecord] = [:]
        var unverifiedKeys: Set<PurchaseKey> = []
        var unverifiedEntitlements: Set<Entitlement> = []
        var transactionsToFinish: [UInt64: any EntitlementTransaction] = [:]

        configuration.logDebug("Loading and resolving current entitlements...")
        for await result in transactions {
            guard generation == entitlementRefreshGeneration, !Task.isCancelled else {
                return abandonPass(generation: generation)
            }
            switch result {
            case let .unverified(transaction, entitlement, error):
                logUnverified(error: error)
                unverifiedKeys.insert(PurchaseKey(transaction))
                if let entitlement {
                    unverifiedEntitlements.insert(entitlement)
                }
            case let .verified(transaction, entitlement):
                guard let entitlement, transaction.productType != .consumable else {
                    continue
                }
                guard let resolution = resolution(of: transaction, source: .currentEntitlements) else {
                    logUnsupported(transaction)
                    continue
                }
                if !alreadyFinished.contains(transaction.id) {
                    transactionsToFinish[transaction.id] = transaction
                }
                let key = PurchaseKey(transaction)
                let candidate = ProductRecord(
                    transaction,
                    disposition: resolution == .grant ? .granting(entitlement, .settled) : .withdrawn
                )
                if let prior = records[key], prior.isWithdrawn, candidate.order(relativeTo: prior) != .newer {
                    continue
                }
                if let existing = snapshot[key], candidate.order(relativeTo: existing) == .older {
                    continue
                }
                snapshot[key] = candidate
            }
        }
        guard generation == entitlementRefreshGeneration, !Task.isCancelled else {
            return abandonPass(generation: generation)
        }

        let now = store.now()
        var updated = records
        for (key, prior) in records where snapshot[key] == nil && prior.isGranting {
            let isRetainedDelivery = pendingRetention[key] == prior.revision
            let isUnverifiedThisPass = unverifiedKeys.contains(key) && prior.activeEntitlement(at: now) != nil
            if !isRetainedDelivery, !isUnverifiedThisPass {
                updated[key] = prior.with(disposition: .absent)
            }
        }
        for (key, candidate) in snapshot {
            if let prior = records[key], candidate.order(relativeTo: prior) == .older {
                // A delivered grant outranks an older row from a lagging snapshot, and an active newer settled grant
                // is not downgraded by an older eligible current member or an older signed revision of the same
                // transaction.
                let isRetainedDelivery = prior.isGranting && pendingRetention[key] == prior.revision
                let isNewerSettledGrant = prior.isSettledGranting
                    && prior.activeEntitlement(at: now) != nil
                    && (candidate.isGranting || candidate.revision.transactionID == prior.revision.transactionID)
                if isRetainedDelivery || isNewerSettledGrant {
                    continue
                }
            }
            updated[key] = candidate
        }
        records = updated
        pendingRetention = [:]
        opaqueEntitlements.formIntersection(unverifiedEntitlements)
        reconciliationPass = .idle
        publishAccess(confirming: true)

        // A committed pass settles an unresolved delivery unless it could not verify that delivery's source.
        if let unresolved, !alreadyFinished.contains(unresolved.id), !unverifiedKeys.contains(PurchaseKey(unresolved)) {
            transactionsToFinish[unresolved.id] = unresolved
        }
        configuration.logDebug("Finished loading and resolving current entitlements.")
        return transactionsToFinish.values.map(Self.finish)
    }

    private func resolution(
        of transaction: any EntitlementTransaction,
        source: ResolutionSource
    ) -> TransactionResolution? {
        guard !transaction.isUpgraded else {
            return .preserve
        }
        guard transaction.revocationDate == nil else {
            return .withdraw
        }
        guard let expiration = transaction.expirationDate else {
            return transaction.productType == .nonRenewable ? nil : .grant
        }
        guard expiration <= store.now() else {
            return .grant
        }
        if transaction.productType == .autoRenewable {
            return source == .currentEntitlements ? .grant : .preserve
        }
        return .withdraw
    }
}

extension EntitlementAuthority {
    /// The published entitlement state and the provenance behind it, updated atomically from one snapshot.
    private struct Access {
        let entitlements: EntitlementState
        let entitlementOwnerships: [Entitlement: Set<Transaction.OwnershipType>]
        let hasConfirmedEntitlements: Bool
        let productExpirations: [String: Date]
        let productOwnerships: [String: Set<Transaction.OwnershipType>]
        let purchasedProductIDs: Set<String>

        func hasSameSuccessfulEntitlements(as other: Access) -> Bool {
            switch (entitlements, other.entitlements) {
            case let (.completed(.success(current)), .completed(.success(updated))): current == updated
            default: false
            }
        }
    }
}

private struct AccessMutations: OptionSet {
    static let entitlements = Self(rawValue: 1 << 0)
    static let hasConfirmedEntitlements = Self(rawValue: 1 << 1)
    static let purchasedProductIDs = Self(rawValue: 1 << 2)
    static let productOwnerships = Self(rawValue: 1 << 3)
    static let entitlementOwnerships = Self(rawValue: 1 << 4)
    static let productExpirations = Self(rawValue: 1 << 5)

    let rawValue: UInt8
}

extension EntitlementAuthority {
    private struct EventOutcome {
        let finishing: Finishing
        let granted: Entitlement?

        init(granted: Entitlement?, finishing: Finishing) {
            self.finishing = finishing
            self.granted = granted
        }
    }
}

extension EntitlementAuthority {
    private enum Finishing: Equatable {
        /// Schedule finishing once a committed reconciliation settles the transaction's source.
        case afterConfirmation
        /// Leave the transaction for other code or a later delivery.
        case never
        /// Schedule finishing immediately because the delivery's outcome is settled.
        case now
    }
}

extension EntitlementAuthority {
    /// Cached Observation key paths so hot generic property reads avoid reconstructing them dynamically.
    @MainActor
    private struct KeyPaths {
        let entitlements: KeyPath<EntitlementAuthority<Entitlement>, EntitlementState> = \.entitlements
        let entitlementOwnerships: KeyPath<
            EntitlementAuthority<Entitlement>,
            [Entitlement: Set<Transaction.OwnershipType>]
        > = \.entitlementOwnerships
        let hasConfirmedEntitlements: KeyPath<EntitlementAuthority<Entitlement>, Bool> = \.hasConfirmedEntitlements
        let isStarted: KeyPath<EntitlementAuthority<Entitlement>, Bool> = \.isStarted
        let productExpirations: KeyPath<EntitlementAuthority<Entitlement>, [String: Date]> = \.productExpirations
        let productOwnerships: KeyPath<
            EntitlementAuthority<Entitlement>,
            [String: Set<Transaction.OwnershipType>]
        > = \.productOwnerships
        let products: KeyPath<EntitlementAuthority<Entitlement>, AsyncResult<[Product], any Swift.Error>> = \.products
        let purchasedProductIDs: KeyPath<EntitlementAuthority<Entitlement>, Set<String>> = \.purchasedProductIDs
        let purchasingProductIDs: KeyPath<EntitlementAuthority<Entitlement>, Set<String>> = \.purchasingProductIDs
        let subscriptionStatuses: KeyPath<
            EntitlementAuthority<Entitlement>,
            [Entitlement.ProductIdentifier: EntitlementSubscriptionStatus<Entitlement>]
        > = \.subscriptionStatuses
    }
}

extension EntitlementAuthority {
    /// Identifies one subscription status lane by subscription group (falling back to product identifier) and
    /// ownership type, so in-group plan changes supersede older products while personal and shared subscriptions
    /// coexist independently.
    private struct SubscriptionStatusKey: Hashable {
        let groupOrProductKey: String
        let ownershipType: Transaction.OwnershipType

        init(_ status: EntitlementSubscriptionStatus<Entitlement>) {
            groupOrProductKey = status.subscriptionGroupID ?? status.productIdentifier.id
            ownershipType = status.ownershipType
        }
    }
}

extension EntitlementAuthority {
    /// Identifies one source of a product's support, such as the person's own purchase or a family member's purchase.
    private struct PurchaseKey: Hashable {
        let ownershipType: Transaction.OwnershipType
        let productID: String

        init(_ transaction: any EntitlementTransaction) {
            ownershipType = transaction.ownershipType
            productID = transaction.productID
        }
    }
}

extension EntitlementAuthority {
    /// The latest accepted evidence for one purchase source.
    private struct ProductRecord {
        let disposition: Disposition
        let nonRenewingCutoff: Date?
        let purchaseDate: Date
        let reportedExpirationDate: Date?
        let revision: Revision

        var isAwaitingConfirmation: Bool {
            if case .granting(_, .awaitingConfirmation) = disposition {
                return true
            }
            return false
        }

        var isGranting: Bool {
            if case .granting = disposition {
                return true
            }
            return false
        }

        var isSettledGranting: Bool {
            if case .granting(_, .settled) = disposition {
                return true
            }
            return false
        }

        var isWithdrawn: Bool {
            if case .withdrawn = disposition {
                return true
            }
            return false
        }

        init(_ transaction: any EntitlementTransaction, disposition: Disposition) {
            self.disposition = disposition
            nonRenewingCutoff = transaction.productType == .nonRenewable ? transaction.expirationDate : nil
            purchaseDate = transaction.purchaseDate
            reportedExpirationDate = transaction.expirationDate
            revision = Revision(transaction)
        }

        private init(
            disposition: Disposition,
            nonRenewingCutoff: Date?,
            purchaseDate: Date,
            reportedExpirationDate: Date?,
            revision: Revision
        ) {
            self.disposition = disposition
            self.nonRenewingCutoff = nonRenewingCutoff
            self.purchaseDate = purchaseDate
            self.reportedExpirationDate = reportedExpirationDate
            self.revision = revision
        }

        func activeEntitlement(at date: Date) -> Entitlement? {
            guard case let .granting(entitlement, _) = disposition else {
                return nil
            }
            if let nonRenewingCutoff, nonRenewingCutoff <= date {
                return nil
            }
            return entitlement
        }

        /// Orders `transaction` relative to `self`, returning `.newer` when `transaction` is more recent.
        func order(of transaction: any EntitlementTransaction) -> EvidenceOrder {
            Self.order(
                revision: Revision(transaction),
                purchaseDate: transaction.purchaseDate,
                relativeTo: self
            )
        }

        /// Orders distinct purchases by purchase date and revisions of one transaction by signing date.
        func order(relativeTo other: ProductRecord) -> EvidenceOrder {
            Self.order(revision: revision, purchaseDate: purchaseDate, relativeTo: other)
        }

        func with(disposition: Disposition) -> ProductRecord {
            ProductRecord(
                disposition: disposition,
                nonRenewingCutoff: nonRenewingCutoff,
                purchaseDate: purchaseDate,
                reportedExpirationDate: reportedExpirationDate,
                revision: revision
            )
        }

        private static func order(
            revision: Revision,
            purchaseDate: Date,
            relativeTo other: ProductRecord
        ) -> EvidenceOrder {
            let lhs: Date
            let rhs: Date
            if revision.transactionID == other.revision.transactionID {
                (lhs, rhs) = (revision.signedDate, other.revision.signedDate)
            } else {
                (lhs, rhs) = (purchaseDate, other.purchaseDate)
            }
            if lhs < rhs {
                return .older
            }
            return lhs > rhs ? .newer : .equal
        }
    }
}

extension EntitlementAuthority {
    private enum Confirmation: Equatable {
        /// A past-expiry auto-renewable update advanced a granting head before a committed reconciliation settled it.
        case awaitingConfirmation
        /// A verified grant, upgraded update, or committed reconciliation settled the granting head.
        case settled
    }
}

extension EntitlementAuthority {
    private enum Disposition {
        /// A completed reconciliation omitted the source. A later current member may restore it.
        case absent
        /// The source grants the entitlement, paired with whether its head is settled or awaiting confirmation.
        case granting(Entitlement, Confirmation)
        /// Signed evidence, such as a refund, an upgraded current member, or an elapsed cutoff, ended the source's
        /// support.
        case withdrawn
    }
}

extension EntitlementAuthority {
    private enum EvidenceOrder {
        case equal
        case newer
        case older
    }
}

extension EntitlementAuthority {
    /// Tracks which live reconciliation pass owns publication of any deferred withdrawal.
    private enum ReconciliationPass {
        /// No live reconciliation pass owns the current generation and no deferred withdrawal awaits publication.
        case idle
        /// An event recorded or superseded a deferred withdrawal before a replacement reconciliation claimed ownership.
        case awaitingClaim
        /// The in-flight pass for `generation` owns the current generation and any deferred withdrawal.
        case active(generation: Int, publishesDeferredWithdrawalOnCancel: Bool)

        var hasDeferredWithdrawal: Bool {
            switch self {
            case .idle: false
            case .awaitingClaim: true
            case let .active(_, publishesDeferredWithdrawalOnCancel): publishesDeferredWithdrawalOnCancel
            }
        }
    }
}

extension EntitlementAuthority {
    private enum ResolutionSource: Equatable {
        case currentEntitlements
        case transactionEvent
    }
}

extension EntitlementAuthority {
    /// One signed revision of one transaction.
    private struct Revision: Hashable {
        let signedDate: Date
        let transactionID: UInt64

        init(_ transaction: any EntitlementTransaction) {
            signedDate = transaction.signedDate
            transactionID = transaction.id
        }
    }
}

extension EntitlementAuthority {
    /// StoreKit I/O operations used by the authority.
    package struct StoreBoundary: Sendable {
        package typealias EntitlementStream = any AsyncSequence<EntitlementTransactionResult<Entitlement>, Never>
            & Sendable
        package typealias StatusStream = any AsyncSequence<EntitlementSubscriptionStatus<Entitlement>?, Never>
            & Sendable
        package typealias TransactionUpdateStream = any AsyncSequence<
            @Sendable () -> EntitlementTransactionResult<Entitlement>, Never
        > & Sendable

        let currentEntitlements: @Sendable () -> EntitlementStream
        let loadProducts: @Sendable (Set<String>) async throws -> [Product]
        let now: @Sendable () -> Date
        let statusUpdates: @Sendable () -> StatusStream
        let transactionUpdates: @Sendable () -> TransactionUpdateStream

        package init(
            currentEntitlements: @escaping @Sendable () -> EntitlementStream,
            loadProducts: @escaping @Sendable (Set<String>) async throws -> [Product],
            now: @escaping @Sendable () -> Date = { .now },
            statusUpdates: @escaping @Sendable () -> StatusStream,
            transactionUpdates: @escaping @Sendable () -> TransactionUpdateStream
        ) {
            self.currentEntitlements = currentEntitlements
            self.loadProducts = loadProducts
            self.now = now
            self.statusUpdates = statusUpdates
            self.transactionUpdates = transactionUpdates
        }

        static func live(
            nonRenewingSubscriptionExpirationDate: @escaping @Sendable (Transaction) -> Date?
        ) -> Self {
            let map: @Sendable (VerificationResult<Transaction>) -> EntitlementTransactionResult<Entitlement> = {
                EntitlementTransactionResult(
                    $0,
                    nonRenewingSubscriptionExpirationDate: nonRenewingSubscriptionExpirationDate
                )
            }
            return Self(
                currentEntitlements: { Transaction.currentEntitlements.map(map) },
                loadProducts: { try await Product.products(for: $0) },
                statusUpdates: { Product.SubscriptionInfo.Status.updates.map(EntitlementSubscriptionStatus.init) },
                // Defer mapping until after the observer task verifies cancellation and ownership.
                transactionUpdates: { Transaction.updates.map { result in { map(result) } } }
            )
        }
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
    /// Bypasses `loadCachedEntitlements` on initialization without writing to the cache, starts with an empty loaded
    /// product list, no purchase attribution (`hasPurchased(_:)` returns `false`), and `hasConfirmedEntitlements` set
    /// to `false`, and does not start StoreKit observation. Transactions or refreshes it later processes update its
    /// state like any other authority.
    ///
    /// - Parameter configuration: The app-specific configuration to keep on the authority.
    public static func locked(configuration: Configuration) -> EntitlementAuthority {
        unlocked(with: [], configuration: configuration)
    }

    /// Creates a debug authority with the supplied entitlements active.
    ///
    /// Bypasses `loadCachedEntitlements` on initialization without writing to the cache, starts with an empty loaded
    /// product list, no purchase attribution (`hasPurchased(_:)` returns `false`), and `hasConfirmedEntitlements` set
    /// to `false`, and does not start StoreKit observation. Transactions or refreshes the authority later processes
    /// update its state like any other authority, and a completed reconciliation settles the supplied entitlements
    /// against current StoreKit state.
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
            configuration: configuration,
            store: .live(nonRenewingSubscriptionExpirationDate: configuration.nonRenewingSubscriptionExpirationDate)
        )
    }
}

#endif
