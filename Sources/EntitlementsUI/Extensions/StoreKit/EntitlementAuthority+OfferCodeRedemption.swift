//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(iOS) || os(visionOS)

public import Entitlements
public import StoreKit
public import UIKit

@available(iOS 27.0, macCatalyst 27.0, visionOS 27.0, *)
@available(macOS, unavailable)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
extension EntitlementAuthority {
    /// Presents the system offer-code redemption sheet from a view controller and processes the redeemed transaction.
    ///
    /// Forwards to StoreKit's `AppStore.presentOfferCodeRedeemSheet(from:options:)` and awaits `process(_:)` on the
    /// returned verification result before returning so entitlement state, provenance, and the app-owned cache update
    /// immediately, even while observation is stopped. Available on iOS, iPadOS, Mac Catalyst, and visionOS 27.0+.
    ///
    /// - Parameter viewController: The view controller from which StoreKit presents the redemption sheet.
    /// - Parameter options: Optional StoreKit redemption options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: The `VerificationResult<Transaction>` returned by StoreKit.
    /// - Throws: A StoreKit error if the offer-code redemption sheet cannot be presented or fails.
    @discardableResult
    public func presentOfferCodeRedeemSheet(
        from viewController: UIViewController,
        options: Set<RedeemOption> = []
    ) async throws -> VerificationResult<Transaction> {
        let verificationResult = try await AppStore.presentOfferCodeRedeemSheet(
            from: viewController,
            options: options
        )
        await process(verificationResult)
        return verificationResult
    }
}

#elseif os(macOS)

public import AppKit
public import Entitlements
public import StoreKit

@available(macOS 27.0, *)
@available(iOS, unavailable)
@available(macCatalyst, unavailable)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
@available(visionOS, unavailable)
extension EntitlementAuthority {
    /// Presents the system offer-code redemption sheet from a window and processes the redeemed transaction.
    ///
    /// Forwards to StoreKit's `AppStore.presentOfferCodeRedeemSheet(from:options:)` and awaits `process(_:)` on the
    /// returned verification result before returning so entitlement state, provenance, and the app-owned cache update
    /// immediately, even while observation is stopped. Available on native macOS 27.0+.
    ///
    /// - Parameter window: The window from which StoreKit presents the redemption sheet.
    /// - Parameter options: Optional StoreKit redemption options forwarded unchanged to StoreKit. Defaults to an empty
    ///   set.
    /// - Returns: The `VerificationResult<Transaction>` returned by StoreKit.
    /// - Throws: A StoreKit error if the offer-code redemption sheet cannot be presented or fails.
    @discardableResult
    public func presentOfferCodeRedeemSheet(
        from window: NSWindow,
        options: Set<RedeemOption> = []
    ) async throws -> VerificationResult<Transaction> {
        let verificationResult = try await AppStore.presentOfferCodeRedeemSheet(
            from: window,
            options: options
        )
        await process(verificationResult)
        return verificationResult
    }
}

#endif
