# Entitlements

[![Platform Versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fkylehughes%2Fswift-entitlements%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/kylehughes/swift-entitlements)
[![Swift Versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fkylehughes%2Fswift-entitlements%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/kylehughes/swift-entitlements)
[![Test](https://github.com/kylehughes/swift-entitlements/actions/workflows/ci.yml/badge.svg)](https://github.com/kylehughes/swift-entitlements/actions/workflows/ci.yml)

Entitlements sits between StoreKit transactions and app feature access. You define Swift types for
product identifiers, domain entitlements, and gated features, and `EntitlementAuthority` handles
product loading, current entitlement reconciliation, transaction and subscription status
observation, and launch-time caching through closures you supply.

App Store Connect setup, cache storage, logging, and server policy remain in your app.

## Quick start

Suppose an app gates `ExportView` behind `AppFeature.export`, unlocked by a `pro` entitlement from
monthly, annual, or lifetime products. In a descendant SwiftUI view, `@EntitledFeature` reads
access from the environment and `@Environment(\.purchase)` runs the upgrade.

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

When the user taps the button, `purchase(export)` looks up the loaded product (`proAnnual`) for
`export`'s preferred entitlement (`pro`), awaits StoreKit's purchase flow, and passes a returned
StoreKit result to `EntitlementAuthority.process(_:)` before returning. A verified, eligible
purchase updates `export.isEntitled()` immediately and writes your cache when the active
entitlement set changes. Pending and cancelled purchases (including normalized
`StoreKitError.userCancelled`) leave state unchanged without showing an alert, unverified
transactions never grant access on their own, and missing products or other StoreKit errors
bypass processing and populate `purchaseResult` for `.purchaseErrorAlert(for:)`.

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

    var preferredProductIdentifier: AppProductIdentifier {
        .proAnnual
    }

    var title: String {
        "Pro"
    }
}

enum AppFeature: EntitlementFeature {
    typealias Entitlement = AppEntitlement

    case export

    var entitlementRequirement: EntitlementRequirement<AppEntitlement> {
        .init(.pro)
    }
}
```

Create an `EntitlementAuthority` with app-owned cache closures and install it at the root of your
SwiftUI hierarchy. Here `EntitlementCache` is an app-defined `@MainActor` store with a `shared`
instance and `var entitlements: Set<AppEntitlement>?` backed by `UserDefaults` or another store.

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

`.entitlementAuthority(_:)` adds the authority to the environment, starts loading products and
observing StoreKit updates when the view appears, and stops observing when the view disappears.

## Installation

This repository (`https://github.com/kylehughes/swift-entitlements.git`) is private and has no
tagged release yet. You need repository access and should depend on `main` until a version tag
exists.

Add the package to `Package.swift`, then link `Entitlements` (core model, authority, and manual
observation, with no UI framework dependency) in model, AppKit, or SwiftUI-free UIKit targets and
`EntitlementsUI` in SwiftUI or UIKit targets that use the package's purchase, alert, subscription,
or `ProductView` helpers.

```swift
dependencies: [
    .package(url: "https://github.com/kylehughes/swift-entitlements.git", branch: "main"),
]
```

```swift
dependencies: [
    .product(name: "Entitlements", package: "swift-entitlements"),
    .product(name: "EntitlementsUI", package: "swift-entitlements"),
]
```

In Xcode, choose File > Add Package Dependencies, enter
`https://github.com/kylehughes/swift-entitlements.git`, select the `main` branch, and link the
products your targets use. `Entitlements` depends on
[AsyncResult](https://github.com/kylehughes/swift-async-result) (`1.0.0` up to next major).

### Compatibility

- **Swift** 6.3 or later (`swift-tools-version: 6.3`, Swift 6 language mode).
- **Xcode** 26.4 or later.
- **Platforms** iOS 26.0+ and macOS 26.0+.

`View.manageSubscriptionsSheet(isPresented:subscriptionGroupID:)` is unavailable on macOS, tvOS,
and watchOS, so among declared platforms it is available only on iOS. `EntitlementsUI`'s UIKit
conveniences (`EntitlementAuthority.purchase(_:confirmIn:options:)`,
`UIAlertController.purchaseError`, `UIViewController.presentPurchaseError`, and
`AppStore.showManageSubscriptions(in:subscriptionGroupID:)`) are available on iOS and iPadOS 26.0+
(excluding Mac Catalyst). Automated checks in [CI](.github/workflows/ci.yml) run on macOS 26 with
Xcode 26.4.1, executing the macOS package tests and the iOS Simulator package and hosted
`StoreKitTest` suites.

## Modeling products, entitlements, and features

### Product identifiers and entitlements

An enum conforming to `CaseIterable`, `RawRepresentable` (`RawValue == String`), and
`StoreProductIdentifier` gets default `allIDs`, `id`, and `init?(transaction:)` implementations.
`EntitlementAuthority` requests `Product.products(for: Entitlement.ProductIdentifier.allIDs)` on
`start()` and `refreshProducts()`.

`StoreEntitlement` refines `Codable`, `Hashable`, `Identifiable` (`ID == Self`), and `Sendable`.
Return `nil` from `init?(transaction:)` for products outside this entitlement domain, including
distinct items sold under one shared generic product identifier such as Advanced Commerce items, so
your app can deliver and finish them outside this authority.

Check entitlements directly on `EntitlementAuthority` with `has(_:)`, `has(anyOf:)`,
`doesNotHave(_:)`, and `doesNotHave(anyOf:)`. When several products grant the same entitlement,
call `hasPurchased(_:)` to tell them apart, for example when promoting a lifetime purchase only to
active subscribers who do not already own it.

```swift
if entitlementAuthority.hasPurchased(.proAnnual),
   !entitlementAuthority.hasPurchased(.proLifetime)
{
    // Offer an upgrade to the lifetime purchase.
}
```

The authority tracks one current purchase record per product identifier and ownership type, so
personal (`.purchased`) and Family Sharing (`.familyShared`) purchases of the same product coexist
and update independently. `hasPurchased(_:)` reports only independently supported personal
purchases. Shared or other non-purchased ownership types grant their entitlement through `has(_:)`
and `isEntitled(to:)` while `hasPurchased(_:)` returns `false`. Cached entitlements have no product
provenance and report `false` for `hasPurchased(_:)` until a verified delivery (even with
reconciliation disabled) or reconciliation attributes them. Debug authorities also start without
attributed purchases.

### Features and alternative access

`EntitlementFeature` pairs a capability with an `EntitlementRequirement<Entitlement>`.
`EntitlementRequirement(preferredEntitlement:entitlements:)` and its `Codable` decoder insert
`preferredEntitlement` into `entitlements` when omitted so the preferred purchase option stays in
the unlocking set. That guarantees membership in the requirement, not that a purchase always
unlocks access.

Check StoreKit-backed access with `isEntitled(to:)` or `isNotEntitled(to:)`. Features without
non-StoreKit access keep the default `AlternativeCondition == Never`. To also grant access from
app state such as staff accounts, team plans, or migrations, declare an `AlternativeCondition` type
and implement `isAlternativelyEntitled(basedOn:)`.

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

Given an app-owned `account` value with an `isStaff: Bool` property, evaluate StoreKit entitlements
or the alternative condition together with `isEntitled(to:given:)` or `isNotEntitled(to:given:)`.

```swift
let canExport = entitlementAuthority.isEntitled(to: TeamFeature.export, given: account.isStaff)
```

On `EntitlementAuthority`, `isEntitled(to:)` checks StoreKit entitlements alone and
`isEntitled(to:given:)` checks either path. On SwiftUI `@EntitledFeature` and `@Entitled`
resolvers, a non-`Never` `AlternativeCondition` replaces the no-argument `isEntitled()` and
`isNotEntitled()` methods with `isEntitled(given:)` and `isNotEntitled(given:)` so views cannot
omit the condition.

## Configuring and running the authority

`EntitlementAuthority` is a `@MainActor`, `@Observable` class exposing `entitlements`
(`EntitlementState`, loaded synchronously from `loadCachedEntitlements`), `products`
(`AsyncResult<[Product], any Error>`, starting `.inProgress`), and `isStarted`. Failed and
in-progress entitlement states evaluate as not entitled. `product(for:)` accepts a product
identifier, entitlement, or feature and returns `nil` while products are loading, after a failed
initial load, or when StoreKit did not return that identifier.

### Caching and StoreKit policy

`EntitlementAuthorityConfiguration` takes app-owned closures for caching, logging, and StoreKit
policy. Every closure runs on `@MainActor` except `nonRenewingSubscriptionExpirationDate`, which
is `@Sendable`, synchronous, and may run off the main actor.

- Use `.cached(loadEntitlements:storeEntitlements:)` when your cache stores `Set<Entitlement>?`. A
  `nil` load becomes `.inProgress`, updated successful sets write back, and `.inProgress` or failed
  states clear storage with `nil`. Opt out of persistence across launches by passing
  `loadEntitlements: { nil }` and `storeEntitlements: { _ in }`, or construct
  `EntitlementAuthorityConfiguration` directly with `loadCachedEntitlements` and
  `storeCachedEntitlements`.
- Optional hooks default to enabling StoreKit loading
  (`shouldLoadCurrentEntitlementsFromStoreKit: { true }`), syncing through `AppStore.sync()`
  (`syncPurchasesWithAppStore`), ignoring debug logs (`logDebug`), and returning `nil` for
  non-renewing cutoffs (`nonRenewingSubscriptionExpirationDate`).

StoreKit supplies no expiration dates for non-renewing subscriptions, so apps selling them supply
`nonRenewingSubscriptionExpirationDate` to compute each verified transaction's cutoff. Returning
`nil` leaves an otherwise active non-renewing purchase undelivered, granting nothing and staying
unfinished, while already revoked or upgraded transactions still settle. This example reuses
`AppEntitlement` and `EntitlementCache` from [Quick start](#quick-start).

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

See [StoreKit semantics](#storekit-semantics) for cache writes, disabled StoreKit loading, and
cutoff rechecks.

### Lifecycle, refreshes, and restore

Call `start()` from an app lifecycle boundary or attach `.entitlementAuthority(_:)` to a root
SwiftUI view. `start()` begins observing `Transaction.updates` and
`Product.SubscriptionInfo.Status.updates`, then runs `refreshProducts()` and
`refreshEntitlements()` concurrently. Calling `start()` while already started has no effect, and
cancelling `start()` discards its unfinished entitlement pass without recording a failed cancelled
product load. `stop()` cancels both observers, even from `logDebug` during startup, without
cancelling independently requested refreshes.

Reload StoreKit state when needed, such as on foreground return, and call `restorePurchases()` (or
`syncPurchases()`) from restore UI. `refreshEntitlements()` reconciles only when
`shouldLoadCurrentEntitlementsFromStoreKit` returns `true`. Both restore methods run
`syncPurchasesWithAppStore` before calling `refreshEntitlements()`, propagating sync errors without
refreshing entitlements.

```swift
await entitlementAuthority.refreshProducts()
await entitlementAuthority.refreshEntitlements()
try await entitlementAuthority.restorePurchases()
```

Outside `EntitlementsUI`, pass any `Product.purchase()` result to
`await entitlementAuthority.process(purchaseResult)`. `.pending` and `.userCancelled` leave state
unchanged. In `DEBUG` builds, `EntitlementAuthority.locked(configuration:)` and
`EntitlementAuthority.unlocked(with:configuration:)` return authorities with completed
entitlements, an empty successful product list, and no attributed purchases.

## Integrating with SwiftUI, UIKit, and AppKit

### SwiftUI lifecycle and modifiers

Install one matching `EntitlementAuthority` in the environment above any view reading
`@EntitledFeature` or `@Entitled`.

- Use `.entitlementAuthority(authority)` when the view owns lifecycle. Replacing the authority on a
  visible view stops the old authority before starting the new one without resetting content
  identity. Give each authority one lifecycle owner.
- Use `.environment(authority)` when an app delegate, scene controller, or root model calls
  `start()` and `stop()`, including multi-window macOS apps sharing one authority.
- Use `.previewEntitlementAuthority(_:)`, `.previewEntitlementAuthority(lockedFor:configuration:)`,
  or `.previewEntitlementAuthority(unlockedWith:configuration:)` in `#if DEBUG` previews so
  StoreKit observation never starts outside a running app.

Read features with `@EntitledFeature(AppFeature.export)` (or `@Entitled(feature:)`) and
entitlements with `@Entitled(entitlement: AppEntitlement.pro)`. Check access with `isEntitled()` or
`isNotEntitled()`, or `isEntitled(given:)` and `isNotEntitled(given:)` when the feature declares an
`AlternativeCondition` (see [Features and alternative access](#features-and-alternative-access)).

`.animation(onPurchaseOf:)` animates default SwiftUI transitions when StoreKit-backed access
changes for a resolver, and does not track a feature's `AlternativeCondition`.
`.manageSubscriptionsSheet(isPresented:subscriptionGroupID:)` accepts any `RawRepresentable` string
identifier on iOS (see [Compatibility](#compatibility)).

### Purchases and ProductView

Choose either StoreKit's native `ProductView` or a custom button with `@Environment(\.purchase)`
rather than placing two competing purchase controls for the same product.

`ProductView(for:)` builds a StoreKit [`ProductView`][productview-docs] from an entitlement,
feature, or resolver (including custom icon, `prefersPromotionalIcon`, `placeholderIcon`, and
`ProductIconPhase` overloads). `ProductView` renders its own native purchase button, and a running
authority picks up completed purchases through `Transaction.updates`. This example reuses
`AppFeature` from [Quick start](#quick-start).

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

For custom purchase buttons, `EntitlementsUI` extends `PurchaseAction` (`@Environment(\.purchase)`)
for resolvers, features, entitlements, and product identifiers. Resolvers carry their authority,
whereas direct feature, entitlement, and product-identifier calls take `with: entitlementAuthority`.
Feature purchases resolve through `entitlementRequirement.preferredEntitlement`, and entitlement
purchases resolve through `preferredProductIdentifier`.

Each overload offers a typed-throwing form
(`async throws(EntitlementPurchaseError) -> Product.PurchaseResult`) and a non-throwing form
returning `EntitlementPurchaseResult` (`Result<Product.PurchaseResult, EntitlementPurchaseError>`).
Provide explicit return type context so Swift selects the form you intend, such as assigning to
`EntitlementPurchaseResult?` (as in [Quick start](#quick-start)) or annotating
`Product.PurchaseResult` (or discarding the result with `try await`) for the throwing form.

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

When the product is loaded and StoreKit returns a `Product.PurchaseResult`, the overload awaits
`entitlementAuthority.process(_:)` before returning. If the product is missing or StoreKit throws,
no purchase result is produced or processed. A missing product fails with
`EntitlementPurchaseError.productUnavailable(productName:)`, using `entitlement.title` for feature
and entitlement purchases or the raw identifier for product-identifier purchases.
`StoreKitError.userCancelled` normalizes to `Product.PurchaseResult.userCancelled`. Other StoreKit
failures map to `.storeKit(.purchase(_:))` or `.storeKit(.store(_:))` and forward StoreKit's
localized error descriptions, while unrecognized errors stay in `.unknown(any Error)` with a
generic localized title.

`.purchaseErrorAlert(for:)` accepts `Binding<EntitlementPurchaseResult?>` or
`Binding<EntitlementPurchaseError?>`, presents a localized alert from the package's string catalog,
and resets the binding to `nil` on dismissal. `EntitlementPurchaseResult.error` exposes the failure
or returns `nil` on success.

[productview-docs]: https://developer.apple.com/documentation/storekit/productview

### UIKit and manual observation

UIKit, AppKit, and model targets that need only `EntitlementAuthority` can import `Entitlements`
without any UI framework dependency. On iOS and iPadOS 26.0+ (excluding Mac Catalyst), importing
`EntitlementsUI` adds scene- and view-controller-aware purchases, localized error alerts, and typed
subscription management without importing `SwiftUI`. Hosting StoreKit's SwiftUI-only
`ProductView(for:)` via `UIHostingController` or `UIHostingConfiguration` also uses `EntitlementsUI`
alongside `import SwiftUI` where those hosting views are constructed. The examples below reuse
`AppEntitlement`, `AppFeature`, and `EntitlementCache` from [Quick start](#quick-start).

#### Lifecycle and injection

Create one app-scoped `EntitlementAuthority` in your app composition root (such as `AppDelegate` or
an app-dependencies container) and inject it explicitly into view controllers, views, and
coordinators via `init(entitlementAuthority:)` (or Storyboard
`instantiateViewController(identifier:creator:)`). Start it once at launch with
`Task { await entitlementAuthority.start() }`—never from `viewWillAppear` or `viewDidDisappear`,
and never stop it on individual `sceneDidDisconnect(_:)` callbacks in multi-window iPadOS apps.
Observe `UIApplication.willEnterForegroundNotification` once at the composition root to call
`await entitlementAuthority.refreshEntitlements()` (and `refreshProducts()` if `products` has not
loaded), coalescing foreground transitions across connected scenes.

#### Automatic observation, purchases, and error alerts

On iOS 26.0+, UIKit automatic Observation tracking is enabled by default (no `Info.plist` key
required). Reading `EntitlementAuthority` inside `UIView.updateProperties()`,
`UIViewController.updateProperties()`, `updateContentUnavailableConfiguration(using:)`,
`UIButton.configurationUpdateHandler`, cell and header `configurationUpdateHandler`, or
compositional layout section providers invalidates automatically when those reads change.

To start a purchase from UIKit, call `entitlementAuthority.purchase(_:confirmIn:options:)` with a
feature, entitlement, or product identifier and either a `UIViewController` or `some UIScene`.
`options:` defaults to `[]` and forwards `Set<Product.PurchaseOption>` unchanged to StoreKit. Like
SwiftUI's `PurchaseAction` overloads, each variant provides both a typed-throwing form
(`async throws(EntitlementPurchaseError) -> Product.PurchaseResult`) and a non-throwing form
returning `EntitlementPurchaseResult`, awaits `process(_:)` before returning (so verified, eligible
purchases update access immediately and write your cache when the active entitlement set changes,
even with observation stopped), normalizes `StoreKitError.userCancelled`, and maps missing products
and StoreKit errors identically.

Present failures with `presentPurchaseError(for:animated:onDismiss:)` or
`presentPurchaseError(_:animated:onDismiss:)` on `UIViewController`, or customize the alert built
by `UIAlertController.purchaseError(_:onDismiss:)` / `UIAlertController.purchaseError(for:onDismiss:)`.
Result-based helpers return `nil` for `.success` outcomes (including `.pending` and
`.userCancelled`). Do not cancel an in-flight purchase task in `viewWillDisappear`, since StoreKit's
confirmation sheet is modal; guard only post-purchase UI work on `viewIfLoaded?.window != nil`.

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

            if authority.isEntitled(to: AppFeature.export) {
                updatePropertiesIfNeeded()
                view.layoutIfNeeded()
                UIAccessibility.post(notification: .screenChanged, argument: exportButton)
            }
        }
    }

    private func runExport() {
        // Perform the unlocked export action.
    }
}

#if DEBUG
#Preview("Locked") {
    ExportViewController(
        entitlementAuthority: .locked(
            configuration: .cached(loadEntitlements: { nil }, storeEntitlements: { _ in })
        )
    )
}
#endif
```

For intentional post-load lock/unlock animations, trigger `setNeedsUpdateProperties()` inside
`UIView.animate(withDuration:delay:options:animations:completion:)` with `[.flushUpdates]` (for
example, `UIView.animate(withDuration: 0.25, delay: 0, options: [.flushUpdates]) { ... }`) when
`!UIAccessibility.isReduceMotionEnabled`, rather than animating unconditionally inside
`updateProperties()`.

#### Cells, subscription management, and hosted `ProductView`

Collection and table cells re-track authority reads automatically across reuse inside
`configurationUpdateHandler`, and `AppStore.showManageSubscriptions(in:subscriptionGroupID:)`
accepts any `RawRepresentable` string group identifier on a `UIWindowScene` (omit or hide the
control when `ProcessInfo.processInfo.isiOSAppOnMac` is `true`):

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

StoreKit's merchandising views (`ProductView`, `StoreView`, `SubscriptionStoreView`) are
SwiftUI-only on iOS 26. Host `ProductView(for:)` in UIKit via `UIHostingController`—setting
`sizingOptions = [.intrinsicContentSize]` for Auto Layout-embedded cards,
`sizingOptions = [.preferredContentSize]` for self-sizing sheets and popovers, or leaving it at its
default when using fixed sheet detents such as `.medium()`—or via `UIHostingConfiguration` inside
cells. Pass `.environment(entitlementAuthority)`—never
`.entitlementAuthority(entitlementAuthority)`—so the UIKit app keeps single lifecycle ownership.
By default (or with `.onInAppPurchaseCompletion(perform: nil)`), StoreKit emits completed purchases
through `Transaction.updates` for your started authority and shows its own failure alert. If you
install a custom non-`nil` `.onInAppPurchaseCompletion(perform:)` handler, it overrides both, so
your closure owns error presentation and forwarding successful `Product.PurchaseResult` values to
`await entitlementAuthority.process(purchaseResult)`. See
[`PaywallPresenterExample.swift`](Tests/StoreKitHost/HostTests/PaywallPresenterExample.swift) for a
complete, tested UIKit paywall presenter that hosts `ProductView(for:)` in a sheet and dismisses it
automatically via `observeState(_:)` when an entitlement grant arrives.

#### Manual observation

Outside UIKit's automatic update passes—including AppKit, coordinators, diffable data source
snapshots, and auto-dismissing a presented paywall when an external grant arrives—call
`observeState(_:)`. The closure runs immediately and reruns whenever any authority property it read
changes. Retain the returned `EntitlementAuthorityObservation` token while updates should run, and
call `cancel()` on teardown or dismissal to stop updates and release captured references.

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

Symbol comments in `Sources/` document individual declarations. The rules below govern caching,
eligibility, reconciliation, finishing, and product refreshes across `EntitlementAuthority`.

### Cache writes, disabled reconciliation, and Xcode transactions

`loadCachedEntitlements` runs synchronously during initialization without writing back, and
`storeCachedEntitlements` writes only when the published successful entitlement set changes.
Confirming an identical entitlement set with unchanged personal product attribution is a no-op.
Newly attributing cached access to a verified personal purchase (or changing personal purchases
behind an unchanged entitlement set) notifies `hasPurchased(_:)` observers without rewriting the
cache.

Transaction updates preserve unattributed cached access until an allowed reconciliation completes.
When `shouldLoadCurrentEntitlementsFromStoreKit` returns `false`, `refreshEntitlements()`,
subscription status reconciliations, and post-event reconciliations are skipped. Direct verified
deliveries still publish access and establish provenance (see
[Product identifiers and entitlements](#product-identifiers-and-entitlements)), and verified
withdrawals remove known attributed support, while unattributed cached access stays until an
allowed reconciliation completes.

Deleting a transaction in Xcode's StoreKit Transaction Manager emits no revocation event. Cached
entitlements tied to a deleted development transaction remain until the next allowed, completed
reconciliation no longer supports them or until you clear the cache.

### Eligibility, ordering, and non-renewing cutoffs

Unknown transactions (`StoreEntitlement.init?(transaction:)` returning `nil`) and consumables grant
no entitlements and stay unfinished. `Transaction.currentEntitlements` never surfaces consumables,
so only auto-renewable subscriptions, non-consumables, and non-renewing subscriptions can grant
entitlements.

A verified revocation or elapsed non-renewing cutoff withdraws only its own product and ownership
source, preserving other products or ownership types granting the same entitlement. When StoreKit
loading is enabled, removing access from a verified withdrawal waits for reconciliation to settle
and publishes immediately if that pass is cancelled. Transactions marked `isUpgraded` never
directly change access because the replacement transaction is authoritative, and completed
reconciliation prunes superseded subscription tiers.

Distinct purchases for one source order by `purchaseDate`, and revisions of one transaction (such
as a refund and refund reversal) order by `signedDate`. Older or equal deliveries never undo a
newer refund and never restore an omitted source. Direct replays of an omitted transaction are
ignored, whereas a newer purchase, a later signed revision, or a verified member of
`Transaction.currentEntitlements` restores the source.

Non-renewing subscription cutoffs from `nonRenewingSubscriptionExpirationDate` apply at the
StoreKit boundary and are rechecked whenever access publishes. To end access at a specific cutoff
timestamp, call `refreshEntitlements()` at that time (reconciles only when
`shouldLoadCurrentEntitlementsFromStoreKit` returns `true`).

### Billing grace, reconciliation, and unverified transactions

A past `expirationDate` on an auto-renewable subscription does not prove access has ended because
StoreKit keeps subscriptions in billing grace inside `Transaction.currentEntitlements`. A
transaction update with a past expiration date alone neither grants nor removes access. While
started, `Product.SubscriptionInfo.Status.updates` calls `refreshEntitlements()` so access ends
after billing grace when `shouldLoadCurrentEntitlementsFromStoreKit` returns `true`.

Allowed reconciliations resolve `Transaction.currentEntitlements` and commit each completed pass
atomically, pruning stale cached entitlements, omitted sources, and superseded tiers while keeping
previously held access left unverified during the pass. Direct verified grants delivered while a
pass is pending survive the completing pass because `Transaction.currentEntitlements` can lag, and
a later pass prunes them if StoreKit still omits them.

Cancelled and superseded passes discard their snapshot without committing its records, access, or
cache and without finishing transactions seen in that pass. If a pass ends by cancellation while a
previously recorded withdrawal is waiting to publish, cancellation still publishes that deferred
withdrawal independent of the discarded snapshot. An already-cancelled refresh never interrupts an
in-flight pass.

Unverified transactions never grant or revoke access. Previously verified purchases left unverified
during reconciliation keep their provenance for `hasPurchased(_:)` and later refunds, and
unverified entries preserve only their own source's previously verified support and unattributed
cached access for that mapped entitlement (never an omitted purchase of another product). Enforce
stricter fraud policy outside this authority.

### Transaction finishing and product refreshes

The authority finishes each mapped transaction at most once per delivery.

- Unknown transactions, consumables, and otherwise active non-renewing subscriptions without an
  app-supplied cutoff never finish.
- Direct verified grants publish access before finishing.
- Direct terminal withdrawals (revocations and elapsed non-renewing cutoffs) finish once recorded.
  When reconciliation is enabled, they can finish before their deferred access removal publishes on
  reconciliation or cancellation.
- Upgraded transactions, older replays, and equal replays of settled records finish immediately
  without changing access.
- Past-expiry auto-renewable updates—including equal-revision redeliveries while the source still
  awaits confirmation—finish only after a committed reconciliation settles their source. If that
  pass is cancelled, superseded, skipped, or leaves the source unverified, the update stays
  unfinished so StoreKit delivers it again.
- Verified, mapped, finishable transactions read during a committed reconciliation finish after
  the snapshot publishes. Transactions seen only in a cancelled or superseded pass are not
  finished by that pass.

When `refreshProducts()` fails, products already loaded this session stay available. A product load
that fails while its task is cancelled is ignored without recording a failure, whereas a load that
returns products before cancellation still applies unless a newer load has already been applied.
Product loads apply in generation order, so an older late load never replaces a newer applied
result, and a cancelled or unfinished newer load does not block an older load from applying.

## Development

Run the package unit tests (fixture-backed core and SwiftUI coverage) on macOS from the package
root:

```sh
swift build
swift test
swift test -c release
```

To run the package unit tests on an iOS Simulator (including iOS-only SwiftUI and UIKit APIs such
as `manageSubscriptionsSheet`, `EntitlementAuthority.purchase(_:confirmIn:options:)`, and
`UIAlertController.purchaseError`), or to run the application-hosted `StoreKitTest` suite in
`Tests/StoreKitHost/StoreKitHost.xcodeproj` (which exercises local StoreKit products, SwiftUI
`PurchaseAction`, UIKit `purchase(_:confirmIn:options:)`, iOS 26 automatic UIKit observation, and
hosted alerts/sheets against a `.storekit` configuration without an Apple ID or signing team):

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

`Package.resolved` is generated locally by SwiftPM and is ignored by Git.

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
