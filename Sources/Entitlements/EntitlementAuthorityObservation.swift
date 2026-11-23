//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Observation

/// A cancellable observation of authority state.
///
/// Retain an instance for as long as its update should rerun. Deallocating the observation stops future updates, and
/// calling `cancel()` stops them immediately while releasing the update closure.
@MainActor
public final class EntitlementAuthorityObservation<Entitlement> where Entitlement: StoreEntitlement {
    /// A closure that updates app state from an entitlement authority.
    public typealias Update = @MainActor (EntitlementAuthority<Entitlement>) -> Void

    private var observed: (entitlementAuthority: EntitlementAuthority<Entitlement>, update: Update)?

    init(entitlementAuthority: EntitlementAuthority<Entitlement>, update: @escaping Update) {
        observed = (entitlementAuthority, update)
        observe()
    }

    /// Stops delivering future updates and releases the update closure.
    public func cancel() {
        observed = nil
    }

    private func observe() {
        guard let observed else {
            return
        }

        withObservationTracking {
            observed.update(observed.entitlementAuthority)
        } onChange: {
            [weak self] in
            Task {
                [weak self] in
                await self?.observe()
            }
        }
    }
}
