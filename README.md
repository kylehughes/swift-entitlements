# Entitlements

[![Platform Versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fkylehughes%2Fswift-entitlements%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/kylehughes/swift-entitlements)
[![Swift Versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fkylehughes%2Fswift-entitlements%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/kylehughes/swift-entitlements)
[![Test](https://github.com/kylehughes/swift-entitlements/actions/workflows/ci.yml/badge.svg)](https://github.com/kylehughes/swift-entitlements/actions/workflows/ci.yml)

Entitlements lets Apple-platform apps check StoreKit access by capability, such as exporting documents or raising a workspace quota, instead of raw product identifier strings. You declare your product identifiers, subscription group identifiers, entitlements, features, and valued capabilities as Swift types. `EntitlementAuthority` loads products, reconciles current entitlements, seeds and observes subscription status and storefront updates, observes transactions, and restores launch state through your cache closures.

Link `Entitlements` alone for UI-free models or custom UI code, or add `EntitlementsUI` for SwiftUI property wrappers, typed StoreKit views (`ProductView`, `StoreView`, `SubscriptionStoreView`), SwiftUI, UIKit, and AppKit purchase helpers, localized error alerts across 38 locales, refund requests, and offer-code redemption. App Store Connect setup, persistence, stock paywall UI, logging, consumable delivery, promoted purchases, StoreKit messages, and server policy remain in your app.

[Quick start](#quick-start) · [Installation](#installation) · [SwiftUI](#swiftui) · [UIKit](#uikit) · [AppKit and manual observation](#appkit-and-manual-observation) · [StoreKit semantics](#storekit-semantics)

## Quick start

Suppose an app gates `ExportView` behind an app-defined feature `AppFeature.export`, unlocked by either a `plus` entitlement (from monthly, annual, or lifetime products) or an `ultra` entitlement, while preferring `plus` for export upgrades. In a descendant SwiftUI view, `@EntitledFeature` reads access from the environment and `@Environment(\.purchase)` runs the upgrade.

```swift
import EntitlementsUI
import StoreKit
import SwiftUI

struct ContentView: View {
    @Environment(\.purchase)
    private var purchase

    @EntitledFeature(AppFeature.export)
    private var export

    @State private var purchaseError: EntitlementPurchaseError?

    var body: some View {
        if export.isEntitled {
            ExportView()
        } else {
            Button("Upgrade to Plus") {
                Task {
                    await upgrade()
                }
            }
            .purchaseErrorAlert(for: $purchaseError)
        }
    }

    private func upgrade() async {
        do {
            try await purchase(export)
        } catch {
            purchaseError = error
        }
    }
}
```

When the user taps the upgrade button, `purchase(export)` buys the feature's preferred product and awaits `EntitlementAuthority.process(_:)` before returning. A verified, eligible purchase updates `export.isEntitled` immediately, writes your cache when the active entitlement set changes, and schedules `Transaction.finish()`. Pending, cancelled, and unverified outcomes return without throwing or showing an alert, while thrown `EntitlementPurchaseError` values present a localized alert through `.purchaseErrorAlert(for:)`.

Define the product identifiers, entitlement mapping, and features that back `ContentView`.

```swift
import Entitlements
import StoreKit

enum AppProductIdentifier: String, CaseIterable, StoreProductIdentifier {
    case plusMonthly = "com.example.app.plus.monthly"
    case plusAnnual = "com.example.app.plus.annual"
    case plusLifetime = "com.example.app.plus.lifetime"
    case ultraMonthly = "com.example.app.ultra.monthly"
    case ultraAnnual = "com.example.app.ultra.annual"
}

enum AppEntitlement: String, Codable, StoreEntitlement {
    case plus
    case ultra

    init?(transaction: Transaction) {
        switch AppProductIdentifier(transaction: transaction) {
        case .plusMonthly, .plusAnnual, .plusLifetime:
            self = .plus
        case .ultraMonthly, .ultraAnnual:
            self = .ultra
        case nil:
            return nil
        }
    }

    var preferredProductIdentifier: AppProductIdentifier {
        switch self {
        case .plus: .plusAnnual
        case .ultra: .ultraAnnual
        }
    }
}

enum AppFeature: EntitlementFeature {
    typealias Entitlement = AppEntitlement

    case export
    case cloudSync

    var entitlementRequirement: EntitlementRequirement<AppEntitlement> {
        switch self {
        case .export:
            .init(.plus, or: [.ultra])
        case .cloudSync:
            .init(.ultra)
        }
    }
}
```

Next, create one `EntitlementAuthority` on your `App` struct and install it at the root of your SwiftUI hierarchy. Here `EntitlementCache` is an app-defined `@MainActor` store exposing `shared` and `var entitlements: Set<AppEntitlement>?`.

```swift
import Entitlements
import EntitlementsUI
import SwiftUI

@MainActor
func makeEntitlementAuthority(cache: EntitlementCache) -> EntitlementAuthority<AppEntitlement> {
    EntitlementAuthority(
        configuration: .cached(
            loadEntitlements: { cache.entitlements },
            storeEntitlements: { cache.entitlements = $0 }
        )
    )
}

@main
struct ExampleApp: App {
    @State private var entitlementAuthority = makeEntitlementAuthority(cache: .shared)

    var body: some Scene {
        WindowGroup {
            ContentView()
                .entitlementAuthority(entitlementAuthority)
        }
    }
}
```

`.entitlementAuthority(_:)` adds the authority to the environment and counts mounted scenes sharing it, calling `start()` when the first view mounts (to load products, reconcile entitlements, seed subscription statuses, and observe StoreKit updates) and `stop()` when the last mounted view disappears. For UIKit or AppKit apps, create one app-scoped authority and call `start()` at launch instead (see [UIKit](#uikit) and [AppKit and manual observation](#appkit-and-manual-observation)).

## Installation

Add the package to `Package.swift`, then link the products your targets need.

```swift
dependencies: [
    .package(url: "https://github.com/kylehughes/swift-entitlements.git", from: "2.0.0"),
]
```

```swift
dependencies: [
    .product(name: "Entitlements", package: "swift-entitlements"),
    .product(name: "EntitlementsUI", package: "swift-entitlements"),
]
```

| Product | Use |
| --- | --- |
| `Entitlements` | Core protocols (`StoreProductIdentifier`, `StoreSubscriptionGroupIdentifier`, `StoreEntitlement`, `EntitlementFeature`, `EntitlementCapability`), `EntitlementAuthority`, `EntitlementSubscriptionStatus`, typed `Transaction` helpers, and configuration, with no UI framework dependency. Re-exports `AsyncResult`. Link in model or SwiftUI-free targets. |
| `EntitlementsUI` | SwiftUI property wrappers (`@EntitledFeature`, `@Entitled`, `@EntitledCapability`), modifiers, typed `ProductView`, `StoreView`, and `SubscriptionStoreView` initializers, `PurchaseAction` overloads, localized error alerts across 38 locales, refund request helpers, OS 27 offer-code redemption helpers, UIKit helpers, and native macOS AppKit helpers. Does not re-export `Entitlements`, so modular apps can define their own `EntitlementAuthority` typealiases without colliding in SwiftUI views; import `Entitlements` alongside `EntitlementsUI` in files that reference `EntitlementAuthority`, `.preview(...)`, or core protocols directly. |

In Xcode, choose File > Add Package Dependencies, enter `https://github.com/kylehughes/swift-entitlements.git`, select Up to Next Major Version from `2.0.0`, and link the products your targets use. `Entitlements` depends on [AsyncResult](https://github.com/kylehughes/swift-async-result) (`1.0.0` up to next major).

### Compatibility

- **Swift** 6.4 or later (`swift-tools-version: 6.4`, Swift 6 language mode).
- **Xcode** 27 or later.
- **Platforms** iOS 26.0+, macOS 26.0+, tvOS 26.0+, watchOS 26.0+, and visionOS 26.0+.

SwiftUI's `PurchaseAction` overloads, `ProductView(for:)`, `StoreView(for:)`, `SubscriptionStoreView`, and `@Entitled` / `@EntitledFeature` / `@EntitledCapability` work natively across all five platforms, including visionOS. Platform-specific `EntitlementsUI` helpers follow StoreKit's own platform matrix:

- `View.manageSubscriptionsSheet(isPresented:subscriptionGroupID:)` compiles for iOS, iPadOS, Mac Catalyst, and visionOS, and is unavailable on native macOS, tvOS, and watchOS. Because macOS 26 does not display StoreKit's manage-subscriptions sheet in Mac Catalyst or in iOS apps running on Mac (`ProcessInfo.processInfo.isiOSAppOnMac`), hide that control there.
- UIKit purchase and alert helpers (`EntitlementAuthority.purchase(_:confirmIn:options:)` for `UIViewController` and `some UIScene`, `UIAlertController.purchaseError(_:onDismiss:)`, and `UIViewController.presentPurchaseError(_:animated:onDismiss:)`) compile for iOS, iPadOS, Mac Catalyst, tvOS, and visionOS 26.0+.
- `AppStore.showManageSubscriptions(in:subscriptionGroupID:)` compiles for iOS, iPadOS, Mac Catalyst, and visionOS 26.0+ (unavailable on native macOS, tvOS, and watchOS); hide that control in Mac Catalyst and when `ProcessInfo.processInfo.isiOSAppOnMac` is `true` for the same macOS 26 reason.
- AppKit helpers (`EntitlementAuthority.purchase(_:confirmIn:options:)` for `NSWindow`, and `NSAlert.purchaseError(_:)`) compile for native macOS 26.0+.
- `Transaction.beginRefundRequest(for:in:)` takes a `UIWindowScene` on iOS, iPadOS, Mac Catalyst, and visionOS, and an `NSViewController` on native macOS (unavailable on tvOS and watchOS).
- `View.offerCodeRedemption(options:isPresented:with:onCompletion:)`, `View.offerCodeRedemption(options:isPresented:for:onCompletion:)`, and `EntitlementAuthority.presentOfferCodeRedeemSheet(from:options:)` (taking a `UIViewController` on iOS, iPadOS, Mac Catalyst, and visionOS, or an `NSWindow` on native macOS) require OS 27.0+ and are unavailable on tvOS and watchOS. All process the redeemed `VerificationResult<Transaction>` through `EntitlementAuthority.process(_:)`.

### Non-goals

Entitlements leaves app policy and opinionated UI outside the package by design:

- **No built-in persistence.** Provide your own cache closures via `.cached(...)` or opt out with `.ephemeral(...)` / `EntitlementAuthority()`.
- **No stock paywall UI.** `EntitlementsUI` offers thin typed wrappers over StoreKit's native views and purchase actions rather than opinionated paywall screens.
- **No consumable delivery.** `Transaction.currentEntitlements` never surfaces consumables, so `EntitlementAuthority` skips them without granting or finishing them.
- **No promoted App Store purchases or StoreKit messages.** `PurchaseIntent.intents` and `Message.messages` depend on app navigation and presentation policy, so handle them directly in your app and pass any completed purchase result to `EntitlementAuthority.process(_:)`.

## Modeling products, entitlements, and features

### Product identifiers and entitlements

An enum conforming to `CaseIterable`, `RawRepresentable` (`RawValue == String`), and `StoreProductIdentifier` receives default `allIDs`, `id`, and `init?(transaction:)` implementations. `EntitlementAuthority` loads `Product.products(for: Entitlement.ProductIdentifier.allIDs)` on `start()` and `refreshProducts()`. Subscription groups follow the same typed pattern with `StoreSubscriptionGroupIdentifier`.

`StoreEntitlement` refines `Hashable` and `Sendable` (add `Codable` or `Identifiable` on your own type if your cache or UI needs them). Return `nil` from `init?(transaction:)` for products outside this entitlement domain, including distinct items sold under one shared generic product identifier such as Advanced Commerce items, so your app can deliver and finish them outside the authority. Because `init?(transaction:)` may run off the main actor and receives both verified and unverified transactions, inspect transaction metadata without granting access or performing side effects.

Check entitlements on `EntitlementAuthority` with `has(_:)` and `has(anyOf:)`. When several products grant the same entitlement, call `hasActivePurchase(of:)` to tell them apart, for example when offering a lifetime upgrade only to active subscribers who do not already own it.

```swift
if entitlementAuthority.hasActivePurchase(of: .plusAnnual),
   !entitlementAuthority.hasActivePurchase(of: .plusLifetime)
{
    // Offer an upgrade to the lifetime purchase.
}
```

`EntitlementAuthority` tracks one current purchase record per product identifier and ownership type, so personal (`.purchased`), Family Sharing (`.familyShared`), and other StoreKit ownership types coexist and update independently. Provenance queries inspect active attributed records and commit atomically with `entitlements`, each tracked on its own Observation key path:

- `hasActivePurchase(of:)` reports active personal (`.purchased`) purchases that currently grant access. Non-purchased ownership types grant their entitlement through `has(_:)` and `isEntitled(to:)` while `hasActivePurchase(of:)` returns `false`.
- `ownershipTypes(for productIdentifier:)`, `ownershipTypes(for entitlement:)`, and `isFamilyShared(_:)` expose ownership provenance. `isFamilyShared(_:)` returns `true` only when active attributed access includes `.familyShared` without `.purchased`.
- `expirationDate(for:)` returns the transaction's reported `expirationDate` for auto-renewable subscriptions (even during billing grace, without enforcing a local cutoff) or the app-supplied cutoff date for non-renewing subscriptions. When multiple active ownership records back one product, it returns `nil` if any record is non-expiring and otherwise returns the latest date among them.

Cached entitlements start without purchase provenance until a verified delivery or completed reconciliation attributes them. Until then, `hasActivePurchase(of:)` and `isFamilyShared(_:)` return `false`, `ownershipTypes(for:)` returns an empty set, and `expirationDate(for:)` returns `nil`.

### Features and alternative access

`EntitlementFeature` pairs a capability with an `EntitlementRequirement<Entitlement>`. Both `EntitlementRequirement(_:or:)` and its conditional `Decodable` initializer always include the preferred entitlement in `entitlements`, so the preferred purchase option always belongs to the unlocking set. Purchasing that product still depends on verification, revocation status, and any app-owned cutoff before access unlocks.

Check StoreKit-backed access with `isEntitled(to:)`. Features without non-StoreKit access keep the default `AlternativeCondition == Never`. To also grant access from app state such as staff accounts, team plans, or legacy migrations, declare an `AlternativeCondition` type and implement `isUnlocked(by:)`.

```swift
import Entitlements

struct AccountContext: Sendable {
    let isStaff: Bool
    let purchasedV1: Bool
}

enum AccountFeature: EntitlementFeature {
    typealias AlternativeCondition = AccountContext
    typealias Entitlement = AppEntitlement

    case export
    case cloudSync

    var entitlementRequirement: EntitlementRequirement<AppEntitlement> {
        switch self {
        case .export:
            .init(.plus, or: [.ultra])
        case .cloudSync:
            .init(.ultra)
        }
    }

    func isUnlocked(by account: AccountContext) -> Bool {
        switch self {
        case .export:
            account.isStaff || account.purchasedV1
        case .cloudSync:
            account.isStaff
        }
    }
}
```

Given an app-owned `account: AccountContext`, evaluate StoreKit entitlements or the alternative condition together with `isEntitled(to:given:)`.

```swift
let canExport = entitlementAuthority.isEntitled(to: AccountFeature.export, given: account)
```

Both `EntitlementAuthority` and SwiftUI `@EntitledFeature` restrict `isEntitled(to:)` / `isEntitled` to `AlternativeCondition == Never` and require `isEntitled(to:given:)` / `isEntitled(given:)` whenever a feature declares an `AlternativeCondition`, so call sites cannot accidentally omit the condition.

### Valued capabilities

When app logic needs a typed value, such as a quota, limit, or tier, instead of a boolean check, conform to `EntitlementCapability`. Capabilities map the active `Set<Entitlement>` (or an empty set while entitlements are in progress) to any `Value` in `value(for:)`. When a capability also depends on non-StoreKit inputs, store those inputs as properties on the capability value itself.

```swift
import Entitlements

struct WorkspaceLimit: EntitlementCapability {
    typealias Entitlement = AppEntitlement

    func value(for entitlements: Set<AppEntitlement>) -> Int {
        if entitlements.contains(.ultra) {
            return 1_000
        }
        if entitlements.contains(.plus) {
            return 100
        }
        return 3
    }
}

let limit = entitlementAuthority.value(for: WorkspaceLimit())
```

In SwiftUI, `@EntitledCapability(WorkspaceLimit()) private var workspaceLimit` resolves directly to `Int` from the environment authority.

## Configuring and running the authority

`EntitlementAuthority` is a `@MainActor`, `@Observable` class exposing:

- `entitlements` (`AsyncResult<Set<Entitlement>, Never>`, loaded synchronously from your `.cached(loadEntitlements:storeEntitlements:)` `loadEntitlements` closure, or starting `.inProgress` under `.ephemeral(...)`), where `.inProgress` evaluates as not entitled.
- `hasConfirmedEntitlements`, starting `false` (even when cached entitlements were loaded) and flipping to `true` only once a StoreKit reconciliation commits a completed snapshot, tracked independently from `entitlements` without triggering cache writes.
- `products` (`AsyncResult<[Product], any Error>`, starting `.inProgress`), `isStarted`, and in-flight purchase state (`isPurchasing`, `isPurchasing(_:)` for a product identifier, entitlement, or feature, tracked on its own Observation key path for purchases routed through `EntitlementsUI`'s `PurchaseAction` and `EntitlementAuthority.purchase(_:confirmIn:options:)` helpers).
- `subscriptionStatuses` and `subscriptionStatus(for:)` (by product identifier or entitlement), returning `EntitlementSubscriptionStatus` snapshots seeded at launch from `Product.SubscriptionInfo.Status.all` and kept current from `Product.SubscriptionInfo.Status.updates`. Each snapshot exposes `entitlement`, `state`, `ownershipType`, `subscriptionGroupID`, `productIdentifier`, nested `renewalInfo: RenewalInfo?` (`willAutoRenew`, `autoRenewPreferenceProductID`, typed `autoRenewPreference`, `renewalDate`, `gracePeriodExpirationDate`, `isInBillingRetry`, `expirationReason`), `isInBillingGracePeriod`, and `isPendingRenewalChange`. Snapshots are tracked per subscription group and ownership type so in-group plan changes supersede the previous product while separate groups and personal vs. Family Sharing subscriptions coexist independently.

`product(for:)` accepts a product identifier, entitlement, or feature for O(1) lookup, and `products(for:)` returns loaded products matching a collection of product identifiers in caller order (omitting unloaded ones). Both return no product before an initial load succeeds, after a failed initial load, or when StoreKit did not return that identifier. Once products load during a session, they stay available across later in-flight or failed refreshes.

### Caching and StoreKit policy

`EntitlementAuthorityConfiguration` takes app-owned closures for caching, logging, and StoreKit policy. Every closure runs on `@MainActor` except `nonRenewingSubscriptionExpirationDate`, which is `@Sendable`, synchronous, and may run off the main actor.

- Use `.cached(loadEntitlements:storeEntitlements:)` when your cache stores `Set<Entitlement>?`. A `nil` load becomes `.inProgress`, and whenever the published entitlement set changes it writes back a non-optional `Set<Entitlement>` through `storeEntitlements`.
- Use `.ephemeral(...)` (or the default `EntitlementAuthority()` initializer) to opt out of persistence across launches: entitlements start as `.inProgress` and cache writes are discarded.
- Optional hooks default to enabling StoreKit loading (`shouldLoadCurrentEntitlementsFromStoreKit: { true }`), syncing through `AppStore.sync()` (`syncPurchasesWithAppStore`), ignoring debug logs (`logDebug`), and returning `nil` for non-renewing cutoffs (`nonRenewingSubscriptionExpirationDate`).

StoreKit supplies no expiration dates for non-renewing subscriptions, so apps selling them must provide `nonRenewingSubscriptionExpirationDate` to compute each verified transaction's cutoff. Returning `nil` leaves an otherwise active non-renewing purchase undelivered, granting nothing and staying unfinished, while already revoked or upgraded transactions still settle and finish. Verified support expires at or after the returned cutoff whenever access publishes. Because the authority runs no internal timer, enforce exact wall-clock expiry in app logic when your UI needs immediate gating without waiting for an allowed refresh (see [Non-renewing subscription cutoffs](Documentation/StoreKit-Semantics.md#non-renewing-subscription-cutoffs)). This example reuses `AppEntitlement` and `EntitlementCache` from [Quick start](#quick-start).

```swift
import Entitlements
import Foundation
import StoreKit

@MainActor
func makeNonRenewingConfiguration(
    cache: EntitlementCache
) -> EntitlementAuthorityConfiguration<AppEntitlement> {
    .cached(
        loadEntitlements: { cache.entitlements },
        storeEntitlements: { cache.entitlements = $0 },
        nonRenewingSubscriptionExpirationDate: { transaction in
            Calendar.current.date(byAdding: .month, value: 1, to: transaction.purchaseDate)
        }
    )
}
```

### Lifecycle, refreshes, and restore

Call `start()` from an app lifecycle boundary or attach `.entitlementAuthority(_:)` to a root SwiftUI view. `start()` begins observing `Transaction.updates`, `Product.SubscriptionInfo.Status.updates`, and `Storefront.updates`, then runs `refreshProducts()`, `refreshEntitlements()`, and `Product.SubscriptionInfo.Status.all` launch seeding concurrently. Calling `start()` while already started or from an already-cancelled task does nothing. `stop()` cancels all observer tasks (including any reconciliation or storefront product refresh running inside them) without cancelling caller-initiated refreshes or startup refreshes that have already begun. See [Product refreshes and startup lifecycle](Documentation/StoreKit-Semantics.md#product-refreshes-and-startup-lifecycle) for startup cancellation, re-entrancy, and observer lifetime details.

Reload StoreKit state when needed, such as on foreground return. Call `restorePurchases()` only from explicit restore UI, because the default `AppStore.sync()` may prompt for authentication. `refreshEntitlements()` reconciles only when `shouldLoadCurrentEntitlementsFromStoreKit` returns `true`. `restorePurchases()` runs `syncPurchasesWithAppStore` before calling `refreshEntitlements()` and throws sync errors without refreshing entitlements.

```swift
await entitlementAuthority.refreshProducts()
await entitlementAuthority.refreshEntitlements()
try await entitlementAuthority.restorePurchases()
```

Outside `EntitlementsUI`, pass any StoreKit `Product.PurchaseResult` (such as from `product.purchase(confirmIn:options:)`) or `VerificationResult<Transaction>` (such as from offer-code redemption or a custom transaction handler) to `await entitlementAuthority.process(_:)`. A verified, eligible transaction publishes access immediately, writes your cache when the active entitlement set changes, schedules `Transaction.finish()` without awaiting it, and reconciles against `Transaction.currentEntitlements` when StoreKit loading is enabled. `.pending` and `.userCancelled` purchase results leave state unchanged.

In `#if DEBUG` builds, `EntitlementAuthority.preview(entitlements:purchases:subscriptionStatuses:)` constructs an inert authority with `hasConfirmedEntitlements == true`, an empty successful product list, optional `PreviewPurchase` records, and optional `EntitlementSubscriptionStatus` snapshots. It never contacts StoreKit, even when passed directly to `.entitlementAuthority(_:)`.

For direct StoreKit history lookups without raw product ID strings, `Entitlements` provides `Transaction.all(for:)`, `Transaction.currentEntitlements(for:)`, `Transaction.latest(for:)`, and `Transaction.verifiedLatest(for:)`. In `EntitlementsUI`, `Transaction.beginRefundRequest(for:in:)` resolves `Transaction.verifiedLatest(for:)` and presents StoreKit's refund sheet in a `UIWindowScene` (iOS, iPadOS, Mac Catalyst, visionOS) or `NSViewController` (macOS), returning `nil` without presenting UI when no verified transaction exists.

## Integrating with SwiftUI, UIKit, and AppKit

### SwiftUI

#### Lifecycle and modifiers

Install one matching `EntitlementAuthority` in the environment above any view reading `@EntitledFeature`, `@Entitled`, or `@EntitledCapability`.

- Use `.entitlementAuthority(authority)` when SwiftUI owns lifecycle. It counts mounted views sharing an authority so multi-window scenes start it on the first mount and stop it on the last unmount, and cancels a scheduled startup if all mounts disappear before startup runs. Replacing the authority on a visible view unmounts the old authority before mounting the new one without resetting content identity.
- Use `.environment(authority)` when an app delegate, scene controller, or root model calls `start()` and `stop()`.
- In `#Preview` blocks wrapped in `#if DEBUG` (because `#Preview` bodies compile in Release builds), pass an inert preview authority directly through `.entitlementAuthority(.preview(entitlements: [.plus]))` (importing `Entitlements` alongside `EntitlementsUI` when calling `.preview(...)` directly under `MemberImportVisibility`) — lifecycle, refresh, restore, and transaction processing are no-ops and never contact StoreKit.

Read features with `@EntitledFeature(AppFeature.export)`, entitlements with `@Entitled(AppEntitlement.plus)`, and valued capabilities with `@EntitledCapability(WorkspaceLimit())`. Each wrapper also provides a labeled designated initializer (`init(feature:)`, `init(entitlement:)`, and `init(capability:)`) so constrained app extensions that add concrete `init(_:)` defaults can delegate without recursing. Check access with `export.isEntitled` (or `export.isEntitled(given:)` when the feature declares an `AlternativeCondition`); `@EntitledCapability` projects `Capability.Value` directly.

`.manageSubscriptionsSheet(isPresented:subscriptionGroupID:)` accepts any `StoreSubscriptionGroupIdentifier` and forwards it to StoreKit. It compiles for iOS, iPadOS, Mac Catalyst, and visionOS and is unavailable on native macOS, tvOS, and watchOS; macOS 26 does not display the sheet in Mac Catalyst or when `ProcessInfo.processInfo.isiOSAppOnMac` is `true` (see [Compatibility](#compatibility)).

On iOS, iPadOS, macOS, Mac Catalyst, and visionOS 27.0+ (unavailable on tvOS and watchOS), `.offerCodeRedemption(options:isPresented:with:onCompletion:)` and `.offerCodeRedemption(options:isPresented:for:onCompletion:)` forward to StoreKit's offer-code redemption sheet and await `entitlementAuthority.process(_:)` on any redeemed `VerificationResult<Transaction>` before invoking `onCompletion`.

#### Purchases and StoreKit views

In SwiftUI, handle purchases with either StoreKit's native merchandising views (`ProductView`, `StoreView`, `SubscriptionStoreView`) or a custom button calling `@Environment(\.purchase)`. Pick one per product so two purchase controls do not compete.

`EntitlementsUI` adds typed initializers for all three StoreKit views:

- `ProductView(for:)` accepts an entitlement, feature, `StoreProductIdentifier`, or `@Entitled` / `@EntitledFeature` resolver (with `prefersPromotionalIcon`, icon, `placeholderIcon`, and `ProductIconPhase` overloads).
- `StoreView(for:)` accepts any collection of `StoreProductIdentifier` (with icon, `prefersPromotionalIcon`, `placeholderIcon`, and `ProductIconPhase` overloads).
- `SubscriptionStoreView(groupID:visibleRelationships:)` accepts a `StoreSubscriptionGroupIdentifier`, and `SubscriptionStoreView(for:)` accepts a collection of `StoreProductIdentifier` (both with optional `marketingContent:`).

Attach `.onInAppPurchaseCompletion(for:)` (using the environment authority) or `.onInAppPurchaseCompletion(with:)` to a container that stays mounted across entitlement changes so completed purchases from `ProductView`, `StoreView`, and `SubscriptionStoreView` are forwarded straight to `entitlementAuthority.process(_:)` without waiting for `Transaction.updates`. Because installing an `onInAppPurchaseCompletion` handler suppresses StoreKit's built-in failure alert, the modifier also presents `.purchaseErrorAlert(for:)` on non-cancellation failures by default (pass `presentsErrorAlert: false` to handle failures yourself in `onCompletion`). This example reuses `AppEntitlement` and `AppFeature` from [Quick start](#quick-start).

```swift
import EntitlementsUI
import StoreKit
import SwiftUI

struct UpgradeSheet: View {
    var body: some View {
        ProductView(for: AppFeature.export) {
            Image(systemName: "shippingbox")
        }
        .onInAppPurchaseCompletion(for: AppEntitlement.self)
    }
}
```

For custom purchase buttons, `EntitlementsUI` extends `PurchaseAction` (`@Environment(\.purchase)`) for `@Entitled` and `@EntitledFeature` resolvers, features, entitlements, and product identifiers across all five platforms, including visionOS. Resolvers carry their authority. Direct feature, entitlement, and product-identifier calls take `with: entitlementAuthority`. All 5 overloads are `@discardableResult`, accept an optional `options: Set<Product.PurchaseOption> = []` forwarded unchanged to StoreKit, and have the typed-throwing signature `async throws(EntitlementPurchaseError) -> Product.PurchaseResult`. Feature purchases resolve through `entitlementRequirement.preferredEntitlement`, and entitlement purchases resolve through `preferredProductIdentifier`. While a purchase runs through these helpers, `entitlementAuthority.isPurchasing` and `entitlementAuthority.isPurchasing(_:)` reflect the in-flight product automatically.

```swift
do throws(EntitlementPurchaseError) {
    let outcome = try await purchase(
        AppFeature.export,
        with: entitlementAuthority,
        options: [.appAccountToken(accountID)]
    )
    // Inspect `.success`, `.pending`, or `.userCancelled`.
    _ = outcome
} catch {
    // `error` has type `EntitlementPurchaseError`.
    purchaseError = error
}
```

Inside a named `async` method (as in [Quick start](#quick-start)), a plain `do { ... } catch` infers `EntitlementPurchaseError` automatically; inline `Task` closures require `do throws(EntitlementPurchaseError)` in Swift 6.4.

When the product is loaded and StoreKit returns a `Product.PurchaseResult`, the overload awaits `entitlementAuthority.process(_:)` before returning. For a verified, eligible purchase, that publishes access (and writes your cache if the active entitlement set changed) before returning even while observation is stopped, schedules `Transaction.finish()`, and reconciles against `Transaction.currentEntitlements` when StoreKit loading is enabled. If the product is missing or StoreKit throws, no purchase result is processed.

- A missing product throws `EntitlementPurchaseError.productUnavailable(productID:)`, whose localized `failureReason` is `"This purchase isn't available right now."` without exposing raw product IDs in UI.
- `StoreKitError.userCancelled` normalizes to `Product.PurchaseResult.userCancelled`.
- Other StoreKit failures map to `.purchase(Product.PurchaseError)` or `.storeKit(StoreKitError)` and forward StoreKit's `LocalizedError` properties, with alert helpers falling back to a generic localized title when `errorDescription` is `nil`. Unrecognized errors stay in `.unknown(any Error)` with a generic localized title.

`.purchaseErrorAlert(for:)` accepts `Binding<EntitlementPurchaseError?>`, presents a localized alert when non-`nil`, and resets the binding to `nil` on dismissal.

### UIKit

UIKit targets that need only `EntitlementAuthority` can link `Entitlements` with no UI framework dependency. Linking `EntitlementsUI` adds scene- and view-controller-aware purchases and localized error alerts on iOS, iPadOS, Mac Catalyst, tvOS, and visionOS 26.0+, `UIWindowScene` subscription management and refund requests on iOS, iPadOS, Mac Catalyst, and visionOS 26.0+, and `UIViewController` offer-code redemption on iOS, iPadOS, Mac Catalyst, and visionOS 27.0+, all without importing `SwiftUI`. Hosting StoreKit's SwiftUI-only `ProductView(for:)` via `UIHostingController` or `UIHostingConfiguration` uses `EntitlementsUI` alongside `import SwiftUI` where those hosting views are built.

#### Lifecycle and automatic observation

Create one app-scoped `EntitlementAuthority` in your app composition root (such as `AppDelegate` or an app dependencies container) and inject it explicitly into view controllers, views, and coordinators through `init(entitlementAuthority:)` or Storyboard `instantiateViewController(identifier:creator:)`. Start it once at launch with `Task { await entitlementAuthority.start() }`. Never start or stop it from `viewWillAppear` or `viewDidDisappear`, and never stop it on individual `sceneDidDisconnect(_:)` callbacks in multi-window iPadOS apps. Observe `UIApplication.willEnterForegroundNotification` once at the composition root to call `await entitlementAuthority.refreshEntitlements()` (and `refreshProducts()` if `products` has not loaded).

On iOS 26.0+, UIKit automatic Observation tracking is enabled by default with no `Info.plist` key required. Reading `EntitlementAuthority` inside `UIView.updateProperties()`, `UIViewController.updateProperties()`, `updateContentUnavailableConfiguration(using:)`, `UIButton.configurationUpdateHandler`, cell and header `configurationUpdateHandler`, or compositional layout section providers invalidates automatically when those reads change.

This self-contained controller reuses `AppEntitlement` and `AppFeature` from [Quick start](#quick-start), with `runExport()` as a placeholder for your app's unlocked action.

```swift
import Entitlements
import EntitlementsUI
import StoreKit
import UIKit

@MainActor
final class ExportViewController: UIViewController {
    private let entitlementAuthority: EntitlementAuthority<AppEntitlement>
    private let exportButton = UIButton(configuration: .prominentGlass())
    private var purchaseTask: Task<Void, Never>?

    init(entitlementAuthority: EntitlementAuthority<AppEntitlement>) {
        self.entitlementAuthority = entitlementAuthority
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is unavailable.")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        var configuration = exportButton.configuration ?? .prominentGlass()
        configuration.title = "Export"
        exportButton.configuration = configuration
        exportButton.translatesAutoresizingMaskIntoConstraints = false
        exportButton.addAction(
            UIAction { [weak self] _ in self?.runExport() },
            for: .primaryActionTriggered
        )
        view.addSubview(exportButton)
        NSLayoutConstraint.activate([
            exportButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            exportButton.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
    }

    override func updateProperties() {
        super.updateProperties()
        let entitled = entitlementAuthority.isEntitled(to: AppFeature.export)
        exportButton.isHidden = !entitled
        exportButton.isEnabled = entitled
    }

    override func updateContentUnavailableConfiguration(
        using state: UIContentUnavailableConfigurationState
    ) {
        guard !entitlementAuthority.isEntitled(to: AppFeature.export) else {
            contentUnavailableConfiguration = nil
            return
        }

        var configuration = UIContentUnavailableConfiguration.empty()
        configuration.image = UIImage(systemName: "lock.fill")
        configuration.text = "Export Requires Plus"

        var button = UIButton.Configuration.filled()
        if let price = entitlementAuthority.product(for: AppFeature.export)?.displayPrice {
            button.title = "Upgrade to Plus — \(price)"
        } else {
            button.title = "Upgrade to Plus"
        }
        let isPurchasing = entitlementAuthority.isPurchasing(AppFeature.export)
        button.showsActivityIndicator = isPurchasing

        configuration.button = button
        configuration.buttonProperties.isEnabled = !isPurchasing
        configuration.buttonProperties.primaryAction = UIAction { [weak self] _ in
            self?.purchasePlus()
        }
        contentUnavailableConfiguration = configuration
    }

    private func purchasePlus() {
        guard purchaseTask == nil else { return }

        let authority = entitlementAuthority
        purchaseTask = Task { @MainActor [weak self] in
            defer { self?.purchaseTask = nil }
            guard let self else { return }

            do throws(EntitlementPurchaseError) {
                try await authority.purchase(AppFeature.export, confirmIn: self)
            } catch {
                guard viewIfLoaded?.window != nil else { return }
                presentPurchaseError(error)
            }
        }
    }

    private func runExport() {
        // Perform the unlocked export action.
    }
}
```

Avoid unnecessary auto-focus on passive updates. When replacing a locked overlay removes the control the person just activated and you want VoiceOver focus on a newly visible control after a successful purchase, flush pending updates first (`updatePropertiesIfNeeded()`, then `view.layoutIfNeeded()`) before calling `UIAccessibility.post(notification: .screenChanged, argument: exportButton)`. For intentional post-load lock and unlock animations, trigger `setNeedsUpdateProperties()` inside `UIView.animate(withDuration:delay:options:animations:completion:)` with `[.flushUpdates]` only when `!UIAccessibility.isReduceMotionEnabled`, instead of animating unconditionally inside `updateProperties()`.

#### Purchases, alerts, cells, and subscriptions

Call `entitlementAuthority.purchase(_:confirmIn:options:)` with a feature, entitlement, or product identifier and either a `UIViewController` or `some UIScene`. `options:` defaults to `[]` and forwards `Set<Product.PurchaseOption>` unchanged to StoreKit. Each variant is `@discardableResult` and throws `EntitlementPurchaseError`, with the same `isPurchasing` tracking, `process(_:)` completion before return, `StoreKitError.userCancelled` normalization, and error mapping as SwiftUI's [`PurchaseAction` overloads](#purchases-and-storekit-views).

Present caught errors with `presentPurchaseError(_:animated:onDismiss:)` on `UIViewController`, or customize the alert from `UIAlertController.purchaseError(_:onDismiss:)`. Do not cancel an in-flight purchase task in `viewWillDisappear`, because StoreKit's confirmation sheet is modal. Guard only post-purchase UI work on `viewIfLoaded?.window != nil`.

Collection and table cells re-track authority reads automatically across reuse inside `configurationUpdateHandler`.

For system subscription, refund, and offer-code sheets:

- `AppStore.showManageSubscriptions(in:subscriptionGroupID:)` accepts any `StoreSubscriptionGroupIdentifier` on a `UIWindowScene` on iOS, iPadOS, Mac Catalyst, and visionOS 26.0+ (omit or hide that control in Mac Catalyst or when `ProcessInfo.processInfo.isiOSAppOnMac` is `true`).
- `Transaction.beginRefundRequest(for:in:)` presents StoreKit's refund sheet for a typed product identifier in a `UIWindowScene` on iOS, iPadOS, Mac Catalyst, and visionOS 26.0+.
- `entitlementAuthority.presentOfferCodeRedeemSheet(from:options:)` presents StoreKit's offer-code sheet from a `UIViewController` on iOS, iPadOS, Mac Catalyst, and visionOS 27.0+ and awaits `process(_:)` before returning.

Here `feature` is an `AppFeature`, `entitlementAuthority` is your authority, and `AppSubscriptionGroup` conforms to `StoreSubscriptionGroupIdentifier`.

```swift
cell.configurationUpdateHandler = { cell, state in
    var content = UIListContentConfiguration.cell().updated(for: state)
    content.text = String(describing: feature)
    let entitled = entitlementAuthority.isEntitled(to: feature)
    content.image = UIImage(systemName: entitled ? "checkmark.circle.fill" : "lock.fill")
    cell.contentConfiguration = content
}

if !ProcessInfo.processInfo.isiOSAppOnMac,
   !ProcessInfo.processInfo.isMacCatalystApp,
   let windowScene = viewIfLoaded?.window?.windowScene
{
    Task { @MainActor in
        try? await AppStore.showManageSubscriptions(
            in: windowScene,
            subscriptionGroupID: AppSubscriptionGroup.membership
        )
    }
}
```

#### Hosted ProductView

StoreKit's merchandising views (`ProductView`, `StoreView`, `SubscriptionStoreView`) are SwiftUI-only. Host `ProductView(for:)` in UIKit via `UIHostingController` (setting `sizingOptions = [.intrinsicContentSize]` for Auto Layout cards, `sizingOptions = [.preferredContentSize]` for self-sizing sheets and popovers, or leaving the default for fixed sheet detents such as `.medium()`) or via `UIHostingConfiguration` inside cells. Pass `.environment(entitlementAuthority)`, never `.entitlementAuthority(entitlementAuthority)`, so the UIKit app keeps single lifecycle ownership.

Attach `.onInAppPurchaseCompletion(with: entitlementAuthority)` to the hosted view so completed `ProductView` purchases forward straight to `entitlementAuthority.process(_:)` and present localized error alerts automatically, instead of waiting for `Transaction.updates`. Pass `presentsErrorAlert: false` and an `onCompletion` closure if you prefer custom error presentation.

See [`PaywallPresenterExample.swift`](Tests/StoreKitHost/HostTests/PaywallPresenterExample.swift) for a complete, tested UIKit paywall presenter that hosts `ProductView(for:)` in a sheet and dismisses it automatically through Swift's `Observations` async sequence when an entitlement grant arrives.

### AppKit and manual observation

SwiftUI-free macOS models can link `Entitlements` alone, while AppKit targets on macOS 26.0+ can link `EntitlementsUI` for `NSWindow`-aware purchases (`entitlementAuthority.purchase(_:confirmIn:options:)`), localized `NSAlert` builders (`NSAlert.purchaseError(_:)`), `NSViewController` refund requests (`Transaction.beginRefundRequest(for:in:)`), and macOS 27.0+ `NSWindow` offer-code redemption (`entitlementAuthority.presentOfferCodeRedeemSheet(from:options:)`), as well as embedding SwiftUI `ProductView(for:)` inside `NSHostingController` or `NSHostingView`.

Create one app-scoped `EntitlementAuthority` in `NSApplicationDelegate` (or an app dependencies container), start it once in `applicationDidFinishLaunching(_:)`, stop it in `applicationWillTerminate(_:)`, and refresh on `NSApplication.willBecomeActiveNotification` when you want foreground updates. Never tie `start()` and `stop()` to individual windows in a multi-window macOS app. When embedding SwiftUI views via `NSHostingController` or `NSHostingView`, attach `.environment(entitlementAuthority)` instead of `.entitlementAuthority(_:)`.

`entitlementAuthority.purchase(_:confirmIn:options:)` accepts a feature, entitlement, or product identifier and an `NSWindow`, throwing `EntitlementPurchaseError` with the same `isPurchasing` tracking, `process(_:)` completion before return, `StoreKitError.userCancelled` normalization, and error mapping as SwiftUI and UIKit. Present caught errors with `NSAlert.purchaseError(_:)`. This example reuses `AppEntitlement`, `AppFeature`, `EntitlementCache`, and `makeEntitlementAuthority(cache:)` from [Quick start](#quick-start).

```swift
import AppKit
import Entitlements
import EntitlementsUI
import StoreKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let entitlementAuthority = makeEntitlementAuthority(cache: .shared)

    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { await entitlementAuthority.start() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        entitlementAuthority.stop()
    }

    func purchaseExport(in window: NSWindow) {
        Task { @MainActor in
            do throws(EntitlementPurchaseError) {
                try await entitlementAuthority.purchase(AppFeature.export, confirmIn: window)
            } catch {
                _ = await NSAlert.purchaseError(error).beginSheetModal(for: window)
            }
        }
    }
}
```

Outside SwiftUI and UIKit's automatic update passes (including AppKit controllers, coordinators, diffable data source snapshots, and auto-dismissing a presented paywall when an external grant arrives), observe `EntitlementAuthority` directly with Swift's standard `Observation.Observations` async sequence. Cancel the observation task on teardown or dismissal to stop updates immediately.

```swift
import Entitlements
import Observation

@MainActor
final class ExportCoordinator {
    private var observationTask: Task<Void, Never>?
    private(set) var canExport = false

    func bind(to entitlementAuthority: EntitlementAuthority<AppEntitlement>) {
        observationTask?.cancel()
        observationTask = Task { @MainActor [weak self] in
            let stream = Observations { @MainActor in
                entitlementAuthority.isEntitled(to: AppFeature.export)
            }
            for await entitled in stream {
                guard let self else { break }
                self.canExport = entitled
            }
        }
    }

    func unbind() {
        observationTask?.cancel()
        observationTask = nil
    }
}
```

## StoreKit semantics

Symbol comments in `Sources/` document individual declarations. Five core rules apply to every integration.

- **Unknown products and consumables stay untouched.** Transactions where `StoreEntitlement.init?(transaction:)` returns `nil` and all consumable transactions grant no entitlements and are never finished by the authority.
- **Billing grace stays entitled.** A past `expirationDate` on an auto-renewable subscription does not remove access on its own because StoreKit keeps grace-period subscriptions in `Transaction.currentEntitlements`. `expirationDate(for:)` still reports that date for display without enforcing a local cutoff. While started, the authority seeds `subscriptionStatuses` from `Product.SubscriptionInfo.Status.all` at launch, observes `Product.SubscriptionInfo.Status.updates` for live status changes, and triggers reconciliation when grace ends.
- **Unverified transactions never grant or revoke access.** A transient verification failure preserves previously verified support for that exact product and ownership source (and already-held unattributed cached access for its mapped entitlement) without locking out existing users.
- **Non-renewing cutoffs are app-owned.** Returning `nil` from `nonRenewingSubscriptionExpirationDate` leaves an otherwise active non-renewing purchase undelivered and unfinished, while revoked or upgraded transactions still settle. The authority rechecks verified cutoffs whenever access publishes and runs no internal timer.
- **Access, confirmation, and provenance commit together, tracked separately.** `entitlements`, `hasConfirmedEntitlements`, `hasActivePurchase(of:)`, ownership provenance, and `expirationDate(for:)` publish from one snapshot so observers never see a mixed state, while Observation tracks each domain separately (alongside independent key paths for `subscriptionStatuses` and `isPurchasing`). `storeEntitlements` runs only when the published entitlement set changes.

Read [`Documentation/StoreKit-Semantics.md`](Documentation/StoreKit-Semantics.md) for the complete lookup reference on rare StoreKit edge cases.

| Lookup topic | Section |
| --- | --- |
| Cache writes, ephemeral mode, `hasConfirmedEntitlements`, snapshot observation, disabled reconciliation, and Transaction Manager deletions | [Caching and disabled reconciliation](Documentation/StoreKit-Semantics.md#caching-and-disabled-reconciliation) |
| Ownership and expiration provenance, `purchaseDate`/`signedDate` ordering, refund reversals, lagging replays, and omitted sources | [Eligibility, ownership, and ordering](Documentation/StoreKit-Semantics.md#eligibility-ownership-and-ordering) |
| Non-renewing cutoff evaluation, `nil` handling, and expiration rechecks | [Non-renewing subscription cutoffs](Documentation/StoreKit-Semantics.md#non-renewing-subscription-cutoffs) |
| Billing grace, launch-seeded and live `subscriptionStatuses`, completed snapshots, pending-delivery retention, cancelled passes, and deferred withdrawals | [Reconciliation, billing grace, and cancellation](Documentation/StoreKit-Semantics.md#reconciliation-billing-grace-and-cancellation) |
| Unverified provenance retention and fraud policy boundary | [Unverified transactions](Documentation/StoreKit-Semantics.md#unverified-transactions) |
| Complete transaction finishing rules, including unsettled past-expiry redelivery | [Transaction finishing](Documentation/StoreKit-Semantics.md#transaction-finishing) |
| Product refresh generation ordering, cancellation, storefront updates, startup re-entrancy, observer lifetimes, and `isPurchasing` tracking | [Product refreshes and startup lifecycle](Documentation/StoreKit-Semantics.md#product-refreshes-and-startup-lifecycle) |

## Development

Run the macOS package build and fixture-backed unit tests (core, SwiftUI, and AppKit coverage) from the package root.

```sh
swift build
swift test
swift test -c release
```

Run the iOS Simulator package suite (including iOS-only SwiftUI and UIKit APIs) and the application-hosted `StoreKitTest` suite in `Tests/StoreKitHost/StoreKitHost.xcodeproj` (which runs against a local `.storekit` configuration with no Apple ID or signing team required).

```sh
xcodebuild test \
  -scheme swift-entitlements-Package \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' \
  SWIFT_SUPPRESS_WARNINGS=NO

xcodebuild test \
  -project Tests/StoreKitHost/StoreKitHost.xcodeproj \
  -scheme StoreKitHost \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' \
  -parallel-testing-enabled NO \
  SWIFT_SUPPRESS_WARNINGS=NO
```

`Package.resolved` is generated locally by Swift Package Manager and is ignored by Git. [CI](.github/workflows/ci.yml) runs `swift build`, `swift test --enable-code-coverage`, `swift test -c release`, cross-platform builds for `tvOS`, `watchOS`, `visionOS`, and `Mac Catalyst`, the iOS Simulator package tests, and the hosted `StoreKitHost` suite on GitHub's `xcode-27` runner.

## Contributions

Entitlements is not accepting source contributions at this time. Bug reports will be considered.

## Author

[Kyle Hughes](https://kylehugh.es)

[![Bluesky][bluesky_image]][bluesky_url]<br>
[![LinkedIn][linkedin_image]][linkedin_url]<br>
[![Mastodon][mastodon_image]][mastodon_url]

[bluesky_image]: https://img.shields.io/badge/Bluesky-0285FF?logo=bluesky&logoColor=fff
[bluesky_url]: https://bsky.app/profile/kylehugh.es
[linkedin_image]: https://img.shields.io/badge/LinkedIn-0A66C2?logo=linkedin&logoColor=fff
[linkedin_url]: https://www.linkedin.com/in/kyle-hughes
[mastodon_image]: https://img.shields.io/mastodon/follow/109356914477272810?domain=https%3A%2F%2Fmister.computer&style=social
[mastodon_url]: https://mister.computer/@kyle

## Resources

- [StoreKit `Product`](https://developer.apple.com/documentation/storekit/product)
- [StoreKit `Transaction`](https://developer.apple.com/documentation/storekit/transaction)
- [StoreKit `Transaction.currentEntitlements`](https://developer.apple.com/documentation/storekit/transaction/currententitlements)
- [StoreKit `ProductView`](https://developer.apple.com/documentation/storekit/productview)

## License

Entitlements is available under the MIT license. See [`LICENSE`](LICENSE) for details.
