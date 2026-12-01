# ``EntitlementsUI``

Thin SwiftUI, UIKit, AppKit, and StoreKit UI conveniences built on `Entitlements`.

## Overview

`EntitlementsUI` translates typed product identifiers, subscription group identifiers, entitlements, features, and capabilities from `Entitlements` into native StoreKit, SwiftUI, UIKit, and AppKit APIs without adding app policy or stock paywall screens. Import `Entitlements` alongside `EntitlementsUI` in files that reference `EntitlementAuthority`, `.preview(...)`, or core protocols directly.

In addition to the SwiftUI property wrappers and error type below, `EntitlementsUI` extends SwiftUI `View` (`.entitlementAuthority(_:)`, `.onInAppPurchaseCompletion(...)`, `.purchaseErrorAlert(for:)`, `.manageSubscriptionsSheet(...)`, and OS 27.0+ `.offerCodeRedemption(...)`), StoreKit's `ProductView`, `StoreView`, `SubscriptionStoreView`, `PurchaseAction`, `AppStore`, and `Transaction`, `EntitlementAuthority` (UIKit/AppKit purchases and OS 27.0+ offer-code redemption), `UIAlertController` / `UIViewController`, and `NSAlert`.

## Topics

### SwiftUI Property Wrappers

- ``EntitledFeature``
- ``Entitled``
- ``EntitledCapability``

### Purchase Errors

- ``EntitlementPurchaseError``
