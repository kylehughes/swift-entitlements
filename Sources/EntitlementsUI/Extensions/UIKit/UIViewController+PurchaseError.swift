//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(iOS) && !targetEnvironment(macCatalyst)

import UIKit

extension UIViewController {
    /// Builds and presents a localized alert controller for an entitlement purchase error.
    ///
    /// - Parameter error: The entitlement purchase error to present.
    /// - Parameter animated: Whether to animate the presentation.
    /// - Parameter onDismiss: An optional closure called when the user taps the dismiss action.
    /// - Returns: The presented alert controller.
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
    /// Does nothing and returns `nil` when `result` is `.success`, including `.pending` and `.userCancelled`.
    ///
    /// - Parameter result: The entitlement purchase result to inspect.
    /// - Parameter animated: Whether to animate the presentation.
    /// - Parameter onDismiss: An optional closure called when the user taps the dismiss action.
    /// - Returns: The presented alert controller when `result` is `.failure`, or `nil` when `result` is `.success`.
    @discardableResult
    @MainActor
    public func presentPurchaseError(
        for result: EntitlementPurchaseResult,
        animated: Bool = true,
        onDismiss: (@MainActor () -> Void)? = nil
    ) -> UIAlertController? {
        guard let alertController = UIAlertController.purchaseError(for: result, onDismiss: onDismiss) else {
            return nil
        }
        present(alertController, animated: animated)
        return alertController
    }
}

#endif
