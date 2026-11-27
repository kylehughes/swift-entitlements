# Entitlements

[![Platform Versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fkylehughes%2Fswift-entitlements%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/kylehughes/swift-entitlements)
[![Swift Versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fkylehughes%2Fswift-entitlements%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/kylehughes/swift-entitlements)
[![Test](https://github.com/kylehughes/swift-entitlements/actions/workflows/ci.yml/badge.svg)](https://github.com/kylehughes/swift-entitlements/actions/workflows/ci.yml)

Entitlements lets iOS, iPadOS, and macOS apps check StoreKit access by capability, such as exporting documents, instead of raw product identifier strings. You declare your product identifiers, entitlements, and features as Swift types. `EntitlementAuthority` loads products, reconciles current entitlements, observes transaction and subscription status updates, and restores launch state through your cache closures.

Link `Entitlements` alone for UI-free models, AppKit, or custom UIKit code, or add `EntitlementsUI` for SwiftUI property wrappers, `ProductView(for:)`, purchase helpers, and localized error alerts. App Store Connect setup, cache storage, logging, and server policy remain in your app.

[Quick start](#quick-start) · [Installation](#installation) · [SwiftUI](#swiftui) · [UIKit](#uikit) · [AppKit and manual observation](#appkit-and-manual-observation) · [StoreKit semantics](#storekit-semantics)

## Quick start

Suppose an app gates `ExportView` behind an app-defined feature `AppFeature.export`, unlocked by a `pro` entitlement from monthly, annual, or lifetime products. In a descendant SwiftUI view, `@EntitledFeature` reads access from the environment and `@Environment(\.purchase)` runs the upgrade.

```swift
import EntitlementsUI
import StoreKit
import SwiftUI

struct ContentView: View {
    @Environment(\.purchase)
    private var purchase

    @EntitledFeature(AppFeature.export)
    private var export

    @State private var purchaseResult: EntitlementPurchaseResult?

    var body: some View {
        if export.isEntitled() {
            ExportView()
        } else {
            Button("Upgrade to Pro") {
                Task {
                    purchaseResult = await purchase(export)
                }
            }
            .purchaseErrorAlert(for: $purchaseResult)
        }
    }
}
```

When the user taps the upgrade button, `purchase(export)` buys the feature's preferred product and awaits `EntitlementAuthority.process(_:)` before returning. A verified, eligible purchase updates `export.isEntitled()` immediately, writes your cache when the active entitlement set changes, and schedules `Transaction.finish()`. Pending, cancelled, and unverified outcomes leave entitlement state unchanged without showing an alert, while `.failure` results present a localized alert through `.purchaseErrorAlert(for:)`.

Define the product identifiers, entitlement mapping, and feature that back `ContentView`.

```swift
import Entitlements
import StoreKit

enum AppProductIdentifier: String, CaseIterable, StoreProductIdentifier {
    case proMonthly = "com.example.app.pro.monthly"
    case proAnnual = "com.example.app.pro.annual"
    case proLifetime = "com.example.app.pro.lifetime"
}

enum AppEntitlement: String, StoreEntitlement {
    case pro

    init?(transaction: Transaction) {
        switch AppProductIdentifier(transaction: transaction) {
        case .proMonthly, .proAnnual, .proLifetime:
            self = .pro
        case nil:
            return nil
        }
    }

    var preferredProductIdentifier: AppProductIdentifier { .proAnnual }
    var title: String { "Pro" }
}

enum AppFeature: EntitlementFeature {
    typealias Entitlement = AppEntitlement

    case export

    var entitlementRequirement: EntitlementRequirement<AppEntitlement> { .init(.pro) }
}
```

Next, create an `EntitlementAuthority` and install it at the root of your SwiftUI hierarchy. Here `EntitlementCache` is an app-defined `@MainActor` store exposing `shared` and `var entitlements: Set<AppEntitlement>?`.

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

struct RootView: View {
    @State private var entitlementAuthority = makeEntitlementAuthority(cache: .shared)

    var body: some View {
        ContentView()
            .entitlementAuthority(entitlementAuthority)
    }
}
```

`.entitlementAuthority(_:)` adds the authority to the environment, calls `start()` on appear to load products, reconcile entitlements, and observe StoreKit updates, and calls `stop()` on disappear. For UIKit or AppKit apps, create one app-scoped authority and call `start()` at launch instead (see [UIKit](#uikit) and [AppKit and manual observation](#appkit-and-manual-observation)).

## Installation

This repository (`https://github.com/kylehughes/swift-entitlements.git`) is private, so you need repository access to fetch it.

Add the package to `Package.swift`, then link the products your targets need.

```swift
dependencies: [
    .package(url: "https://github.com/kylehughes/swift-entitlements.git", from: "1.0.0"),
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
| `Entitlements` | Core protocols, `EntitlementAuthority`, configuration, and `observeState(_:)`, with no UI framework dependency. Link in model, AppKit, or SwiftUI-free UIKit targets. |
| `EntitlementsUI` | SwiftUI property wrappers, modifiers, `ProductView(for:)`, `PurchaseAction` overloads, localized error alerts, and iOS/iPadOS (excluding Mac Catalyst) UIKit purchase, alert, and subscription helpers. |

In Xcode, choose File > Add Package Dependencies, enter `https://github.com/kylehughes/swift-entitlements.git`, select Up to Next Major Version from `1.0.0`, and link the products your targets use. `Entitlements` depends on [AsyncResult](https://github.com/kylehughes/swift-async-result) (`1.0.0` up to next major).

### Compatibility

- **Swift** 6.3 or later (`swift-tools-version: 6.3`, Swift 6 language mode).
- **Xcode** 26.4 or later.
- **Platforms** iOS 26.0+ and macOS 26.0+.

`View.manageSubscriptionsSheet(isPresented:subscriptionGroupID:)` compiles for iOS, iPadOS, and Mac Catalyst and is unavailable on native macOS, tvOS, and watchOS. Because macOS 26 does not display StoreKit's manage-subscriptions sheet in Mac Catalyst or in iOS apps running on Mac (`ProcessInfo.processInfo.isiOSAppOnMac`), hide that control there. `EntitlementsUI`'s UIKit helpers (`EntitlementAuthority.purchase(_:confirmIn:options:)`, `UIAlertController.purchaseError`, `UIViewController.presentPurchaseError`, and `AppStore.showManageSubscriptions(in:subscriptionGroupID:)`) compile only for iOS and iPadOS 26.0+ and are excluded on Mac Catalyst.

[CI](.github/workflows/ci.yml) runs the macOS package tests, the iOS Simulator package tests, and the hosted `StoreKitTest` suite on macOS 26 with Xcode 26.4.1.

## Modeling products, entitlements, and features

### Product identifiers and entitlements

An enum conforming to `CaseIterable`, `RawRepresentable` (`RawValue == String`), and `StoreProductIdentifier` receives default `allIDs`, `id`, and `init?(transaction:)` implementations. `EntitlementAuthority` loads `Product.products(for: Entitlement.ProductIdentifier.allIDs)` on `start()` and `refreshProducts()`.

`StoreEntitlement` refines `Codable`, `Hashable`, `Identifiable` (`ID == Self`), and `Sendable`. Return `nil` from `init?(transaction:)` for products outside this entitlement domain, including distinct items sold under one shared generic product identifier such as Advanced Commerce items, so your app can deliver and finish them outside the authority. Because `init?(transaction:)` may run off the main actor and receives both verified and unverified transactions, inspect transaction metadata without granting access or performing side effects.

Check entitlements on `EntitlementAuthority` with `has(_:)`, `has(anyOf:)`, `doesNotHave(_:)`, and `doesNotHave(anyOf:)`. When several products grant the same entitlement, call `hasPurchased(_:)` to tell them apart, for example when offering a lifetime upgrade only to active subscribers who do not already own it.

```swift
if entitlementAuthority.hasPurchased(.proAnnual),
   !entitlementAuthority.hasPurchased(.proLifetime)
{
    // Offer an upgrade to the lifetime purchase.
}
```

`EntitlementAuthority` tracks one current purchase record per product identifier and ownership type, so personal (`.purchased`), Family Sharing (`.familyShared`), and other StoreKit ownership types coexist and update independently. `hasPurchased(_:)` reports only active personal (`.purchased`) purchases that currently grant access. Non-purchased ownership types grant their entitlement through `has(_:)` and `isEntitled(to:)` while `hasPurchased(_:)` returns `false`. Cached entitlements and `#if DEBUG` authorities start without purchase provenance and report `false` for `hasPurchased(_:)` until a verified personal delivery or completed reconciliation attributes them.

### Features and alternative access

`EntitlementFeature` pairs a capability with an `EntitlementRequirement<Entitlement>`. Both `EntitlementRequirement(preferredEntitlement:entitlements:)` and its `Codable` decoder insert `preferredEntitlement` into `entitlements` when omitted, so the preferred purchase option always belongs to the unlocking set. Purchasing that product still depends on verification, revocation status, and any app-owned cutoff before access unlocks.

Check StoreKit-backed access with `isEntitled(to:)` or `isNotEntitled(to:)`. Features without non-StoreKit access keep the default `AlternativeCondition == Never`. To also grant access from app state such as staff accounts, team plans, or legacy migrations, declare an `AlternativeCondition` type and implement `isAlternativelyEntitled(basedOn:)`.

```swift
import Entitlements

enum TeamFeature: EntitlementFeature {
    typealias AlternativeCondition = Bool
    typealias Entitlement = AppEntitlement

    case export

    var entitlementRequirement: EntitlementRequirement<AppEntitlement> {
        .init(.pro)
    }

    func isAlternativelyEntitled(basedOn alternativeCondition: Bool) -> Bool {
        alternativeCondition
    }
}
```

Given an app-owned `account` value with `isStaff: Bool`, evaluate StoreKit entitlements or the alternative condition together with `isEntitled(to:given:)` or `isNotEntitled(to:given:)`.

```swift
let canExport = entitlementAuthority.isEntitled(to: TeamFeature.export, given: account.isStaff)
```

On `EntitlementAuthority`, `isEntitled(to:)` checks StoreKit entitlements alone and `isEntitled(to:given:)` checks either path. On SwiftUI `@EntitledFeature` and `@Entitled` resolvers, a non-`Never` `AlternativeCondition` replaces the no-argument `isEntitled()` and `isNotEntitled()` methods with `isEntitled(given:)` and `isNotEntitled(given:)` so views cannot omit the condition.

## Configuring and running the authority

`EntitlementAuthority` is a `@MainActor`, `@Observable` class exposing `entitlements` (`EntitlementState`, loaded synchronously from `loadCachedEntitlements`), `products` (`AsyncResult<[Product], any Error>`, starting `.inProgress`), and `isStarted`. Failed and in-progress entitlement states evaluate as not entitled. `product(for:)` accepts a product identifier, entitlement, or feature and returns `nil` before an initial load succeeds, after a failed initial load, or when StoreKit did not return that identifier. Once products load during a session, they stay available across later in-flight or failed refreshes.

### Caching and StoreKit policy

`EntitlementAuthorityConfiguration` takes app-owned closures for caching, logging, and StoreKit policy. Every closure runs on `@MainActor` except `nonRenewingSubscriptionExpirationDate`, which is `@Sendable`, synchronous, and may run off the main actor.

- Use `.cached(loadEntitlements:storeEntitlements:)` when your cache stores `Set<Entitlement>?`. A `nil` load becomes `.inProgress`, updated successful sets write back, and `.inProgress` or failed states clear storage with `nil`. Opt out of persistence across launches by passing `loadEntitlements: { nil }` and `storeEntitlements: { _ in }`, or initialize `EntitlementAuthorityConfiguration` directly with `loadCachedEntitlements` and `storeCachedEntitlements`.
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

Call `start()` from an app lifecycle boundary or attach `.entitlementAuthority(_:)` to a root SwiftUI view. `start()` begins observing `Transaction.updates` and `Product.SubscriptionInfo.Status.updates`, then runs `refreshProducts()` and `refreshEntitlements()` concurrently. Calling `start()` while already started or from an already-cancelled task does nothing. `stop()` cancels both observer tasks (including any reconciliation running inside them) without cancelling caller-initiated refreshes or startup refreshes that have already begun. See [Product refreshes and startup lifecycle](Documentation/StoreKit-Semantics.md#product-refreshes-and-startup-lifecycle) for startup cancellation, re-entrancy, and observer lifetime details.

Reload StoreKit state when needed, such as on foreground return. Call `restorePurchases()` (or `syncPurchases()`) only from explicit restore UI, because the default `AppStore.sync()` may prompt for authentication. `refreshEntitlements()` reconciles only when `shouldLoadCurrentEntitlementsFromStoreKit` returns `true`. Both restore methods run `syncPurchasesWithAppStore` before calling `refreshEntitlements()` and throw sync errors without refreshing entitlements.

```swift
await entitlementAuthority.refreshProducts()
await entitlementAuthority.refreshEntitlements()
try await entitlementAuthority.restorePurchases()
```

Outside `EntitlementsUI`, pass any StoreKit `Product.PurchaseResult` (such as from `product.purchase(confirmIn:options:)`) to `await entitlementAuthority.process(purchaseResult)`. A verified, eligible `.success` publishes access immediately, writes your cache when the active entitlement set changes, schedules `Transaction.finish()` without awaiting it, and reconciles against `Transaction.currentEntitlements` when StoreKit loading is enabled. `.pending` and `.userCancelled` leave state unchanged. In `DEBUG` builds, `EntitlementAuthority.locked(configuration:)` and `EntitlementAuthority.unlocked(with:configuration:)` return authorities with completed entitlements, an empty successful product list, and no attributed purchases, bypassing `loadCachedEntitlements` without writing to the cache or starting StoreKit observation.

## Integrating with SwiftUI, UIKit, and AppKit

### SwiftUI

#### Lifecycle and modifiers

Install one matching `EntitlementAuthority` in the environment above any view reading `@EntitledFeature` or `@Entitled`.

- Use `.entitlementAuthority(authority)` when the view owns lifecycle. It starts on appear, stops on disappear, and cancels a scheduled startup if the view disappears before startup runs. Replacing the authority on a visible view stops the old authority before starting the new one without resetting content identity. Give each authority one lifecycle owner.
- Use `.environment(authority)` when an app delegate, scene controller, or root model calls `start()` and `stop()`, including multi-window macOS apps sharing one authority.
- Use `.previewEntitlementAuthority(_:)`, `.previewEntitlementAuthority(lockedFor:configuration:)`, or `.previewEntitlementAuthority(unlockedWith:configuration:)` in `#if DEBUG` previews so StoreKit observation never starts outside a running app.

Read features with `@EntitledFeature(AppFeature.export)` (or `@Entitled(feature:)`) and entitlements with `@Entitled(entitlement: AppEntitlement.pro)`. Check access with `isEntitled()` or `isNotEntitled()`, or `isEntitled(given:)` and `isNotEntitled(given:)` when the feature declares an `AlternativeCondition` (see [Features and alternative access](#features-and-alternative-access)).

`.animation(onPurchaseOf:)` animates default SwiftUI transitions when StoreKit-backed access changes for a resolver and does not track a feature's `AlternativeCondition`. `.manageSubscriptionsSheet(isPresented:subscriptionGroupID:)` accepts any `RawRepresentable` string identifier and forwards it to StoreKit. It is unavailable on native macOS, tvOS, and watchOS, and macOS 26 does not display the sheet in Mac Catalyst or when `ProcessInfo.processInfo.isiOSAppOnMac` is `true` (see [Compatibility](#compatibility)).

#### Purchases and ProductView

In SwiftUI, handle purchases with either StoreKit's native `ProductView(for:)` or a custom button calling `@Environment(\.purchase)`. Pick one per product so two purchase controls do not compete.

`ProductView(for:)` builds a StoreKit [`ProductView`][productview-docs] from an entitlement, feature, or resolver (with icon, `prefersPromotionalIcon`, `placeholderIcon`, and `ProductIconPhase` overloads) and renders StoreKit's own purchase button. By default, StoreKit shows its own failure alerts and delivers completed purchases to your started authority through `Transaction.updates`. If you attach a custom `.onInAppPurchaseCompletion(perform:)` handler, StoreKit stops doing both, so your closure owns error presentation and must forward successful `Product.PurchaseResult` values to `await entitlementAuthority.process(_:)`. This example reuses `AppFeature` from [Quick start](#quick-start).

```swift
import EntitlementsUI
import StoreKit
import SwiftUI

struct UpgradeSheet: View {
    @EntitledFeature(AppFeature.export)
    private var export

    var body: some View {
        ProductView(for: export) {
            Image(systemName: "shippingbox")
        }
        .animation(onPurchaseOf: export)
    }
}
```

For custom purchase buttons, `EntitlementsUI` extends `PurchaseAction` (`@Environment(\.purchase)`) for resolvers, features, entitlements, and product identifiers. Resolvers carry their authority. Direct feature, entitlement, and product-identifier calls take `with: entitlementAuthority`. Feature purchases resolve through `entitlementRequirement.preferredEntitlement`, and entitlement purchases resolve through `preferredProductIdentifier`.

Each overload offers a typed-throwing form (`async throws(EntitlementPurchaseError) -> Product.PurchaseResult`) and a non-throwing form returning `EntitlementPurchaseResult` (`Result<Product.PurchaseResult, EntitlementPurchaseError>`). Provide return type context so Swift selects the form you intend, such as assigning to `EntitlementPurchaseResult?` (as in [Quick start](#quick-start)) or annotating `Product.PurchaseResult` (or discarding the result with `try await`) for the throwing form. Inside a view with `@Environment(\.purchase) private var purchase` and `entitlementAuthority`, the throwing form looks like this.

```swift
do {
    let outcome: Product.PurchaseResult = try await purchase(
        AppFeature.export,
        with: entitlementAuthority
    )
    // Inspect `.success`, `.pending`, or `.userCancelled`.
    _ = outcome
} catch {
    // `error` has type `EntitlementPurchaseError`.
}
```

When the product is loaded and StoreKit returns a `Product.PurchaseResult`, the overload awaits `entitlementAuthority.process(_:)` before returning. For a verified, eligible purchase, that publishes access (and writes your cache if the active entitlement set changed) before returning even while observation is stopped, schedules `Transaction.finish()`, and reconciles against `Transaction.currentEntitlements` when StoreKit loading is enabled. If the product is missing or StoreKit throws, no purchase result is processed.

- A missing product fails with `EntitlementPurchaseError.productUnavailable(productName:)`, using `entitlement.title` for feature and entitlement purchases or the raw identifier for product-identifier purchases.
- `StoreKitError.userCancelled` normalizes to `Product.PurchaseResult.userCancelled`.
- Other StoreKit failures map to `.storeKit(.purchase(_:))` or `.storeKit(.store(_:))` and forward StoreKit's `LocalizedError` properties, with alert helpers falling back to a generic localized title when `errorDescription` is `nil`. Unrecognized errors stay in `.unknown(any Error)` with a generic localized title.

`.purchaseErrorAlert(for:)` accepts `Binding<EntitlementPurchaseResult?>` or `Binding<EntitlementPurchaseError?>`. It ignores `.success` (including `.pending`, `.userCancelled`, and unverified transactions) and `nil` results, presents a localized alert from the package's string catalog for failures, and resets the binding to `nil` on dismissal. `EntitlementPurchaseResult.error` exposes the failure or returns `nil` on success.

[productview-docs]: https://developer.apple.com/documentation/storekit/productview

### UIKit

UIKit targets that need only `EntitlementAuthority` can link `Entitlements` with no UI framework dependency. On iOS and iPadOS 26.0+ (excluding Mac Catalyst), linking `EntitlementsUI` adds scene- and view-controller-aware purchases, localized error alerts, and typed subscription management without importing `SwiftUI`. Hosting StoreKit's SwiftUI-only `ProductView(for:)` via `UIHostingController` or `UIHostingConfiguration` uses `EntitlementsUI` alongside `import SwiftUI` where those hosting views are built.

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
    private var isPurchasing = false {
        didSet {
            setNeedsUpdateContentUnavailableConfiguration()
            setNeedsUpdateProperties()
        }
    }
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
        guard entitlementAuthority.isNotEntitled(to: AppFeature.export) else {
            contentUnavailableConfiguration = nil
            return
        }

        var configuration = UIContentUnavailableConfiguration.empty()
        configuration.image = UIImage(systemName: "lock.fill")
        configuration.text = "Export Requires Pro"

        var button = UIButton.Configuration.filled()
        if let price = entitlementAuthority.product(for: AppFeature.export)?.displayPrice {
            button.title = "Upgrade to Pro — \(price)"
        } else {
            button.title = "Upgrade to Pro"
        }
        button.showsActivityIndicator = isPurchasing

        configuration.button = button
        configuration.buttonProperties.isEnabled = !isPurchasing
        configuration.buttonProperties.primaryAction = UIAction { [weak self] _ in
            self?.purchasePro()
        }
        contentUnavailableConfiguration = configuration
    }

    private func purchasePro() {
        guard purchaseTask == nil else { return }
        isPurchasing = true

        let authority = entitlementAuthority
        purchaseTask = Task { @MainActor [weak self] in
            defer {
                self?.isPurchasing = false
                self?.purchaseTask = nil
            }
            guard let self else { return }

            let result: EntitlementPurchaseResult = await authority.purchase(
                AppFeature.export,
                confirmIn: self
            )

            guard viewIfLoaded?.window != nil else { return }
            presentPurchaseError(for: result)
        }
    }

    private func runExport() {
        // Perform the unlocked export action.
    }
}
```

Avoid unnecessary auto-focus on passive updates. When replacing a locked overlay removes the control the person just activated and you want VoiceOver focus on a newly visible control after a successful purchase, flush pending updates first (`updatePropertiesIfNeeded()`, then `view.layoutIfNeeded()`) before calling `UIAccessibility.post(notification: .screenChanged, argument: exportButton)`. For intentional post-load lock and unlock animations, trigger `setNeedsUpdateProperties()` inside `UIView.animate(withDuration:delay:options:animations:completion:)` with `[.flushUpdates]` only when `!UIAccessibility.isReduceMotionEnabled`, instead of animating unconditionally inside `updateProperties()`.

#### Purchases, alerts, cells, and subscriptions

Call `entitlementAuthority.purchase(_:confirmIn:options:)` with a feature, entitlement, or product identifier and either a `UIViewController` or `some UIScene`. `options:` defaults to `[]` and forwards `Set<Product.PurchaseOption>` unchanged to StoreKit. Each variant provides the same typed-throwing and `EntitlementPurchaseResult` overloads, `process(_:)` completion before return, `StoreKitError.userCancelled` normalization, and error mapping as SwiftUI's [`PurchaseAction` overloads](#purchases-and-productview).

Present failures with `presentPurchaseError(for:animated:onDismiss:)` or `presentPurchaseError(_:animated:onDismiss:)` on `UIViewController`, or customize the alert from `UIAlertController.purchaseError(_:onDismiss:)` or `UIAlertController.purchaseError(for:onDismiss:)`. Result-based helpers do nothing and return `nil` for `.success` outcomes, including `.pending`, `.userCancelled`, and unverified transactions. Do not cancel an in-flight purchase task in `viewWillDisappear`, because StoreKit's confirmation sheet is modal. Guard only post-purchase UI work on `viewIfLoaded?.window != nil`.

Collection and table cells re-track authority reads automatically across reuse inside `configurationUpdateHandler`. `AppStore.showManageSubscriptions(in:subscriptionGroupID:)` accepts any `RawRepresentable` string group identifier on a `UIWindowScene` (omit or hide that control when `ProcessInfo.processInfo.isiOSAppOnMac` is `true`). Here `feature` is an `AppFeature`, `entitlementAuthority` is your authority, and `AppSubscriptionGroup` is a `String`-backed enum holding your App Store Connect subscription group ID.

```swift
cell.configurationUpdateHandler = { cell, state in
    var content = UIListContentConfiguration.cell().updated(for: state)
    content.text = String(describing: feature)
    let entitled = entitlementAuthority.isEntitled(to: feature)
    content.image = UIImage(systemName: entitled ? "checkmark.circle.fill" : "lock.fill")
    cell.contentConfiguration = content
}

if !ProcessInfo.processInfo.isiOSAppOnMac,
   let windowScene = viewIfLoaded?.window?.windowScene
{
    Task { @MainActor in
        try? await AppStore.showManageSubscriptions(
            in: windowScene,
            subscriptionGroupID: AppSubscriptionGroup.pro
        )
    }
}
```

#### Hosted ProductView

StoreKit's merchandising views (`ProductView`, `StoreView`, `SubscriptionStoreView`) are SwiftUI-only on iOS 26. Host `ProductView(for:)` in UIKit via `UIHostingController` (setting `sizingOptions = [.intrinsicContentSize]` for Auto Layout cards, `sizingOptions = [.preferredContentSize]` for self-sizing sheets and popovers, or leaving the default for fixed sheet detents such as `.medium()`) or via `UIHostingConfiguration` inside cells. Pass `.environment(entitlementAuthority)`, never `.entitlementAuthority(entitlementAuthority)`, so the UIKit app keeps single lifecycle ownership.

By default (or with `.onInAppPurchaseCompletion(perform: nil)`), StoreKit emits completed purchases through `Transaction.updates` for your started authority and shows its own failure alert. Installing a custom non-`nil` `.onInAppPurchaseCompletion(perform:)` handler overrides both, so your closure owns error presentation and must forward successful `Product.PurchaseResult` values to `await entitlementAuthority.process(purchaseResult)`.

See [`PaywallPresenterExample.swift`](Tests/StoreKitHost/HostTests/PaywallPresenterExample.swift) for a complete, tested UIKit paywall presenter that hosts `ProductView(for:)` in a sheet and dismisses it automatically through `observeState(_:)` when an entitlement grant arrives.

### AppKit and manual observation

AppKit targets and SwiftUI-free macOS models link `Entitlements` alone (add `EntitlementsUI` only when embedding SwiftUI `ProductView(for:)` inside `NSHostingController` or `NSHostingView`). Because `EntitlementsUI`'s `UIViewController`/`UIScene` purchase helpers, `UIAlertController` alerts, `AppStore.showManageSubscriptions(in:subscriptionGroupID:)`, and `View.manageSubscriptionsSheet(isPresented:subscriptionGroupID:)` are unavailable on native macOS, AppKit code runs purchases and observation through `EntitlementAuthority` directly.

Create one app-scoped `EntitlementAuthority` in `NSApplicationDelegate` (or an app dependencies container), start it once in `applicationDidFinishLaunching(_:)`, stop it in `applicationWillTerminate(_:)`, and refresh on `NSApplication.willBecomeActiveNotification` when you want foreground updates. Never tie `start()` and `stop()` to individual windows in a multi-window macOS app. When embedding SwiftUI views via `NSHostingController` or `NSHostingView`, attach `.environment(entitlementAuthority)` instead of `.entitlementAuthority(_:)`.

To run a purchase from AppKit code, look up the loaded `Product` with `entitlementAuthority.product(for:)`, call StoreKit's [`product.purchase(confirmIn:options:)`][product-purchase-window-docs] with the presenting `NSWindow` (so confirmation appears on the right window in multi-window macOS apps), and forward the result to `await entitlementAuthority.process(_:)`. This example reuses `AppEntitlement`, `AppFeature`, `EntitlementCache`, and `makeEntitlementAuthority(cache:)` from [Quick start](#quick-start).

```swift
import AppKit
import Entitlements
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

    func purchaseExport(in window: NSWindow) async throws -> Product.PurchaseResult? {
        guard let product = entitlementAuthority.product(for: AppFeature.export) else {
            return nil
        }
        let result = try await product.purchase(confirmIn: window)
        await entitlementAuthority.process(result)
        return result
    }
}
```

[product-purchase-window-docs]: https://developer.apple.com/documentation/storekit/product/purchase(confirmin:options:)-8eai6

Outside UIKit's automatic update passes (including AppKit controllers, coordinators, diffable data source snapshots, and auto-dismissing a presented paywall when an external grant arrives), call `observeState(_:)`. The closure runs immediately and reruns whenever any authority property it read changes. Retain the returned `EntitlementAuthorityObservation` token while updates should run, and call `cancel()` on teardown or dismissal to stop updates immediately and release captured references.

```swift
import Entitlements

@MainActor
final class ExportCoordinator {
    private var observation: EntitlementAuthorityObservation<AppEntitlement>?
    private(set) var canExport = false

    func bind(to entitlementAuthority: EntitlementAuthority<AppEntitlement>) {
        observation = entitlementAuthority.observeState { [weak self] authority in
            self?.canExport = authority.isEntitled(to: AppFeature.export)
        }
    }

    func unbind() {
        observation?.cancel()
        observation = nil
    }
}
```

## StoreKit semantics

Symbol comments in `Sources/` document individual declarations. Five core rules apply to every integration.

- **Unknown products and consumables stay untouched.** Transactions where `StoreEntitlement.init?(transaction:)` returns `nil` and all consumable transactions grant no entitlements and are never finished by the authority.
- **Billing grace stays entitled.** A past `expirationDate` on an auto-renewable subscription does not remove access on its own because StoreKit keeps grace-period subscriptions in `Transaction.currentEntitlements`. While started, `Product.SubscriptionInfo.Status.updates` triggers reconciliation when grace ends.
- **Unverified transactions never grant or revoke access.** A transient verification failure preserves previously verified support for that exact product and ownership source (and already-held unattributed cached access for its mapped entitlement) without locking out existing users.
- **Non-renewing cutoffs are app-owned.** Returning `nil` from `nonRenewingSubscriptionExpirationDate` leaves an otherwise active non-renewing purchase undelivered and unfinished, while revoked or upgraded transactions still settle. The authority rechecks verified cutoffs whenever access publishes and runs no internal timer.
- **Access and purchase attribution commit together, tracked separately.** `entitlements` (read by `has(_:)` and `isEntitled(to:)`) and `hasPurchased(_:)` publish from one snapshot so observers never see a mixed state, while Observation tracks them separately so observers of one do not rerun when only the other changes. `storeCachedEntitlements` runs only when the published successful entitlement set changes.

Read [`Documentation/StoreKit-Semantics.md`](Documentation/StoreKit-Semantics.md) for the complete lookup reference on rare StoreKit edge cases.

| Lookup topic | Section |
| --- | --- |
| Cache write suppression, snapshot observation, disabled reconciliation, unattributed cache, and Xcode Transaction Manager deletions | [Caching and disabled reconciliation](Documentation/StoreKit-Semantics.md#caching-and-disabled-reconciliation) |
| Ownership separation, `purchaseDate`/`signedDate` ordering, refund reversals, lagging replays, and omitted sources | [Eligibility, ownership, and ordering](Documentation/StoreKit-Semantics.md#eligibility-ownership-and-ordering) |
| Non-renewing cutoff evaluation, `nil` handling, and expiration rechecks | [Non-renewing subscription cutoffs](Documentation/StoreKit-Semantics.md#non-renewing-subscription-cutoffs) |
| Billing grace, completed snapshots, pending-delivery retention, cancelled or superseded passes, and deferred withdrawals | [Reconciliation, billing grace, and cancellation](Documentation/StoreKit-Semantics.md#reconciliation-billing-grace-and-cancellation) |
| Unverified provenance retention and fraud policy boundary | [Unverified transactions](Documentation/StoreKit-Semantics.md#unverified-transactions) |
| Complete transaction finishing rules, including unsettled past-expiry redelivery | [Transaction finishing](Documentation/StoreKit-Semantics.md#transaction-finishing) |
| Product refresh generation ordering, cancellation, startup re-entrancy, and observer lifetimes | [Product refreshes and startup lifecycle](Documentation/StoreKit-Semantics.md#product-refreshes-and-startup-lifecycle) |

## Development

Run the macOS package build and fixture-backed unit tests (core and SwiftUI coverage) from the package root.

```sh
swift build
swift test
swift test -c release
```

Run the iOS Simulator package suite (including iOS-only SwiftUI and UIKit APIs) and the application-hosted `StoreKitTest` suite in `Tests/StoreKitHost/StoreKitHost.xcodeproj` (which runs against a local `.storekit` configuration with no Apple ID or signing team required).

```sh
xcodebuild test \
  -scheme Entitlements-Package \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' \
  SWIFT_SUPPRESS_WARNINGS=NO

xcodebuild test \
  -project Tests/StoreKitHost/StoreKitHost.xcodeproj \
  -scheme StoreKitHost \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' \
  -parallel-testing-enabled NO \
  SWIFT_SUPPRESS_WARNINGS=NO
```

`Package.resolved` is generated locally by Swift Package Manager and is ignored by Git.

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

No license file is present. All rights reserved.
