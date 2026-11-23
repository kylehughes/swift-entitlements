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
    /// - Parameter scene: The window scene in which StoreKit displays subscription management.
    /// - Parameter subscriptionGroupID: The typed subscription group identifier.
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
