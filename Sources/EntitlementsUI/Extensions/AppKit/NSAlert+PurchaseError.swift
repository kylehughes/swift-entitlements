//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(macOS)

import AppKit

extension NSAlert {
    /// Creates an alert describing an entitlement purchase error with a localized dismiss button.
    ///
    /// Available on macOS 26.0+. Configures `.warning` style, uses `error.errorDescription` (or a localized generic
    /// fallback title when `errorDescription` is `nil`) for `messageText`, joins any non-empty `failureReason` and
    /// `recoverySuggestion` with a space into `informativeText` (leaving it empty when both are absent or empty), and
    /// adds a localized dismiss button.
    ///
    /// - Parameter error: The entitlement purchase error to describe.
    /// - Returns: A configured alert ready for presentation.
    @MainActor
    public static func purchaseError(_ error: EntitlementPurchaseError) -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = error.alertTitle
        alert.informativeText = error.alertMessage ?? ""
        alert.addButton(withTitle: String.purchaseErrorDismissTitle)
        return alert
    }

    /// Creates an alert describing a failed entitlement purchase result, or returns `nil` for successful outcomes.
    ///
    /// Available on macOS 26.0+. All `.success` outcomes, including unverified transactions, `.pending`, and
    /// `.userCancelled`, return `nil`. For `.failure`, formats the alert with `purchaseError(_:)`, using
    /// `errorDescription` (or a localized generic fallback title when `nil`), any non-empty `failureReason` and
    /// `recoverySuggestion`, and a localized dismiss button.
    ///
    /// - Parameter result: The entitlement purchase result to inspect.
    /// - Returns: A configured alert when `result` is `.failure`, or `nil` when `result` is `.success`.
    @MainActor
    public static func purchaseError(for result: EntitlementPurchaseResult) -> NSAlert? {
        guard let error = result.error else {
            return nil
        }
        return purchaseError(error)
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
