//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(iOS) || os(tvOS) || os(visionOS)

public import UIKit

@available(macOS, unavailable)
@available(watchOS, unavailable)
extension UIAlertController {
    /// Creates an alert controller describing an entitlement purchase error with a localized dismiss action.
    ///
    /// Available on iOS, iPadOS, Mac Catalyst, tvOS, and visionOS 26.0+. Uses `error.errorDescription` (or a localized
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
}

extension String {
    fileprivate static let purchaseErrorDismissTitle = String(
        localized: "OK",
        bundle: .module,
        comment: "Button title that dismisses a purchase error alert."
    )
}

#endif
