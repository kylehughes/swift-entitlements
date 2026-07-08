//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import SwiftUI

extension View {
    /// Presents an alert for an entitlement purchase error.
    ///
    /// The binding is reset to `nil` when the alert is dismissed.
    ///
    /// - Parameter error: The binding to the current entitlement purchase error.
    public func purchaseErrorAlert(for error: Binding<EntitlementPurchaseError?>) -> some View {
        alert(
            isPresented: Binding {
                error.wrappedValue != nil
            } set: {
                guard !$0 else {
                    return
                }
                error.wrappedValue = nil
            },
            error: error.wrappedValue
        ) {}
    }

    /// Presents an alert for a failed entitlement purchase result.
    ///
    /// The binding is reset to `nil` when the alert is dismissed.
    ///
    /// - Parameter result: The binding to the most recent entitlement purchase result.
    public func purchaseErrorAlert(for result: Binding<EntitlementPurchaseResult?>) -> some View {
        purchaseErrorAlert(
            for: Binding {
                result.wrappedValue?.error
            } set: { newValue in
                guard newValue == nil else {
                    return
                }
                result.wrappedValue = nil
            }
        )
    }
}
