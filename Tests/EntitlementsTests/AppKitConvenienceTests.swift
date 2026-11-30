//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(macOS)

import AppKit
import Entitlements
import EntitlementsUI
import Foundation
import StoreKit
import Testing

@MainActor
@Suite("AppKit Conveniences")
struct AppKitConvenienceTests {
    @Test("NSWindow purchases without loaded products throw productUnavailable across all overloads")
    func windowPurchasesWithoutLoadedProductsThrowUnavailableProductIDs() async {
        let authority = makeAuthority()
        let window = NSWindow()
        let options: Set<Product.PurchaseOption> = [.appAccountToken(UUID())]

        await expectThrowsProductUnavailable(productID: TestProductIdentifier.lifetime.id) {
            try await authority.purchase(TestFeature.export, confirmIn: window)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.lifetime.id) {
            try await authority.purchase(TestFeature.export, confirmIn: window, options: options)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.yearly.id) {
            try await authority.purchase(TestEntitlement.pro, confirmIn: window)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.yearly.id) {
            try await authority.purchase(TestEntitlement.pro, confirmIn: window, options: options)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.yearly.id) {
            try await authority.purchase(TestProductIdentifier.yearly, confirmIn: window)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.yearly.id) {
            try await authority.purchase(TestProductIdentifier.yearly, confirmIn: window, options: options)
        }
    }

    @Test("Alert factory formats product-unavailable errors with AppKit's default dismiss button")
    func alertFactoryFormatsProductUnavailableErrors() {
        let alert = NSAlert.purchaseError(.productUnavailable(productID: TestProductIdentifier.yearly.id))

        #expect(alert.alertStyle == .warning)
        #expect(alert.messageText == "Product Unavailable")
        #expect(alert.informativeText == "This purchase isn't available right now. Try again in a moment.")
        #expect(alert.buttons.count == 1)
        #expect(alert.buttons.first?.title == "OK")
    }

    @Test("Alert factory formats StoreKit purchase and general errors using LocalizedError fields")
    func alertFactoryFormatsStoreKitErrors() {
        let errors: [EntitlementPurchaseError] = [
            .purchase(.productUnavailable),
            .purchase(.purchaseNotAllowed),
            .storeKit(.unknown),
            .storeKit(.networkError(URLError(.notConnectedToInternet))),
        ]

        for error in errors {
            let alert = NSAlert.purchaseError(error)
            let expectedTitle = error.errorDescription ?? "Something Went Wrong"
            let expectedMessageComponents = [error.failureReason, error.recoverySuggestion]
                .compactMap { component -> String? in
                    guard let component, !component.isEmpty else {
                        return nil
                    }
                    return component
                }
            let expectedMessage = expectedMessageComponents.isEmpty
                ? ""
                : expectedMessageComponents.joined(separator: " ")

            #expect(alert.alertStyle == .warning)
            #expect(alert.messageText == expectedTitle)
            #expect(alert.informativeText == expectedMessage)
            #expect(alert.buttons.count == 1)
            #expect(alert.buttons.first?.title == "OK")
        }
    }

    @Test("Alert factory formats unknown purchase errors with the localized fallback title and empty informative text")
    func alertFactoryFormatsUnknownErrors() {
        let alert = NSAlert.purchaseError(.unknown(CancellationError()))

        #expect(alert.alertStyle == .warning)
        #expect(alert.messageText == "Something Went Wrong")
        #expect(alert.informativeText.isEmpty)
        #expect(alert.buttons.count == 1)
        #expect(alert.buttons.first?.title == "OK")
    }

    @Test("Typed NSViewController refund request helper compiles with expected signature")
    func viewControllerRefundRequestHelperCompiles() {
        let verifyRefundRequest: @MainActor (
            NSViewController
        ) async throws -> Transaction.RefundRequestStatus? = { viewController in
            try await Transaction.beginRefundRequest(for: TestProductIdentifier.yearly, in: viewController)
        }

        _ = verifyRefundRequest
    }

    @Test("Offer-code redemption sheet helper compiles for NSWindow on macOS 27+ and is discardable")
    func offerCodeRedeemSheetHelperCompilesForWindow() {
        if #available(macOS 27.0, *) {
            let verifyOfferCode: @MainActor (
                EntitlementAuthority<TestEntitlement>,
                NSWindow,
                Set<RedeemOption>
            ) async throws -> VerificationResult<Transaction> = { authority, window, options in
                try await authority.presentOfferCodeRedeemSheet(from: window)
                return try await authority.presentOfferCodeRedeemSheet(from: window, options: options)
            }
            _ = verifyOfferCode
        }
    }
}

#endif
