//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import SwiftUI

extension View {
    /// Adds an entitlement authority to the environment and manages its observation lifecycle.
    ///
    /// The authority starts when this view appears and stops when it disappears. Replacing the authority while the
    /// view is visible stops the previous authority before starting its replacement without resetting the content
    /// view's identity. Give each authority one lifecycle owner. Use `.environment(_:)` instead when lifecycle is
    /// managed somewhere else.
    ///
    /// - Parameter entitlementAuthority: The entitlement authority to add to the SwiftUI environment.
    public func entitlementAuthority<Entitlement>(
        _ entitlementAuthority: EntitlementAuthority<Entitlement>
    ) -> some View where Entitlement: StoreEntitlement {
        self.entitlementAuthority(entitlementAuthority, start: { await $0.start() })
    }

    func entitlementAuthority<Entitlement>(
        _ entitlementAuthority: EntitlementAuthority<Entitlement>,
        start: @escaping @MainActor (EntitlementAuthority<Entitlement>) async -> Void
    ) -> some View where Entitlement: StoreEntitlement {
        modifier(EntitlementAuthorityModifier(entitlementAuthority: entitlementAuthority, start: start))
    }
}

@MainActor
private struct EntitlementAuthorityModifier<Entitlement>: ViewModifier where Entitlement: StoreEntitlement {
    let entitlementAuthority: EntitlementAuthority<Entitlement>
    let start: @MainActor (EntitlementAuthority<Entitlement>) async -> Void

    @State private var activeAuthority: EntitlementAuthority<Entitlement>?
    @State private var isVisible = false
    @State private var startupTask: Task<Void, Never>?

    init(
        entitlementAuthority: EntitlementAuthority<Entitlement>,
        start: @escaping @MainActor (EntitlementAuthority<Entitlement>) async -> Void
    ) {
        self.entitlementAuthority = entitlementAuthority
        self.start = start
    }

    func body(content: Content) -> some View {
        content
            .environment(entitlementAuthority)
            .onAppear {
                isVisible = true
                activate(entitlementAuthority)
            }
            .onChange(of: ObjectIdentifier(entitlementAuthority)) {
                guard isVisible else {
                    return
                }
                activate(entitlementAuthority)
            }
            .onDisappear {
                isVisible = false
                startupTask?.cancel()
                startupTask = nil
                activeAuthority?.stop()
                activeAuthority = nil
            }
    }

    private func activate(_ authority: EntitlementAuthority<Entitlement>) {
        guard activeAuthority !== authority else {
            return
        }

        startupTask?.cancel()
        activeAuthority?.stop()
        activeAuthority = authority
        let start = start
        startupTask = Task { @MainActor in
            guard !Task.isCancelled else {
                return
            }
            await start(authority)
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

    /// Adds a locked preview entitlement authority to the environment without starting StoreKit observation.
    ///
    /// - Parameter entitlementType: The entitlement type for the locked preview authority.
    /// - Parameter configuration: The configuration to keep on the preview authority.
    @inlinable
    public func previewEntitlementAuthority<Entitlement>(
        lockedFor entitlementType: Entitlement.Type,
        configuration: EntitlementAuthority<Entitlement>.Configuration
    ) -> some View where Entitlement: StoreEntitlement {
        previewEntitlementAuthority(.locked(configuration: configuration))
    }

    /// Adds an unlocked preview entitlement authority to the environment without starting StoreKit observation.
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
