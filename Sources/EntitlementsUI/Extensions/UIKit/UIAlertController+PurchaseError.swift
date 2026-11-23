//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(iOS) && !targetEnvironment(macCatalyst)

import UIKit

extension UIAlertController {
    /// Creates an alert controller describing an entitlement purchase error with a localized dismiss action.
    ///
    /// Uses `error.errorDescription` (or a localized generic fallback title) for the alert title, and joins any
    /// non-empty `failureReason` and `recoverySuggestion` into the alert message.
    ///
    /// - Parameter error: The entitlement purchase error to describe.
    /// - Parameter onDismiss: An optional closure called when the user taps the dismiss action.
    /// - Returns: A configured alert controller ready for presentation.
    @MainActor
    public static func purchaseError(
        _ error: EntitlementPurchaseError,
        onDismiss: (@MainActor () -> Void)? = nil
    ) -> UIAlertController {
        let title = error.errorDescription ?? String.somethingWentWrongTitle
        let messageComponents = [error.failureReason, error.recoverySuggestion]
            .compactMap { component -> String? in
                guard let component, !component.isEmpty else {
                    return nil
                }
                return component
            }
        let message = messageComponents.isEmpty ? nil : messageComponents.joined(separator: " ")

        let alertController = UIAlertController(
            title: title,
            message: message,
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
    /// Pending and user-cancelled purchase results are treated as non-error outcomes and return `nil`.
    ///
    /// - Parameter result: The entitlement purchase result to inspect.
    /// - Parameter onDismiss: An optional closure called when the user taps the dismiss action.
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
