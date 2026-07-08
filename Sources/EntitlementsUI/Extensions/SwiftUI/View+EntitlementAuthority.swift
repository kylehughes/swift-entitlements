//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import SwiftUI

extension View {
    /// Adds an entitlement authority to the environment and manages its observation lifecycle.
    ///
    /// The authority starts when this view appears and stops when it disappears. Use `.environment(_:)` instead when
    /// lifecycle is managed somewhere else.
    ///
    /// - Parameter entitlementAuthority: The entitlement authority to add to the SwiftUI environment.
    public func entitlementAuthority<Entitlement>(
        _ entitlementAuthority: EntitlementAuthority<Entitlement>
    ) -> some View where Entitlement: StoreEntitlement {
        environment(entitlementAuthority)
            .task {
                await entitlementAuthority.start()
            }
            .onDisappear {
                entitlementAuthority.stop()
            }
    }
}

#if DEBUG

extension View {
    /// Adds a preview entitlement authority to the environment without starting StoreKit observation.
    ///
    /// - Parameter entitlementAuthority: The entitlement authority to add to the SwiftUI environment.
    @inlinable
    public func previewEntitlementAuthority<Entitlement>(
        _ entitlementAuthority: EntitlementAuthority<Entitlement>
    ) -> some View where Entitlement: StoreEntitlement {
        environment(entitlementAuthority)
    }

    /// Adds a locked preview entitlement authority to the environment.
    ///
    /// - Parameter entitlementType: The entitlement type to install a locked authority for.
    /// - Parameter configuration: The configuration to keep on the preview authority.
    @inlinable
    public func previewEntitlementAuthority<Entitlement>(
        lockedFor entitlementType: Entitlement.Type,
        configuration: EntitlementAuthority<Entitlement>.Configuration
    ) -> some View where Entitlement: StoreEntitlement {
        previewEntitlementAuthority(.locked(configuration: configuration))
    }

    /// Adds an unlocked preview entitlement authority to the environment.
    ///
    /// - Parameter entitlements: The entitlements to make active in the preview authority.
    /// - Parameter configuration: The configuration to keep on the preview authority.
    @inlinable
    public func previewEntitlementAuthority<Entitlement>(
        unlockedWith entitlements: Set<Entitlement>,
        configuration: EntitlementAuthority<Entitlement>.Configuration
    ) -> some View where Entitlement: StoreEntitlement {
        previewEntitlementAuthority(.unlocked(with: entitlements, configuration: configuration))
    }
}

#endif
