//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import StoreKit
import SwiftUI

@available(iOS 27.0, macOS 27.0, macCatalyst 27.0, visionOS 27.0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
extension View {
    /// Presents the system offer-code redemption sheet and processes redeemed transactions through an entitlement
    /// authority.
    ///
    /// Forwards to StoreKit's `offerCodeRedemption(options:isPresented:onCompletion:)`. When redemption succeeds,
    /// awaits `entitlementAuthority.process(_:)` so entitlement state, provenance, and the app-owned cache update
    /// before invoking `onCompletion` with `.success`. Failures pass through to `onCompletion` without changing
    /// authority state. Available on iOS, iPadOS, macOS, Mac Catalyst, and visionOS 27.0+; unavailable on tvOS and
    /// watchOS.
    ///
    /// - Parameter isPresented: The binding that controls whether the redemption sheet is visible.
    /// - Parameter options: Optional StoreKit redemption options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` that processes redeemed transactions.
    /// - Parameter onCompletion: An optional `@MainActor` closure called after processing a redeemed transaction or
    ///   when redemption fails. Defaults to `nil`.
    public nonisolated func offerCodeRedemption<Entitlement>(
        isPresented: Binding<Bool>,
        options: Set<RedeemOption> = [],
        with entitlementAuthority: EntitlementAuthority<Entitlement>,
        onCompletion: (@MainActor (Result<VerificationResult<StoreKit.Transaction>, any Error>) -> Void)? = nil
    ) -> some View where Entitlement: StoreEntitlement {
        offerCodeRedemption(options: options, isPresented: isPresented) { result in
            switch result {
            case let .success(verificationResult):
                Task { @MainActor in
                    await entitlementAuthority.process(verificationResult)
                    onCompletion?(.success(verificationResult))
                }
            case let .failure(error):
                onCompletion?(.failure(error))
            }
        }
    }
}
