//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import SwiftUI
import _StoreKit_SwiftUI

extension View {
    /// Presents the system subscription management sheet for a typed subscription group identifier.
    ///
    /// - Parameter isPresented: The binding that controls whether the sheet is visible.
    /// - Parameter subscriptionGroupID: The typed subscription group identifier.
    @available(macOS, unavailable)
    @available(tvOS, unavailable)
    @available(watchOS, unavailable)
    @inlinable
    nonisolated public func manageSubscriptionsSheet<SubscriptionGroupID>(
        isPresented: Binding<Bool>,
        subscriptionGroupID: SubscriptionGroupID
    ) -> some View where SubscriptionGroupID: RawRepresentable, SubscriptionGroupID.RawValue == String {
        manageSubscriptionsSheet(isPresented: isPresented, subscriptionGroupID: subscriptionGroupID.rawValue)
    }
}
