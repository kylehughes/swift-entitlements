//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(iOS) || os(visionOS)

public import Entitlements
public import StoreKit
public import UIKit

@available(macOS, unavailable)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
extension AppStore {
    /// Displays the system subscription management sheet for a typed subscription group identifier.
    ///
    /// Forwards `subscriptionGroupID.rawValue` to StoreKit's
    /// `AppStore.showManageSubscriptions(in:subscriptionGroupID:)`. Available on iOS, iPadOS, Mac Catalyst, and
    /// visionOS 26.0+. Avoid showing a manage-subscriptions control in Mac Catalyst or when
    /// `ProcessInfo.processInfo.isiOSAppOnMac` is `true`, because macOS 26 does not display StoreKit's sheet there.
    ///
    /// - Parameter scene: The window scene in which StoreKit displays subscription management.
    /// - Parameter subscriptionGroupID: The typed subscription group identifier.
    /// - Throws: A StoreKit error if subscription management cannot be displayed.
    @MainActor
    @inlinable
    public static func showManageSubscriptions<SubscriptionGroupID>(
        in scene: UIWindowScene,
        subscriptionGroupID: SubscriptionGroupID
    ) async throws where SubscriptionGroupID: StoreSubscriptionGroupIdentifier {
        try await showManageSubscriptions(in: scene, subscriptionGroupID: subscriptionGroupID.rawValue)
    }
}

#endif
