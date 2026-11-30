//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

public import Entitlements
public import SwiftUI

extension View {
    /// Adds an entitlement authority to the environment and manages its observation lifecycle.
    ///
    /// Tracks active appearances on the authority so multi-window apps can attach this modifier inside a `WindowGroup`
    /// while sharing one authority owned by the `App`: the authority starts when the first window appears and stops
    /// when the last window disappears. If the only mounted view disappears before scheduled startup runs, startup is
    /// cancelled without starting the authority. Replacing the authority while the view is visible releases the
    /// previous authority before mounting its replacement without resetting the content view's identity. Replacing the
    /// authority while hidden waits until the view appears.
    ///
    /// Use `.environment(_:)` instead when an app delegate or scene controller calls `start()` and `stop()` directly.
    /// In `#if DEBUG` previews, passing `EntitlementAuthority.preview(...)` to this modifier is safe because preview
    /// authorities are inert and never contact StoreKit.
    ///
    /// - Parameter entitlementAuthority: The entitlement authority to add to the SwiftUI environment.
    public nonisolated func entitlementAuthority<Entitlement>(
        _ entitlementAuthority: EntitlementAuthority<Entitlement>
    ) -> some View where Entitlement: StoreEntitlement {
        self.entitlementAuthority(entitlementAuthority, start: { await $0.start() })
    }

    nonisolated func entitlementAuthority<Entitlement>(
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

    nonisolated init(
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
                mount(entitlementAuthority)
            }
            .onChange(of: ObjectIdentifier(entitlementAuthority)) {
                guard activeAuthority != nil else {
                    return
                }
                mount(entitlementAuthority)
            }
            .onDisappear {
                activeAuthority?.unmountLifecycle()
                activeAuthority = nil
            }
    }

    private func mount(_ authority: EntitlementAuthority<Entitlement>) {
        guard activeAuthority !== authority else {
            return
        }

        activeAuthority?.unmountLifecycle()
        activeAuthority = authority
        authority.mountLifecycle(start: start)
    }
}
