# CLAUDE.md

This handcrafted file gives programming agents the project context, architecture, and workflows needed to work in this
repository. `AGENTS.md` is a symlink to this file, so update `CLAUDE.md` when changing agent guidance.

## Overview

### Repository

This is the Swift Package Manager repository for `Entitlements`, a small StoreKit entitlement library. It contains the
core entitlement model, SwiftUI, UIKit, and AppKit conveniences, localized UI strings, and Swift Testing coverage.

### Project

- **Package Name**: `Entitlements`
- **Swift Version**: 6.3
- **Minimum Platforms**: iOS 26.0, macOS 26.0, tvOS 26.0, watchOS 26.0, visionOS 26.0
- **IDE**: Xcode 27 (CI runs on GitHub's `xcode-27` runner)
- **Shell**: zsh
- **Test Framework**: Swift Testing

### Product

Entitlements provides a type-safe layer between StoreKit transactions and app feature access. Apps define product
identifier, entitlement, feature, and capability types. The package loads StoreKit products, resolves transactions,
observes updates, caches launch state through app-owned closures, and exposes entitlement state to SwiftUI, UIKit,
AppKit, and `@Observable` consumers.

### Dependencies

- **StoreKit**: Product loading, purchases, transaction updates, subscription status updates, offer-code redemption,
  refund requests, and restore/sync behavior.
- **SwiftUI**: `EntitlementsUI` property wrappers, modifiers (including offer-code redemption on OS 27.0+), purchase
  helpers, and `ProductView`, `StoreView`, and `SubscriptionStoreView` conveniences.
- **UIKit**: `EntitlementsUI` iOS/iPadOS (non-Catalyst) purchase, localized alert, and subscription management helpers,
  plus iOS/Mac Catalyst/visionOS `UIWindowScene` refund request helpers and OS 27.0+ `UIViewController` offer-code
  redemption helpers.
- **AppKit**: `EntitlementsUI` native macOS purchase, localized `NSAlert`, `NSViewController` refund request, and
  macOS 27.0+ `NSWindow` offer-code redemption helpers.
- **Observation**: `EntitlementAuthority` is `@Observable`. UIKit observes authority reads automatically in iOS 26
  update passes such as `updateProperties()` and `updateContentUnavailableConfiguration(using:)`.
- **AsyncResult**: Loading state for entitlements and products.

## Responsibilities

Reduce cognitive load and keep the public surface app-shaped. The package exists so app code asks about capabilities and
entitlements rather than raw StoreKit product strings.

Prefer type-system constraints over runtime checks. `StoreProductIdentifier`, `StoreEntitlement`,
`EntitlementFeature`, `EntitlementCapability`, and `EntitlementRequirement` should make invalid or drifting product and
feature relationships difficult to represent.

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

## Repository Structure

```text
├── Package.swift
├── README.md
├── CLAUDE.md / AGENTS.md
├── Documentation/
│   └── StoreKit-Semantics.md  # StoreKit caching, reconciliation, and finishing contracts
├── Sources/
│   ├── Entitlements/          # Core StoreKit entitlement model and authority
│   └── EntitlementsUI/        # SwiftUI, UIKit, AppKit, StoreKit view, purchase, and localization conveniences
└── Tests/
    ├── EntitlementsTests/     # Swift Testing coverage for core and UI surfaces
    └── StoreKitHost/          # iOS Simulator host app and StoreKitTest suite (StoreKitHost.xcodeproj)
```

## Package Architecture

### Entitlements

`Entitlements` is the core target. It may depend on StoreKit, Observation, and AsyncResult, not SwiftUI, UIKit, or
AppKit. The target exposes these main types.

- `StoreProductIdentifier`: Typed StoreKit product identifiers.
- `StoreEntitlement`: Domain-specific access granted by StoreKit transactions.
- `EntitlementRequirement`: A checked relationship between unlocking entitlements and the preferred purchase option.
- `EntitlementFeature`: Feature-level access expressed in terms of entitlements, with optional non-StoreKit conditions.
- `EntitlementCapability`: Valued capability (such as a quota, limit, or tier) derived from active StoreKit
  entitlements, with an optional `AlternativeCondition`, evaluated via `EntitlementAuthority.value(for:)` and
  `value(for:given:)`.
- `EntitlementSubscriptionStatus`: Passively observed subscription renewal snapshot tracked per subscription group and
  ownership type (projected by product identifier), exposing `ownershipType`, `subscriptionGroupID`,
  `isInBillingGracePeriod`, `isPendingRenewalChange`, and typed `autoRenewPreference` (for `String`-backed
  `RawRepresentable` product identifiers).
- `EntitlementAuthority`: A `@MainActor`, `@Observable` runtime authority for products, entitlements, lifecycle, and
  transaction processing (`process(_:)` for both `Product.PurchaseResult` and `VerificationResult<Transaction>`).
  Provides `EntitlementAuthority()` convenience init (ephemeral), O(1) `product(for:)` and ordered `products(for:)`
  lookups, `hasConfirmedEntitlements`, provenance queries (`hasPurchased(_:)`, `ownershipTypes(for:)`,
  `hasAccess(from:ownership:)`, `isFamilyShared(_:)`, `expirationDate(for:)`), passive `subscriptionStatuses` /
  `subscriptionStatus(for:)`, in-flight purchase tracking (`isPurchasing`, `isPurchasing(_:)`), and
  `latestTransaction(for:)`.
- `EntitlementAuthorityConfiguration`: App-owned closures for caching, logging, StoreKit loading policy, App Store sync,
  and non-renewing subscription cutoffs. Provides `.cached(...)` for optional `Set` caches and `.ephemeral(...)` for
  zero-persistence setups.
- `Transaction` extensions: Typed `Transaction.all(for:)`, `Transaction.currentEntitlements(for:)`,
  `Transaction.latest(for:)`, and `Transaction.verifiedLatest(for:)`.
- `EntitlementAuthorityObservation`: A cancellable manual Observation bridge for non-SwiftUI consumers.

### EntitlementsUI

`EntitlementsUI` builds on the core target and may import SwiftUI, StoreKit UI APIs, UIKit (under
`#if os(iOS) && !targetEnvironment(macCatalyst)`, or `#if os(iOS) || os(visionOS)` for `Transaction.beginRefundRequest`
and `EntitlementAuthority.presentOfferCodeRedeemSheet`), and AppKit (under `#if os(macOS)`). Keep UI conveniences thin.
They should translate typed package values into native StoreKit, SwiftUI, UIKit, and AppKit APIs without adding app
policy. The target exposes these main surfaces.

- `@EntitledFeature`: Resolves features from the SwiftUI environment.
- `@Entitled`: Resolves entitlements or features from the SwiftUI environment and provides the low-level generic
  resolver.
- `@EntitledCapability`: Resolves valued `EntitlementCapability` types from the SwiftUI environment.
- `View.entitlementAuthority(_:)`: Installs an authority and starts and stops it with the view's lifecycle.
- `View.previewEntitlementAuthority(...)`: `#if DEBUG` modifiers that install a preview, locked, or unlocked authority
  without starting StoreKit observation.
- `View.animation(onPurchaseOf:)`: Animates entitlement state changes for an `@EntitledFeature` or `@Entitled` resolver.
- `View.manageSubscriptionsSheet(isPresented:subscriptionGroupID:)`: Presents the system subscription management sheet
  for a typed subscription group identifier. Compiles for iOS, iPadOS, Mac Catalyst, and visionOS, and is unavailable on
  native macOS, tvOS, and watchOS.
- `ProductView(for:)`: Typed StoreKit product view initializers for entitlements, features, resolvers, and product
  identifiers.
- `StoreView(for:)`: Typed StoreKit store view initializers for collections of `StoreProductIdentifier`.
- `SubscriptionStoreView(groupID:visibleRelationships:)` / `SubscriptionStoreView(productIdentifiers:)`: Typed StoreKit
  subscription store view initializers (with optional `marketingContent:`).
- `PurchaseAction` extensions: Typed SwiftUI purchase helpers (all 10 overloads accept `options:`) across all five
  platforms (including visionOS), processing purchase results and tracking `isPurchasing` through the shared internal
  `EntitlementPurchase` executor.
- `EntitlementAuthority.purchase(_:confirmIn:options:)`: Typed purchase helpers sharing `EntitlementPurchase` with
  `PurchaseAction`: `UIViewController` and `some UIScene` on iOS/iPadOS (non-Catalyst), and `NSWindow` on native macOS.
- `EntitlementPurchaseError` / `EntitlementPurchaseResult` (with `Result.error` for
  `Failure == EntitlementPurchaseError`): Typed purchase failure and result types for the SwiftUI, UIKit, and AppKit
  purchase helpers.
- `View.onInAppPurchaseCompletion(with:presentsErrorAlert:onCompletion:)` /
  `View.onInAppPurchaseCompletion(for:presentsErrorAlert:onCompletion:)`: Wires descendant `ProductView`, `StoreView`,
  and `SubscriptionStoreView` purchases directly to `EntitlementAuthority.process(_:)` and presents
  `.purchaseErrorAlert(for:)` on failure by default.
- `View.purchaseErrorAlert(for:)`: Localized SwiftUI error presentation for purchase failures.
- `UIAlertController.purchaseError(...)` / `UIViewController.presentPurchaseError(...)`: Localized UIKit alert builders
  and presentation helpers (iOS/iPadOS non-Catalyst) backed by `Localizable.xcstrings`.
- `NSAlert.purchaseError(...)`: Localized AppKit alert builders (native macOS) backed by `Localizable.xcstrings`.
- `AppStore.showManageSubscriptions(in:subscriptionGroupID:)`: Typed `UIWindowScene` subscription management helper
  (iOS/iPadOS non-Catalyst).
- `Transaction.beginRefundRequest(for:in:)`: Typed refund request helper taking a `UIWindowScene` on
  iOS/iPadOS/Mac Catalyst/visionOS or an `NSViewController` on native macOS, returning `nil` without presenting UI when
  no verified transaction exists.
- `View.offerCodeRedemption(isPresented:options:with:onCompletion:)` /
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
  -scheme Entitlements-Package \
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
`swift test -c release`. Also run the iOS Simulator package suite when touching iOS-only APIs, SwiftUI conveniences, or
UIKit conveniences, and run the `StoreKitHost` suite when touching StoreKit product loading, purchase handling,
transaction processing, or UIKit integration.

Use `git diff --check` before committing documentation or source edits.

CI runs on GitHub's `xcode-27` runner (selecting Xcode 27.2) for pushes to `main` and every pull request through
`.github/workflows/ci.yml`. It runs `swift build`, `swift test --enable-code-coverage`, `swift test -c release`, the
`Entitlements-Package` scheme on iOS Simulator with `-enableCodeCoverage YES`, and the `StoreKitHost` scheme on iOS
Simulator with `-parallel-testing-enabled NO` (building once with `build-for-testing`, seeding `storekitd`'s Octane
configuration on the fresh simulator via a single product-load test, then running the full suite with
`test-without-building`).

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
`hasPurchased(_:)`, product ownership (`ownershipTypes(for productIdentifier:)`, `hasAccess(from:ownership:)`),
entitlement ownership (`ownershipTypes(for entitlement:)`, `isFamilyShared(_:)`), and product expiration
(`expirationDate(for:)`) together from one snapshot so observers never see a mixed state, while tracking Observation
changes on separate key paths so updates to one domain do not invalidate observers of another and observers reading
multiple domains fire once when several change. `subscriptionStatuses` and `isPurchasing` / `isPurchasing(_:)` each
participate in Observation on their own independent key paths.

For UIKit on iOS 26 and later, prefer native update passes by reading authority state from
`UIView.updateProperties()`, `UIViewController.updateProperties()`, `updateContentUnavailableConfiguration(using:)`, or
`UIButton.configurationUpdateHandler`. UIKit tracks those `@Observable` reads and schedules another update pass when
they change.

Use `EntitlementAuthority.observeState(_:)` for manual bridges outside SwiftUI and UIKit's automatic observation passes,
including AppKit controllers, app-owned `@Observable` models, or custom controller update pipelines. Retain the returned
token for as long as updates should run.

### StoreKit Boundaries

Treat StoreKit as the source of truth for purchases and transactions, but keep app-specific policy outside this package.

- Product identifiers are typed through `StoreProductIdentifier`.
- Transactions become app entitlements through `StoreEntitlement.init?(transaction:)`.
- Unknown transactions do not grant access and are left unfinished, since they may belong to a product domain the app
  handles outside the authority.
- Consumable transactions never grant entitlements. `Transaction.currentEntitlements` never surfaces consumables, so
  the authority skips them without granting or finishing them, leaving the app's own consumable delivery code to
  finish them.
- Track purchase support per product identifier and ownership type. Revocation withdraws only the affected purchase
  source's support, preserving access from other products or ownership types. Defer removals until reconciliation when
  StoreKit loading is enabled. `hasPurchased(_:)` counts only `.purchased` ownership (not `.familyShared` or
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
- While started, the authority observes `Transaction.updates` and `Product.SubscriptionInfo.Status.updates`. Status
  changes, such as a billing grace period ending, passively populate `subscriptionStatuses` (tracked per subscription
  group and ownership type and projected by product identifier, with zero extra StoreKit IPC calls) and trigger
  reconciliation inside the observer task. Cancelling the task awaiting `start()` cancels its initial refreshes while
  both observers keep running until `stop()` is called or the authority is deallocated. `stop()` cancels both observer
  tasks (including any reconciliation running inside them) without cancelling caller-initiated refreshes or
  already-begun startup refreshes, and a reentrant `stop()` before startup refreshes begin skips them.
- `hasConfirmedEntitlements` starts `false` and transitions to `true` only when a StoreKit reconciliation commits a
  completed snapshot, without triggering `storeCachedEntitlements` when the entitlement set is unchanged.
- `expirationDate(for:)` reports the transaction's `expirationDate` for auto-renewable subscriptions (even during
  billing grace, completely separate from non-renewing cutoff enforcement) and the app-supplied cutoff for non-renewing
  subscriptions.
- Failed or in-progress entitlement state is not entitled (and evaluates capabilities with an empty entitlement set).
- Debug `locked` and `unlocked` authorities stay behind `#if DEBUG`.

### SwiftUI

Install exactly one matching `EntitlementAuthority` in the SwiftUI environment before reading `@Entitled`,
`@EntitledFeature`, or `@EntitledCapability`.

Use `.entitlementAuthority(authority)` when a view owns lifecycle. It starts the authority when the view appears and
stops it when the view disappears. A visible authority replacement stops the old authority before starting the new one
without replacing the content's identity. Give each authority exactly one lifecycle owner. Use `.environment(authority)`
only when lifecycle is managed somewhere else. Use `.previewEntitlementAuthority(...)` in previews so StoreKit
observation never starts outside a running app.

Keep SwiftUI conveniences in `Sources/EntitlementsUI/Extensions/SwiftUI/`. Keep UIKit conveniences in
`Sources/EntitlementsUI/Extensions/UIKit/` gated with `#if os(iOS) && !targetEnvironment(macCatalyst)`. Keep AppKit
conveniences in `Sources/EntitlementsUI/Extensions/AppKit/` gated with `#if os(macOS)`. Keep StoreKit helpers in
`Sources/EntitlementsUI/Extensions/StoreKit/`, gating platform-specific helpers with
`#if os(iOS) && !targetEnvironment(macCatalyst)`, `#if os(iOS) || os(visionOS)`, or `#if os(macOS)` as required by
StoreKit. Standard library conveniences (such as `Result+Error.swift`) live in
`Sources/EntitlementsUI/Extensions/Standard Library/`.

### Localization

User-facing strings in `EntitlementsUI` belong in `Sources/EntitlementsUI/Resources/Localizable.xcstrings`. Do not add
hardcoded localized presentation strings in SwiftUI, UIKit, or AppKit helpers.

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
  AppKit `NSWindow`/`NSAlert` coverage) and via `xcodebuild test -scheme Entitlements-Package` on the iOS Simulator
  (including iOS-only SwiftUI and UIKit APIs such as `manageSubscriptionsSheet`,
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
  `.ephemeral()`, typed `latestTransaction` / `verifiedLatest` lookups, and live
  `Product.SubscriptionInfo.Status.updates` on purchase and auto-renew disable. It also verifies SwiftUI
  `PurchaseAction` (including `options:` forwarding across all 10 overloads) and UIKit
  `EntitlementAuthority.purchase(_:confirmIn:options:)` tracking `isPurchasing` and publishing access, purchase
  attribution, and cache updates before returning (with transaction finishing awaited afterward, even with observation
  stopped), iOS 26 automatic UIKit observation (`updateProperties()`, `updateContentUnavailableConfiguration(using:)`,
  `UIButton.configurationUpdateHandler`), localized alert presentation, hosted paywall presentation and observation
  lifecycle, and explicit reconciliation after simulated subscription expiration with observation running.

When adding source files under a public target, add focused tests for the new public surface unless the change is purely
documentation.

## Documentation

Keep README, [Documentation/StoreKit-Semantics.md](Documentation/StoreKit-Semantics.md), and public symbol
documentation aligned. README explains workflows and the package model. The StoreKit semantics guide records runtime
contracts for caching, evidence ordering, reconciliation, unverified transactions, finishing, and startup. Symbol
comments explain API contracts, parameters, return values, actor requirements, and StoreKit boundaries.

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
