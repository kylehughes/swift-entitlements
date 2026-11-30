# StoreKit semantics

`EntitlementAuthority` keeps StoreKit as the source of truth while leaving cache storage, logging, App Store sync policy, and non-renewing subscription durations to your app. This guide documents the runtime contracts that govern caching, evidence ordering, reconciliation, unverified transactions, finishing, and startup. Return to [README.md](../README.md) for setup, modeling, and UI integration.

## Caching and disabled reconciliation

### Cache reads and writes

`init(configuration:)` invokes your `.cached(loadEntitlements:storeEntitlements:)` `loadEntitlements` closure synchronously without writing back. Use `.ephemeral(...)` (or `EntitlementAuthority()`) to opt out of persistence: entitlements start as `.inProgress` and cache writes are discarded. `storeEntitlements` runs only when the published entitlement set changes, including the first transition from `.inProgress` to a completed set (even an empty set).

Confirming an identical entitlement set with unchanged confirmation and provenance state does nothing. Entitlement access (`entitlements`, read by `has(_:)`, `isEntitled(to:)`, and `value(for:)`), reconciliation confirmation (`hasConfirmedEntitlements`), personal purchase attribution (`hasActivePurchase(of:)`), product ownership (`ownershipTypes(for productIdentifier:)`), entitlement ownership (`ownershipTypes(for entitlement:)` and `isFamilyShared(_:)`), and product expiration (`expirationDate(for:)`) always commit together from one snapshot. Observers (including synchronous Observation callbacks and reentrant reads during publication) never see a mixed snapshot across those fields, while Observation tracks each of the six domains on its own key path.

- `hasConfirmedEntitlements` starts as `false` for `init(configuration:)` (including the default `EntitlementAuthority()` call, whether or not cached entitlements were loaded). It transitions to `true` only when a StoreKit reconciliation commits a completed snapshot, without calling `storeEntitlements` if the published entitlement set did not change. `#if DEBUG` authorities constructed with `.preview(...)` start with `hasConfirmedEntitlements == true`.
- Attributing cached access to a verified personal purchase, or changing which personal products back an unchanged entitlement set, notifies observers of the affected provenance key paths (and observers reading multiple fields) without notifying entitlement-only observers and without calling `storeEntitlements`.
- Changing `entitlements` without changing personal product attribution (for example, granting or revoking Family Sharing access) notifies observers of `entitlements` and the affected ownership key paths without notifying `hasActivePurchase(of:)`-only observers.
- Changing multiple fields notifies observers reading more than one of them once from the committed snapshot.

`has(_:)` and `hasActivePurchase(of:)` keep independent meanings (for example, shared or cached access reports `has(_:) == true` with `hasActivePurchase(of:) == false`). When the published entitlement set changes, the authority invokes `storeEntitlements` after publishing the in-memory snapshot. The authority cannot make external cache storage atomic with in-memory state, so durability belongs to your cache.

When you construct a configuration with `.cached(loadEntitlements:storeEntitlements:)`, a `nil` load maps to `.inProgress`, a stored `Set` (including an empty set) maps to `.completed(.success(_))`, and updated sets write back through `storeEntitlements` as a non-optional `Set<Entitlement>`. `entitlements` has type `AsyncResult<Set<Entitlement>, Never>`, so it never enters a failure state.

### Disabled StoreKit reconciliation and unattributed cache

`shouldLoadCurrentEntitlementsFromStoreKit` is sampled once per delivered transaction event and on each `refreshEntitlements()` call. When it returns `false`, `refreshEntitlements()`, subscription status reconciliations, and post-event reconciliations are skipped.

Direct verified deliveries still publish access immediately, and personal (`.purchased`) deliveries establish purchase provenance for `hasActivePurchase(of:)`. Verified withdrawals remove known attributed support immediately. Cached entitlements have no product provenance, so they remain active across direct deliveries and withdrawals until an allowed reconciliation completes.

### Xcode StoreKit Transaction Manager deletions

Deleting a transaction in Xcode's StoreKit Transaction Manager emits no revocation event. Cached entitlements backed by a deleted development transaction stay active until the next allowed, completed reconciliation omits them or until your app clears its cache.

## Eligibility, ownership, and ordering

### Product types and unknown transactions

Transactions where `StoreEntitlement.init?(transaction:)` returns `nil` and all consumable transactions grant no entitlements and stay unfinished. `Transaction.currentEntitlements` never surfaces consumables, so only auto-renewable subscriptions, non-consumables, and non-renewing subscriptions can grant entitlements through `EntitlementAuthority`.

### Per-product and per-ownership tracking

The authority tracks one current purchase record per product identifier and `Transaction.OwnershipType`. Personal (`.purchased`), Family Sharing (`.familyShared`), and any other ownership types StoreKit reports coexist and update independently for the same product.

A verified revocation or elapsed non-renewing cutoff withdraws only its own product and ownership source. Access supported by another product or another ownership type remains active.

`has(_:)`, `has(anyOf:)`, `isEntitled(to:)`, `isEntitled(to:given:)`, and `value(for:)` reflect active entitlements from every ownership type and from unattributed cache. Provenance queries inspect only active attributed records:

- `hasActivePurchase(of:)` reports active `.purchased` ownership that currently grants access.
- `ownershipTypes(for productIdentifier:)` reports active ownership types for a specific product.
- `ownershipTypes(for entitlement:)` reports all active ownership types backing an entitlement, and `isFamilyShared(_:)` returns `true` only when active attributed access includes `.familyShared` without `.purchased`.
- `expirationDate(for:)` returns the transaction's reported `expirationDate` for auto-renewable subscriptions (even during billing grace, without enforcing a local cutoff) and the app-supplied cutoff date for non-renewing subscriptions. When multiple active ownership records grant access for the same product, it returns `nil` if any active record is non-expiring and otherwise returns the latest date among them.

Cached entitlements start without attributed purchases, so `hasActivePurchase(of:)` and `isFamilyShared(_:)` return `false`, `ownershipTypes(for:)` returns an empty set, and `expirationDate(for:)` returns `nil` until a verified delivery or completed reconciliation attributes access. `#if DEBUG` authorities constructed with `.preview(entitlements:purchases:subscriptionStatuses:)` reflect whatever `purchases` and `subscriptionStatuses` were supplied at creation.

### Ordering purchases, revisions, and refund reversals

Distinct purchases for one product and ownership source order by `purchaseDate`. Revisions of one transaction (same transaction `id`, such as a purchase, a refund, and a refund reversal) order by `signedDate`.

- Older or equal direct deliveries never undo a newer refund or other withdrawal.
- Once a verified refund reversal or other newer settled grant is active, a later `Transaction.currentEntitlements` snapshot carrying an older eligible entry or an older revoked revision of that same transaction does not downgrade the active grant or lower its recorded revision. A subsequent replay of the obsolete refund is therefore still rejected.
- A genuinely newer signed refund or omission from a completed reconciliation still withdraws access.
- A verified grant delivered while a reconciliation pass is pending outranks an older lagging row in that snapshot (including an older revoked purchase of the same product). A snapshot carrying a newer revocation replaces an older delivered purchase.
- When two distinct transactions for the same source share an identical `purchaseDate`, direct delivery does not overwrite the existing record. A completed `Transaction.currentEntitlements` pass settles which transaction is current unless the existing record is already withdrawn, which requires a newer purchase or revision to replace.
- Transactions marked `isUpgraded` never directly grant or remove access because the replacement transaction is authoritative. Completed reconciliations prune superseded subscription tiers.

### Omitted sources and direct replays

When a completed reconciliation omits a previously active source, the authority records that omission. Direct replays of the omitted transaction are ignored. Only a genuinely newer purchase, a later signed revision, or a verified member of a subsequent `Transaction.currentEntitlements` pass restores the source.

## Non-renewing subscription cutoffs

StoreKit supplies no expiration date for non-renewing subscriptions. Apps selling them must supply `nonRenewingSubscriptionExpirationDate` on `EntitlementAuthorityConfiguration`. The closure is `@Sendable`, synchronous, may run off the main actor, and runs only for verified, mapped non-renewing subscriptions.

Cutoffs apply at the StoreKit boundary when verified transactions are mapped and are rechecked against the current time whenever access publishes. Verified non-renewing support stops granting at or after the returned cutoff timestamp.

- Returning `nil` leaves an otherwise active non-renewing subscription undelivered. It grants no entitlement and stays unfinished, even when newer support exists for the same product.
- Already revoked or upgraded non-renewing subscriptions still settle and finish even when the cutoff closure returns `nil`.
- A non-renewing subscription whose cutoff has already passed withdraws its source and finishes.
- Passing a cutoff while no StoreKit event arrives does not trigger a timer inside the authority. Published access continues to reflect the last publication until an allowed `refreshEntitlements()` completes or another publication rechecks the clock. Unattributed cached access carries no cutoff and stays active until an allowed reconciliation completes. Calling `refreshEntitlements()` after a cutoff does nothing when `shouldLoadCurrentEntitlementsFromStoreKit` returns `false`, and an asynchronous pass may still be cancelled or superseded before committing. If UI must stop granting at an exact wall-clock timestamp without waiting for a refresh to complete, enforce that deadline in app logic.

## Reconciliation, billing grace, and cancellation

### Billing grace and past expiration dates

A past `expirationDate` on an auto-renewable subscription does not prove access has ended, because StoreKit keeps subscriptions in billing grace inside `Transaction.currentEntitlements`. A direct transaction update with a past expiration date neither grants new access nor removes existing access. If the source is already granting access, the authority records the newer renewal while awaiting confirmation from reconciliation, so an older refund cannot undo it.

While started, the authority seeds `subscriptionStatuses` at launch from `Product.SubscriptionInfo.Status.all` (without triggering an extra reconciliation, pruning lanes omitted from the completed `Status.all` snapshot unless delivered live since `start()` or reported unverified in that pass, and never overwriting keys already delivered by a live update since `start()` began) and observes `Product.SubscriptionInfo.Status.updates` for subsequent changes, calling `refreshEntitlements()` on live status changes. Snapshots are tracked per subscription group and ownership type, so in-group plan changes supersede the prior product while separate subscription groups and personal versus Family Sharing subscriptions coexist without overwriting each other. They are projected onto `subscriptionStatuses` by product identifier (choosing the highest-priority state per product) and participate in Observation on `subscriptionStatuses` independently from entitlements and products. Unverified or unmapped status transactions do not update `subscriptionStatuses`, though live ones still trigger reconciliation; when `renewalInfo` is unverified on a verified status transaction, `renewalInfo` is `nil` while `state` still reflects StoreKit's renewal state (such as `.inBillingRetryPeriod`). When billing grace ends and StoreKit omits the subscription from `Transaction.currentEntitlements`, the next allowed reconciliation removes access.

### Completed snapshots and lagging current entitlements

Each allowed reconciliation reads `Transaction.currentEntitlements` to completion before publishing one snapshot of entitlements, `hasConfirmedEntitlements` (`true`), and provenance state, then calls `storeEntitlements` if the published entitlement set changed. A completed pass prunes stale cached entitlements, omitted sources, and superseded subscription tiers while keeping previously held access that could not be verified during the pass. Cancelled and superseded passes never set `hasConfirmedEntitlements` to `true`.

Direct verified grants delivered while a pass is pending survive the completing pass because `Transaction.currentEntitlements` can lag behind `Transaction.updates` or `Product.purchase()`. A subsequent reconciliation prunes them if StoreKit still omits them.

### Cancelled and superseded passes

A newer reconciliation or a direct transaction event that updates recorded evidence invalidates any older in-flight reconciliation pass. Cancelled and superseded passes discard their partial snapshots without changing purchase records, published access, or cached entitlements, and without finishing transactions seen only in that pass.

An already-cancelled `refreshEntitlements()` call returns immediately without interrupting or superseding an in-flight reconciliation.

### Deferred withdrawals

When `shouldLoadCurrentEntitlementsFromStoreKit` returns `true`, a verified withdrawal (revocation or elapsed non-renewing cutoff) records immediately and defers publishing the access removal until reconciliation settles. That avoids briefly revoking access when another purchase still backs the entitlement.

The deferred withdrawal publishes immediately without waiting for another pass in three cases.

- The live reconciliation pass that owns the deferred withdrawal is cancelled.
- The withdrawal event's task is already cancelled before reconciliation begins.
- A later non-reconciling transaction event supersedes the live pass while `shouldLoadCurrentEntitlementsFromStoreKit` is `false`.

An already-cancelled `refreshEntitlements()` call or cancelling an older superseded pass never flushes a newer live pass's deferred withdrawal.

## Unverified transactions

Unverified transactions never grant access and never revoke it, so a transient verification error does not lock out a user who already has access.

During reconciliation, an unverified entry preserves only two things.

- Previously verified support for that exact product identifier and ownership type, keeping its purchase, ownership, and expiration provenance intact for `hasActivePurchase(of:)`, `ownershipTypes(for:)`, `expirationDate(for:)`, and future refunds.
- Already-held unattributed cached access for its mapped entitlement.

An unverified entry for one product never preserves an omitted purchase of a different product, even when both map to the same entitlement. Enforce stricter verification or fraud policy outside `EntitlementAuthority`.

## Transaction finishing

The authority finishes each mapped transaction at most once per delivery, and only once its outcome is settled. Finishing is scheduled asynchronously and is not awaited before `process(_:)` (for either `Product.PurchaseResult` or `VerificationResult<Transaction>`) or `refreshEntitlements()` returns.

| Transaction case | Finishing behavior |
| --- | --- |
| Unknown (`StoreEntitlement.init?(transaction:)` returns `nil`) or consumable | Never finished. Left for your app's own handling. |
| Active non-renewing subscription with `nil` app cutoff | Never finished. Undelivered until a cutoff is supplied. |
| Direct verified grant | Finishes after publishing access, even if its follow-up reconciliation is superseded. |
| Direct terminal withdrawal (revocation or elapsed non-renewing cutoff) | Finishes once recorded. With reconciliation enabled, finishing can happen before deferred access removal publishes. |
| Upgraded transaction, older replay, or equal replay of a settled record | Finishes immediately without changing access. |
| Past-expiry auto-renewable update (including equal-revision redeliveries while awaiting confirmation) | Finishes only after a committed reconciliation settles its source (confirming billing grace or omitting it). Stays unfinished if the pass is cancelled, superseded, skipped, or leaves the source unverified, so StoreKit delivers it again. Once settled, later replays finish immediately even if reconciliation is disabled. A distinct transaction (`id`) with an equal `purchaseDate` does not reuse another transaction's confirmation hold. |
| Verified, mapped, finishable transaction read in reconciliation | Finishes after the completed snapshot publishes. Never finished by a cancelled or superseded pass. |

## Product refreshes and startup lifecycle

### Product refresh ordering and failures

When `refreshProducts()` fails, products already loaded during the current session stay available so transient network failures do not break purchases. An already-cancelled `refreshProducts()` call returns immediately without calling StoreKit. Once a load has started, a failure thrown while its task is cancelled is ignored without recording an error, while a successful product array returned by that already-started request still applies even after cancellation unless a newer load has already been applied.

Product loads apply in request order. An older load finishing late never replaces a newer applied result, and a cancelled or unfinished newer load never blocks an older load from applying.

### Startup cancellation, storefront changes, and re-entrancy

Calling `start()` while already started has no effect. Calling `start()` from an already-cancelled task returns immediately without setting `isStarted`, starting observers, or refreshing products or entitlements. On `#if DEBUG` inert `.preview(...)` authorities, `start()`, `stop()`, `refreshProducts()`, `refreshEntitlements()`, `restorePurchases()`, and `process(_:)` are no-ops and never touch StoreKit or alter seeded state.

`start()` installs `Transaction.updates`, `Product.SubscriptionInfo.Status.updates`, and `Storefront.updates` observers before running `refreshProducts()`, `refreshEntitlements()`, and `Product.SubscriptionInfo.Status.all` seeding concurrently inside the caller's task. Whenever `Storefront.updates` emits a storefront change, the authority calls `refreshProducts()` so product pricing and availability stay current. Calling `stop()` reentrantly before those initial tasks begin (for instance from inside `logDebug` during startup) cancels all observers and skips the initial tasks. Cancelling the task awaiting `start()` after it begins cancels those initial tasks (discarding an unfinished entitlement pass and skipping a cancelled product-load failure), while `isStarted` remains `true` and all three observers keep running until `stop()` is called or the authority is deallocated.

Calling `stop()` cancels all three observer tasks without cancelling caller-initiated refreshes (`refreshProducts()`, `refreshEntitlements()`, `process(_:)`, `restorePurchases()`, or `start()`'s initial refreshes once they have begun). Because incoming transaction events, subscription status updates, and storefront updates run inside those observer tasks, `stop()` cancels any reconciliation or product refresh currently running inside an observer, discarding an unfinished entitlement snapshot and publishing any deferred withdrawal owned by that pass while preserving already-published direct grants. While waiting for updates, observer tasks hold the authority weakly, and `isolated deinit` cancels all remaining observer and startup tasks so deallocating the authority stops observation automatically. While actively processing an emitted update, an observer task retains the authority until that handler returns or `stop()` cancels the task.

In SwiftUI, `.entitlementAuthority(_:)` counts mounted views sharing one authority so multi-window scenes only start the authority when the first view mounts and stop it when the last mounted view disappears.

### In-flight purchase tracking

Purchases routed through `EntitlementsUI`'s purchase helpers (SwiftUI `PurchaseAction`, UIKit `purchase(_:confirmIn:options:)`, and AppKit `purchase(_:confirmIn:options:)`) register their product identifier on the authority while awaiting StoreKit and `process(_:)`. Missing or unloaded products fail before registering and never toggle `isPurchasing` or `isPurchasing(_:)`. Both properties participate in Observation on their own key path so in-flight purchase activity does not invalidate entitlement or product observers, and overlapping purchases of the same product remain marked in flight until the last one completes. StoreKit's native merchandising views (`ProductView`, `StoreView`, `SubscriptionStoreView`), offer-code redemption, and direct calls to `Product.purchase(...)` outside `EntitlementsUI`'s purchase helpers do not update `isPurchasing`.
