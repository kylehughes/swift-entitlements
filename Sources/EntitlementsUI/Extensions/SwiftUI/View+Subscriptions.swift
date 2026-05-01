//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import SwiftUI
import _StoreKit_SwiftUI

extension View {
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
