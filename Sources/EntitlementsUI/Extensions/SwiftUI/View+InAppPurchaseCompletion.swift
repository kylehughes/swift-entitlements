//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import StoreKit
import SwiftUI

extension View {
    /// Processes completed purchases from descendant StoreKit merchandising views through an entitlement authority.
    ///
    /// Wraps StoreKit's `onInAppPurchaseCompletion(perform:)` for descendant `ProductView`, `StoreView`, and
    /// `SubscriptionStoreView` instances. Successful `Product.PurchaseResult` values are forwarded to
    /// `entitlementAuthority.process(_:)` immediately so entitlement state, provenance, and the app-owned cache update
    /// without waiting for `Transaction.updates`. `StoreKitError.userCancelled` normalizes to
    /// `.success(.userCancelled)`, and other thrown errors map to `EntitlementPurchaseError`.
    ///
    /// Because installing `onInAppPurchaseCompletion(perform:)` suppresses StoreKit's built-in failure alert, this
    /// modifier presents `.purchaseErrorAlert(for:)` automatically when `presentsErrorAlert` is `true`. Pass
    /// `presentsErrorAlert: false` to handle failure presentation in `onCompletion` instead. Place this modifier on a
    /// container that remains mounted when entitlements change so completion handling and error alerts stay active.
    ///
    /// - Parameter entitlementAuthority: The `EntitlementAuthority` that processes completed purchases.
    /// - Parameter presentsErrorAlert: Whether to present a localized alert on purchase failures. Defaults to `true`.
    /// - Parameter onCompletion: An optional `@MainActor` closure called after processing completes with the purchased
    ///   product and mapped `EntitlementPurchaseResult`. Defaults to `nil`.
    public func onInAppPurchaseCompletion<Entitlement>(
        with entitlementAuthority: EntitlementAuthority<Entitlement>,
        presentsErrorAlert: Bool = true,
        onCompletion: (@MainActor (Product, EntitlementPurchaseResult) -> Void)? = nil
    ) -> some View where Entitlement: StoreEntitlement {
        modifier(
            InAppPurchaseCompletionModifier(
                entitlementAuthority: entitlementAuthority,
                presentsErrorAlert: presentsErrorAlert,
                onCompletion: onCompletion
            )
        )
    }

    /// Processes completed purchases from descendant StoreKit merchandising views through the environment's entitlement
    /// authority.
    ///
    /// Reads `EntitlementAuthority<Entitlement>` from the SwiftUI environment and forwards to
    /// `onInAppPurchaseCompletion(with:presentsErrorAlert:onCompletion:)`. Install a matching authority with
    /// `.entitlementAuthority(_:)` or `.environment(_:)` in an ancestor view.
    ///
    /// - Parameter entitlementType: The `StoreEntitlement` type identifying the environment's authority.
    /// - Parameter presentsErrorAlert: Whether to present a localized alert on purchase failures. Defaults to `true`.
    /// - Parameter onCompletion: An optional `@MainActor` closure called after processing completes with the purchased
    ///   product and mapped `EntitlementPurchaseResult`. Defaults to `nil`.
    public func onInAppPurchaseCompletion<Entitlement>(
        for entitlementType: Entitlement.Type,
        presentsErrorAlert: Bool = true,
        onCompletion: (@MainActor (Product, EntitlementPurchaseResult) -> Void)? = nil
    ) -> some View where Entitlement: StoreEntitlement {
        modifier(
            EnvironmentInAppPurchaseCompletionModifier<Entitlement>(
                presentsErrorAlert: presentsErrorAlert,
                onCompletion: onCompletion
            )
        )
    }
}

@MainActor
private struct EnvironmentInAppPurchaseCompletionModifier<Entitlement>: ViewModifier
where Entitlement: StoreEntitlement {
    let presentsErrorAlert: Bool
    let onCompletion: (@MainActor (Product, EntitlementPurchaseResult) -> Void)?

    @Environment(EntitlementAuthority<Entitlement>.self)
    private var entitlementAuthority

    func body(content: Content) -> some View {
        content.onInAppPurchaseCompletion(
            with: entitlementAuthority,
            presentsErrorAlert: presentsErrorAlert,
            onCompletion: onCompletion
        )
    }
}

@MainActor
private struct InAppPurchaseCompletionModifier<Entitlement>: ViewModifier
where Entitlement: StoreEntitlement {
    let entitlementAuthority: EntitlementAuthority<Entitlement>
    let presentsErrorAlert: Bool
    let onCompletion: (@MainActor (Product, EntitlementPurchaseResult) -> Void)?

    @State
    private var purchaseError: EntitlementPurchaseError?

    func body(content: Content) -> some View {
        content
            .onInAppPurchaseCompletion { product, result in
                let outcome = await EntitlementPurchase.process(result) { purchaseResult in
                    await entitlementAuthority.process(purchaseResult)
                }
                if presentsErrorAlert, let error = outcome.error {
                    purchaseError = error
                }
                onCompletion?(product, outcome)
            }
            .purchaseErrorAlert(for: $purchaseError)
    }
}
