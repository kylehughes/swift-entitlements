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

#if DEBUG

extension View {
    /// Adds a preview entitlement authority to the environment without starting StoreKit observation.
    ///
    /// - Parameter entitlementAuthority: The entitlement authority to add to the SwiftUI environment.
    @MainActor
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
    @MainActor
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
    @MainActor
    @inlinable
    public func previewEntitlementAuthority<Entitlement>(
        unlockedWith entitlements: Set<Entitlement>,
        configuration: EntitlementAuthority<Entitlement>.Configuration
    ) -> some View where Entitlement: StoreEntitlement {
        previewEntitlementAuthority(.unlocked(with: entitlements, configuration: configuration))
    }
}

#endif
