# CLAUDE.md

This handcrafted file gives programming agents the project context, architecture, and workflows needed to work in this
repository. `AGENTS.md` is a symlink to this file, so update `CLAUDE.md` when changing agent guidance.

## Overview

### Repository

This is the Swift Package Manager repository for `swift-entitlements` (`Entitlements` and `EntitlementsUI`), a small
StoreKit entitlement library. It contains the core entitlement model, SwiftUI, UIKit, and AppKit conveniences,
localized UI strings across 38 locales, DocC catalogs, and Swift Testing coverage.

### Project

- **Package Name**: `swift-entitlements` (products: `Entitlements`, `EntitlementsUI`)
- **Swift Version**: 6.4 (`swift-tools-version: 6.4`, Swift 6 language mode, `InternalImportsByDefault`,
  `MemberImportVisibility`, `ExistentialAny`, `.treatAllWarnings(as: .error)`)
- **Minimum Platforms**: iOS 26.0, macOS 26.0, tvOS 26.0, watchOS 26.0, visionOS 26.0
- **IDE**: Xcode 27 (CI runs on GitHub's `xcode-27` runner)
- **Shell**: zsh
- **Test Framework**: Swift Testing

### Product

Entitlements provides a type-safe layer between StoreKit transactions and app feature access. Apps define product
identifier, subscription group identifier, entitlement, feature, and capability types. The package loads StoreKit
products, resolves transactions, observes transaction, subscription status, and storefront updates, seeds launch
subscription statuses, caches launch state through app-owned closures, and exposes entitlement state to SwiftUI, UIKit,
AppKit, and `@Observable` consumers.

### Dependencies

- **StoreKit**: Product loading, purchases, transaction updates, subscription status seeding and updates, storefront
  updates, offer-code redemption, refund requests, and restore/sync behavior.
- **SwiftUI**: `EntitlementsUI` property wrappers, modifiers (including offer-code redemption on OS 27.0+), purchase
  helpers, and `ProductView`, `StoreView`, and `SubscriptionStoreView` conveniences.
- **UIKit**: `EntitlementsUI` iOS/iPadOS/Mac Catalyst/tvOS/visionOS purchase and localized alert helpers,
  iOS/Mac Catalyst/visionOS `UIWindowScene` subscription management and refund request helpers, and OS 27.0+
  `UIViewController` offer-code redemption helpers.
- **AppKit**: `EntitlementsUI` native macOS purchase, localized `NSAlert`, `NSViewController` refund request, and
  macOS 27.0+ `NSWindow` offer-code redemption helpers.
- **Observation**: `EntitlementAuthority` is `@Observable`. UIKit observes authority reads automatically in iOS 26
  update passes such as `updateProperties()` and `updateContentUnavailableConfiguration(using:)`. Manual bridges use
  the standard library's `Observation.Observations` async sequence.
- **AsyncResult**: Loading state for entitlements (`AsyncResult<Set<Entitlement>, Never>`) and products
  (`AsyncResult<[Product], any Error>`), re-exported via `@_exported public import AsyncResult`.

## Responsibilities

Reduce cognitive load and keep the public surface app-shaped. The package exists so app code asks about capabilities and
entitlements rather than raw StoreKit product strings.

Prefer type-system constraints over runtime checks. `StoreProductIdentifier`, `StoreSubscriptionGroupIdentifier`,
`StoreEntitlement`, `EntitlementFeature`, `EntitlementCapability`, and `EntitlementRequirement` should make invalid or
drifting product and feature relationships difficult to represent.

Keep StoreKit policy app-owned. This package must not choose persistence, logging, subscription grouping strategy,
receipt validation, server policy, or product configuration. Expose hooks and stable semantics, and leave app decisions
to the app.

The following are intentionally excluded by design:

- **Built-in persistence**: Apps own cache storage via `.cached(...)` or opt out with `.ephemeral(...)` /
  `EntitlementAuthority()`.
- **Stock paywall UI**: `EntitlementsUI` provides thin typed wrappers over StoreKit's native views and purchase actions,
  not opinionated paywall screens.
- **Consumables**: `Transaction.currentEntitlements` never surfaces consumables; `EntitlementAuthority` skips them
  without granting or finishing them.
- **Promoted purchases & StoreKit messages**: `PurchaseIntent.intents` and `Message.messages` depend on app navigation
  and presentation policy and stay in app code.

## Repository Structure

```text
├── Package.swift
├── LICENSE
├── .spi.yml
├── README.md
├── CLAUDE.md / AGENTS.md
├── Documentation/
│   └── StoreKit-Semantics.md  # StoreKit caching, reconciliation, and finishing contracts
├── Sources/
│   ├── Entitlements/          # Core StoreKit entitlement model, authority, and DocC catalog
│   └── EntitlementsUI/        # SwiftUI, UIKit, AppKit, StoreKit view, purchase, localization, and DocC catalog
└── Tests/
    ├── EntitlementsTests/     # Swift Testing coverage for core and UI surfaces
    └── StoreKitHost/          # iOS Simulator host app and StoreKitTest suite (StoreKitHost.xcodeproj)
```

## Package Architecture

### Entitlements

`Entitlements` is the core target. It may depend on StoreKit, Observation, and AsyncResult (re-exported via
`Exports.swift`), not SwiftUI, UIKit, or AppKit. The target exposes these main types.

- `StoreProductIdentifier`: Typed `String`-backed `RawRepresentable` StoreKit product identifiers (`allIDs` defaulted
  for `CaseIterable`, `id` and `init?(transaction:)` conveniences).
- `StoreSubscriptionGroupIdentifier`: Typed `String`-backed `RawRepresentable` subscription group identifiers.
- `StoreEntitlement`: Domain-specific access (`Hashable, Sendable`) granted by StoreKit transactions via
  `init?(transaction:)` and `preferredProductIdentifier`.
- `EntitlementRequirement`: A checked relationship between unlocking entitlements and the preferred purchase option
  (`init(_:or:)`, conditionally `Encodable` / `Decodable`).
- `EntitlementFeature`: Feature-level access expressed in terms of entitlements, with optional non-StoreKit conditions
  via `isUnlocked(by:)`.
- `EntitlementCapability`: Valued capability (such as a quota, limit, or tier) derived from active StoreKit
  entitlements via `value(for:)`. Extra inputs belong on stored properties of the capability value.
- `EntitlementSubscriptionStatus`: Passively observed subscription snapshot tracked per subscription group and
  ownership type (projected by product identifier), exposing `entitlement`, `state`, `ownershipType`,
  `subscriptionGroupID`, `productIdentifier`, nested `RenewalInfo?` (with typed `autoRenewPreference` and
  `isInBillingRetry`), `isInBillingGracePeriod`, and `isPendingRenewalChange`.
- `EntitlementAuthority`: A `@MainActor`, `@Observable` runtime authority for products, entitlements, lifecycle, and
  transaction processing (`process(_:)` for both `Product.PurchaseResult` and `VerificationResult<Transaction>`).
  Provides `init(configuration: Configuration = .ephemeral())`, `isolated deinit`, O(1) `product(for:)` and ordered
  `products(for:)` lookups, `entitlements: AsyncResult<Set<Entitlement>, Never>`, `hasConfirmedEntitlements`,
  provenance queries (`hasActivePurchase(of:)`, `ownershipTypes(for:)`, `isFamilyShared(_:)`, `expirationDate(for:)`),
  `isEntitled(to:)` (constrained to `AlternativeCondition == Never`) and `isEntitled(to:given:)`, `value(for:)`,
  launch-seeded and live-observed `subscriptionStatuses` / `subscriptionStatus(for:)`, `Storefront.updates` product
  refreshes, in-flight purchase tracking (`isPurchasing`, `isPurchasing(_:)`), `restorePurchases()`, and `#if DEBUG`
  inert `.preview(entitlements:purchases:subscriptionStatuses:)` with `PreviewPurchase`.
- `EntitlementAuthorityConfiguration`: App-owned closures for caching, logging, StoreKit loading policy, App Store sync,
  and non-renewing subscription cutoffs. Constructed via `.cached(...)` (non-optional `Set<Entitlement>` writes) or
  `.ephemeral(...)`.
- `Transaction` extensions: Typed `Transaction.all(for:)`, `Transaction.currentEntitlements(for:)`,
  `Transaction.latest(for:)`, and `Transaction.verifiedLatest(for:)`.

### EntitlementsUI

`EntitlementsUI` builds on `Entitlements` (without `@_exported`, so modular apps can define their own
`EntitlementAuthority` typealiases without colliding in SwiftUI view files) and may import SwiftUI, StoreKit UI APIs,
UIKit (under `#if os(iOS) || os(tvOS) || os(visionOS)` or `#if os(iOS) || os(visionOS)` matching StoreKit's platform
matrix), and AppKit (under `#if os(macOS)`). Keep UI conveniences thin. They should translate typed package values into
native StoreKit, SwiftUI, UIKit, and AppKit APIs without adding app policy. The target exposes these main surfaces.

- `@EntitledFeature`: Resolves features from the SwiftUI environment via `EntitledFeature.Resolver` (`isEntitled`
  property when `AlternativeCondition == Never`, or `isEntitled(given:)`), with both `init(_:)` and labeled
  `init(feature:)`.
- `@Entitled`: Resolves entitlements from the SwiftUI environment via `Entitled.Resolver` (`isEntitled` property), with
  both `init(_:)` and labeled `init(entitlement:)`.
- `@EntitledCapability`: Resolves valued `EntitlementCapability` types directly to `Capability.Value` from the SwiftUI
  environment, with both `init(_:)` and labeled `init(capability:)`.
- `View.entitlementAuthority(_:)`: Installs an authority in the environment with counted multi-window lifecycle
  mounting (`start()` on first mount, `stop()` on last unmount), also safe with `#if DEBUG` `.preview(...)`.
- `View.manageSubscriptionsSheet(isPresented:subscriptionGroupID:)`: Presents the system subscription management sheet
  for a `StoreSubscriptionGroupIdentifier`. Compiles for iOS, iPadOS, Mac Catalyst, and visionOS, and is unavailable on
  native macOS, tvOS, and watchOS.
- `ProductView(for:)`: Typed StoreKit product view initializers (20 `nonisolated` overloads) for entitlements,
  features, product identifiers, and `@Entitled` / `@EntitledFeature` resolvers (including
  `prefersPromotionalIcon: Bool = false`).
- `StoreView(for:)`: Typed StoreKit store view initializers for collections of `StoreProductIdentifier`.
- `SubscriptionStoreView(groupID:visibleRelationships:)` / `SubscriptionStoreView(for:)`: Typed StoreKit subscription
  store view initializers (with optional `marketingContent:`).
- `PurchaseAction` extensions: 5 `@discardableResult` typed-throws (`EntitlementPurchaseError`) SwiftUI purchase
  helpers (all accepting `options:`) across all five platforms, processing purchase results and tracking `isPurchasing`
  through the shared internal `EntitlementPurchase` executor.
- `EntitlementAuthority.purchase(_:confirmIn:options:)`: `@discardableResult` typed-throws (`EntitlementPurchaseError`)
  purchase helpers sharing `EntitlementPurchase` with `PurchaseAction`: `UIViewController` and `some UIScene` on
  iOS/iPadOS/Mac Catalyst/tvOS/visionOS (6 overloads), and `NSWindow` on native macOS (3 overloads).
- `EntitlementPurchaseError`: Flat typed purchase failure enum (`.productUnavailable(productID:)`, `.purchase(_:)`,
  `.storeKit(_:)`, `.unknown(_:)`).
- `View.onInAppPurchaseCompletion(with:presentsErrorAlert:onCompletion:)` /
  `View.onInAppPurchaseCompletion(for:presentsErrorAlert:onCompletion:)`: Wires descendant `ProductView`, `StoreView`,
  and `SubscriptionStoreView` purchases directly to `EntitlementAuthority.process(_:)` and presents
  `.purchaseErrorAlert(for:)` on failure by default (skipping `CancellationError`).
- `View.purchaseErrorAlert(for:)`: Localized SwiftUI error presentation for `Binding<EntitlementPurchaseError?>`.
- `UIAlertController.purchaseError(_:onDismiss:)` / `UIViewController.presentPurchaseError(_:animated:onDismiss:)`:
  Localized UIKit alert builders and presentation helpers (iOS/iPadOS/Mac Catalyst/tvOS/visionOS) backed by
  `Localizable.xcstrings`.
- `NSAlert.purchaseError(_:)`: Localized AppKit alert builder (native macOS) backed by `Localizable.xcstrings`.
- `AppStore.showManageSubscriptions(in:subscriptionGroupID:)`: Typed `UIWindowScene` subscription management helper
  (iOS/iPadOS/Mac Catalyst/visionOS).
- `Transaction.beginRefundRequest(for:in:)`: Typed refund request helper taking a `UIWindowScene` on
  iOS/iPadOS/Mac Catalyst/visionOS or an `NSViewController` on native macOS, returning `nil` without presenting UI when
  no verified transaction exists.
- `View.offerCodeRedemption(options:isPresented:with:onCompletion:)` /
  `View.offerCodeRedemption(options:isPresented:for:onCompletion:)` /
  `EntitlementAuthority.presentOfferCodeRedeemSheet(from:options:)`: OS 27.0+ offer-code redemption helpers on iOS,
  iPadOS, macOS, Mac Catalyst, and visionOS (unavailable on tvOS and watchOS), taking a `UIViewController` on
  iOS/iPadOS/Mac Catalyst/visionOS or an `NSWindow` on native macOS, forwarding to StoreKit's OS 27 APIs, and awaiting
  `EntitlementAuthority.process(_:)` on the redeemed `VerificationResult<Transaction>`.

### Tests

`Tests/EntitlementsTests/` contains the SwiftPM test target for both package products, covering core and UI surfaces
with transaction fixtures on macOS and the iOS Simulator. `TestSupport.swift` owns shared test fixtures. Keep product,
entitlement, and feature fixtures there unless they are specific to one test suite.

`Tests/StoreKitHost/` contains an iOS Simulator host app project (`StoreKitHost.xcodeproj`, shared scheme
`StoreKitHost`) with a local `.storekit` configuration for `StoreKitTest` integration tests that require a hosted app
runtime.

## Development

### Essential Commands

Run commands from the package root.

```sh
swift package resolve
```

Resolves dependencies. `Package.resolved` is generated locally and intentionally ignored.

```sh
swift build
```

Builds both library products and catches compiler, availability, and strict-concurrency diagnostics.

```sh
swift test
```

Runs the Swift Testing suite.

```sh
swift test --enable-code-coverage
```

Runs the macOS package tests with coverage instrumentation when checking the blast radius of public API changes.

```sh
xcodebuild test \
  -scheme swift-entitlements-Package \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' \
  SWIFT_SUPPRESS_WARNINGS=NO
```

Runs the package unit tests on the iOS Simulator, including iOS-only SwiftUI and UIKit APIs such as
`manageSubscriptionsSheet`, `EntitlementAuthority.purchase(_:confirmIn:options:)`, and
`UIAlertController.purchaseError`.

```sh
xcodebuild test \
  -project Tests/StoreKitHost/StoreKitHost.xcodeproj \
  -scheme StoreKitHost \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' \
  -parallel-testing-enabled NO \
  SWIFT_SUPPRESS_WARNINGS=NO
```

Runs the application-hosted `StoreKitTest` suite on the iOS Simulator with parallel testing disabled.

### Validation

For Swift source changes, run `swift test` unless the change is documentation-only. For changes touching package
configuration, public API, Observation behavior, or StoreKit-facing helpers, run `swift build`, `swift test`, and
`swift test -c release`. Also run the iOS Simulator package suite (and cross-platform `xcodebuild build` for `tvOS`,
`watchOS`, `visionOS`, and `Mac Catalyst`) when touching platform-gated APIs, SwiftUI conveniences, or UIKit
conveniences, and run the `StoreKitHost` suite when touching StoreKit product loading, purchase handling, transaction
processing, or UIKit integration.

Use `git diff --check` before committing documentation or source edits.

CI runs on GitHub's `xcode-27` runner (selecting Xcode 27.2) for pushes to `main` and every pull request through
`.github/workflows/ci.yml`. It runs `swift build`, `swift test --enable-code-coverage`, `swift test -c release`,
cross-platform builds for `tvOS`, `watchOS`, `visionOS`, and `Mac Catalyst`, the `swift-entitlements-Package` scheme on
iOS Simulator with `-enableCodeCoverage YES`, and the `StoreKitHost` scheme on iOS Simulator with
`-parallel-testing-enabled NO` (building once with `build-for-testing`, seeding `storekitd`'s Octane configuration on
the fresh simulator via a single product-load test, then running the full suite with `test-without-building`).

## Programming

### Swift

Use Swift 6 style with strict concurrency in mind.

- Prefer immutable `let` bindings and value types.
- Keep public APIs `@MainActor` only when actor isolation is part of the contract.
- Never use `nonisolated(unsafe)`.
- Never use `// MARK:` comments.
- Preserve the copyright header in new Swift files.
- Document every public declaration with `///` comments that describe caller-visible behavior.
- Keep implementation comments rare and reserved for nonobvious constraints or StoreKit quirks.
- Keep `InternalImportsByDefault`, `MemberImportVisibility`, `ExistentialAny`, and `.treatAllWarnings(as: .error)` clean
  across all targets and platforms.

### API Design

Optimize for call sites that read like app code.

```swift
authority.has(.pro)
authority.isEntitled(to: AppFeature.export)
ProductView(for: AppFeature.export)
```

Prefer typed overloads over raw strings when the package already has a domain type. If an overload accepts a feature,
route through its `entitlementRequirement.preferredEntitlement` so purchase and display behavior stay consistent.

Use `EntitlementRequirement` when modeling feature access. It guarantees the preferred purchase entitlement is also in
the unlocking set.

### Observation

`EntitlementAuthority` is `@Observable` and `@MainActor`. It commits `entitlements`, `hasConfirmedEntitlements`,
`hasActivePurchase(of:)`, product ownership (`ownershipTypes(for productIdentifier:)`), entitlement ownership
(`ownershipTypes(for entitlement:)`, `isFamilyShared(_:)`), and product expiration (`expirationDate(for:)`) together
from one snapshot so observers never see a mixed state, while tracking Observation changes on separate key paths so
updates to one domain do not invalidate observers of another and observers reading multiple domains fire once when
several change. `subscriptionStatuses` and `isPurchasing` / `isPurchasing(_:)` each participate in Observation on their
own independent key paths.

For UIKit on iOS 26 and later, prefer native update passes by reading authority state from
`UIView.updateProperties()`, `UIViewController.updateProperties()`, `updateContentUnavailableConfiguration(using:)`, or
`UIButton.configurationUpdateHandler`. UIKit tracks those `@Observable` reads and schedules another update pass when
they change.

For manual bridges outside SwiftUI and UIKit's automatic observation passes (AppKit controllers, coordinators, or
app-owned models), use Swift's standard `Observation.Observations` async sequence.

### StoreKit Boundaries

Treat StoreKit as the source of truth for purchases and transactions, but keep app-specific policy outside this package.

- Product identifiers are typed through `StoreProductIdentifier` and subscription group identifiers through
  `StoreSubscriptionGroupIdentifier`.
- Transactions become app entitlements through `StoreEntitlement.init?(transaction:)`.
- Unknown transactions do not grant access and are left unfinished, since they may belong to a product domain the app
  handles outside the authority.
- Consumable transactions never grant entitlements. `Transaction.currentEntitlements` never surfaces consumables, so
  the authority skips them without granting or finishing them, leaving the app's own consumable delivery code to
  finish them.
- Track purchase support per product identifier and ownership type. Revocation withdraws only the affected purchase
  source's support, preserving access from other products or ownership types. Defer removals until reconciliation when
  StoreKit loading is enabled. `hasActivePurchase(of:)` counts only `.purchased` ownership (not `.familyShared` or
  `.assigned`).
- Order distinct purchases by `purchaseDate` and revisions of one transaction by `signedDate`. Keep the latest accepted
  evidence for each source, including explicit withdrawals and omission by a completed reconciliation, so an older or
  equal replay never undoes a refund or restores omitted evidence. Only a verified `Transaction.currentEntitlements`
  member can restore that omitted evidence, while a genuinely newer verified purchase or signed revision can establish
  fresh support for the source.
- Non-renewing subscriptions take their cutoff from the app's `nonRenewingSubscriptionExpirationDate` hook, applied
  at the StoreKit boundary. Without a cutoff, an otherwise active purchase cannot be delivered, so it grants nothing
  and stays unfinished, while already revoked or upgraded transactions still settle and finish. Cutoffs are rechecked
  whenever access publishes. The authority runs no internal timer.
- Finish a mapped transaction only once its outcome is settled. Direct grants finish after publication, terminal
  withdrawals finish once recorded, upgraded and settled stale revisions finish immediately, and past-expiry
  auto-renewable updates (including equal-revision redeliveries while awaiting confirmation) finish only when a
  committed reconciliation settles their source (never when that pass is cancelled, superseded, or leaves the source
  unverified). A deferred withdrawal publishes when its reconciliation pass is cancelled, when an already-cancelled
  withdrawal skips reconciliation, or when a non-reconciling event supersedes it.
- A past ordinary expiration date on an auto-renewable subscription does not establish loss of access. Verified
  current-entitlements membership includes billing grace, so an update carrying a past expiration date alone neither
  grants new access nor removes existing access. Upgraded (superseded) transactions never directly change access.
- Preserve cached access without purchase provenance until a completed, allowed reconciliation. When StoreKit loading
  is disabled, even a verified revocation cannot attribute that cached access to a particular purchase.
- Unverified transactions never grant access and never revoke it, so a transient verification failure does not lock
  out a user who already has access. They keep only previously verified support for the same source, with its
  provenance, and cached access that was already unattributed.
- Reconciliation against `Transaction.currentEntitlements` publishes one completed snapshot, pruning stale cached
  entitlements, omitted sources, and superseded subscription tiers while preserving previously held access left
  unverified during the pass. Cancelled and superseded passes must not commit snapshot changes to purchase support,
  access, or cache, and a pass that is already cancelled must not claim a generation. Direct verified purchase grants
  remain immediate, and the pass that completes keeps every grant delivered while it was pending, since
  `Transaction.currentEntitlements` can lag behind delivered transactions.
- A failed `refreshProducts()` call keeps products already loaded this session. Product loads apply in generation order
  so an older load completing late never replaces a newer applied result, while a cancelled or unfinished newer load
  does not block an older one.
- While started, the authority seeds `subscriptionStatuses` from `Product.SubscriptionInfo.Status.all` (without
  triggering an extra reconciliation or overwriting live updates), and observes `Transaction.updates`,
  `Product.SubscriptionInfo.Status.updates`, and `Storefront.updates`. Live status changes update `subscriptionStatuses`
  (tracked per subscription group and ownership type and projected by product identifier) and trigger reconciliation
  inside the observer task; storefront updates trigger `refreshProducts()`. Cancelling the task awaiting `start()`
  cancels its initial tasks while observers keep running until `stop()` is called or the authority is deallocated.
  `stop()` cancels all observer tasks without cancelling caller-initiated refreshes or already-begun startup refreshes,
  and a reentrant `stop()` before startup tasks begin skips them.
- `hasConfirmedEntitlements` starts `false` and transitions to `true` only when a StoreKit reconciliation commits a
  completed snapshot, without triggering `storeEntitlements` when the entitlement set is unchanged.
- `expirationDate(for:)` reports the transaction's `expirationDate` for auto-renewable subscriptions (even during
  billing grace, completely separate from non-renewing cutoff enforcement) and the app-supplied cutoff for non-renewing
  subscriptions.
- In-progress entitlement state is not entitled (and evaluates capabilities with an empty entitlement set).
- Debug inert `.preview(...)` authorities stay behind `#if DEBUG`.

### SwiftUI

Install exactly one matching `EntitlementAuthority` in the SwiftUI environment before reading `@Entitled`,
`@EntitledFeature`, or `@EntitledCapability`.

Use `.entitlementAuthority(authority)` when a view owns lifecycle. It counts mounted views sharing one authority so
multi-window scenes start it on the first mount and stop it on the last unmount. A visible authority replacement
unmounts the old authority before mounting the new one without replacing the content's identity. Use
`.environment(authority)` when lifecycle is managed outside SwiftUI. In `#if DEBUG`-wrapped `#Preview` blocks (since `#Preview` bodies compile in Release builds), pass
`.entitlementAuthority(.preview(...))` directly since preview authorities are inert and never contact StoreKit.

Keep SwiftUI conveniences in `Sources/EntitlementsUI/Extensions/SwiftUI/`. Keep UIKit conveniences in
`Sources/EntitlementsUI/Extensions/UIKit/` gated with `#if os(iOS) || os(tvOS) || os(visionOS)`. Keep AppKit
conveniences in `Sources/EntitlementsUI/Extensions/AppKit/` gated with `#if os(macOS)`. Keep StoreKit helpers in
`Sources/EntitlementsUI/Extensions/StoreKit/`, gating platform-specific helpers with
`#if os(iOS) || os(tvOS) || os(visionOS)`, `#if os(iOS) || os(visionOS)`, or `#if os(macOS)` as required by StoreKit.

### Localization

User-facing strings in `EntitlementsUI` belong in `Sources/EntitlementsUI/Resources/Localizable.xcstrings` (localized
across 38 Apple locales). Do not add hardcoded localized presentation strings in SwiftUI, UIKit, or AppKit helpers.

## Testing

Use Swift Testing, not XCTest.

- Test descriptions should state the behavior being proven.
- Prefer `#expect` and `#require`.
- Use async tests for lifecycle, StoreKit policy closures, and Observation behavior.
- Cover both success and denial paths for entitlement checks.
- For new public SwiftUI or StoreKit overloads, add instantiation tests that prove the call sites compile.
- Avoid asserting private implementation state when observable behavior is enough.

Transaction resolution logic must stay testable through package-visible seams rather than real StoreKit transactions.
`EntitlementTransaction` is a `package` protocol that `TransactionFixture` conforms to. Exercise transaction resolution
and the shared refresh processor with mapped fixture events instead of driving tests through `Transaction.updates` or
`Transaction.currentEntitlements`. `TransactionFixture.signedDate` follows the latest of its purchase and revocation
dates unless `signedDateOverride` is set. Set it when a test needs a later revision, such as a refund reversal. Build
shared fixtures through `init(configuration:)` (see `makeAuthority`) and keep debug-factory tests behind `#if DEBUG`, so
`swift test -c release` exercises the production surface. Use explicit readiness and completion signals for
overlapping passes, cancellation, finishing, and hosted SwiftUI lifecycle tests. Fixed-count yields do not establish
those boundaries.

Keep the two test suites distinct.

- **Package unit tests (`Tests/EntitlementsTests/`)**: Run via `swift test` on macOS (including real SwiftUI view and
  AppKit `NSWindow`/`NSAlert` coverage) and via `xcodebuild test -scheme swift-entitlements-Package` on the iOS
  Simulator (including iOS-only SwiftUI and UIKit APIs such as `manageSubscriptionsSheet`,
  `EntitlementAuthority.purchase(_:confirmIn:options:)`, and `UIAlertController.purchaseError`). These use
  `TransactionFixture` because `SKTestSession` live purchases do not work in a hostless SwiftPM test bundle, and
  `Product`, verified `Product.PurchaseResult.success(_:)` payloads, a live `UIScene`, and a live injected
  `PurchaseAction` cannot be constructed there (tests can still construct `.pending` and `.userCancelled` purchase
  results directly).
- **Hosted StoreKit tests (`Tests/StoreKitHost/StoreKitHost.xcodeproj`, scheme `StoreKitHost`)**: An iOS Simulator host
  app backed by a local `.storekit` configuration, requiring no Apple ID or signing team. Always pass
  `-parallel-testing-enabled NO` because `SKTestSession` instances configure a shared StoreKit test environment and
  settings-mutating tests must run serially. `StoreKitIntegrationTests.swift` and `UIKitStoreKitIntegrationTests.swift`
  (nested under `StoreKitIntegrationTests` so all hosted suites run strictly serially) share the single `SKTestSession`
  holder and exercise `PaywallPresenterExample.swift` directly. This suite verifies real `Product.products` loading and
  ordered `products(for:)`, non-consumable, non-renewing, and auto-renewable purchases, verified and unverified
  outcomes, simulated purchase and App Store sync errors, Ask to Buy approval and refund delivery,
  `hasConfirmedEntitlements`, ownership and expiration provenance, `EntitlementCapability` with `init()` /
  `.ephemeral()`, typed `Transaction.verifiedLatest(for:)` lookups, live `Product.SubscriptionInfo.Status.all` launch
  seeding, and live `Product.SubscriptionInfo.Status.updates` on purchase and auto-renew disable. It also verifies
  SwiftUI `PurchaseAction` (including `options:` forwarding across all 5 overloads) and UIKit
  `EntitlementAuthority.purchase(_:confirmIn:options:)` tracking `isPurchasing` and publishing access, purchase
  attribution, and cache updates before returning (with transaction finishing awaited afterward, even with observation
  stopped), iOS 26 automatic UIKit observation (`updateProperties()`, `updateContentUnavailableConfiguration(using:)`,
  `UIButton.configurationUpdateHandler`), localized alert presentation, hosted paywall presentation and `Observations`
  dismissal lifecycle, and explicit reconciliation after simulated subscription expiration with observation running.

When adding source files under a public target, add focused tests for the new public surface unless the change is purely
documentation.

## Documentation

Keep README, [Documentation/StoreKit-Semantics.md](Documentation/StoreKit-Semantics.md), DocC catalogs, and public
symbol documentation aligned. README explains workflows and the package model. The StoreKit semantics guide records
runtime contracts for caching, evidence ordering, reconciliation, unverified transactions, finishing, and startup.
Symbol comments explain API contracts, parameters, return values, actor requirements, and StoreKit boundaries.

Do not leak implementation details into public documentation. Describe what callers can rely on, not private control
flow.

When editing prose, read the surrounding section first and integrate the change into existing structure. Tighten by
default.

## Contributing

Match the repository's commit style.

```sh
git log --oneline -10
```

Use concise imperative messages in the project owner's voice, for example `Document UIKit observation` or
`Simplify entitlement observation`. Do not credit AI.

Pull requests should include a short description, relevant issue links if any, and validation results such as
`swift build` and `swift test`.
