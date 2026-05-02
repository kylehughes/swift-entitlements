//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import SwiftUI

extension View {
    /// Adds an entitlement authority to the environment and optionally manages its observation lifecycle.
    ///
    /// - Parameter entitlementAuthority: The entitlement authority to add to the SwiftUI environment.
    /// - Parameter startsAutomatically: Whether the authority starts when this view appears and stops when it
    ///   disappears.
    @MainActor
    public func entitlementAuthority<Entitlement>(
        _ entitlementAuthority: EntitlementAuthority<Entitlement>,
        startsAutomatically: Bool = true
    ) -> some View where Entitlement: StoreEntitlement {
        environment(entitlementAuthority)
            .task {
                guard startsAutomatically else {
                    return
                }
                await entitlementAuthority.start()
            }
            .onDisappear {
                guard startsAutomatically else {
                    return
                }
                entitlementAuthority.stop()
            }
    }
}
