//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Observation

/// A cancellable observation of authority state.
///
/// The observation runs its update closure synchronously on the main actor when created. Each run tracks only the
/// observable state read during that run. When any tracked state changes, the observation schedules the next run
/// asynchronously on the main actor rather than reentering synchronously during the state write.
///
/// Retain an instance for as long as its update should rerun. Capture the observation's owner weakly in `update` or
/// call `cancel()` on teardown, because the observation retains `update` and the authority until cancelled or
/// deallocated. Deallocating the observation stops pending and future updates, and calling `cancel()` does the same
/// immediately while releasing `update` and the authority reference.
@MainActor
public final class EntitlementAuthorityObservation<Entitlement> where Entitlement: StoreEntitlement {
    /// A closure that updates app state from an entitlement authority.
    public typealias Update = @MainActor (EntitlementAuthority<Entitlement>) -> Void

    private var observed: (entitlementAuthority: EntitlementAuthority<Entitlement>, update: Update)?

    init(entitlementAuthority: EntitlementAuthority<Entitlement>, update: @escaping Update) {
        observed = (entitlementAuthority, update)
        observe()
    }

    /// Stops delivering pending and future updates and releases the update closure and authority reference.
    ///
    /// Calling `cancel()` more than once has no effect.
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
            guard self != nil else {
                return
            }
            Task { @MainActor [weak self] in
                self?.observe()
            }
        }
    }
}
