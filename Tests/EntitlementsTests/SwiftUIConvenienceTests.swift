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
    @Test("Product views can be initialized from entitlements, features, product identifiers, and resolvers")
    func productViewsCanBeInitializedFromTypedInputs() {
        let entitlementResolver = makeEntitlementResolver(for: .pro)
        let featureResolver = makeFeatureResolver(for: TestFeature.sync)

        _ = ProductView(for: TestFeature.sync)
        _ = ProductView(for: TestFeature.sync, prefersPromotionalIcon: true)
        _ = ProductView(for: TestEntitlement.pro)
        _ = ProductView(for: TestEntitlement.pro, prefersPromotionalIcon: true)
        _ = ProductView(for: TestProductIdentifier.yearly)
        _ = ProductView(for: TestProductIdentifier.yearly, prefersPromotionalIcon: true)
        _ = ProductView(for: entitlementResolver)
        _ = ProductView(for: entitlementResolver, prefersPromotionalIcon: true)
        _ = ProductView(for: featureResolver)
        _ = ProductView(for: featureResolver, prefersPromotionalIcon: true)
    }

    @Test("Product views can use custom icons from entitlements, features, product identifiers, and resolvers")
    func productViewsCanUseCustomIcons() {
        let entitlementResolver = makeEntitlementResolver(for: .pro)
        let featureResolver = makeFeatureResolver(for: TestFeature.sync)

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
        _ = ProductView(for: TestProductIdentifier.yearly) {
            Text("Icon")
        }
        _ = ProductView(for: TestProductIdentifier.yearly, prefersPromotionalIcon: true) {
            Text("Icon")
        } placeholderIcon: {
            Text("Placeholder")
        }
        _ = ProductView(for: TestProductIdentifier.yearly) { _ in
            Text("Icon")
        } placeholderIcon: {
            Text("Placeholder")
        }
        _ = ProductView(for: entitlementResolver) {
            Text("Icon")
        }
        _ = ProductView(for: entitlementResolver, prefersPromotionalIcon: true) {
            Text("Icon")
        } placeholderIcon: {
            Text("Placeholder")
        }
        _ = ProductView(for: entitlementResolver) { _ in
            Text("Icon")
        } placeholderIcon: {
            Text("Placeholder")
        }
        _ = ProductView(for: featureResolver) {
            Text("Icon")
        }
        _ = ProductView(for: featureResolver, prefersPromotionalIcon: true) {
            Text("Icon")
        } placeholderIcon: {
            Text("Placeholder")
        }
        _ = ProductView(for: featureResolver) { _ in
            Text("Icon")
        } placeholderIcon: {
            Text("Placeholder")
        }
    }

    @Test("Store views can be initialized from typed product identifier collections")
    func storeViewsCanBeInitializedFromTypedProductIdentifiers() {
        let identifiers: [TestProductIdentifier] = [.monthly, .yearly]

        _ = StoreView(for: identifiers)
        _ = StoreView(for: identifiers, prefersPromotionalIcon: true)
        _ = StoreView(for: identifiers) { _ in
            Text("Icon")
        }
        _ = StoreView(for: identifiers, prefersPromotionalIcon: true) { _ in
            Text("Icon")
        }
        _ = StoreView(for: identifiers) { _, _ in
            Text("Icon")
        } placeholderIcon: {
            Text("Placeholder")
        }
        _ = StoreView(for: identifiers, prefersPromotionalIcon: true) { _ in
            Text("Icon")
        } placeholderIcon: {
            Text("Placeholder")
        }
    }

    @Test("Subscription store views can be initialized from typed group IDs and product identifiers")
    func subscriptionStoreViewsCanBeInitializedFromTypedIdentifiers() {
        let identifiers: [TestProductIdentifier] = [.monthly, .yearly]

        _ = SubscriptionStoreView(groupID: TestSubscriptionGroupIdentifier.pro)
        _ = SubscriptionStoreView(groupID: TestSubscriptionGroupIdentifier.pro, visibleRelationships: .upgrade)
        _ = SubscriptionStoreView(for: identifiers)
        _ = SubscriptionStoreView(groupID: TestSubscriptionGroupIdentifier.pro) {
            Text("Marketing")
        }
        _ = SubscriptionStoreView(groupID: TestSubscriptionGroupIdentifier.pro, visibleRelationships: .upgrade) {
            Text("Marketing")
        }
        _ = SubscriptionStoreView(for: identifiers) {
            Text("Marketing")
        }
    }

    @Test("Purchase error alerts bind directly to entitlement purchase errors")
    func purchaseErrorAlertsCanBindToEntitlementPurchaseErrors() {
        let error = Binding<EntitlementPurchaseError?> {
            .unknown(CancellationError())
        } set: { _ in
        }

        _ = EmptyView().purchaseErrorAlert(for: error)
        _ = EmptyView().purchaseErrorAlert(for: .constant(nil as EntitlementPurchaseError?))
    }

    @Test("Views can process StoreKit merchandising view purchase completions with an authority")
    func viewsCanProcessInAppPurchaseCompletionsWithAuthority() {
        let authority = makeAuthority()

        _ = EmptyView().onInAppPurchaseCompletion(with: authority)
        _ = EmptyView().onInAppPurchaseCompletion(with: authority, presentsErrorAlert: false) { _, _ in }
        _ = EmptyView().onInAppPurchaseCompletion(for: TestEntitlement.self)
        _ = EmptyView().onInAppPurchaseCompletion(for: TestEntitlement.self, presentsErrorAlert: false) { _, _ in }
    }

    @Test("Views can install and manage entitlement authorities, including inert preview authorities")
    func viewsCanInstallAndManageEntitlementAuthorities() {
        let authority = makeAuthority()

        _ = EmptyView().entitlementAuthority(authority)

        #if DEBUG
        _ = EmptyView().entitlementAuthority(EntitlementAuthority<TestEntitlement>.preview())
        _ = EmptyView().entitlementAuthority(EntitlementAuthority<TestEntitlement>.preview(entitlements: [.pro]))
        #endif
    }

    @Test("Wrappers support inferred features and explicit entitlements")
    func wrappersSupportInferredFeaturesAndExplicitEntitlements() {
        _ = WrapperConvenienceView()
    }

    @Test("Labeled wrapper initializers let constrained app extensions avoid infinite recursion")
    func labeledWrapperInitializersSupportConstrainedAppExtensions() throws {
        let authority = EntitlementAuthority<ConvenienceExtensionEntitlement>(
            configuration: .cached(
                loadEntitlements: { [.unlock] },
                storeEntitlements: { _ in },
                shouldLoadCurrentEntitlementsFromStoreKit: { false }
            )
        )
        var snapshot: (entitlement: Bool, feature: Bool)?
        let renderer = ImageRenderer(
            content: ConstrainedExtensionProbe { snapshot = $0 }
                .environment(authority)
        )
        _ = try #require(renderer.cgImage)
        let resolved = try #require(snapshot)
        #expect(resolved.entitlement)
        #expect(resolved.feature)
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
        #expect(lockedSnapshot.proEntitlement == .pro)
        #expect(!lockedSnapshot.proIsEntitled)
        #expect(lockedSnapshot.syncFeature == .sync)
        #expect(!lockedSnapshot.syncStoreEntitled)
        #expect(lockedSnapshot.syncAlternativeEntitled)
        #expect(lockedSnapshot.exportFeature == .export)
        #expect(!lockedSnapshot.exportStoreEntitled)
        #expect(lockedSnapshot.exportAlternativeEntitled)
        #expect(lockedSnapshot.archiveFeature == .archive)
        #expect(!lockedSnapshot.archiveIsEntitled)

        renderer.content = makeContent(for: pro)
        _ = try #require(renderer.cgImage)
        let proSnapshot = try #require(snapshots.last)
        #expect(proSnapshot.proIsEntitled)
        #expect(proSnapshot.syncStoreEntitled)
        #expect(proSnapshot.syncAlternativeEntitled)
        #expect(proSnapshot.exportStoreEntitled)
        #expect(proSnapshot.exportAlternativeEntitled)
        #expect(!proSnapshot.archiveIsEntitled)

        renderer.content = makeContent(for: lifetime)
        _ = try #require(renderer.cgImage)
        let lifetimeSnapshot = try #require(snapshots.last)
        #expect(!lifetimeSnapshot.proIsEntitled)
        #expect(!lifetimeSnapshot.syncStoreEntitled)
        #expect(lifetimeSnapshot.syncAlternativeEntitled)
        #expect(lifetimeSnapshot.exportStoreEntitled)
        #expect(lifetimeSnapshot.exportAlternativeEntitled)
        #expect(lifetimeSnapshot.archiveIsEntitled)
    }

    @Test("PurchaseAction overloads throw productUnavailable with the product ID when unloaded")
    func purchaseActionOverloadsThrowProductUnavailableWhenUnloaded() async {
        let authority = makeAuthority()
        let purchase = EnvironmentValues().purchase
        let featureResolver = makeFeatureResolver(for: TestFeature.export)
        let entitlementResolver = makeEntitlementResolver(for: .pro)
        let options: Set<Product.PurchaseOption> = [.simulatesAskToBuyInSandbox(true)]

        await expectThrowsProductUnavailable(productID: TestProductIdentifier.lifetime.id) {
            try await purchase(featureResolver)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.lifetime.id) {
            try await purchase(featureResolver, options: options)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.yearly.id) {
            try await purchase(entitlementResolver)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.yearly.id) {
            try await purchase(entitlementResolver, options: options)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.lifetime.id) {
            try await purchase(TestFeature.export, with: authority)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.lifetime.id) {
            try await purchase(TestFeature.export, with: authority, options: options)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.yearly.id) {
            try await purchase(TestEntitlement.pro, with: authority)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.yearly.id) {
            try await purchase(TestEntitlement.pro, with: authority, options: options)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.yearly.id) {
            try await purchase(TestProductIdentifier.yearly, with: authority)
        }
        await expectThrowsProductUnavailable(productID: TestProductIdentifier.yearly.id) {
            try await purchase(TestProductIdentifier.yearly, with: authority, options: options)
        }
    }

    @Test("Typed throws inference works ergonomically and supports @discardableResult")
    func typedThrowsInferenceWorks() async {
        let purchase = EnvironmentValues().purchase
        let resolver = makeFeatureResolver(for: TestFeature.export)
        var capturedError: EntitlementPurchaseError?

        do {
            try await purchase(resolver)
        } catch {
            capturedError = error
        }

        if let capturedError {
            expectProductUnavailable(capturedError, productID: TestProductIdentifier.lifetime.id)
        } else {
            Issue.record("Expected purchase(resolver) to throw EntitlementPurchaseError.")
        }

        var taskCapturedError: EntitlementPurchaseError?
        let task = Task { @MainActor in
            do throws(EntitlementPurchaseError) {
                try await purchase(resolver)
            } catch {
                taskCapturedError = error
            }
        }
        await task.value

        if let taskCapturedError {
            expectProductUnavailable(taskCapturedError, productID: TestProductIdentifier.lifetime.id)
        } else {
            Issue.record("Expected purchase(resolver) inside Task to throw EntitlementPurchaseError.")
        }
    }

    #if !os(macOS) && !os(tvOS) && !os(watchOS)
    @Test("Views can present subscription management sheets for typed subscription group identifiers")
    func viewsCanPresentSubscriptionManagementSheetsForTypedSubscriptionGroupIdentifiers() {
        var isPresented = false
        let binding = Binding(
            get: { isPresented },
            set: { isPresented = $0 }
        )

        _ = EmptyView().manageSubscriptionsSheet(
            isPresented: binding,
            subscriptionGroupID: TestSubscriptionGroupIdentifier.pro
        )
    }
    #endif

    #if !os(tvOS) && !os(watchOS)
    @Test("Views can present offer-code redemption sheets wired to an explicit or environment authority on OS 27+")
    func viewsCanPresentOfferCodeRedemptionSheetsWithAuthority() {
        let authority = makeAuthority()
        var isPresented = false
        let binding = Binding(
            get: { isPresented },
            set: { isPresented = $0 }
        )

        if #available(iOS 27.0, macOS 27.0, macCatalyst 27.0, visionOS 27.0, *) {
            _ = EmptyView().offerCodeRedemption(isPresented: binding, with: authority)
            _ = EmptyView().offerCodeRedemption(options: [], isPresented: binding, with: authority) { _ in }
            _ = EmptyView().offerCodeRedemption(isPresented: binding, for: TestEntitlement.self)
            _ = EmptyView().offerCodeRedemption(options: [], isPresented: binding, for: TestEntitlement.self) { _ in }
        }
    }
    #endif
}

private struct WrapperConvenienceView: View {
    @EntitledFeature(.inferredFeature)
    private var feature

    @Entitled(TestEntitlement.pro)
    private var entitlement

    var body: some View {
        EmptyView()
            .animation(.default, value: entitlement.isEntitled)
            .animation(.default, value: feature.isEntitled)
    }
}

private struct WrapperResolutionSnapshot {
    let proEntitlement: TestEntitlement
    let proIsEntitled: Bool
    let syncFeature: TestFeature
    let syncStoreEntitled: Bool
    let syncAlternativeEntitled: Bool
    let exportFeature: TestFeature
    let exportStoreEntitled: Bool
    let exportAlternativeEntitled: Bool
    let archiveFeature: StoreOnlyFeature
    let archiveIsEntitled: Bool
}

@MainActor
private struct WrapperResolutionProbe: View {
    let onRead: @MainActor (WrapperResolutionSnapshot) -> Void

    @Entitled(TestEntitlement.pro)
    private var proEntitlement

    @EntitledFeature(TestFeature.sync)
    private var syncFeature

    @EntitledFeature(TestFeature.export)
    private var exportFeature

    @EntitledFeature(StoreOnlyFeature.archive)
    private var archiveFeature

    var body: some View {
        let _ = onRead(
            WrapperResolutionSnapshot(
                proEntitlement: proEntitlement.entitlement,
                proIsEntitled: proEntitlement.isEntitled,
                syncFeature: syncFeature.feature,
                syncStoreEntitled: syncFeature.isEntitled(given: false),
                syncAlternativeEntitled: syncFeature.isEntitled(given: true),
                exportFeature: exportFeature.feature,
                exportStoreEntitled: exportFeature.isEntitled(given: false),
                exportAlternativeEntitled: exportFeature.isEntitled(given: true),
                archiveFeature: archiveFeature.feature,
                archiveIsEntitled: archiveFeature.isEntitled
            )
        )
        Color.black.frame(width: 1, height: 1)
    }
}

private enum ConvenienceExtensionEntitlement: StoreEntitlement {
    case unlock

    init?(transaction: StoreKit.Transaction) {
        nil
    }

    var preferredProductIdentifier: TestProductIdentifier {
        .lifetime
    }
}

private enum ConvenienceExtensionFeature: EntitlementFeature {
    case export

    var entitlementRequirement: EntitlementRequirement<ConvenienceExtensionEntitlement> {
        .init(.unlock)
    }
}

extension Entitled where Entitlement == ConvenienceExtensionEntitlement {
    fileprivate init(_ entitlement: ConvenienceExtensionEntitlement = .unlock) {
        self.init(entitlement: entitlement)
    }
}

extension EntitledFeature where Feature == ConvenienceExtensionFeature {
    fileprivate init(_ feature: ConvenienceExtensionFeature = .export) {
        self.init(feature: feature)
    }
}

@MainActor
private struct ConstrainedExtensionProbe: View {
    let onRead: @MainActor ((entitlement: Bool, feature: Bool)) -> Void

    @Entitled(.unlock)
    private var unlock

    @EntitledFeature(.export)
    private var export

    var body: some View {
        let _ = onRead((entitlement: unlock.isEntitled, feature: export.isEntitled))
        Color.black.frame(width: 1, height: 1)
    }
}
