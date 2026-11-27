//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(iOS) && !targetEnvironment(macCatalyst)

import UIKit

extension UIViewController {
    /// Builds and presents a localized alert controller for an entitlement purchase error.
    ///
    /// Available on iOS and iPadOS 26.0+ (excluding Mac Catalyst). Builds the alert with
    /// `UIAlertController.purchaseError(_:onDismiss:)`, using `error.errorDescription` (or a localized generic
    /// fallback title when `nil`), any non-empty `failureReason` and `recoverySuggestion`, and a localized dismiss
    /// action, then presents it from this view controller.
    ///
    /// - Parameter error: The entitlement purchase error to present.
    /// - Parameter animated: Whether to animate the presentation. Defaults to `true`.
    /// - Parameter onDismiss: An optional `@MainActor` closure called when the user taps the dismiss action. Defaults
    ///   to `nil`.
    /// - Returns: The alert controller created and passed to `present(_:animated:)`.
    @discardableResult
    @MainActor
    public func presentPurchaseError(
        _ error: EntitlementPurchaseError,
        animated: Bool = true,
        onDismiss: (@MainActor () -> Void)? = nil
    ) -> UIAlertController {
        let alertController = UIAlertController.purchaseError(error, onDismiss: onDismiss)
        present(alertController, animated: animated)
        return alertController
    }

    /// Builds and presents a localized alert controller when an entitlement purchase result fails.
    ///
    /// Available on iOS and iPadOS 26.0+ (excluding Mac Catalyst). Does nothing and returns `nil` when `result` is
    /// `.success`, including unverified transactions, `.pending`, and `.userCancelled`. For `.failure`, builds the
    /// alert with `UIAlertController.purchaseError(_:onDismiss:)`, using `errorDescription` (or a localized generic
    /// fallback title when `nil`), any non-empty `failureReason` and `recoverySuggestion`, and a localized dismiss
    /// action, then presents it from this view controller.
    ///
    /// - Parameter result: The entitlement purchase result to inspect.
    /// - Parameter animated: Whether to animate the presentation. Defaults to `true`.
    /// - Parameter onDismiss: An optional `@MainActor` closure called when the user taps the dismiss action. Defaults
    ///   to `nil`.
    /// - Returns: The alert controller created and passed to `present(_:animated:)` when `result` is `.failure`, or
    ///   `nil` when `result` is `.success`.
    @discardableResult
    @MainActor
    public func presentPurchaseError(
        for result: EntitlementPurchaseResult,
        animated: Bool = true,
        onDismiss: (@MainActor () -> Void)? = nil
    ) -> UIAlertController? {
        guard let error = result.error else {
            return nil
        }
        return presentPurchaseError(error, animated: animated, onDismiss: onDismiss)
    }
}

#endif
