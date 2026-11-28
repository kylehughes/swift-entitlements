//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(iOS) && !targetEnvironment(macCatalyst)

import Entitlements
import EntitlementsUI
import Foundation
import StoreKit
import Testing
import UIKit

@MainActor
@Suite("UIKit Conveniences")
struct UIKitConvenienceTests {
    @Test("UIViewController purchases without loaded products report unavailable product names across all overloads")
    func viewControllerPurchasesWithoutLoadedProductsReportUnavailableProductNames() async {
        let authority = makeAuthority()
        let viewController = UIViewController()
        let options: Set<Product.PurchaseOption> = [.appAccountToken(UUID())]

        let featureResult: EntitlementPurchaseResult = await authority.purchase(
            TestFeature.export,
            confirmIn: viewController
        )
        expectProductUnavailable(featureResult, productName: "Lifetime")

        let featureResultWithOptions: EntitlementPurchaseResult = await authority.purchase(
            TestFeature.export,
            confirmIn: viewController,
            options: options
        )
        expectProductUnavailable(featureResultWithOptions, productName: "Lifetime")

        await expectThrowsProductUnavailable(productName: "Lifetime") {
            try await authority.purchase(
                TestFeature.export,
                confirmIn: viewController
            )
        }

        await expectThrowsProductUnavailable(productName: "Lifetime") {
            try await authority.purchase(
                TestFeature.export,
                confirmIn: viewController,
                options: options
            )
        }

        let entitlementResult: EntitlementPurchaseResult = await authority.purchase(
            TestEntitlement.pro,
            confirmIn: viewController
        )
        expectProductUnavailable(entitlementResult, productName: "Pro")

        let entitlementResultWithOptions: EntitlementPurchaseResult = await authority.purchase(
            TestEntitlement.pro,
            confirmIn: viewController,
            options: options
        )
        expectProductUnavailable(entitlementResultWithOptions, productName: "Pro")

        await expectThrowsProductUnavailable(productName: "Pro") {
            try await authority.purchase(
                TestEntitlement.pro,
                confirmIn: viewController
            )
        }

        await expectThrowsProductUnavailable(productName: "Pro") {
            try await authority.purchase(
                TestEntitlement.pro,
                confirmIn: viewController,
                options: options
            )
        }

        let productResult: EntitlementPurchaseResult = await authority.purchase(
            TestProductIdentifier.yearly,
            confirmIn: viewController
        )
        expectProductUnavailable(productResult, productName: "com.example.entitlements.yearly")

        let productResultWithOptions: EntitlementPurchaseResult = await authority.purchase(
            TestProductIdentifier.yearly,
            confirmIn: viewController,
            options: options
        )
        expectProductUnavailable(productResultWithOptions, productName: "com.example.entitlements.yearly")

        await expectThrowsProductUnavailable(productName: "com.example.entitlements.yearly") {
            try await authority.purchase(
                TestProductIdentifier.yearly,
                confirmIn: viewController
            )
        }

        await expectThrowsProductUnavailable(productName: "com.example.entitlements.yearly") {
            try await authority.purchase(
                TestProductIdentifier.yearly,
                confirmIn: viewController,
                options: options
            )
        }
    }

    @Test("UIScene purchase overloads and typed subscription management compile with explicit disambiguation")
    func scenePurchaseOverloadsAndSubscriptionManagementCompile() {
        enum SubscriptionGroupID: String {
            case pro = "com.example.entitlements.pro"
        }

        // UIScene cannot be instantiated in a hostless unit test bundle. Live scene execution lives in StoreKitHost.
        let verifySceneOverloads: @MainActor (
            EntitlementAuthority<TestEntitlement>,
            UIWindowScene,
            Set<Product.PurchaseOption>
        ) async throws -> Void = { authority, scene, options in
            let _: Product.PurchaseResult = try await authority.purchase(TestFeature.export, confirmIn: scene)
            let _: Product.PurchaseResult = try await authority.purchase(
                TestFeature.export,
                confirmIn: scene,
                options: options
            )
            let _: EntitlementPurchaseResult = await authority.purchase(TestFeature.export, confirmIn: scene)
            let _: EntitlementPurchaseResult = await authority.purchase(
                TestFeature.export,
                confirmIn: scene,
                options: options
            )

            let _: Product.PurchaseResult = try await authority.purchase(TestEntitlement.pro, confirmIn: scene)
            let _: Product.PurchaseResult = try await authority.purchase(
                TestEntitlement.pro,
                confirmIn: scene,
                options: options
            )
            let _: EntitlementPurchaseResult = await authority.purchase(TestEntitlement.pro, confirmIn: scene)
            let _: EntitlementPurchaseResult = await authority.purchase(
                TestEntitlement.pro,
                confirmIn: scene,
                options: options
            )

            let _: Product.PurchaseResult = try await authority.purchase(
                TestProductIdentifier.yearly,
                confirmIn: scene
            )
            let _: Product.PurchaseResult = try await authority.purchase(
                TestProductIdentifier.yearly,
                confirmIn: scene,
                options: options
            )
            let _: EntitlementPurchaseResult = await authority.purchase(
                TestProductIdentifier.yearly,
                confirmIn: scene
            )
            let _: EntitlementPurchaseResult = await authority.purchase(
                TestProductIdentifier.yearly,
                confirmIn: scene,
                options: options
            )

            try await AppStore.showManageSubscriptions(in: scene, subscriptionGroupID: SubscriptionGroupID.pro)
        }

        _ = verifySceneOverloads
    }

    @Test("Alert factory formats product-unavailable errors with localized title, message, and OK action")
    func alertFactoryFormatsProductUnavailableErrors() {
        let alert = UIAlertController.purchaseError(.productUnavailable(productName: "Pro"))

        #expect(alert.preferredStyle == .alert)
        #expect(alert.title == "Product Unavailable")
        #expect(alert.message == "Pro is not available for purchase right now. Try again in a moment.")
        #expect(alert.actions.count == 1)
        #expect(alert.actions.first?.title == "OK")
        #expect(alert.actions.first?.style == .default)
    }

    @Test("Alert factory formats StoreKit purchase and general errors using LocalizedError fields")
    func alertFactoryFormatsStoreKitErrors() {
        let errors: [EntitlementPurchaseError] = [
            .storeKit(.purchase(.productUnavailable)),
            .storeKit(.purchase(.purchaseNotAllowed)),
            .storeKit(.store(.unknown)),
            .storeKit(.store(.networkError(URLError(.notConnectedToInternet)))),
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

    @Test("Alert factory for purchase results hides successes and builds alerts for failures")
    func alertFactoryForPurchaseResultsHidesSuccessesAndBuildsFailures() throws {
        #expect(UIAlertController.purchaseError(for: .success(.pending)) == nil)
        #expect(UIAlertController.purchaseError(for: .success(.userCancelled)) == nil)

        let alert = try #require(
            UIAlertController.purchaseError(for: .failure(.productUnavailable(productName: "Lifetime")))
        )
        #expect(alert.preferredStyle == .alert)
        #expect(alert.title == "Product Unavailable")
        #expect(alert.message == "Lifetime is not available for purchase right now. Try again in a moment.")
        #expect(alert.actions.count == 1)
        #expect(alert.actions.first?.title == "OK")
    }

    @Test("View controller presentation helper returns nil for non-error purchase results")
    func viewControllerPresentationHelperReturnsNilForNonErrorResults() {
        let viewController = UIViewController()

        #expect(viewController.presentPurchaseError(for: .success(.pending), animated: false) == nil)
        #expect(viewController.presentPurchaseError(for: .success(.userCancelled), animated: false) == nil)
    }

    @Test("Offer-code redemption sheet helper compiles for UIViewController on iOS 27+")
    func offerCodeRedeemSheetHelperCompilesForViewController() {
        if #available(iOS 27.0, *) {
            let verifyOfferCode: @MainActor (
                EntitlementAuthority<TestEntitlement>,
                UIViewController,
                Set<RedeemOption>
            ) async throws -> VerificationResult<Transaction> = { authority, viewController, options in
                _ = try await authority.presentOfferCodeRedeemSheet(from: viewController)
                return try await authority.presentOfferCodeRedeemSheet(from: viewController, options: options)
            }
            _ = verifyOfferCode
        }
    }
}

#endif
