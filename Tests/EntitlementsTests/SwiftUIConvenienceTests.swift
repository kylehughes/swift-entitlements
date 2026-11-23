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
    @Test("Product views can be initialized from entitlements, features, and resolvers")
    func productViewsCanBeInitializedFromEntitlementResolvers() {
        let resolver = makeResolver(for: TestEntitlement.pro, unlockedWith: [.pro])
        let feature = makeResolver(for: TestFeature.sync, unlockedWith: [.pro])

        _ = ProductView(for: resolver)
        _ = ProductView(for: feature)
        _ = ProductView(for: TestFeature.sync)
        _ = ProductView(for: TestEntitlement.pro)
    }

    @Test("Product views can use custom icons from entitlements, features, and resolvers")
    func productViewsCanUseCustomIconsFromResolvers() {
        let entitlement = makeResolver(for: TestEntitlement.pro, unlockedWith: [.pro])
        let feature = makeResolver(for: TestFeature.sync, unlockedWith: [.pro])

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
        let entitlement = makeResolver(for: TestEntitlement.pro, unlockedWith: [.pro])
        let feature = makeResolver(for: TestFeature.sync, unlockedWith: [.pro])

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
        let authority = makeAuthority()

        _ = EmptyView().entitlementAuthority(authority)
    }

    #if DEBUG
    @Test("Views can install preview entitlement authorities")
    func viewsCanInstallPreviewEntitlementAuthorities() {
        let authority = EntitlementAuthority<TestEntitlement>.locked(configuration: makeConfiguration())

        _ = EmptyView().previewEntitlementAuthority(authority)
        _ = EmptyView().previewEntitlementAuthority(lockedFor: TestEntitlement.self, configuration: makeConfiguration())
        _ = EmptyView().previewEntitlementAuthority(unlockedWith: [.pro], configuration: makeConfiguration())
    }
    #endif

    @Test("Wrappers support inferred features and explicit entitlements")
    func wrappersSupportInferredFeaturesAndExplicitEntitlements() {
        _ = WrapperConvenienceView()
    }

    @Test("Entitled and EntitledFeature resolve environment authority state across replacements")
    func wrappersResolveEnvironmentAuthorityStateAcrossReplacements() throws {
        let locked = makeAuthority(holding: [])
        let pro = makeAuthority(holding: [.pro])
        let lifetime = makeAuthority(holding: [.lifetime])
        var snapshots: [WrapperResolutionSnapshot] = []

        func makeContent(for authority: EntitlementAuthority<TestEntitlement>) -> some View {
            WrapperResolutionProbe { snapshots.append($0) }
                .environment(authority)
        }

        let renderer = ImageRenderer(content: makeContent(for: locked))
        _ = try #require(renderer.cgImage)
        let lockedSnapshot = try #require(snapshots.last)
        #expect(lockedSnapshot.proValue == .pro)
        #expect(!lockedSnapshot.proIsEntitled)
        #expect(lockedSnapshot.proIsNotEntitled)
        #expect(lockedSnapshot.syncValue == .sync)
        #expect(!lockedSnapshot.syncStoreEntitled)
        #expect(lockedSnapshot.syncStoreNotEntitled)
        #expect(lockedSnapshot.syncAlternativeEntitled)
        #expect(lockedSnapshot.exportValue == .export)
        #expect(!lockedSnapshot.exportStoreEntitled)
        #expect(lockedSnapshot.exportAlternativeEntitled)
        #expect(lockedSnapshot.archiveValue == .archive)
        #expect(!lockedSnapshot.archiveIsEntitled)
        #expect(lockedSnapshot.archiveIsNotEntitled)

        renderer.content = makeContent(for: pro)
        _ = try #require(renderer.cgImage)
        let proSnapshot = try #require(snapshots.last)
        #expect(proSnapshot.proIsEntitled)
        #expect(!proSnapshot.proIsNotEntitled)
        #expect(proSnapshot.syncStoreEntitled)
        #expect(!proSnapshot.syncStoreNotEntitled)
        #expect(proSnapshot.syncAlternativeEntitled)
        #expect(proSnapshot.exportStoreEntitled)
        #expect(proSnapshot.exportAlternativeEntitled)
        #expect(!proSnapshot.archiveIsEntitled)
        #expect(proSnapshot.archiveIsNotEntitled)

        renderer.content = makeContent(for: lifetime)
        _ = try #require(renderer.cgImage)
        let lifetimeSnapshot = try #require(snapshots.last)
        #expect(!lifetimeSnapshot.proIsEntitled)
        #expect(lifetimeSnapshot.proIsNotEntitled)
        #expect(!lifetimeSnapshot.syncStoreEntitled)
        #expect(lifetimeSnapshot.syncStoreNotEntitled)
        #expect(lifetimeSnapshot.syncAlternativeEntitled)
        #expect(lifetimeSnapshot.exportStoreEntitled)
        #expect(lifetimeSnapshot.exportAlternativeEntitled)
        #expect(lifetimeSnapshot.archiveIsEntitled)
        #expect(!lifetimeSnapshot.archiveIsNotEntitled)
    }

    @Test("Purchasing a feature resolver without a loaded product reports its preferred entitlement")
    func purchasingFeatureResolverWithoutLoadedProductReportsPreferredEntitlement() async {
        let purchase = EnvironmentValues().purchase
        let resolver = makeResolver(for: TestFeature.export)

        let result: EntitlementPurchaseResult = await purchase(resolver)

        expectProductUnavailable(result, productName: "Lifetime")
    }

    @Test("Purchasing a feature without a loaded product reports its preferred entitlement")
    func purchasingFeatureWithoutLoadedProductReportsPreferredEntitlement() async {
        let authority = makeAuthority()
        let purchase = EnvironmentValues().purchase

        let result: EntitlementPurchaseResult = await purchase(TestFeature.export, with: authority)

        expectProductUnavailable(result, productName: "Lifetime")
    }

    @Test("Purchasing an entitlement resolver without a loaded product reports its entitlement")
    func purchasingEntitlementResolverWithoutLoadedProductReportsEntitlement() async {
        let purchase = EnvironmentValues().purchase
        let resolver = makeResolver(for: TestEntitlement.pro)

        let result: EntitlementPurchaseResult = await purchase(resolver)

        expectProductUnavailable(result, productName: "Pro")
    }

    @Test("Purchasing a product identifier without a loaded product reports the identifier")
    func purchasingProductIdentifierWithoutLoadedProductReportsIdentifier() async {
        let authority = makeAuthority()
        let purchase = EnvironmentValues().purchase

        let result: EntitlementPurchaseResult = await purchase(TestProductIdentifier.yearly, with: authority)

        expectProductUnavailable(result, productName: "com.example.entitlements.yearly")
    }

    @Test("Purchasing without a loaded product reports an unavailable product")
    func purchasingWithoutLoadedProductReportsUnavailableProduct() async {
        let authority = makeAuthority()
        let purchase = EnvironmentValues().purchase

        let result: EntitlementPurchaseResult = await purchase(TestEntitlement.pro, with: authority)

        expectProductUnavailable(result, productName: "Pro")
    }

    @Test("Throwing feature purchases without a loaded product throw an unavailable product error")
    func throwingFeaturePurchasesWithoutLoadedProductThrowUnavailableProductError() async {
        let authority = makeAuthority()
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
        let purchase = EnvironmentValues().purchase
        let resolver = makeResolver(for: TestFeature.export)

        do {
            _ = try await purchase(resolver)
            Issue.record("Purchasing a feature resolver without a loaded product should throw.")
        } catch {
            expectProductUnavailable(error, productName: "Lifetime")
        }
    }

    @Test("Throwing entitlement resolver purchases without a loaded product throw an unavailable product error")
    func throwingEntitlementResolverPurchasesWithoutLoadedProductThrowUnavailableProductError() async {
        let purchase = EnvironmentValues().purchase
        let resolver = makeResolver(for: TestEntitlement.pro)

        do {
            _ = try await purchase(resolver)
            Issue.record("Purchasing an entitlement resolver without a loaded product should throw.")
        } catch {
            expectProductUnavailable(error, productName: "Pro")
        }
    }

    @Test("Throwing entitlement purchases without a loaded product throw an unavailable product error")
    func throwingEntitlementPurchasesWithoutLoadedProductThrowUnavailableProductError() async {
        let authority = makeAuthority()
        let purchase = EnvironmentValues().purchase

        do {
            _ = try await purchase(TestEntitlement.pro, with: authority)
            Issue.record("Purchasing an entitlement without a loaded product should throw.")
        } catch {
            expectProductUnavailable(error, productName: "Pro")
        }
    }

    @Test("Throwing purchases without a loaded product throw an unavailable product error")
    func throwingPurchasesWithoutLoadedProductThrowUnavailableProductError() async {
        let authority = makeAuthority()
        let purchase = EnvironmentValues().purchase

        do {
            _ = try await purchase(TestProductIdentifier.yearly, with: authority)
            Issue.record("Purchasing without a loaded product should throw.")
        } catch {
            expectProductUnavailable(error, productName: "com.example.entitlements.yearly")
        }
    }

    #if !os(macOS) && !os(tvOS) && !os(watchOS)
    @Test("Views can present subscription management sheets for typed subscription group identifiers")
    func viewsCanPresentSubscriptionManagementSheetsForTypedSubscriptionGroupIdentifiers() {
        enum SubscriptionGroupID: String {
            case pro = "com.example.entitlements.pro"
        }

        var isPresented = false
        let binding = Binding(
            get: { isPresented },
            set: { isPresented = $0 }
        )

        _ = EmptyView().manageSubscriptionsSheet(
            isPresented: binding,
            subscriptionGroupID: SubscriptionGroupID.pro
        )
    }
    #endif

    private func expectProductUnavailable(_ result: EntitlementPurchaseResult, productName: String) {
        switch result {
        case let .failure(error):
            expectProductUnavailable(error, productName: productName)
        case .success:
            Issue.record("Purchasing without a loaded product should fail.")
        }
    }

    private func expectProductUnavailable(_ error: EntitlementPurchaseError, productName: String) {
        guard case let .productUnavailable(productName: actualProductName) = error else {
            Issue.record("Expected a product-unavailable error.")
            return
        }

        #expect(actualProductName == productName)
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

private struct WrapperResolutionSnapshot {
    let proValue: TestEntitlement
    let proIsEntitled: Bool
    let proIsNotEntitled: Bool
    let syncValue: TestFeature
    let syncStoreEntitled: Bool
    let syncStoreNotEntitled: Bool
    let syncAlternativeEntitled: Bool
    let exportValue: TestFeature
    let exportStoreEntitled: Bool
    let exportAlternativeEntitled: Bool
    let archiveValue: StoreOnlyFeature
    let archiveIsEntitled: Bool
    let archiveIsNotEntitled: Bool
}

@MainActor
private struct WrapperResolutionProbe: View {
    let onRead: @MainActor (WrapperResolutionSnapshot) -> Void

    @Entitled(entitlement: TestEntitlement.pro)
    private var proEntitlement

    @Entitled(feature: TestFeature.sync)
    private var syncFeature

    @EntitledFeature(TestFeature.export)
    private var exportFeature

    @EntitledFeature(feature: StoreOnlyFeature.archive)
    private var archiveFeature

    var body: some View {
        let _ = onRead(
            WrapperResolutionSnapshot(
                proValue: proEntitlement.value,
                proIsEntitled: proEntitlement.isEntitled(),
                proIsNotEntitled: proEntitlement.isNotEntitled(),
                syncValue: syncFeature.value,
                syncStoreEntitled: syncFeature.isEntitled(given: false),
                syncStoreNotEntitled: syncFeature.isNotEntitled(given: false),
                syncAlternativeEntitled: syncFeature.isEntitled(given: true),
                exportValue: exportFeature.value,
                exportStoreEntitled: exportFeature.isEntitled(given: false),
                exportAlternativeEntitled: exportFeature.isEntitled(given: true),
                archiveValue: archiveFeature.value,
                archiveIsEntitled: archiveFeature.isEntitled(),
                archiveIsNotEntitled: archiveFeature.isNotEntitled()
            )
        )
        Color.black.frame(width: 1, height: 1)
    }
}
