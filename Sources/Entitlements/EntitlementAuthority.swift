//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

public import AsyncResult
public import Foundation
public import Observation
public import StoreKit

/// Loads StoreKit products, observes transactions, and exposes the active entitlement set.
///
/// `EntitlementAuthority` is the `@MainActor`, `@Observable` runtime access point for entitlement-backed features.
/// Apps create one authority for their `StoreEntitlement` type, install it in the SwiftUI environment or observe it
/// from UIKit, AppKit, or `Observations`, and start it during app launch or another appropriate lifecycle boundary.
/// Deallocating the authority stops StoreKit observation automatically.
@MainActor
@Observable
public final class EntitlementAuthority<Entitlement> where Entitlement: StoreEntitlement {
    /// The configuration type used by this authority.
    public typealias Configuration = EntitlementAuthorityConfiguration<Entitlement>

    private let configuration: Configuration
    private let isInert: Bool
    private let keyPaths: KeyPaths
    private let store: StoreBoundary

    @ObservationIgnored
    private var entitlementRefreshGeneration = 0

    @ObservationIgnored
    private var lastAppliedProductGeneration = 0

    @ObservationIgnored
    private var lifecycleMountCount = 0

    @ObservationIgnored
    private var lifecycleStartupTask: Task<Void, Never>?

    @ObservationIgnored
    private var liveStatusKeysSinceStart: Set<SubscriptionStatusKey> = []

    @ObservationIgnored
    private var observationTask: Task<Void, Never>?

    @ObservationIgnored
    private var opaqueEntitlements: Set<Entitlement>

    @ObservationIgnored
    private var pendingRetention: [PurchaseKey: Revision] = [:]

    @ObservationIgnored
    private var productRefreshGeneration = 0

    @ObservationIgnored
    private var productsByID: [String: Product] = [:]

    @ObservationIgnored
    private var reconciliationPass: ReconciliationPass = .idle

    @ObservationIgnored
    private var records: [PurchaseKey: ProductRecord] = [:]

    @ObservationIgnored
    private var statusObservationTask: Task<Void, Never>?

    @ObservationIgnored
    private var statusSeedGeneration = 0

    @ObservationIgnored
    private var storedAccess: Access

    @ObservationIgnored
    private var storedActivePurchaseCounts: [String: Int] = [:]

    @ObservationIgnored
    private var storedIsStarted = false

    @ObservationIgnored
    private var storedProducts: AsyncResult<[Product], any Swift.Error>

    @ObservationIgnored
    private var storedSubscriptionStatuses: [Entitlement.ProductIdentifier: EntitlementSubscriptionStatus<Entitlement>] = [:]

    @ObservationIgnored
    private var storefrontObservationTask: Task<Void, Never>?

    @ObservationIgnored
    private var subscriptionStatusRecords: [SubscriptionStatusKey: EntitlementSubscriptionStatus<Entitlement>] = [:]

    /// The currently known entitlement state.
    ///
    /// Starts with the app's cached state for `init(configuration:)`, and publishes atomically with
    /// `hasConfirmedEntitlements`, `hasActivePurchase(of:)`, ownership provenance, and expiration provenance as
    /// StoreKit transactions and reconciliations resolve, notifying entitlement observers only when entitlement state
    /// changes. An in-progress state counts as not entitled.
    public var entitlements: AsyncResult<Set<Entitlement>, Never> {
        access(keyPath: keyPaths.entitlements)
        return storedAccess.entitlements
    }

    /// Whether a StoreKit current-entitlements reconciliation has committed a completed snapshot during this session.
    ///
    /// Starts as `false` for `init(configuration:)` (regardless of whether cached entitlements were loaded) and `true`
    /// for `#if DEBUG` preview authorities. Transitions to `true` only when a StoreKit reconciliation completes without
    /// being cancelled or superseded, and publishes atomically with `entitlements` and provenance state on its own
    /// Observation key path.
    public var hasConfirmedEntitlements: Bool {
        access(keyPath: keyPaths.hasConfirmedEntitlements)
        return storedAccess.hasConfirmedEntitlements
    }

    /// Whether any purchase routed through `EntitlementsUI`'s purchase helpers is currently in flight for this
    /// authority.
    ///
    /// Tracks SwiftUI `PurchaseAction` and UIKit/AppKit `purchase(_:confirmIn:options:)` calls while awaiting StoreKit
    /// and `process(_:)`. Native StoreKit merchandising views (`ProductView`, `StoreView`, `SubscriptionStoreView`),
    /// offer-code redemption, and direct `Product.purchase(...)` calls do not update this property. Participates in
    /// Observation on its own key path so purchase activity does not invalidate entitlement or product observers.
    public var isPurchasing: Bool {
        !activePurchaseCounts.isEmpty
    }

    /// Whether the authority is observing StoreKit transaction, subscription status, and storefront updates.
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
    /// across later in-flight or failed refreshes. `product(for:)` returns `nil` and `products(for:)` returns an empty
    /// array before an initial load succeeds or after a failed initial load.
    public private(set) var products: AsyncResult<[Product], any Swift.Error> {
        get {
            access(keyPath: keyPaths.products)
            return storedProducts
        }
        set {
            withMutation(keyPath: keyPaths.products) {
                storedProducts = newValue
                productsByID = newValue.success.map(Self.indexProducts) ?? [:]
            }
        }
    }

    /// The latest subscription status snapshots seeded from `Product.SubscriptionInfo.Status.all` and updated from
    /// `Product.SubscriptionInfo.Status.updates`, keyed by product identifier.
    ///
    /// Tracked per subscription group and ownership type so in-group plan changes supersede the previous product
    /// instead of leaving stale entries, while personal and Family Sharing subscriptions for the same product coexist
    /// without overwriting each other (selecting the highest-priority state per product). Starts empty and notifies
    /// observers on its own Observation key path only when the published snapshot map changes.
    public var subscriptionStatuses: [Entitlement.ProductIdentifier: EntitlementSubscriptionStatus<Entitlement>] {
        access(keyPath: keyPaths.subscriptionStatuses)
        return storedSubscriptionStatuses
    }

    /// Whether the authority currently holds a transaction observation task, for package-level lifecycle tests.
    package var isObservingTransactionUpdates: Bool {
        observationTask != nil
    }

    private var activeEntitlements: Set<Entitlement> {
        entitlements.value ?? []
    }

    private var activePurchaseCounts: [String: Int] {
        access(keyPath: keyPaths.activePurchaseCounts)
        return storedActivePurchaseCounts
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

    /// Creates an authority with app-specific persistence, logging, and StoreKit policy.
    ///
    /// Defaults to `.ephemeral()`, which starts with `.inProgress` entitlements and discards cache writes. Loads
    /// initial cached entitlements synchronously from `configuration` without writing them back to storage or starting
    /// StoreKit observation. Cached entitlements grant access immediately with no product attribution until StoreKit
    /// confirms them, and `products` starts as `.inProgress`. Call `start()` to begin loading products and observing
    /// StoreKit updates.
    ///
    /// - Parameter configuration: The configuration to use for persistence, logging, and StoreKit behavior. Defaults to
    ///   `.ephemeral()`.
    public convenience init(configuration: Configuration = .ephemeral()) {
        self.init(
            configuration: configuration,
            store: .live(nonRenewingSubscriptionExpirationDate: configuration.nonRenewingSubscriptionExpirationDate)
        )
    }

    package convenience init(configuration: Configuration, store: StoreBoundary) {
        self.init(
            access: Access(initialEntitlements: configuration.loadCachedEntitlements()),
            products: .inProgress,
            subscriptionStatusRecords: [:],
            configuration: configuration,
            store: store,
            isInert: false
        )
    }

    fileprivate init(
        access: Access,
        products: AsyncResult<[Product], any Swift.Error>,
        subscriptionStatusRecords: [SubscriptionStatusKey: EntitlementSubscriptionStatus<Entitlement>],
        configuration: Configuration,
        store: StoreBoundary,
        isInert: Bool
    ) {
        self.configuration = configuration
        self.isInert = isInert
        self.store = store
        keyPaths = KeyPaths()
        storedAccess = access
        storedProducts = products
        self.subscriptionStatusRecords = subscriptionStatusRecords
        storedSubscriptionStatuses = Self.publishedSubscriptionStatuses(from: subscriptionStatusRecords)
        if let loadedProducts = products.success {
            productsByID = Self.indexProducts(loadedProducts)
        }
        opaqueEntitlements = access.entitlements.value ?? []
    }

    isolated deinit {
        lifecycleStartupTask?.cancel()
        observationTask?.cancel()
        statusObservationTask?.cancel()
        storefrontObservationTask?.cancel()
    }

    /// Returns the expiration date of active attributed access for the product, if any.
    ///
    /// For auto-renewable subscriptions this reflects the transaction's reported `expirationDate` even during billing
    /// grace. For non-renewing subscriptions this reflects the app-supplied cutoff date. When multiple active ownership
    /// records grant access for the same product, returns `nil` if any active record is non-expiring, and otherwise
    /// returns the latest expiration date among them. Returns `nil` when access is inactive, non-expiring (such as a
    /// non-consumable purchase), or backed only by unattributed cached entitlements.
    ///
    /// Reads participate in Observation on their own key path and publish atomically with `entitlements`.
    ///
    /// - Parameter productIdentifier: The product identifier to inspect.
    public func expirationDate(for productIdentifier: Entitlement.ProductIdentifier) -> Date? {
        productExpirations[productIdentifier.rawValue]
    }

    /// Returns whether the entitlement is active.
    ///
    /// An in-progress entitlement state is treated as not entitled.
    ///
    /// - Parameter entitlement: The entitlement to evaluate.
    public func has(_ entitlement: Entitlement) -> Bool {
        activeEntitlements.contains(entitlement)
    }

    /// Returns whether at least one of the supplied entitlements is active.
    ///
    /// An in-progress entitlement state is treated as not entitled.
    ///
    /// - Parameter entitlements: The entitlements to evaluate.
    public func has(anyOf entitlements: Set<Entitlement>) -> Bool {
        !activeEntitlements.isDisjoint(with: entitlements)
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
    /// Access restored from the app's cache has no product attribution until StoreKit confirms it. Reads participate in
    /// Observation, publish atomically with `entitlements`, and notify purchase observers only when personal purchase
    /// attribution changes.
    ///
    /// - Parameter productIdentifier: The product to evaluate.
    public func hasActivePurchase(of productIdentifier: Entitlement.ProductIdentifier) -> Bool {
        purchasedProductIDs.contains(productIdentifier.rawValue)
    }

    /// Returns whether the feature is available through its StoreKit entitlements.
    ///
    /// Available only for features with no `AlternativeCondition`. To check only StoreKit entitlements on a
    /// conditional feature, call `has(anyOf: feature.entitlements)`.
    ///
    /// - Parameter feature: The feature to evaluate.
    @inlinable
    public func isEntitled<Feature>(
        to feature: Feature
    ) -> Bool where Feature: EntitlementFeature<Entitlement>, Feature.AlternativeCondition == Never {
        hasStoreKitAccess(to: feature)
    }

    /// Returns whether the feature is available through StoreKit entitlements or the alternative condition.
    ///
    /// Evaluates the alternative condition only when StoreKit entitlements do not grant access, including while
    /// entitlement state is in progress.
    ///
    /// - Parameter feature: The feature to evaluate.
    /// - Parameter alternativeCondition: The app-defined condition to evaluate when StoreKit entitlements are absent.
    @inlinable
    public func isEntitled<Feature>(
        to feature: Feature,
        given alternativeCondition: Feature.AlternativeCondition
    ) -> Bool where Feature: EntitlementFeature<Entitlement> {
        hasStoreKitAccess(to: feature) || feature.isUnlocked(by: alternativeCondition)
    }

    /// Returns whether active attributed access for the entitlement comes from Family Sharing without a personal
    /// purchase.
    ///
    /// Returns `true` when active attributed access for `entitlement` includes `.familyShared` and does not include
    /// `.purchased`. Returns `false` when the entitlement is inactive, backed by a personal purchase (even alongside a
    /// family-shared purchase), or backed only by unattributed cache. Reads participate in Observation on entitlement
    /// ownership state and publish atomically with `entitlements`.
    ///
    /// - Parameter entitlement: The entitlement to evaluate.
    public func isFamilyShared(_ entitlement: Entitlement) -> Bool {
        let ownerships = ownershipTypes(for: entitlement)
        return ownerships.contains(.familyShared) && !ownerships.contains(.purchased)
    }

    /// Returns whether a purchase of the entitlement's preferred product is currently in flight through
    /// `EntitlementsUI`'s purchase helpers.
    ///
    /// Tracks SwiftUI `PurchaseAction` and UIKit/AppKit `purchase(_:confirmIn:options:)` calls; native StoreKit
    /// merchandising views, offer-code redemption, and direct `Product.purchase(...)` calls do not update this state.
    /// Reads participate in Observation on the authority's in-flight purchase state.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product to evaluate.
    @inlinable
    public func isPurchasing(_ entitlement: Entitlement) -> Bool {
        isPurchasing(entitlement.preferredProductIdentifier)
    }

    /// Returns whether a purchase of the feature's preferred entitlement's product is currently in flight through
    /// `EntitlementsUI`'s purchase helpers.
    ///
    /// Tracks SwiftUI `PurchaseAction` and UIKit/AppKit `purchase(_:confirmIn:options:)` calls; native StoreKit
    /// merchandising views, offer-code redemption, and direct `Product.purchase(...)` calls do not update this state.
    /// Reads participate in Observation on the authority's in-flight purchase state.
    ///
    /// - Parameter feature: The feature whose preferred entitlement determines the product.
    @inlinable
    public func isPurchasing(_ feature: some EntitlementFeature<Entitlement>) -> Bool {
        isPurchasing(feature.entitlementRequirement.preferredEntitlement)
    }

    /// Returns whether a purchase of the supplied product identifier is currently in flight through
    /// `EntitlementsUI`'s purchase helpers.
    ///
    /// Tracks SwiftUI `PurchaseAction` and UIKit/AppKit `purchase(_:confirmIn:options:)` calls; native StoreKit
    /// merchandising views, offer-code redemption, and direct `Product.purchase(...)` calls do not update this state.
    /// Reads participate in Observation on the authority's in-flight purchase state.
    ///
    /// - Parameter productIdentifier: The product identifier to evaluate.
    public func isPurchasing(_ productIdentifier: Entitlement.ProductIdentifier) -> Bool {
        activePurchaseCounts[productIdentifier.rawValue] != nil
    }

    /// Returns the active attributed ownership types currently granting the entitlement across all active records.
    ///
    /// Returns an empty set when the entitlement is inactive or when access comes only from unattributed cache. Reads
    /// participate in Observation on entitlement ownership state and publish atomically with `entitlements`.
    ///
    /// - Parameter entitlement: The entitlement to inspect.
    public func ownershipTypes(for entitlement: Entitlement) -> Set<Transaction.OwnershipType> {
        entitlementOwnerships[entitlement] ?? []
    }

    /// Returns the active attributed ownership types currently granting access for the product.
    ///
    /// Returns an empty set when the product does not currently grant access or when access comes only from
    /// unattributed cache. Reads participate in Observation on product ownership state and publish atomically with
    /// `entitlements`.
    ///
    /// - Parameter productIdentifier: The product identifier to inspect.
    public func ownershipTypes(
        for productIdentifier: Entitlement.ProductIdentifier
    ) -> Set<Transaction.OwnershipType> {
        productOwnerships[productIdentifier.rawValue] ?? []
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
        guard !isInert else {
            return
        }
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
    /// eligible to grant updates `entitlements` immediately, records `hasActivePurchase(of:)` only for the person's own
    /// purchase (not Family Sharing or other non-purchased ownership), updates ownership and expiration provenance
    /// atomically, and schedules `Transaction.finish()` without awaiting its completion. The authority writes the cache
    /// only when entitlement state changes (including transitioning from `.inProgress` to `.completed(.success(_))`),
    /// notifies each observation domain only when its state changes, and skips both cache writes and observable updates
    /// when none of `entitlements`, `hasConfirmedEntitlements`, `hasActivePurchase(of:)`, ownership provenance, or
    /// expiration provenance changes. Unmapped transactions, consumables, unverified transactions, and otherwise active
    /// non-renewing subscriptions without an app-supplied expiration date grant nothing and stay unfinished, while
    /// revoked or upgraded non-renewing transactions still settle and are scheduled to finish.
    ///
    /// When `shouldLoadCurrentEntitlementsFromStoreKit` returns `true`, the authority also reconciles against
    /// `Transaction.currentEntitlements` after handling the transaction so superseded tiers and stale cached
    /// entitlements are pruned. A direct grant stays published through that reconciliation even if
    /// `Transaction.currentEntitlements` does not include it yet. Cancelling the task during reconciliation discards
    /// partial snapshot changes while preserving any already-published grant.
    ///
    /// - Parameter verificationResult: The transaction verification result returned by StoreKit.
    public func process(_ verificationResult: VerificationResult<Transaction>) async {
        guard !isInert else {
            return
        }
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
        return productsByID[productIdentifier.rawValue]
    }

    /// Returns the loaded StoreKit products matching the supplied product identifiers, preserving caller order.
    ///
    /// Identifiers that are not currently loaded are omitted. Reads participate in Observation through `products`, and
    /// previously loaded products remain intact across later in-flight or failed refreshes.
    ///
    /// - Parameter productIdentifiers: The ordered product identifiers to look up.
    public func products(for productIdentifiers: some Collection<Entitlement.ProductIdentifier>) -> [Product] {
        access(keyPath: keyPaths.products)
        return productIdentifiers.compactMap { productsByID[$0.rawValue] }
    }

    /// Reloads current StoreKit entitlements and publishes the completed snapshot in one update.
    ///
    /// Does nothing when the configuration's `shouldLoadCurrentEntitlementsFromStoreKit` closure returns `false`. A
    /// completed pass prunes stale cached entitlements, omitted purchases, and superseded subscription tiers,
    /// publishes `entitlements`, `hasConfirmedEntitlements`, `hasActivePurchase(of:)`, ownership provenance, and
    /// expiration provenance atomically from one snapshot when any domain changes (notifying each domain only when it
    /// changes), and writes the cache only when entitlement state changes (including transitioning from `.inProgress`
    /// to `.completed(.success(_))`).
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
        guard !isInert else {
            return
        }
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
        guard !isInert else {
            return
        }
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
    /// Use this for explicit restore-purchases UI, since the default `AppStore.sync()` may prompt for authentication.
    /// Runs the configuration's `syncPurchasesWithAppStore` closure before calling `refreshEntitlements()`. If syncing
    /// fails, the error is thrown without refreshing entitlements. Reloading still respects
    /// `shouldLoadCurrentEntitlementsFromStoreKit`.
    ///
    /// - Throws: An error thrown while syncing purchases with the App Store.
    public func restorePurchases() async throws {
        guard !isInert else {
            return
        }
        configuration.logDebug("Syncing purchases with the App Store...")
        try await configuration.syncPurchasesWithAppStore()
        await refreshEntitlements()
        configuration.logDebug("Finished syncing purchases with the App Store.")
    }

    /// Starts product loading, subscription status seeding, and StoreKit update observation.
    ///
    /// Call from an app lifecycle task or attach `View.entitlementAuthority(_:)`. Calling `start()` while already
    /// started or from an already-cancelled task returns immediately without starting observation or loading state. The
    /// authority remains usable before `start()` completes, though its product and entitlement state may still be in
    /// progress.
    ///
    /// Startup begins observing `Transaction.updates`, `Product.SubscriptionInfo.Status.updates`, and
    /// `Storefront.updates`, then runs `refreshProducts()`, `refreshEntitlements()`, and initial subscription status
    /// seeding from `Product.SubscriptionInfo.Status.all` concurrently unless `stop()` is called during startup (such
    /// as from a debug log callback). Cancelling the task awaiting `start()` cancels those initial loads while the
    /// observers continue until `stop()` is called or the authority is deallocated.
    ///
    /// While started, incoming transactions are processed as they arrive, subscription status updates refresh
    /// `subscriptionStatuses` and trigger `refreshEntitlements()`, and storefront changes trigger `refreshProducts()`.
    /// Those observer tasks hold the authority weakly while waiting for updates (so deallocating the authority stops
    /// observation automatically) and retain it while processing an emitted update.
    public func start() async {
        guard !isInert, !storedIsStarted, !Task.isCancelled else {
            return
        }

        isStarted = true
        liveStatusKeysSinceStart = []
        statusSeedGeneration += 1
        let seedGeneration = statusSeedGeneration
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
            $0.addTask {
                [self] in
                await seedSubscriptionStatuses(generation: seedGeneration)
            }
        }
    }

    /// Stops observing StoreKit transaction, subscription status, and storefront updates.
    ///
    /// Safe to call when already stopped. Stopping does not clear loaded products, previously published entitlements,
    /// subscription statuses, or caller-initiated refreshes (including `start()`'s initial loads once they have begun).
    /// Stopping cancels all observer tasks along with any reconciliation or storefront-triggered product refresh
    /// currently running inside them, discarding an unfinished entitlement snapshot while preserving already-published
    /// grants and publishing any deferred withdrawal that cancelled pass owned. Calling `stop()` reentrantly during
    /// startup before those initial loads begin skips them. Call `start()` again later to resume observation.
    public func stop() {
        guard !isInert else {
            return
        }
        observationTask?.cancel()
        observationTask = nil
        statusObservationTask?.cancel()
        statusObservationTask = nil
        storefrontObservationTask?.cancel()
        storefrontObservationTask = nil
        isStarted = false
    }

    /// Returns the latest passively observed subscription status snapshot for the entitlement, if any.
    ///
    /// Searches observed statuses whose `entitlement` matches, preferring active or recovering states (`.subscribed`,
    /// `.inGracePeriod`, `.inBillingRetryPeriod`) over `.expired` and `.revoked`, and breaking ties by preferring
    /// `entitlement.preferredProductIdentifier`, then personal (`.purchased`) ownership, then ascending
    /// `productIdentifier.rawValue`. Reads participate in Observation through `subscriptionStatuses`.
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
            guard storedProducts.isSuccess else {
                configuration.logDebug("Failed to load products: \(error)")
                products = .completed(.failure(error))
                return
            }
            // A transient refresh failure must not break purchases for products already loaded this session.
            configuration.logDebug("Failed to refresh products, keeping previously loaded products: \(error)")
        }
    }

    /// Reserves the next product-load generation, for package-level product-loading tests.
    ///
    /// - Returns: The generation a completed load must present to be applied.
    package func beginProductLoad() -> Int {
        productRefreshGeneration += 1
        return productRefreshGeneration
    }

    /// Records that a purchase for `productID` has started.
    ///
    /// Supports overlapping purchases of the same product via reference counting, publishing an Observation change only
    /// when `productID` enters the in-flight set.
    ///
    /// - Parameter productID: The raw StoreKit product identifier being purchased.
    package func beginPurchase(for productID: String) {
        if let count = storedActivePurchaseCounts[productID] {
            storedActivePurchaseCounts[productID] = count + 1
        } else {
            withMutation(keyPath: keyPaths.activePurchaseCounts) {
                storedActivePurchaseCounts[productID] = 1
            }
        }
    }

    /// Records that a purchase for `productID` has finished.
    ///
    /// Safely clamps at zero if no purchase is recorded for `productID`, and publishes an Observation change only when
    /// the last in-flight purchase for `productID` completes.
    ///
    /// - Parameter productID: The raw StoreKit product identifier whose purchase completed.
    package func endPurchase(for productID: String) {
        guard let count = storedActivePurchaseCounts[productID] else {
            return
        }
        if count <= 1 {
            withMutation(keyPath: keyPaths.activePurchaseCounts) {
                _ = storedActivePurchaseCounts.removeValue(forKey: productID)
            }
        } else {
            storedActivePurchaseCounts[productID] = count - 1
        }
    }

    /// Increments the active SwiftUI lifecycle mount count and schedules startup on the first mount.
    package func mountLifecycle(start: @escaping @MainActor (EntitlementAuthority<Entitlement>) async -> Void) {
        guard !isInert else {
            return
        }
        lifecycleMountCount += 1
        guard lifecycleMountCount == 1 else {
            return
        }
        lifecycleStartupTask?.cancel()
        lifecycleStartupTask = Task { @MainActor [weak self] in
            guard !Task.isCancelled, let self, lifecycleMountCount > 0 else {
                return
            }
            await start(self)
        }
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
        guard !isInert else {
            return []
        }
        return await reconcile(transactions, alreadyFinished: [], confirming: nil)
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
        guard !isInert else {
            return []
        }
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
        guard !isInert else {
            return nil
        }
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

    /// Decrements the active SwiftUI lifecycle mount count and stops the authority when the last mount disappears.
    package func unmountLifecycle() {
        guard !isInert, lifecycleMountCount > 0 else {
            return
        }
        lifecycleMountCount -= 1
        guard lifecycleMountCount == 0 else {
            return
        }
        lifecycleStartupTask?.cancel()
        lifecycleStartupTask = nil
        stop()
    }

    @usableFromInline
    func hasStoreKitAccess(to feature: some EntitlementFeature<Entitlement>) -> Bool {
        let requirement = feature.entitlementRequirement
        if let entitlements = requirement.allEntitlements {
            return has(anyOf: entitlements)
        }
        return has(requirement.preferredEntitlement)
    }

    private nonisolated static func finish(_ transaction: any EntitlementTransaction) -> Task<Void, Never> {
        Task {
            await transaction.finish()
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

    private static func insertIfHigherPriority<Key: Hashable>(
        _ status: EntitlementSubscriptionStatus<Entitlement>,
        for key: Key,
        into statuses: inout [Key: EntitlementSubscriptionStatus<Entitlement>]
    ) {
        if let existing = statuses[key],
            !isHigherPrioritySubscriptionStatus(status, than: existing, preferredProductIdentifier: nil) {
            return
        }
        statuses[key] = status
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
        if lhs.productIdentifier.rawValue != rhs.productIdentifier.rawValue {
            return lhs.productIdentifier.rawValue < rhs.productIdentifier.rawValue
        }
        return lhs.ownershipType.rawValue < rhs.ownershipType.rawValue
    }

    private static func publishedSubscriptionStatuses(
        from records: [SubscriptionStatusKey: EntitlementSubscriptionStatus<Entitlement>]
    ) -> [Entitlement.ProductIdentifier: EntitlementSubscriptionStatus<Entitlement>] {
        var result: [Entitlement.ProductIdentifier: EntitlementSubscriptionStatus<Entitlement>] = [:]
        for status in records.values {
            insertIfHigherPriority(status, for: status.productIdentifier, into: &result)
        }
        return result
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
        storefrontObservationTask?.cancel()
        observationTask = startTransactionObservation(store.transactionUpdates())
        statusObservationTask = startStatusObservation(store.statusUpdates())
        storefrontObservationTask = startStorefrontObservation(store.storefrontUpdates())
        // Logging runs app code that may stop the authority, so the tasks must already be installed to be cancelled.
        configuration.logDebug("Observing transaction updates...")
    }

    private func publishAccess(confirming: Bool = false) {
        if case .awaitingClaim = reconciliationPass {
            reconciliationPass = .idle
        }
        let now = store.now()
        var builder = Access.Builder(baseEntitlements: opaqueEntitlements)
        for (key, record) in records {
            guard let entitlement = record.activeEntitlement(at: now) else {
                continue
            }
            builder.record(
                productID: key.productID,
                entitlement: entitlement,
                ownershipType: key.ownershipType,
                expirationDate: record.reportedExpirationDate
            )
        }
        let granted = builder.entitlements
        let updated = builder.build(hasConfirmedEntitlements: storedAccess.hasConfirmedEntitlements || confirming)
        let entitlementsChanged = storedAccess.entitlements != updated.entitlements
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
            configuration.storeCachedEntitlements(granted)
        }
    }

    private func publishSubscriptionStatuses() {
        let updatedStatuses = Self.publishedSubscriptionStatuses(from: subscriptionStatusRecords)
        if updatedStatuses != storedSubscriptionStatuses {
            withMutation(keyPath: keyPaths.subscriptionStatuses) {
                storedSubscriptionStatuses = updatedStatuses
            }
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

    private func seedSubscriptionStatuses(generation: Int) async {
        guard !Task.isCancelled, generation == statusSeedGeneration else {
            return
        }
        var seeded: [SubscriptionStatusKey: EntitlementSubscriptionStatus<Entitlement>] = [:]
        var unverifiedKeys: Set<SubscriptionStatusKey> = []
        for await batch in store.currentSubscriptionStatuses() {
            guard !Task.isCancelled, generation == statusSeedGeneration else {
                return
            }
            for entry in batch {
                switch entry {
                case let .verified(status):
                    Self.insertIfHigherPriority(status, for: SubscriptionStatusKey(status), into: &seeded)
                case let .unverified(subscriptionGroupID, ownershipType):
                    unverifiedKeys.insert(
                        SubscriptionStatusKey(ownershipType: ownershipType, subscriptionGroupID: subscriptionGroupID)
                    )
                }
            }
        }
        guard !Task.isCancelled, generation == statusSeedGeneration else {
            return
        }
        var changed = false
        for key in Array(subscriptionStatusRecords.keys)
            where seeded[key] == nil && !liveStatusKeysSinceStart.contains(key) && !unverifiedKeys.contains(key) {
            subscriptionStatusRecords.removeValue(forKey: key)
            changed = true
        }
        for (key, status) in seeded where !liveStatusKeysSinceStart.contains(key) {
            if subscriptionStatusRecords[key] != status {
                subscriptionStatusRecords[key] = status
                changed = true
            }
        }
        if changed {
            publishSubscriptionStatuses()
        }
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
                    liveStatusKeysSinceStart.insert(key)
                    if subscriptionStatusRecords[key] != status {
                        subscriptionStatusRecords[key] = status
                        publishSubscriptionStatuses()
                    }
                }
                await refreshEntitlements()
            }
        }
    }

    private func startStorefrontObservation<Updates>(
        _ updates: Updates
    ) -> Task<Void, Never> where Updates: AsyncSequence & Sendable,
        Updates.Element == Void, Updates.Failure == Never {
        Task {
            [weak self] in
            for await _ in updates {
                guard !Task.isCancelled, let self else {
                    return
                }
                await refreshProducts()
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
}

extension EntitlementAuthority {
    /// The published entitlement state and the provenance behind it, updated atomically from one snapshot.
    ///
    /// Separating `.inProgress` from `.resolved` makes impossible states—such as confirmed entitlements or active
    /// purchase provenance paired with `.inProgress`—unrepresentable.
    fileprivate enum Access {
        case inProgress
        case resolved(Resolved)

        struct Resolved {
            let entitlements: Set<Entitlement>
            let entitlementOwnerships: [Entitlement: Set<Transaction.OwnershipType>]
            let hasConfirmedEntitlements: Bool
            let productExpirations: [String: Date]
            let productOwnerships: [String: Set<Transaction.OwnershipType>]
            let purchasedProductIDs: Set<String>
        }

        struct Builder {
            private(set) var entitlements: Set<Entitlement>
            private var entitlementOwnerships: [Entitlement: Set<Transaction.OwnershipType>] = [:]
            private var nonExpiringProductIDs: Set<String> = []
            private var productExpirations: [String: Date] = [:]
            private var productOwnerships: [String: Set<Transaction.OwnershipType>] = [:]
            private var purchasedProductIDs: Set<String> = []

            init(baseEntitlements: Set<Entitlement>) {
                entitlements = baseEntitlements
            }

            mutating func record(
                productID: String,
                entitlement: Entitlement,
                ownershipType: Transaction.OwnershipType,
                expirationDate: Date?
            ) {
                entitlements.insert(entitlement)
                if ownershipType == .purchased {
                    purchasedProductIDs.insert(productID)
                }
                productOwnerships[productID, default: []].insert(ownershipType)
                entitlementOwnerships[entitlement, default: []].insert(ownershipType)
                if let expirationDate {
                    if !nonExpiringProductIDs.contains(productID) {
                        if let existing = productExpirations[productID] {
                            productExpirations[productID] = max(existing, expirationDate)
                        } else {
                            productExpirations[productID] = expirationDate
                        }
                    }
                } else {
                    nonExpiringProductIDs.insert(productID)
                    productExpirations.removeValue(forKey: productID)
                }
            }

            func build(hasConfirmedEntitlements: Bool) -> Access {
                .resolved(
                    Resolved(
                        entitlements: entitlements,
                        entitlementOwnerships: entitlementOwnerships,
                        hasConfirmedEntitlements: hasConfirmedEntitlements,
                        productExpirations: productExpirations,
                        productOwnerships: productOwnerships,
                        purchasedProductIDs: purchasedProductIDs
                    )
                )
            }
        }

        var entitlements: AsyncResult<Set<Entitlement>, Never> {
            switch self {
            case .inProgress: .inProgress
            case let .resolved(resolved): .completed(.success(resolved.entitlements))
            }
        }

        var entitlementOwnerships: [Entitlement: Set<Transaction.OwnershipType>] {
            switch self {
            case .inProgress: [:]
            case let .resolved(resolved): resolved.entitlementOwnerships
            }
        }

        var hasConfirmedEntitlements: Bool {
            switch self {
            case .inProgress: false
            case let .resolved(resolved): resolved.hasConfirmedEntitlements
            }
        }

        var productExpirations: [String: Date] {
            switch self {
            case .inProgress: [:]
            case let .resolved(resolved): resolved.productExpirations
            }
        }

        var productOwnerships: [String: Set<Transaction.OwnershipType>] {
            switch self {
            case .inProgress: [:]
            case let .resolved(resolved): resolved.productOwnerships
            }
        }

        var purchasedProductIDs: Set<String> {
            switch self {
            case .inProgress: []
            case let .resolved(resolved): resolved.purchasedProductIDs
            }
        }

        init(initialEntitlements: AsyncResult<Set<Entitlement>, Never>) {
            if let cached = initialEntitlements.value {
                self = .resolved(
                    Resolved(
                        entitlements: cached,
                        entitlementOwnerships: [:],
                        hasConfirmedEntitlements: false,
                        productExpirations: [:],
                        productOwnerships: [:],
                        purchasedProductIDs: []
                    )
                )
            } else {
                self = .inProgress
            }
        }
    }
}

private struct AccessMutations: OptionSet {
    static let entitlementOwnerships = Self(rawValue: 1 << 4)
    static let entitlements = Self(rawValue: 1 << 0)
    static let hasConfirmedEntitlements = Self(rawValue: 1 << 1)
    static let productExpirations = Self(rawValue: 1 << 5)
    static let productOwnerships = Self(rawValue: 1 << 3)
    static let purchasedProductIDs = Self(rawValue: 1 << 2)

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
        let activePurchaseCounts: KeyPath<EntitlementAuthority<Entitlement>, [String: Int]> = \.activePurchaseCounts
        let entitlementOwnerships: KeyPath<
            EntitlementAuthority<Entitlement>,
            [Entitlement: Set<Transaction.OwnershipType>]
        > = \.entitlementOwnerships
        let entitlements: KeyPath<EntitlementAuthority<Entitlement>, AsyncResult<Set<Entitlement>, Never>> =
            \.entitlements
        let hasConfirmedEntitlements: KeyPath<EntitlementAuthority<Entitlement>, Bool> = \.hasConfirmedEntitlements
        let isStarted: KeyPath<EntitlementAuthority<Entitlement>, Bool> = \.isStarted
        let productExpirations: KeyPath<EntitlementAuthority<Entitlement>, [String: Date]> = \.productExpirations
        let productOwnerships: KeyPath<
            EntitlementAuthority<Entitlement>,
            [String: Set<Transaction.OwnershipType>]
        > = \.productOwnerships
        let products: KeyPath<EntitlementAuthority<Entitlement>, AsyncResult<[Product], any Swift.Error>> = \.products
        let purchasedProductIDs: KeyPath<EntitlementAuthority<Entitlement>, Set<String>> = \.purchasedProductIDs
        let subscriptionStatuses: KeyPath<
            EntitlementAuthority<Entitlement>,
            [Entitlement.ProductIdentifier: EntitlementSubscriptionStatus<Entitlement>]
        > = \.subscriptionStatuses
    }
}

extension EntitlementAuthority {
    /// Identifies one subscription status lane by subscription group and ownership type, so in-group plan changes
    /// supersede older products while personal and shared subscriptions coexist independently.
    fileprivate struct SubscriptionStatusKey: Hashable {
        let ownershipType: Transaction.OwnershipType
        let subscriptionGroupID: String

        init(ownershipType: Transaction.OwnershipType, subscriptionGroupID: String) {
            self.ownershipType = ownershipType
            self.subscriptionGroupID = subscriptionGroupID
        }

        init(_ status: EntitlementSubscriptionStatus<Entitlement>) {
            ownershipType = status.ownershipType
            subscriptionGroupID = status.subscriptionGroupID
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
        /// One entry from a `Product.SubscriptionInfo.Status.all` group batch.
        package enum StatusSeedEntry: Sendable {
            /// An unverified status transaction whose lane should be preserved across reseeding.
            case unverified(subscriptionGroupID: String, ownershipType: Transaction.OwnershipType)
            /// A verified, mapped subscription status snapshot.
            case verified(EntitlementSubscriptionStatus<Entitlement>)
        }

        package typealias EntitlementStream = any AsyncSequence<EntitlementTransactionResult<Entitlement>, Never>
            & Sendable
        package typealias StatusSeedStream = any AsyncSequence<[StatusSeedEntry], Never> & Sendable
        package typealias StatusStream = any AsyncSequence<EntitlementSubscriptionStatus<Entitlement>?, Never>
            & Sendable
        package typealias StorefrontUpdateStream = any AsyncSequence<Void, Never> & Sendable
        package typealias TransactionUpdateStream = any AsyncSequence<
            @Sendable () -> EntitlementTransactionResult<Entitlement>, Never
        > & Sendable

        let currentEntitlements: @Sendable () -> EntitlementStream
        let currentSubscriptionStatuses: @Sendable () -> StatusSeedStream
        let loadProducts: @Sendable (Set<String>) async throws -> [Product]
        let now: @Sendable () -> Date
        let statusUpdates: @Sendable () -> StatusStream
        let storefrontUpdates: @Sendable () -> StorefrontUpdateStream
        let transactionUpdates: @Sendable () -> TransactionUpdateStream

        package init(
            currentEntitlements: @escaping @Sendable () -> EntitlementStream,
            currentSubscriptionStatuses: @escaping @Sendable () -> StatusSeedStream = {
                AsyncStream { $0.finish() }
            },
            loadProducts: @escaping @Sendable (Set<String>) async throws -> [Product],
            now: @escaping @Sendable () -> Date = { .now },
            statusUpdates: @escaping @Sendable () -> StatusStream,
            storefrontUpdates: @escaping @Sendable () -> StorefrontUpdateStream = {
                AsyncStream { $0.finish() }
            },
            transactionUpdates: @escaping @Sendable () -> TransactionUpdateStream
        ) {
            self.currentEntitlements = currentEntitlements
            self.currentSubscriptionStatuses = currentSubscriptionStatuses
            self.loadProducts = loadProducts
            self.now = now
            self.statusUpdates = statusUpdates
            self.storefrontUpdates = storefrontUpdates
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
                currentSubscriptionStatuses: {
                    Product.SubscriptionInfo.Status.all.map { group in
                        group.statuses.compactMap { status -> StatusSeedEntry? in
                            if let mapped = EntitlementSubscriptionStatus<Entitlement>(status) {
                                return .verified(mapped)
                            }
                            if case let .unverified(transaction, _) = status.transaction,
                                let subscriptionGroupID = transaction.subscriptionGroupID {
                                return .unverified(
                                    subscriptionGroupID: subscriptionGroupID,
                                    ownershipType: transaction.ownershipType
                                )
                            }
                            return nil
                        }
                    }
                },
                loadProducts: { try await Product.products(for: $0) },
                statusUpdates: { Product.SubscriptionInfo.Status.updates.map(EntitlementSubscriptionStatus.init) },
                storefrontUpdates: { Storefront.updates.map { _ in () } },
                // Defer mapping until after the observer task verifies cancellation and ownership.
                transactionUpdates: { Transaction.updates.map { result in { map(result) } } }
            )
        }

        #if DEBUG
        static var inert: Self {
            Self(
                currentEntitlements: { AsyncStream { $0.finish() } },
                currentSubscriptionStatuses: { AsyncStream { $0.finish() } },
                loadProducts: { _ in [] },
                statusUpdates: { AsyncStream { $0.finish() } },
                storefrontUpdates: { AsyncStream { $0.finish() } },
                transactionUpdates: { AsyncStream { $0.finish() } }
            )
        }
        #endif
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
    /// A synthetic active purchase used to seed provenance on a preview authority.
    public struct PreviewPurchase: Sendable {
        /// The entitlement granted by this preview purchase.
        public let entitlement: Entitlement

        /// The reported expiration date for this preview purchase, or `nil` when non-expiring.
        public let expirationDate: Date?

        /// How the person holds this preview purchase, such as `.purchased` or `.familyShared`.
        public let ownershipType: Transaction.OwnershipType

        /// The product identifier backing this preview purchase.
        public let productIdentifier: Entitlement.ProductIdentifier

        /// Creates a synthetic active purchase for `EntitlementAuthority.preview(...)`.
        ///
        /// - Parameter productIdentifier: The product identifier granting access.
        /// - Parameter entitlement: The entitlement granted by the purchase.
        /// - Parameter ownershipType: How the person holds the purchase. Defaults to `.purchased`.
        /// - Parameter expirationDate: The reported expiration date, or `nil` for non-expiring access. Defaults to
        ///   `nil`.
        public init(
            _ productIdentifier: Entitlement.ProductIdentifier,
            granting entitlement: Entitlement,
            ownership ownershipType: Transaction.OwnershipType = .purchased,
            expirationDate: Date? = nil
        ) {
            self.entitlement = entitlement
            self.expirationDate = expirationDate
            self.ownershipType = ownershipType
            self.productIdentifier = productIdentifier
        }
    }

    /// Creates an inert debug authority with fixed state that never observes or reconciles StoreKit.
    ///
    /// Available only in `DEBUG` builds. Preview authorities start with `hasConfirmedEntitlements == true`,
    /// `isStarted == false`, and `products == .completed(.success([]))`. Safe to install with
    /// `View.entitlementAuthority(_:)` or `.environment(_:)` inside `#Preview` blocks (wrap `#Preview` in `#if DEBUG`
    /// because preview bodies compile in Release builds). Calling `start()`, `stop()`, `refreshProducts()`,
    /// `refreshEntitlements()`, `restorePurchases()`, or `process(_:)` is a no-op that never queries StoreKit, mutates
    /// `isStarted` or `products`, or alters seeded entitlements, purchases, or subscription statuses.
    ///
    /// - Parameter entitlements: Entitlements to make active in addition to those granted by `purchases`. Defaults to
    ///   an empty set.
    /// - Parameter purchases: Active purchases used to seed `hasActivePurchase(of:)`, `ownershipTypes(for:)`,
    ///   `isFamilyShared(_:)`, `expirationDate(for:)`, and active entitlements. Defaults to an empty array.
    /// - Parameter subscriptionStatuses: Subscription status snapshots used to seed `subscriptionStatuses` and
    ///   `subscriptionStatus(for:)`. Defaults to an empty array.
    public static func preview(
        entitlements: Set<Entitlement> = [],
        purchases: [PreviewPurchase] = [],
        subscriptionStatuses: [EntitlementSubscriptionStatus<Entitlement>] = []
    ) -> EntitlementAuthority {
        var builder = Access.Builder(baseEntitlements: entitlements)
        for purchase in purchases {
            builder.record(
                productID: purchase.productIdentifier.rawValue,
                entitlement: purchase.entitlement,
                ownershipType: purchase.ownershipType,
                expirationDate: purchase.expirationDate
            )
        }

        var statusRecords: [SubscriptionStatusKey: EntitlementSubscriptionStatus<Entitlement>] = [:]
        for status in subscriptionStatuses {
            insertIfHigherPriority(status, for: SubscriptionStatusKey(status), into: &statusRecords)
        }

        return EntitlementAuthority(
            access: builder.build(hasConfirmedEntitlements: true),
            products: .completed(.success([])),
            subscriptionStatusRecords: statusRecords,
            configuration: .ephemeral(
                shouldLoadCurrentEntitlementsFromStoreKit: { false },
                syncPurchasesWithAppStore: {}
            ),
            store: .inert,
            isInert: true
        )
    }
}

#endif
