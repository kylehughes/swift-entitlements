# Entitlements

[![Platform Versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fkylehughes%2Fswift-entitlements%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/kylehughes/swift-entitlements)
[![Swift Versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fkylehughes%2Fswift-entitlements%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/kylehughes/swift-entitlements)

*Type-safe StoreKit entitlements for Swift and SwiftUI.*

## About

Entitlements provides a small, app-defined layer between StoreKit transactions and feature access. It centralizes
product loading, current entitlement resolution, transaction observation, cached launch state, and SwiftUI access around
the types that matter to an app.

The framework encourages:

- Defining StoreKit product identifiers as Swift types
- Mapping transactions into domain-specific entitlements
- Expressing gated capabilities as `EntitlementFeature` values
- Driving purchase UI from entitlements instead of raw product identifiers

Entitlements stays close to StoreKit. Product setup, cache persistence, logging, and server-side policy remain
application concerns.

All constraints of [`Product`][product-docs], [`Transaction`][transaction-docs], and StoreKit configuration apply.
Familiarity with StoreKit products, purchases, subscriptions, and transaction verification is recommended.

Public APIs are documented in source, and a Swift Testing suite covers the core and SwiftUI package surfaces.

[product-docs]: https://developer.apple.com/documentation/storekit/product
[transaction-docs]: https://developer.apple.com/documentation/storekit/transaction

### Capabilities

- [x] Strongly typed StoreKit product identifiers.
- [x] Domain-specific entitlement models.
- [x] Feature requirements that keep preferred purchase options inside the unlocking entitlement set.
- [x] Observable authority for loaded products and active entitlements.
- [x] Per-product purchase checks for entitlements that several products grant.
- [x] Observation token for UIKit, AppKit, and `@Observable` view models.
- [x] Explicit authority lifecycle control with `start()`, `stop()`, and `isStarted`.
- [x] Product and entitlement refresh APIs.
- [x] Restore-purchases support through `AppStore.sync()`.
- [x] Resolution of `Transaction.currentEntitlements`.
- [x] Observation of `Transaction.updates` and subscription status changes.
- [x] App-owned entitlement caching and debug logging.
- [x] Feature modeling through `EntitlementFeature`.
- [x] SwiftUI feature access through `@EntitledFeature`.
- [x] SwiftUI entitlement access through `@Entitled`.
- [x] StoreKit `ProductView` and `PurchaseAction` conveniences.
- [x] Debug-only locked and unlocked authorities.
- [x] Public API documentation.
- [x] Swift Testing coverage for core and SwiftUI APIs.
- [x] Swift 6 language mode support.

## Supported Platforms

- iOS 26.0+
- macOS 26.0+

## Requirements

- Swift 6.3+
- Xcode 26.4+

## Documentation

This README explains the package model and common workflows. Symbol comments in source describe API contracts,
parameters, return behavior, and StoreKit boundaries.

## Installation

### Swift Package Manager

Until a version tag exists, depend on `main`.

```swift
dependencies: [
    .package(url: "https://github.com/kylehughes/swift-entitlements.git", branch: "main"),
]
```

Add the products needed by the target.

```swift
dependencies: [
    .product(name: "Entitlements", package: "swift-entitlements"),
    .product(name: "EntitlementsUI", package: "swift-entitlements"),
]
```

## Quick Start

Define product identifiers that can grant an entitlement.

```swift
import Entitlements
import StoreKit

enum AppProductIdentifier: String, CaseIterable, StoreProductIdentifier {
    case proMonthly = "com.example.app.pro.monthly"
    case proAnnual = "com.example.app.pro.annual"
}
```

Map StoreKit transactions into app entitlements.

```swift
import Entitlements
import StoreKit

enum AppEntitlement: StoreEntitlement {
    case pro

    init?(transaction: Transaction) {
        switch AppProductIdentifier(transaction: transaction) {
        case .some(.proMonthly), .some(.proAnnual):
            self = .pro
        case .none:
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
```

Describe feature access in terms of entitlements.

```swift
import Entitlements

enum AppFeature: EntitlementFeature {
    typealias Entitlement = AppEntitlement

    case export

    var entitlementRequirement: EntitlementRequirement<AppEntitlement> {
        .init(.pro)
    }
}
```

Create an authority and put it in the SwiftUI environment.

```swift
import Entitlements
import EntitlementsUI
import SwiftUI

@MainActor
func makeEntitlementAuthority() -> EntitlementAuthority<AppEntitlement> {
    EntitlementAuthority(
        configuration: .init(
            loadCachedEntitlements: { .completed(.success([])) },
            storeCachedEntitlements: { _ in }
        )
    )
}

struct RootView: View {
    @State private var entitlementAuthority = makeEntitlementAuthority()

    var body: some View {
        ContentView()
            .entitlementAuthority(entitlementAuthority)
    }
}
```

Use the entitlement from a view.

```swift
import EntitlementsUI
import SwiftUI

struct ContentView: View {
    @EntitledFeature(AppFeature.export)
    private var export

    var body: some View {
        if export.isEntitled() {
            ExportView()
        } else {
            UpgradeView()
        }
    }
}
```

## Usage

### Product Identifiers

A `StoreProductIdentifier` maps StoreKit's string product identifiers into an app-defined type. The type provides every
identifier that should be loaded from StoreKit and decodes identifiers from transactions.

Types that are `CaseIterable` and `RawRepresentable<String>` get default implementations for `allIDs`, `id`, and
`init(transaction:)`.

```swift
Product.products(for: AppProductIdentifier.allIDs)
```

`EntitlementAuthority` performs this product load when `start()` is called.

### Entitlements

A `StoreEntitlement` represents access granted by one or more StoreKit products. The entitlement type owns the mapping
from transaction product identifiers to app access.

Check an entitlement directly when a view or business logic already thinks in terms of entitlements rather than
features.

```swift
entitlementAuthority.has(.pro)
```

`preferredProductIdentifier` is used when presenting or purchasing the entitlement.

### Features

An `EntitlementFeature` describes app functionality that requires one or more entitlements. Use features when UI code
should ask about the capability, not the product that unlocks it.

`EntitlementRequirement` keeps the preferred purchase entitlement inside the set of entitlements that unlock the
feature. If the supplied set does not contain `preferredEntitlement`, the requirement inserts it.

Ask the authority whether a feature is available:

```swift
entitlementAuthority.isEntitled(to: AppFeature.export)
```

Features with no alternative access path do not need to declare `AlternativeCondition`; it defaults to `Never`. Declare
`AlternativeCondition` and implement `isAlternativelyEntitled(basedOn:)` to also accept access granted outside of
StoreKit, such as team plans, staff accounts, migrations, or temporary promotions.

```swift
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

```swift
entitlementAuthority.isEntitled(to: TeamFeature.export, given: account.isStaff)
```

Declaring an alternative condition replaces the resolver's no-argument `isEntitled()` with `isEntitled(given:)`; the
no-argument form is only available when `AlternativeCondition` is `Never`.

### Entitlement Authority

`EntitlementAuthority` is a `@MainActor`, `@Observable` object that loads products, resolves current transactions, and
observes transaction updates. Its configuration supplies application-specific persistence and logging. Use `start()` and
`stop()` to control transaction observation.

```swift
let authority = EntitlementAuthority<AppEntitlement>(
    configuration: .init(
        loadCachedEntitlements: loadCachedEntitlements,
        storeCachedEntitlements: storeCachedEntitlements,
        shouldLoadCurrentEntitlementsFromStoreKit: shouldLoadCurrentEntitlementsFromStoreKit,
        logDebug: logDebug
    )
)
```

`loadCachedEntitlements` is synchronous, so launch UI can reflect the last known entitlement state before StoreKit
finishes loading. An entitlement refresh publishes its result after the complete current-entitlements pass; verified
purchases can grant access immediately.

Apps that cache an optional `Set<Entitlement>` can skip building the state-mapping closures themselves.
`EntitlementAuthorityConfiguration.cached(loadEntitlements:storeEntitlements:)` treats a `nil` load as in-progress
entitlement state and clears storage whenever entitlement resolution fails or resets.

```swift
let configuration = EntitlementAuthorityConfiguration<AppEntitlement>.cached(
    loadEntitlements: { userDefaults.cachedEntitlements },
    storeEntitlements: { userDefaults.cachedEntitlements = $0 }
)
```

StoreKit gives non-renewing subscriptions no expiration date, so apps that sell them supply the cutoff. The closure
receives the verified transaction and may run off the main actor. Without a cutoff, a non-renewing subscription grants
nothing and is left unfinished.

```swift
let configuration = EntitlementAuthorityConfiguration<AppEntitlement>.cached(
    loadEntitlements: { userDefaults.cachedEntitlements },
    storeEntitlements: { userDefaults.cachedEntitlements = $0 },
    nonRenewingSubscriptionExpirationDate: { transaction in
        Calendar.current.date(byAdding: .month, value: 1, to: transaction.purchaseDate)
    }
)
```

Refresh StoreKit state explicitly when app lifecycle events require it.

```swift
await authority.refreshProducts()
await authority.refreshEntitlements()
```

Use `restorePurchases()` from explicit restore UI.

```swift
try await authority.restorePurchases()
```

When several products grant the same entitlement, `hasPurchased(_:)` reports which of them currently provide it, for
example to offer a lifetime purchase to a subscriber or to tell someone who owns both that the subscription is no
longer needed. It follows the same rules as entitlement resolution. It reports only the person's own purchases: a
purchase shared through Family Sharing, or any other ownership StoreKit reports, still grants its entitlement, and
cached access counts as no purchase until the authority reconciles with StoreKit.

```swift
if authority.hasPurchased(.yearly), !authority.hasPurchased(.lifetime) {
    // Offer the lifetime purchase.
}
```

UIKit code can observe the same authority without importing `EntitlementsUI`. On iOS 26 and later, UIKit tracks
`@Observable` reads made from `UIView.updateProperties()` and `UIViewController.updateProperties()`, then schedules a
properties update when those reads change.

```swift
import Entitlements
import UIKit

@MainActor
final class ExportViewController: UIViewController {
    private let entitlementAuthority: EntitlementAuthority<AppEntitlement>
    private let exportButton = UIButton(type: .system)

    init(entitlementAuthority: EntitlementAuthority<AppEntitlement>) {
        self.entitlementAuthority = entitlementAuthority
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is unavailable.")
    }

    override func updateProperties() {
        super.updateProperties()
        exportButton.isEnabled = entitlementAuthority.isEntitled(to: AppFeature.export)
    }
}
```

Use `observeState(_:)` for manual bridges outside UIKit's native properties update pass, such as an app-owned
`@Observable` model object or a controller that centralizes updates somewhere other than `updateProperties()`. Retain the
observation token for as long as updates should run.

### SwiftUI

Use `.entitlementAuthority(authority)` when a view owns the authority's lifecycle. It starts the authority on appearance,
stops it on disappearance, and stops the previous authority before starting a replacement in the same visible view.
Give each authority one lifecycle owner. When lifecycle is managed elsewhere, install it with `.environment(authority)`.
Use `.previewEntitlementAuthority(...)` in previews to avoid starting StoreKit observation.

`@EntitledFeature` resolves a feature from the SwiftUI environment.

```swift
@EntitledFeature(AppFeature.export)
private var export
```

`@Entitled` resolves an entitlement from the SwiftUI environment.

```swift
@Entitled(entitlement: AppEntitlement.pro)
private var pro
```

Use the resolver to gate UI.

```swift
export.isEntitled()
```

`EntitlementsUI` also includes convenience APIs for purchase animations, purchase error alerts, `ProductView`, and typed
subscription group identifiers.

```swift
ProductView(for: AppFeature.export)
```

```swift
ProductView(for: AppFeature.export) {
    Image(systemName: "shippingbox")
}
```

### Purchases

`PurchaseAction` extensions purchase products using entitlements, features, product identifiers, `@EntitledFeature`
resolvers, or `@Entitled` resolvers. The authority processes successful purchase results so local entitlement state
updates. If no loaded product exists for the requested value, the purchase fails with
`EntitlementPurchaseError.productUnavailable`.

`@EntitledFeature` and `@Entitled` resolvers already carry their authority, so `purchase(export)` is enough. Purchasing
an entitlement, feature, or product identifier directly requires passing the authority explicitly, for example
`purchase(AppFeature.export, with: entitlementAuthority)`.

```swift
import EntitlementsUI
import StoreKit
import SwiftUI

struct UpgradeView: View {
    @Environment(\.purchase)
    private var purchase

    @EntitledFeature(AppFeature.export)
    private var export

    @State private var purchaseResult: EntitlementPurchaseResult?

    var body: some View {
        Button("Upgrade") {
            Task {
                purchaseResult = await purchase(export)
            }
        }
        .purchaseErrorAlert(for: $purchaseResult)
    }
}
```

Present StoreKit product UI from an entitlement resolver.

```swift
@Entitled(entitlement: AppEntitlement.pro)
private var pro

var body: some View {
    ProductView(for: pro)
}
```

## Important Behavior Differences

Entitlements is type-safe infrastructure on top of StoreKit. It changes behavior only where the package needs a stable,
app-shaped interface.

### Cache Persistence Is App-Owned

The authority stores every entitlement state change through `storeCachedEntitlements`, but it does not choose a storage
mechanism. Apps decide whether cached state belongs in `UserDefaults`, a file, the keychain, or nowhere.

The cache is launch-time state, not an independent source of truth. StoreKit resolution should still run unless an app
has a deliberate reason to skip it.

Cached entitlement sets do not identify the purchases that granted them. Transaction updates therefore preserve cached
access until a completed reconciliation establishes current access. Disabling reconciliation can retain access after a
refund; apps that disable it own that freshness policy. An empty, verified reconciliation clears stale cached access.

### Unknown Transactions Are Not Entitlements

Transactions grant access only if the app's `StoreEntitlement` can decode them. This keeps unexpected or retired product
identifiers from silently unlocking features. Unknown transactions are also left unfinished rather than consumed, since
they may belong to a product domain the app handles outside the authority, such as consumables.

### Consumables Cannot Grant Entitlements

`Transaction.currentEntitlements` never surfaces consumable transactions, so this package's durable, reconciled
entitlement model cannot support them. The authority skips consumable transactions without granting an entitlement and
leaves them unfinished so the app's own consumable delivery code can still receive and finish them. Entitlements are
backed only by transactions that appear in the App Store's current entitlements: auto-renewable subscriptions,
non-consumables, and non-renewing subscriptions.

### Revocation, Expiration, and Upgrades

A revoked purchase withdraws that product's support for an entitlement, as does a non-renewing subscription past the
app-supplied cutoff. Other products granting the same entitlement continue to provide access. When StoreKit loading is
enabled, reconciliation completes before a transaction update removes access. When loading is disabled, a revocation
withdraws only the affected product's known support; cached access without purchase provenance remains until
reconciliation.

A refund and a refund reversal re-sign the same transaction, so the authority orders them by signing date. An older
copy of a transaction, such as a delayed purchase result, never undoes a newer refund. Non-renewing cutoffs are
evaluated whenever the authority publishes access, so an app that needs access to end at the exact cutoff should refresh
entitlements at that time.

An auto-renewable subscription's ordinary expiration date does not establish that access has ended: StoreKit includes
subscriptions in billing grace in `Transaction.currentEntitlements`. Those subscriptions retain access. An update carrying
a past expiration date alone neither grants new auto-renewable subscription access nor removes existing access; an allowed
reconciliation determines current eligibility. While started, the authority also reconciles when StoreKit reports a
subscription status change, so access ends when a billing grace period does. A transaction superseded by an upgrade never
directly changes access, since the replacement transaction is authoritative.

### Unverified Transactions Preserve Existing Access

A transaction that fails StoreKit verification never grants access, but it also never revokes access the app already
has. Verification failures include environmental cases, such as a device restored from a backup, that do not indicate
the user lost the purchase. A purchase the authority already verified keeps its attribution, so `hasPurchased(_:)` and a
later refund still apply to it. An unverified transaction keeps only that same product's support; it never keeps access
from a different product. Apps that need stricter fraud handling own that policy outside this authority.

### Refreshes Reconcile Against the App Store

`refreshEntitlements()`, a successful purchase, and the automatic observers all resolve
`Transaction.currentEntitlements` and publish the completed pass as one result. Reconciliation prunes stale cached
entitlements, products the App Store no longer lists, and superseded subscription tiers, while preserving previously held
access whose transactions failed verification during the pass. Cancelled and superseded passes publish none of their
results, and a refresh that is already cancelled when it starts never interrupts one in progress. Cached access and
direct verified purchase grants remain available while a refresh is in progress. Products granted by purchases or
updates delivered while a pass is pending are kept through the pass that completes, because
`Transaction.currentEntitlements` can lag behind the delivered transactions. A later refresh prunes them normally if the
App Store still does not list them. Reconciliation is skipped when the configuration's
`shouldLoadCurrentEntitlementsFromStoreKit` returns `false`.

### Transactions Finish Once Their Outcome Is Settled

The authority finishes a mapped transaction after it publishes the resulting access, and finishes each transaction at most
once per delivery. An auto-renewable update with a past expiration date may still be in billing grace, so it finishes only
after a completed reconciliation settles its product; it stays unfinished, and StoreKit delivers it again, if that
reconciliation is cancelled or cannot verify the product. A non-renewing subscription without an app-supplied cutoff is
never finished.

### One Purchase Source per Product

The authority tracks one current purchase per product identifier and ownership type. Apps that sell several items under
one generic product identifier, as Advanced Commerce does, should return `nil` from `StoreEntitlement.init?(transaction:)`
for those transactions and deliver them in their own code.

### A Failed Product Refresh Keeps Previously Loaded Products

`refreshProducts()` does not overwrite products already loaded this session when a refresh fails. A transient network
failure does not interrupt purchases of products the app already knows about. Only the most recently started product
load is applied, so an older request that completes late never replaces a newer result.

### Startup Is Cancellation-Safe

`start()` loads products, reconciles entitlements, and observes transaction updates and subscription status changes. Cancelling startup discards its
unfinished entitlement pass and does not record a cancelled product load as a failure. Calling `start()` while already
started has no effect. `stop()` stops both observers, even when called from the app's own logging during startup; it does
not cancel independently requested refreshes.

### Development Transactions Can Leave Cached State

StoreKit does not surface transactions deleted during development through Xcode. A cached entitlement tied to a deleted
development transaction can remain until the app's cache is reset.

### Feature Purchases Use Preferred Entitlements

Purchasing a feature uses `entitlementRequirement.preferredEntitlement`, then that entitlement's `preferredProductIdentifier`.
If a feature can be unlocked by multiple products, choose the product that should be displayed and purchased by default.
`EntitlementRequirement` ensures that preferred entitlement is also part of the unlocking entitlement set.

## Development

Run local validation with SwiftPM.

```sh
swift build
```

```sh
swift test
```

`Package.resolved` is generated locally by SwiftPM and is not tracked by this repository.

## Contributions

Entitlements is not accepting source contributions at this time. Bug reports will be considered.

## Author

[Kyle Hughes](https://kylehugh.es)

[![Bluesky][bluesky_image]][bluesky_url]
[![LinkedIn][linkedin_image]][linkedin_url]
[![Mastodon][mastodon_image]][mastodon_url]

[bluesky_image]: https://img.shields.io/badge/Bluesky-0285FF?logo=bluesky&logoColor=fff
[bluesky_url]: https://bsky.app/profile/kylehugh.es
[linkedin_image]: https://img.shields.io/badge/LinkedIn-0A66C2?logo=linkedin&logoColor=fff
[linkedin_url]: https://www.linkedin.com/in/kyle-hughes
[mastodon_image]: https://img.shields.io/mastodon/follow/109356914477272810?domain=https%3A%2F%2Fmister.computer&style=social
[mastodon_url]: https://mister.computer/@kyle

## Resources

- Apple: [Product](https://developer.apple.com/documentation/storekit/product)
- Apple: [Transaction](https://developer.apple.com/documentation/storekit/transaction)
- Apple: [ProductView](https://developer.apple.com/documentation/storekit/productview)
- Apple: [Offering, completing, and restoring in-app purchases](https://developer.apple.com/documentation/storekit/offering-completing-and-restoring-in-app-purchases)

## License

No license file is present. All rights reserved.
