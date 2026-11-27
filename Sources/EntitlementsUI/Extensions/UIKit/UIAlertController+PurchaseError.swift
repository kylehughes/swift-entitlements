//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(iOS) && !targetEnvironment(macCatalyst)

import UIKit

extension UIAlertController {
    /// Creates an alert controller describing an entitlement purchase error with a localized dismiss action.
    ///
    /// Available on iOS and iPadOS 26.0+ (excluding Mac Catalyst). Uses `error.errorDescription` (or a localized
    /// generic fallback title when `errorDescription` is `nil`) for the alert title, and joins any non-empty
    /// `failureReason` and `recoverySuggestion` with a space into the alert message (omitting the message when both
    /// are absent or empty).
    ///
    /// - Parameter error: The entitlement purchase error to describe.
    /// - Parameter onDismiss: An optional `@MainActor` closure called when the user taps the dismiss action. Defaults
    ///   to `nil`.
    /// - Returns: A configured alert controller ready for presentation.
    @MainActor
    public static func purchaseError(
        _ error: EntitlementPurchaseError,
        onDismiss: (@MainActor () -> Void)? = nil
    ) -> UIAlertController {
        let alertController = UIAlertController(
            title: error.alertTitle,
            message: error.alertMessage,
            preferredStyle: .alert
        )
        alertController.addAction(
            UIAlertAction(title: String.purchaseErrorDismissTitle, style: .default) { _ in
                onDismiss?()
            }
        )
        return alertController
    }

    /// Creates an alert controller describing a failed entitlement purchase result, or returns `nil` for successful
    /// outcomes.
    ///
    /// Available on iOS and iPadOS 26.0+ (excluding Mac Catalyst). All `.success` outcomes, including unverified
    /// transactions, `.pending`, and `.userCancelled`, return `nil`. For `.failure`, formats the alert with
    /// `purchaseError(_:onDismiss:)`, using `errorDescription` (or a localized generic fallback title when `nil`), any
    /// non-empty `failureReason` and `recoverySuggestion`, and a localized dismiss action.
    ///
    /// - Parameter result: The entitlement purchase result to inspect.
    /// - Parameter onDismiss: An optional `@MainActor` closure called when the user taps the dismiss action. Defaults
    ///   to `nil`.
    /// - Returns: A configured alert controller when `result` is `.failure`, or `nil` when `result` is `.success`.
    @MainActor
    public static func purchaseError(
        for result: EntitlementPurchaseResult,
        onDismiss: (@MainActor () -> Void)? = nil
    ) -> UIAlertController? {
        guard let error = result.error else {
            return nil
        }
        return purchaseError(error, onDismiss: onDismiss)
    }
}

extension String {
    fileprivate static let purchaseErrorDismissTitle = String(
        localized: "OK",
        bundle: .module,
        comment: "Button title that dismisses a purchase error alert."
    )
}

#endif
