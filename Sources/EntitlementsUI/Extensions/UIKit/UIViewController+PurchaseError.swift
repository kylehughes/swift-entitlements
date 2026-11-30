//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(iOS) || os(tvOS) || os(visionOS)

public import UIKit

@available(macOS, unavailable)
@available(watchOS, unavailable)
extension UIViewController {
    /// Builds and presents a localized alert controller for an entitlement purchase error.
    ///
    /// Available on iOS, iPadOS, Mac Catalyst, tvOS, and visionOS 26.0+. Builds the alert with
    /// `UIAlertController.purchaseError(_:onDismiss:)` and presents it from this view controller.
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
}

#endif
