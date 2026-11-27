//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import SwiftUI

extension View {
    /// Presents an alert for an entitlement purchase error.
    ///
    /// Presents when `error` is non-`nil`. Uses `error.errorDescription` (or a localized generic fallback title when
    /// `errorDescription` is `nil`) for the alert title, joins any non-empty `failureReason` and `recoverySuggestion`
    /// with a space into the alert message (omitting the message when both are absent or empty), and resets `error` to
    /// `nil` when dismissed.
    ///
    /// - Parameter error: The binding to the current entitlement purchase error.
    public func purchaseErrorAlert(for error: Binding<EntitlementPurchaseError?>) -> some View {
        alert(
            Text(verbatim: error.wrappedValue?.alertTitle ?? ""),
            isPresented: error.isPresentingPurchaseError,
            presenting: error.wrappedValue
        ) { _ in
        } message: { error in
            if let message = error.alertMessage {
                Text(verbatim: message)
            }
        }
    }

    /// Presents an alert for a failed entitlement purchase result.
    ///
    /// Presents only when `result` is `.failure`. Successful outcomes (including unverified transactions, `.pending`,
    /// and `.userCancelled`) and `nil` do not present an alert and leave the binding unchanged. Uses the failure's
    /// `errorDescription` (or a localized generic fallback title when `errorDescription` is `nil`) for the alert
    /// title, joins any non-empty `failureReason` and `recoverySuggestion` with a space into the alert message
    /// (omitting the message when both are absent or empty), and resets `result` to `nil` when dismissed.
    ///
    /// - Parameter result: The binding to the most recent entitlement purchase result.
    public func purchaseErrorAlert(for result: Binding<EntitlementPurchaseResult?>) -> some View {
        purchaseErrorAlert(for: result.purchaseError)
    }
}

extension Binding where Value == EntitlementPurchaseError? {
    var isPresentingPurchaseError: Binding<Bool> {
        Binding<Bool> {
            wrappedValue != nil
        } set: { isPresented in
            guard !isPresented else {
                return
            }
            wrappedValue = nil
        }
    }
}

extension Binding where Value == EntitlementPurchaseResult? {
    var purchaseError: Binding<EntitlementPurchaseError?> {
        Binding<EntitlementPurchaseError?> {
            wrappedValue?.error
        } set: { newValue in
            guard newValue == nil else {
                return
            }
            wrappedValue = nil
        }
    }
}
