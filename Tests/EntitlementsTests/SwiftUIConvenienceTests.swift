//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import EntitlementsUI
import StoreKit
import SwiftUI
import Testing

@MainActor
@Suite("SwiftUI Conveniences")
struct SwiftUIConvenienceTests {
    @Test("Product views can be initialized from entitlement resolvers")
    func productViewsCanBeInitializedFromEntitlementResolvers() {
        let authority = EntitlementAuthority<TestEntitlement>.unlocked(
            with: [.pro],
            configuration: makeConfiguration()
        )
        let resolver = Entitled<TestEntitlement, TestEntitlement>.Resolver(
            entitlementAuthority: authority,
            value: .pro
        )
        let feature = Entitled<TestFeature, TestEntitlement>.Resolver(
            entitlementAuthority: authority,
            value: .sync
        )

        _ = ProductView(for: resolver)
        _ = ProductView(for: feature)
        _ = ProductView(for: TestFeature.sync)
        _ = ProductView(for: TestEntitlement.pro)
    }

    @Test("Product views can use custom icons from entitlement and feature resolvers")
    func productViewsCanUseCustomIconsFromResolvers() {
        let authority = EntitlementAuthority<TestEntitlement>.unlocked(
            with: [.pro],
            configuration: makeConfiguration()
        )
        let entitlement = Entitled<TestEntitlement, TestEntitlement>.Resolver(
            entitlementAuthority: authority,
            value: .pro
        )
        let feature = Entitled<TestFeature, TestEntitlement>.Resolver(
            entitlementAuthority: authority,
            value: .sync
        )

        _ = ProductView(for: entitlement) {
            Text("Icon")
        }
        _ = ProductView(for: entitlement, prefersPromotionalIcon: true) {
            Text("Icon")
        } placeholderIcon: {
            Text("Placeholder")
        }
        _ = ProductView(for: entitlement) { _ in
            Text("Icon")
        } placeholderIcon: {
            Text("Placeholder")
        }
        _ = ProductView(for: feature) {
            Text("Icon")
        }
        _ = ProductView(for: feature, prefersPromotionalIcon: true) {
            Text("Icon")
        } placeholderIcon: {
            Text("Placeholder")
        }
        _ = ProductView(for: feature) { _ in
            Text("Icon")
        } placeholderIcon: {
            Text("Placeholder")
        }
        _ = ProductView(for: TestFeature.sync) {
            Text("Icon")
        }
        _ = ProductView(for: TestFeature.sync, prefersPromotionalIcon: true) {
            Text("Icon")
        } placeholderIcon: {
            Text("Placeholder")
        }
        _ = ProductView(for: TestFeature.sync) { _ in
            Text("Icon")
        } placeholderIcon: {
            Text("Placeholder")
        }
        _ = ProductView(for: TestEntitlement.pro) {
            Text("Icon")
        }
        _ = ProductView(for: TestEntitlement.pro, prefersPromotionalIcon: true) {
            Text("Icon")
        } placeholderIcon: {
            Text("Placeholder")
        }
        _ = ProductView(for: TestEntitlement.pro) { _ in
            Text("Icon")
        } placeholderIcon: {
            Text("Placeholder")
        }
    }

    @Test("Purchase animations can be keyed to entitlement and feature resolvers")
    func purchaseAnimationsCanBeKeyedToResolvers() {
        let authority = EntitlementAuthority<TestEntitlement>.unlocked(
            with: [.pro],
            configuration: makeConfiguration()
        )
        let entitlement = Entitled<TestEntitlement, TestEntitlement>.Resolver(
            entitlementAuthority: authority,
            value: .pro
        )
        let feature = Entitled<TestFeature, TestEntitlement>.Resolver(
            entitlementAuthority: authority,
            value: .sync
        )

        _ = EmptyView().animation(onPurchaseOf: entitlement)
        _ = EmptyView().animation(onPurchaseOf: feature)
    }

    @Test("Purchase error alerts can bind directly to entitlement purchase errors")
    func purchaseErrorAlertsCanBindToEntitlementPurchaseErrors() {
        let error = Binding<EntitlementPurchaseError?> {
            .unknown(CancellationError())
        } set: { _ in
        }

        _ = EmptyView().purchaseErrorAlert(for: error)
    }

    @Test("Purchase error alerts can bind to entitlement purchase results")
    func purchaseErrorAlertsCanBindToEntitlementPurchaseResults() {
        let result = Binding<EntitlementPurchaseResult?> {
            .failure(.unknown(CancellationError()))
        } set: { _ in
        }

        _ = EmptyView().purchaseErrorAlert(for: result)
    }

    @Test("Views can install and manage entitlement authorities")
    func viewsCanInstallAndManageEntitlementAuthorities() {
        let authority = EntitlementAuthority<TestEntitlement>.locked(configuration: makeConfiguration())

        _ = EmptyView().entitlementAuthority(authority)
        _ = EmptyView().entitlementAuthority(authority, startsAutomatically: false)
    }

    @Test("Views can install preview entitlement authorities")
    func viewsCanInstallPreviewEntitlementAuthorities() {
        let authority = EntitlementAuthority<TestEntitlement>.locked(configuration: makeConfiguration())

        _ = EmptyView().previewEntitlementAuthority(authority)
        _ = EmptyView().previewEntitlementAuthority(lockedFor: TestEntitlement.self, configuration: makeConfiguration())
        _ = EmptyView().previewEntitlementAuthority(unlockedWith: [.pro], configuration: makeConfiguration())
    }

    @Test("Wrappers support inferred features and explicit entitlements")
    func wrappersSupportInferredFeaturesAndExplicitEntitlements() {
        _ = WrapperConvenienceView()
    }

    @Test("Purchasing a feature resolver without a loaded product reports its preferred entitlement")
    func purchasingFeatureResolverWithoutLoadedProductReportsPreferredEntitlement() async {
        let authority = EntitlementAuthority<TestEntitlement>.locked(configuration: makeConfiguration())
        let purchase = EnvironmentValues().purchase
        let resolver = Entitled<TestFeature, TestEntitlement>.Resolver(
            entitlementAuthority: authority,
            value: .export
        )

        let result: EntitlementPurchaseResult = await purchase(resolver)

        expectProductUnavailable(result, productName: "Lifetime")
    }

    @Test("Purchasing a feature without a loaded product reports its preferred entitlement")
    func purchasingFeatureWithoutLoadedProductReportsPreferredEntitlement() async {
        let authority = EntitlementAuthority<TestEntitlement>.locked(configuration: makeConfiguration())
        let purchase = EnvironmentValues().purchase

        let result: EntitlementPurchaseResult = await purchase(TestFeature.export, with: authority)

        expectProductUnavailable(result, productName: "Lifetime")
    }

    @Test("Purchasing an entitlement resolver without a loaded product reports its entitlement")
    func purchasingEntitlementResolverWithoutLoadedProductReportsEntitlement() async {
        let authority = EntitlementAuthority<TestEntitlement>.locked(configuration: makeConfiguration())
        let purchase = EnvironmentValues().purchase
        let resolver = Entitled<TestEntitlement, TestEntitlement>.Resolver(
            entitlementAuthority: authority,
            value: .pro
        )

        let result: EntitlementPurchaseResult = await purchase(resolver)

        expectProductUnavailable(result, productName: "Pro")
    }

    @Test("Purchasing a product identifier without a loaded product reports the identifier")
    func purchasingProductIdentifierWithoutLoadedProductReportsIdentifier() async {
        let authority = EntitlementAuthority<TestEntitlement>.locked(configuration: makeConfiguration())
        let purchase = EnvironmentValues().purchase

        let result: EntitlementPurchaseResult = await purchase(TestProductIdentifier.yearly, with: authority)

        expectProductUnavailable(result, productName: "com.example.entitlements.yearly")
    }

    @Test("Purchasing without a loaded product reports an unavailable product")
    func purchasingWithoutLoadedProductReportsUnavailableProduct() async {
        let authority = EntitlementAuthority<TestEntitlement>.locked(configuration: makeConfiguration())
        let purchase = EnvironmentValues().purchase

        let result: EntitlementPurchaseResult = await purchase(TestEntitlement.pro, with: authority)

        expectProductUnavailable(result, productName: "Pro")
    }

    @Test("Throwing feature purchases without a loaded product throw an unavailable product error")
    func throwingFeaturePurchasesWithoutLoadedProductThrowUnavailableProductError() async {
        let authority = EntitlementAuthority<TestEntitlement>.locked(configuration: makeConfiguration())
        let purchase = EnvironmentValues().purchase

        do {
            _ = try await purchase(TestFeature.export, with: authority)
            Issue.record("Purchasing a feature without a loaded product should throw.")
        } catch {
            expectProductUnavailable(error, productName: "Lifetime")
        }
    }

    @Test("Throwing feature resolver purchases without a loaded product throw an unavailable product error")
    func throwingFeatureResolverPurchasesWithoutLoadedProductThrowUnavailableProductError() async {
        let authority = EntitlementAuthority<TestEntitlement>.locked(configuration: makeConfiguration())
        let purchase = EnvironmentValues().purchase
        let resolver = Entitled<TestFeature, TestEntitlement>.Resolver(
            entitlementAuthority: authority,
            value: .export
        )

        do {
            _ = try await purchase(resolver)
            Issue.record("Purchasing a feature resolver without a loaded product should throw.")
        } catch {
            expectProductUnavailable(error, productName: "Lifetime")
        }
    }

    @Test("Throwing entitlement resolver purchases without a loaded product throw an unavailable product error")
    func throwingEntitlementResolverPurchasesWithoutLoadedProductThrowUnavailableProductError() async {
        let authority = EntitlementAuthority<TestEntitlement>.locked(configuration: makeConfiguration())
        let purchase = EnvironmentValues().purchase
        let resolver = Entitled<TestEntitlement, TestEntitlement>.Resolver(
            entitlementAuthority: authority,
            value: .pro
        )

        do {
            _ = try await purchase(resolver)
            Issue.record("Purchasing an entitlement resolver without a loaded product should throw.")
        } catch {
            expectProductUnavailable(error, productName: "Pro")
        }
    }

    @Test("Throwing purchases without a loaded product throw an unavailable product error")
    func throwingPurchasesWithoutLoadedProductThrowUnavailableProductError() async {
        let authority = EntitlementAuthority<TestEntitlement>.locked(configuration: makeConfiguration())
        let purchase = EnvironmentValues().purchase

        do {
            _ = try await purchase(TestProductIdentifier.yearly, with: authority)
            Issue.record("Purchasing without a loaded product should throw.")
        } catch {
            expectProductUnavailable(error, productName: "com.example.entitlements.yearly")
        }
    }

    private func expectProductUnavailable(_ result: EntitlementPurchaseResult, productName: String) {
        switch result {
        case let .failure(error):
            expectProductUnavailable(error, productName: productName)
        case .success:
            Issue.record("Purchasing without a loaded product should fail.")
        }
    }

    private func expectProductUnavailable(_ error: EntitlementPurchaseError, productName: String) {
        #expect(error.errorDescription == "Product Unavailable")
        #expect(error.failureReason == "No product is loaded for \(productName).")
    }
}

private struct WrapperConvenienceView: View {
    @EntitledFeature(.inferredFeature)
    private var feature

    @Entitled<TestEntitlement, TestEntitlement>(.pro)
    private var entitlement

    var body: some View {
        EmptyView()
            .animation(onPurchaseOf: entitlement)
            .animation(onPurchaseOf: feature)
    }
}
