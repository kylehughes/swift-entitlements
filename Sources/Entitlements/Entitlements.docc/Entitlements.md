# ``Entitlements``

A type-safe layer between StoreKit transactions and app feature access.

## Overview

`Entitlements` lets Apple-platform apps model product identifiers, subscription group identifiers, entitlements, features, and valued capabilities as Swift types rather than checking raw StoreKit product strings. ``EntitlementAuthority`` loads products, reconciles `Transaction.currentEntitlements`, seeds and observes subscription status updates, observes transaction and storefront updates, and restores launch state through app-owned cache closures.

App Store Connect setup, persistence, stock paywall UI, logging, consumable delivery, promoted purchases, StoreKit messages, and server policy remain in your app.

## Topics

### Domain Modeling

- ``StoreProductIdentifier``
- ``StoreSubscriptionGroupIdentifier``
- ``StoreEntitlement``
- ``EntitlementRequirement``
- ``EntitlementFeature``
- ``EntitlementCapability``

### Runtime Authority

- ``EntitlementAuthority``
- ``EntitlementAuthorityConfiguration``
- ``EntitlementSubscriptionStatus``

### StoreKit Transactions

- ``StoreKit/Transaction``
