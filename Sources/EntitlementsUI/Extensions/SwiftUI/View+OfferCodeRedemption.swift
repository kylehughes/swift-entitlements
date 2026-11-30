//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

public import Entitlements
public import StoreKit
public import SwiftUI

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
    /// - Parameter options: Optional StoreKit redemption options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Parameter isPresented: The binding that controls whether the redemption sheet is visible.
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` that processes redeemed transactions.
    /// - Parameter onCompletion: An optional `@MainActor` closure called after processing a redeemed transaction or
    ///   when redemption fails. Defaults to `nil`.
    public nonisolated func offerCodeRedemption<Entitlement>(
        options: Set<RedeemOption> = [],
        isPresented: Binding<Bool>,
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

    /// Presents the system offer-code redemption sheet and processes redeemed transactions through the environment's
    /// entitlement authority.
    ///
    /// Reads `EntitlementAuthority<Entitlement>` from the SwiftUI environment and forwards to
    /// `offerCodeRedemption(options:isPresented:with:onCompletion:)`. Install a matching authority with
    /// `.entitlementAuthority(_:)` or `.environment(_:)` in an ancestor view. Available on iOS, iPadOS, macOS, Mac
    /// Catalyst, and visionOS 27.0+; unavailable on tvOS and watchOS.
    ///
    /// - Parameter options: Optional StoreKit redemption options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Parameter isPresented: The binding that controls whether the redemption sheet is visible.
    /// - Parameter entitlementType: The `StoreEntitlement` type identifying the environment's authority.
    /// - Parameter onCompletion: An optional `@MainActor` closure called after processing a redeemed transaction or
    ///   when redemption fails. Defaults to `nil`.
    public nonisolated func offerCodeRedemption<Entitlement>(
        options: Set<RedeemOption> = [],
        isPresented: Binding<Bool>,
        for entitlementType: Entitlement.Type,
        onCompletion: (@MainActor (Result<VerificationResult<StoreKit.Transaction>, any Error>) -> Void)? = nil
    ) -> some View where Entitlement: StoreEntitlement {
        modifier(
            EnvironmentOfferCodeRedemptionModifier<Entitlement>(
                options: options,
                isPresented: isPresented,
                onCompletion: onCompletion
            )
        )
    }
}

@available(iOS 27.0, macOS 27.0, macCatalyst 27.0, visionOS 27.0, *)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
@MainActor
private struct EnvironmentOfferCodeRedemptionModifier<Entitlement>: ViewModifier
where Entitlement: StoreEntitlement {
    let onCompletion: (@MainActor (Result<VerificationResult<StoreKit.Transaction>, any Error>) -> Void)?
    let options: Set<RedeemOption>

    @Binding
    var isPresented: Bool

    @Environment(EntitlementAuthority<Entitlement>.self)
    private var entitlementAuthority

    nonisolated init(
        options: Set<RedeemOption>,
        isPresented: Binding<Bool>,
        onCompletion: (@MainActor (Result<VerificationResult<StoreKit.Transaction>, any Error>) -> Void)?
    ) {
        self.options = options
        _isPresented = isPresented
        self.onCompletion = onCompletion
    }

    func body(content: Content) -> some View {
        content.offerCodeRedemption(
            options: options,
            isPresented: $isPresented,
            with: entitlementAuthority,
            onCompletion: onCompletion
        )
    }
}
