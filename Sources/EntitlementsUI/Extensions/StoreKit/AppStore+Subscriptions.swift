//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(iOS) && !targetEnvironment(macCatalyst)

import StoreKit
import UIKit

@available(macOS, unavailable)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
extension AppStore {
    /// Displays the system subscription management sheet for a typed subscription group identifier.
    ///
    /// Forwards `subscriptionGroupID.rawValue` to StoreKit's
    /// `AppStore.showManageSubscriptions(in:subscriptionGroupID:)`. Available on iOS and iPadOS 26.0+ (excluding Mac
    /// Catalyst). Avoid showing a manage-subscriptions control when `ProcessInfo.processInfo.isiOSAppOnMac` is `true`,
    /// because macOS 26 does not display StoreKit's sheet for iOS apps running on Mac. In SwiftUI views, use
    /// `View.manageSubscriptionsSheet(isPresented:subscriptionGroupID:)`.
    ///
    /// - Parameter scene: The window scene in which StoreKit displays subscription management.
    /// - Parameter subscriptionGroupID: The string-backed subscription group identifier whose `rawValue` matches the
    ///   subscription group ID configured in App Store Connect or a local StoreKit configuration.
    /// - Throws: A StoreKit error if subscription management cannot be displayed.
    @MainActor
    @inlinable
    public static func showManageSubscriptions<SubscriptionGroupID>(
        in scene: UIWindowScene,
        subscriptionGroupID: SubscriptionGroupID
    ) async throws where SubscriptionGroupID: RawRepresentable, SubscriptionGroupID.RawValue == String {
        try await showManageSubscriptions(in: scene, subscriptionGroupID: subscriptionGroupID.rawValue)
    }
}

#endif
