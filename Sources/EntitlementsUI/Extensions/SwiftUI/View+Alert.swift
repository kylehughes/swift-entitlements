//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

public import SwiftUI

extension View {
    /// Presents a localized alert for an entitlement purchase error.
    ///
    /// Presents when `error` is non-`nil`. Uses `error.errorDescription` (or a localized generic fallback title when
    /// `errorDescription` is `nil`) for the alert title, joins any non-empty `failureReason` and `recoverySuggestion`
    /// with a space into the alert message (omitting the message when both are absent or empty), and resets `error` to
    /// `nil` when dismissed.
    ///
    /// - Parameter error: The binding to the current entitlement purchase error.
    public nonisolated func purchaseErrorAlert(for error: Binding<EntitlementPurchaseError?>) -> some View {
        modifier(PurchaseErrorAlertModifier(error: error))
    }
}

@MainActor
private struct PurchaseErrorAlertModifier: ViewModifier {
    @Binding var error: EntitlementPurchaseError?

    nonisolated init(error: Binding<EntitlementPurchaseError?>) {
        _error = error
    }

    func body(content: Content) -> some View {
        content.alert(
            Text(verbatim: error?.alertTitle ?? ""),
            isPresented: $error.isPresentingPurchaseError,
            presenting: error
        ) { _ in
        } message: { error in
            if let message = error.alertMessage {
                Text(verbatim: message)
            }
        }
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
