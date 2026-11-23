//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import SwiftUI

extension View {
    /// Presents an alert for an entitlement purchase error.
    ///
    /// Dismissing the alert resets the binding to `nil`.
    ///
    /// - Parameter error: The binding to the current entitlement purchase error.
    public func purchaseErrorAlert(for error: Binding<EntitlementPurchaseError?>) -> some View {
        alert(
            isPresented: error.isPresentingPurchaseError,
            error: error.wrappedValue
        ) {}
    }

    /// Presents an alert for a failed entitlement purchase result.
    ///
    /// Dismissing the alert resets the binding to `nil`.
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
