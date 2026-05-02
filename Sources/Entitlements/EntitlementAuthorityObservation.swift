//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Observation

/// A cancellable observation of authority state.
///
/// Keep an instance alive for as long as its update should rerun.
@MainActor
public final class EntitlementAuthorityObservation<Entitlement> where Entitlement: StoreEntitlement {
    /// A closure that updates app state from an entitlement authority.
    public typealias Update = @MainActor (EntitlementAuthority<Entitlement>) -> Void

    private let entitlementAuthority: EntitlementAuthority<Entitlement>
    private let update: Update

    /// Whether the observation has been cancelled.
    public private(set) var isCancelled = false

    init(entitlementAuthority: EntitlementAuthority<Entitlement>, update: @escaping Update) {
        self.entitlementAuthority = entitlementAuthority
        self.update = update
        observe()
    }

    /// Stops future updates from being delivered.
    public func cancel() {
        isCancelled = true
    }

    private func observe() {
        guard !isCancelled else {
            return
        }

        withObservationTracking {
            update(entitlementAuthority)
        } onChange: {
            [weak self] in
            Task {
                [weak self] in
                await self?.observe()
            }
        }
    }
}
