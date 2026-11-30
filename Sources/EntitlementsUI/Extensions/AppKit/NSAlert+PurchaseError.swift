//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(macOS)

public import AppKit

@available(iOS, unavailable)
@available(macCatalyst, unavailable)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
@available(visionOS, unavailable)
extension NSAlert {
    /// Creates an alert describing an entitlement purchase error.
    ///
    /// Available on native macOS 26.0+. Configures `.warning` style, uses `error.errorDescription` (or a localized
    /// generic fallback title when `errorDescription` is `nil`) for `messageText`, and joins any non-empty
    /// `failureReason` and `recoverySuggestion` with a space into `informativeText` (leaving it empty when both are
    /// absent or empty). Relies on AppKit's system-localized default dismiss button.
    ///
    /// - Parameter error: The entitlement purchase error to describe.
    /// - Returns: A configured alert ready for presentation.
    @MainActor
    public static func purchaseError(_ error: EntitlementPurchaseError) -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = error.alertTitle
        alert.informativeText = error.alertMessage ?? ""
        return alert
    }
}

#endif
