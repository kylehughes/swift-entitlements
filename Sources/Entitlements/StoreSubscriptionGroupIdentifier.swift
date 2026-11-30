//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

/// Identifies a StoreKit auto-renewable subscription group.
///
/// Conform your app's subscription group identifier type to this protocol so subscription management sheets and
/// `SubscriptionStoreView` initializers reject unrelated string-backed enums, such as product identifiers, at compile
/// time. Each value's `rawValue` must match the subscription group identifier configured in App Store Connect or a
/// local StoreKit configuration.
public protocol StoreSubscriptionGroupIdentifier: Hashable, RawRepresentable, Sendable where RawValue == String {}
