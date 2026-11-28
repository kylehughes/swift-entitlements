//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import StoreKit
import SwiftUI

extension View {
    /// Presents the system subscription management sheet for a typed subscription group identifier.
    ///
    /// Forwards `subscriptionGroupID.rawValue` to StoreKit's
    /// `manageSubscriptionsSheet(isPresented:subscriptionGroupID:)`. Unavailable on native macOS, tvOS, and watchOS.
    /// Compiles for iOS, iPadOS, Mac Catalyst, and visionOS, though macOS 26 does not display StoreKit's
    /// manage-subscriptions sheet in Mac Catalyst or in iOS apps running on Mac
    /// (`ProcessInfo.processInfo.isiOSAppOnMac`), so avoid showing that control there. For UIKit scenes on iOS and
    /// iPadOS (excluding Mac Catalyst), use `AppStore.showManageSubscriptions(in:subscriptionGroupID:)`.
    ///
    /// - Parameter isPresented: The binding that controls whether the sheet is visible.
    /// - Parameter subscriptionGroupID: The string-backed subscription group identifier whose `rawValue` matches the
    ///   subscription group ID configured in App Store Connect or a local StoreKit configuration.
    @available(macOS, unavailable)
    @available(tvOS, unavailable)
    @available(watchOS, unavailable)
    @inlinable
    public nonisolated func manageSubscriptionsSheet<SubscriptionGroupID>(
        isPresented: Binding<Bool>,
        subscriptionGroupID: SubscriptionGroupID
    ) -> some View where SubscriptionGroupID: RawRepresentable, SubscriptionGroupID.RawValue == String {
        manageSubscriptionsSheet(isPresented: isPresented, subscriptionGroupID: subscriptionGroupID.rawValue)
    }
}
