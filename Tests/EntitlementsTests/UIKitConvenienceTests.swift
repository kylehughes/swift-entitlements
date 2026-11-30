//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(iOS) || os(tvOS) || os(visionOS)

import Entitlements
import EntitlementsUI
import Foundation
import StoreKit
import Testing
import UIKit

@MainActor
@Suite("UIKit Conveniences")
struct UIKitConvenienceTests {
    @Test("UIViewController purchases without loaded products throw productUnavailable across all overloads")
    func viewControllerPurchasesWithoutLoadedProductsThrowUnavailableProductIDs() async {
        let authority = makeAuthority()
        let viewController = UIViewController()
        let options: Set<Product.PurchaseOption> = [.appAccountToken(UUID())]

        await expectThrowsProductUnavailable(productID: TestProductIdentifier.lifetime.id) {
            try await authority.purchase(TestFeature.export, confirmIn: viewController)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.lifetime.id) {
            try await authority.purchase(TestFeature.export, confirmIn: viewController, options: options)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.yearly.id) {
            try await authority.purchase(TestEntitlement.pro, confirmIn: viewController)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.yearly.id) {
            try await authority.purchase(TestEntitlement.pro, confirmIn: viewController, options: options)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.yearly.id) {
            try await authority.purchase(TestProductIdentifier.yearly, confirmIn: viewController)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.yearly.id) {
            try await authority.purchase(TestProductIdentifier.yearly, confirmIn: viewController, options: options)
        }
    }

    @Test("UIScene purchase overloads and typed subscription management compile")
    func scenePurchaseOverloadsAndSubscriptionManagementCompile() {
        // UIScene cannot be instantiated in a hostless unit test bundle. Live scene execution lives in StoreKitHost.
        let verifySceneOverloads: @MainActor (
            EntitlementAuthority<TestEntitlement>,
            UIWindowScene,
            Set<Product.PurchaseOption>
        ) async throws -> Void = { authority, scene, options in
            try await authority.purchase(TestFeature.export, confirmIn: scene)
            try await authority.purchase(TestFeature.export, confirmIn: scene, options: options)
            try await authority.purchase(TestEntitlement.pro, confirmIn: scene)
            try await authority.purchase(TestEntitlement.pro, confirmIn: scene, options: options)
            try await authority.purchase(TestProductIdentifier.yearly, confirmIn: scene)
            try await authority.purchase(TestProductIdentifier.yearly, confirmIn: scene, options: options)

            #if os(iOS) || os(visionOS)
            try await AppStore.showManageSubscriptions(
                in: scene,
                subscriptionGroupID: TestSubscriptionGroupIdentifier.pro
            )
            #endif
        }

        _ = verifySceneOverloads
    }

    @Test("Alert factory formats product-unavailable errors with localized title, generic message, and OK action")
    func alertFactoryFormatsProductUnavailableErrors() {
        let alert = UIAlertController.purchaseError(.productUnavailable(productID: TestProductIdentifier.yearly.id))

        #expect(alert.preferredStyle == .alert)
        #expect(alert.title == "Product Unavailable")
        #expect(alert.message == "This purchase isn't available right now. Try again in a moment.")
        #expect(alert.actions.count == 1)
        #expect(alert.actions.first?.title == "OK")
        #expect(alert.actions.first?.style == .default)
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
            let alert = UIAlertController.purchaseError(error)
            let expectedTitle = error.errorDescription ?? "Something Went Wrong"
            let expectedMessageComponents = [error.failureReason, error.recoverySuggestion]
                .compactMap { component -> String? in
                    guard let component, !component.isEmpty else {
                        return nil
                    }
                    return component
                }
            let expectedMessage = expectedMessageComponents.isEmpty
                ? nil
                : expectedMessageComponents.joined(separator: " ")

            #expect(alert.preferredStyle == .alert)
            #expect(alert.title == expectedTitle)
            #expect(alert.message == expectedMessage)
            #expect(alert.actions.count == 1)
            #expect(alert.actions.first?.title == "OK")
            #expect(alert.actions.first?.style == .default)
        }
    }

    @Test("Alert factory formats unknown purchase errors with the localized fallback title and no message")
    func alertFactoryFormatsUnknownErrors() {
        let alert = UIAlertController.purchaseError(.unknown(CancellationError()))

        #expect(alert.preferredStyle == .alert)
        #expect(alert.title == "Something Went Wrong")
        #expect(alert.message == nil)
        #expect(alert.actions.count == 1)
        #expect(alert.actions.first?.title == "OK")
        #expect(alert.actions.first?.style == .default)
    }

    #if os(iOS) || os(visionOS)
    @Test("Offer-code redemption sheet helper compiles for UIViewController on OS 27+ and is discardable")
    func offerCodeRedeemSheetHelperCompilesForViewController() {
        if #available(iOS 27.0, macCatalyst 27.0, visionOS 27.0, *) {
            let verifyOfferCode: @MainActor (
                EntitlementAuthority<TestEntitlement>,
                UIViewController,
                Set<RedeemOption>
            ) async throws -> VerificationResult<Transaction> = { authority, viewController, options in
                try await authority.presentOfferCodeRedeemSheet(from: viewController)
                return try await authority.presentOfferCodeRedeemSheet(from: viewController, options: options)
            }
            _ = verifyOfferCode
        }
    }
    #endif
}

#endif
