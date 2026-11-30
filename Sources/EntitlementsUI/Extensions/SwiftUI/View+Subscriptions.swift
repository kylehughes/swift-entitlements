//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

public import Entitlements
public import StoreKit
public import SwiftUI

extension View {
    /// Presents the system subscription management sheet for a typed subscription group identifier.
    ///
    /// Forwards `subscriptionGroupID.rawValue` to StoreKit's
    /// `manageSubscriptionsSheet(isPresented:subscriptionGroupID:)`. Unavailable on native macOS, tvOS, and watchOS.
    /// Compiles for iOS, iPadOS, Mac Catalyst, and visionOS, though macOS 26 does not display StoreKit's
    /// manage-subscriptions sheet in Mac Catalyst or in iOS apps running on Mac
    /// (`ProcessInfo.processInfo.isiOSAppOnMac`), so avoid showing that control there. For UIKit scenes, use
    /// `AppStore.showManageSubscriptions(in:subscriptionGroupID:)`.
    ///
    /// - Parameter isPresented: The binding that controls whether the sheet is visible.
    /// - Parameter subscriptionGroupID: The typed subscription group identifier.
    @available(macOS, unavailable)
    @available(tvOS, unavailable)
    @available(watchOS, unavailable)
    @inlinable
    public nonisolated func manageSubscriptionsSheet<SubscriptionGroupID>(
        isPresented: Binding<Bool>,
        subscriptionGroupID: SubscriptionGroupID
    ) -> some View where SubscriptionGroupID: StoreSubscriptionGroupIdentifier {
        manageSubscriptionsSheet(isPresented: isPresented, subscriptionGroupID: subscriptionGroupID.rawValue)
    }
}
