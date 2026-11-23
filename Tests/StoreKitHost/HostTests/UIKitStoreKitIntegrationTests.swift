//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import EntitlementsUI
import Foundation
import StoreKit
import StoreKitTest
import Testing
import UIKit

extension StoreKitIntegrationTests {
    @Suite("UIKit StoreKit Integration", .serialized)
    struct UIKit {}
}

extension StoreKitIntegrationTests.UIKit {
    @Test("UIKit purchases publish access, attribute purchases, write cache, and finish before returning with observation off")
    @MainActor
    func uiKitPurchasesPublishAndCacheBeforeReturnWithObservationStopped() async throws {
        try await withStoreKitSession { session in
            let context = try await captureHostedUIKitContext()

            var controllerCachedSnapshots: [EntitlementAuthority<HostEntitlement>.EntitlementState] = []
            let controllerAuthority = makeHostAuthority(
                storeCachedEntitlements: { controllerCachedSnapshots.append($0) }
            )
            await controllerAuthority.refreshProducts()
            #expect(!controllerAuthority.isStarted)
            #expect(!controllerAuthority.has(.lifetime))
            #expect(controllerCachedSnapshots.isEmpty)

            let controllerResult = try await controllerAuthority.purchase(
                HostEntitlement.lifetime,
                confirmIn: context.rootViewController
            )

            guard case let .success(.verified(controllerTransaction)) = controllerResult else {
                Issue.record("Expected verified lifetime purchase, got \(controllerResult).")
                return
            }
            #expect(controllerTransaction.environment == .xcode)
            #expect(HostProductIdentifier(transaction: controllerTransaction) == .lifetime)
            #expect(HostEntitlement(transaction: controllerTransaction) == .lifetime)
            #expect(!controllerAuthority.isStarted)
            #expect(controllerAuthority.has(.lifetime))
            #expect(controllerAuthority.hasPurchased(.lifetime))
            #expect(controllerCachedSnapshots.count == 1)
            #expect(controllerCachedSnapshots.last?.hostEntitlements == [.lifetime])
            try #require(await waitForFinishedTransaction(controllerTransaction.id))

            session.clearTransactions()

            var sceneCachedSnapshots: [EntitlementAuthority<HostEntitlement>.EntitlementState] = []
            let sceneAuthority = makeHostAuthority(
                storeCachedEntitlements: { sceneCachedSnapshots.append($0) }
            )
            await sceneAuthority.refreshProducts()
            #expect(!sceneAuthority.isStarted)
            #expect(!sceneAuthority.has(.lifetime))
            #expect(sceneCachedSnapshots.isEmpty)

            let sceneResult: EntitlementPurchaseResult = await sceneAuthority.purchase(
                HostEntitlement.lifetime,
                confirmIn: context.windowScene
            )

            guard case let .success(.success(.verified(sceneTransaction))) = sceneResult else {
                Issue.record("Expected verified scene purchase result, got \(sceneResult).")
                return
            }
            #expect(sceneTransaction.environment == .xcode)
            #expect(!sceneAuthority.isStarted)
            #expect(sceneAuthority.has(.lifetime))
            #expect(sceneAuthority.hasPurchased(.lifetime))
            #expect(sceneCachedSnapshots.count == 1)
            #expect(sceneCachedSnapshots.last?.hostEntitlements == [.lifetime])
            try #require(await waitForFinishedTransaction(sceneTransaction.id))
        }
    }

    @Test("UIKit purchases without loaded products report expected product names on a live scene")
    @MainActor
    func uiKitScenePurchasesWithoutLoadedProductsReportExpectedNames() async throws {
        let context = try await captureHostedUIKitContext()
        var cachedSnapshots: [EntitlementAuthority<HostEntitlement>.EntitlementState] = []
        let authority = makeHostAuthority(storeCachedEntitlements: { cachedSnapshots.append($0) })
        let options: Set<Product.PurchaseOption> = [.appAccountToken(UUID())]

        let featureResult: EntitlementPurchaseResult = await authority.purchase(
            HostFeature.export,
            confirmIn: context.windowScene
        )
        expectProductUnavailable(featureResult, productName: "Lifetime")

        let featureResultWithOptions: EntitlementPurchaseResult = await authority.purchase(
            HostFeature.export,
            confirmIn: context.windowScene,
            options: options
        )
        expectProductUnavailable(featureResultWithOptions, productName: "Lifetime")

        do {
            let _: Product.PurchaseResult = try await authority.purchase(
                HostFeature.export,
                confirmIn: context.windowScene
            )
            Issue.record("Expected feature purchase without loaded products to throw.")
        } catch {
            expectProductUnavailable(error, productName: "Lifetime")
        }

        let entitlementResult: EntitlementPurchaseResult = await authority.purchase(
            HostEntitlement.pro,
            confirmIn: context.windowScene
        )
        expectProductUnavailable(entitlementResult, productName: "Pro")

        do {
            let _: Product.PurchaseResult = try await authority.purchase(
                HostEntitlement.pro,
                confirmIn: context.windowScene,
                options: options
            )
            Issue.record("Expected entitlement purchase without loaded products to throw.")
        } catch {
            expectProductUnavailable(error, productName: "Pro")
        }

        let productResult: EntitlementPurchaseResult = await authority.purchase(
            HostProductIdentifier.yearly,
            confirmIn: context.windowScene
        )
        expectProductUnavailable(productResult, productName: HostProductIdentifier.yearly.id)

        do {
            let _: Product.PurchaseResult = try await authority.purchase(
                HostProductIdentifier.yearly,
                confirmIn: context.windowScene,
                options: options
            )
            Issue.record("Expected product purchase without loaded products to throw.")
        } catch {
            expectProductUnavailable(error, productName: HostProductIdentifier.yearly.id)
        }

        #expect(cachedSnapshots.isEmpty)
        #expect(!authority.has(.lifetime))
        #expect(!authority.has(.pro))
    }

    @Test("UIKit purchase overloads resolve preferred entitlements and forward purchase options unmodified")
    @MainActor
    func uiKitPurchaseOverloadsResolvePreferredEntitlementsAndForwardOptions() async throws {
        try await withStoreKitSession { session in
            let context = try await captureHostedUIKitContext()

            let sceneFeatureAuthority = makeHostAuthority()
            await sceneFeatureAuthority.refreshProducts()
            let sceneFeatureResult = try await sceneFeatureAuthority.purchase(
                HostFeature.export,
                confirmIn: context.windowScene
            )
            try #require(await verifiedAndFinished(sceneFeatureResult, productID: HostProductIdentifier.lifetime.id))
            #expect(sceneFeatureAuthority.isEntitled(to: HostFeature.export))
            #expect(sceneFeatureAuthority.hasPurchased(.lifetime))

            session.clearTransactions()
            let sceneFeatureNonThrowingAuthority = makeHostAuthority()
            await sceneFeatureNonThrowingAuthority.refreshProducts()
            let sceneFeatureNonThrowingResult: EntitlementPurchaseResult = await sceneFeatureNonThrowingAuthority.purchase(
                HostFeature.export,
                confirmIn: context.windowScene
            )
            try #require(
                await verifiedAndFinished(sceneFeatureNonThrowingResult, productID: HostProductIdentifier.lifetime.id)
            )
            #expect(sceneFeatureNonThrowingAuthority.isEntitled(to: HostFeature.export))

            session.clearTransactions()
            let vcFeatureAuthority = makeHostAuthority()
            await vcFeatureAuthority.refreshProducts()
            let vcFeatureResult = try await vcFeatureAuthority.purchase(
                HostFeature.export,
                confirmIn: context.rootViewController
            )
            try #require(await verifiedAndFinished(vcFeatureResult, productID: HostProductIdentifier.lifetime.id))
            #expect(vcFeatureAuthority.isEntitled(to: HostFeature.export))

            session.clearTransactions()
            let vcFeatureNonThrowingAuthority = makeHostAuthority()
            await vcFeatureNonThrowingAuthority.refreshProducts()
            let vcFeatureNonThrowingResult: EntitlementPurchaseResult = await vcFeatureNonThrowingAuthority.purchase(
                HostFeature.export,
                confirmIn: context.rootViewController
            )
            try #require(
                await verifiedAndFinished(vcFeatureNonThrowingResult, productID: HostProductIdentifier.lifetime.id)
            )
            #expect(vcFeatureNonThrowingAuthority.isEntitled(to: HostFeature.export))

            session.clearTransactions()
            let proEntitlementAuthority = makeHostAuthority()
            await proEntitlementAuthority.refreshProducts()
            let proEntitlementResult = try await proEntitlementAuthority.purchase(
                HostEntitlement.pro,
                confirmIn: context.windowScene
            )
            try #require(await verifiedAndFinished(proEntitlementResult, productID: HostProductIdentifier.yearly.id))
            #expect(proEntitlementAuthority.has(.pro))
            #expect(proEntitlementAuthority.hasPurchased(.yearly))

            session.clearTransactions()
            let vcEntitlementNonThrowingAuthority = makeHostAuthority()
            await vcEntitlementNonThrowingAuthority.refreshProducts()
            let vcEntitlementNonThrowingResult: EntitlementPurchaseResult = await vcEntitlementNonThrowingAuthority.purchase(
                HostEntitlement.pro,
                confirmIn: context.rootViewController
            )
            try #require(
                await verifiedAndFinished(vcEntitlementNonThrowingResult, productID: HostProductIdentifier.yearly.id)
            )
            #expect(vcEntitlementNonThrowingAuthority.has(.pro))

            session.clearTransactions()
            let vcToken = UUID()
            let vcProductAuthority = makeHostAuthority()
            await vcProductAuthority.refreshProducts()
            let vcProductResult = try await vcProductAuthority.purchase(
                HostProductIdentifier.lifetime,
                confirmIn: context.rootViewController,
                options: [.appAccountToken(vcToken)]
            )
            guard case let .success(.verified(vcTransaction)) = vcProductResult else {
                Issue.record("Expected verified view controller product purchase, got \(vcProductResult).")
                return
            }
            #expect(vcTransaction.appAccountToken == vcToken)
            try #require(await waitForFinishedTransaction(vcTransaction.id))
            #expect(vcProductAuthority.has(.lifetime))

            session.clearTransactions()
            let sceneToken = UUID()
            let sceneProductAuthority = makeHostAuthority()
            await sceneProductAuthority.refreshProducts()
            let sceneProductResult: EntitlementPurchaseResult = await sceneProductAuthority.purchase(
                HostProductIdentifier.lifetime,
                confirmIn: context.windowScene,
                options: [.appAccountToken(sceneToken)]
            )
            guard case let .success(.success(.verified(sceneTransaction))) = sceneProductResult else {
                Issue.record("Expected verified scene product purchase, got \(sceneProductResult).")
                return
            }
            #expect(sceneTransaction.appAccountToken == sceneToken)
            try #require(await waitForFinishedTransaction(sceneTransaction.id))
            #expect(sceneProductAuthority.has(.lifetime))

            session.clearTransactions()
            let vcProductResultAuthority = makeHostAuthority()
            await vcProductResultAuthority.refreshProducts()
            let vcProductNonThrowingResult: EntitlementPurchaseResult = await vcProductResultAuthority.purchase(
                HostProductIdentifier.lifetime,
                confirmIn: context.rootViewController
            )
            try #require(
                await verifiedAndFinished(vcProductNonThrowingResult, productID: HostProductIdentifier.lifetime.id)
            )
            #expect(vcProductResultAuthority.has(.lifetime))

            session.clearTransactions()
            let sceneProductThrowingAuthority = makeHostAuthority()
            await sceneProductThrowingAuthority.refreshProducts()
            let sceneProductThrowingResult = try await sceneProductThrowingAuthority.purchase(
                HostProductIdentifier.lifetime,
                confirmIn: context.windowScene
            )
            try #require(
                await verifiedAndFinished(sceneProductThrowingResult, productID: HostProductIdentifier.lifetime.id)
            )
            #expect(sceneProductThrowingAuthority.has(.lifetime))
        }
    }

    @Test("UIKit purchases handle Ask to Buy pending outcomes and map simulated StoreKit errors across both contexts")
    @MainActor
    func uiKitPurchasesHandlePendingAndMapSimulatedErrorsAcrossContexts() async throws {
        try await withStoreKitSession { session in
            let context = try await captureHostedUIKitContext()
            var cachedSnapshots: [EntitlementAuthority<HostEntitlement>.EntitlementState] = []
            let authority = makeHostAuthority(storeCachedEntitlements: { cachedSnapshots.append($0) })
            await authority.refreshProducts()

            session.askToBuyEnabled = true
            let vcPendingResult = try await authority.purchase(
                HostEntitlement.lifetime,
                confirmIn: context.rootViewController
            )
            guard case .pending = vcPendingResult else {
                Issue.record("Expected .pending from view controller purchase, got \(vcPendingResult).")
                return
            }

            let scenePendingResult: EntitlementPurchaseResult = await authority.purchase(
                HostEntitlement.lifetime,
                confirmIn: context.windowScene
            )
            guard case .success(.pending) = scenePendingResult else {
                Issue.record("Expected .success(.pending) from scene purchase, got \(scenePendingResult).")
                return
            }
            #expect(!authority.has(.lifetime))
            #expect(cachedSnapshots.isEmpty)
            session.askToBuyEnabled = false
            session.clearTransactions()

            try await withSimulatedError(.generic(.userCancelled), forAPI: .purchase, in: session) {
                let vcThrowingResult = try await authority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.rootViewController
                )
                guard case .userCancelled = vcThrowingResult else {
                    Issue.record("Expected .userCancelled from view controller, got \(vcThrowingResult).")
                    return
                }

                let vcNonThrowingResult: EntitlementPurchaseResult = await authority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.rootViewController
                )
                guard case .success(.userCancelled) = vcNonThrowingResult else {
                    Issue.record("Expected .success(.userCancelled) from view controller, got \(vcNonThrowingResult).")
                    return
                }

                let sceneThrowingResult = try await authority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.windowScene
                )
                guard case .userCancelled = sceneThrowingResult else {
                    Issue.record("Expected .userCancelled from scene, got \(sceneThrowingResult).")
                    return
                }

                let sceneNonThrowingResult: EntitlementPurchaseResult = await authority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.windowScene
                )
                guard case .success(.userCancelled) = sceneNonThrowingResult else {
                    Issue.record("Expected .success(.userCancelled) from scene, got \(sceneNonThrowingResult).")
                    return
                }
            }
            #expect(!authority.has(.lifetime))

            try await withSimulatedError(.purchase(.productUnavailable), forAPI: .purchase, in: session) {
                await #expect {
                    _ = try await authority.purchase(
                        HostEntitlement.lifetime,
                        confirmIn: context.rootViewController
                    )
                } throws: { error in
                    guard case .storeKit(.purchase(.productUnavailable)) = error as? EntitlementPurchaseError else {
                        return false
                    }
                    return true
                }

                let vcResult: EntitlementPurchaseResult = await authority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.rootViewController
                )
                guard case .failure(.storeKit(.purchase(.productUnavailable))) = vcResult else {
                    Issue.record("Expected .storeKit(.purchase(.productUnavailable)) from VC, got \(vcResult).")
                    return
                }

                await #expect {
                    _ = try await authority.purchase(
                        HostEntitlement.lifetime,
                        confirmIn: context.windowScene
                    )
                } throws: { error in
                    guard case .storeKit(.purchase(.productUnavailable)) = error as? EntitlementPurchaseError else {
                        return false
                    }
                    return true
                }

                let sceneResult: EntitlementPurchaseResult = await authority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.windowScene
                )
                guard case .failure(.storeKit(.purchase(.productUnavailable))) = sceneResult else {
                    Issue.record("Expected .storeKit(.purchase(.productUnavailable)) from scene, got \(sceneResult).")
                    return
                }
            }
            #expect(!authority.has(.lifetime))

            try await withSimulatedError(
                .generic(.networkError(URLError(.notConnectedToInternet))),
                forAPI: .purchase,
                in: session
            ) {
                await #expect {
                    _ = try await authority.purchase(
                        HostEntitlement.lifetime,
                        confirmIn: context.rootViewController
                    )
                } throws: { error in
                    guard case let .storeKit(.store(.networkError(urlError))) = error as? EntitlementPurchaseError else {
                        return false
                    }
                    return urlError.code == .notConnectedToInternet
                }

                let vcResult: EntitlementPurchaseResult = await authority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.rootViewController
                )
                guard case let .failure(.storeKit(.store(.networkError(vcURLError)))) = vcResult else {
                    Issue.record("Expected network error from VC, got \(vcResult).")
                    return
                }
                #expect(vcURLError.code == .notConnectedToInternet)

                await #expect {
                    _ = try await authority.purchase(
                        HostEntitlement.lifetime,
                        confirmIn: context.windowScene
                    )
                } throws: { error in
                    guard case let .storeKit(.store(.networkError(urlError))) = error as? EntitlementPurchaseError else {
                        return false
                    }
                    return urlError.code == .notConnectedToInternet
                }

                let sceneResult: EntitlementPurchaseResult = await authority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.windowScene
                )
                guard case let .failure(.storeKit(.store(.networkError(sceneURLError)))) = sceneResult else {
                    Issue.record("Expected network error from scene, got \(sceneResult).")
                    return
                }
                #expect(sceneURLError.code == .notConnectedToInternet)
            }
            #expect(!authority.has(.lifetime))
            #expect(cachedSnapshots.isEmpty)
        }
    }

    @Test("iOS 26 automatic UIKit observation re-runs updateProperties, contentUnavailable, and button configuration after purchase")
    @MainActor
    func automaticUIKitObservationUpdatesViewControllerAndButtonAfterPurchase() async throws {
        try await withStoreKitSession { _ in
            let context = try await captureHostedUIKitContext()
            let authority = makeHostAuthority()
            await authority.refreshProducts()

            let probe = ObservationProbeViewController(entitlementAuthority: authority)
            try await withTemporaryWindow(rootViewController: probe, in: context) { _ in
                try #require(await probe.initialPropertiesUpdated.wait())
                try #require(await probe.initialContentUnavailableUpdated.wait())
                try #require(await probe.initialButtonConfigured.wait())

                #expect(!probe.lastObservedEntitled)
                #expect(probe.contentUnavailableConfiguration != nil)
                #expect(probe.exportButton.isHidden)
                #expect(!probe.lastButtonEntitled)

                let purchaseResult = try await authority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: probe
                )
                try #require(await verifiedAndFinished(purchaseResult, productID: HostProductIdentifier.lifetime.id))

                try #require(await probe.unlockedPropertiesUpdated.wait())
                try #require(await probe.unlockedContentUnavailableUpdated.wait())
                try #require(await probe.unlockedButtonConfigured.wait())

                #expect(probe.lastObservedEntitled)
                #expect(probe.contentUnavailableConfiguration == nil)
                #expect(!probe.exportButton.isHidden)
                #expect(probe.exportButton.isEnabled)
                #expect(probe.lastButtonEntitled)
            }
        }
    }

    @Test("Live purchase error alert presentation ignores successes and presents localized failure alerts cleanly")
    @MainActor
    func livePurchaseErrorAlertPresentationHandlesSuccessesAndFailures() async throws {
        let context = try await captureHostedUIKitContext()
        let presenter = ControlledPresentationViewController()

        try await withTemporaryWindow(rootViewController: presenter, in: context) { _ in
            #expect(presenter.presentPurchaseError(for: .success(.userCancelled), animated: false) == nil)
            #expect(presenter.presentedViewController == nil)

            #expect(presenter.presentPurchaseError(for: .success(.pending), animated: false) == nil)
            #expect(presenter.presentedViewController == nil)

            let unavailableAlert = try #require(
                presenter.presentPurchaseError(
                    for: .failure(.productUnavailable(productName: "Lifetime")),
                    animated: false
                )
            )
            #expect(presenter.presentedViewController === unavailableAlert)
            #expect(unavailableAlert.title == "Product Unavailable")
            #expect(
                unavailableAlert.message == "Lifetime is not available for purchase right now. Try again in a moment."
            )
            #expect(unavailableAlert.actions.map(\.title) == ["OK"])

            await dismissAndWait(from: presenter)
            #expect(presenter.presentedViewController == nil)

            let unknownAlert = presenter.presentPurchaseError(
                .unknown(CancellationError()),
                animated: false
            )
            #expect(presenter.presentedViewController === unknownAlert)
            #expect(unknownAlert.title == "Something Went Wrong")
            #expect(unknownAlert.message == nil)
            #expect(unknownAlert.actions.map(\.title) == ["OK"])

            await dismissAndWait(from: presenter)
            #expect(presenter.presentedViewController == nil)
        }
    }

    @Test("Typed AppStore subscription management compiles against the live window scene and catalog group ID")
    @MainActor
    func typedSubscriptionManagementCallShapeMatchesLiveWindowScene() async throws {
        enum HostSubscriptionGroup: String {
            case pro = "20000001"
        }

        let context = try await captureHostedUIKitContext()
        let windowScene = context.windowScene

        #expect(HostSubscriptionGroup.pro.rawValue == "20000001")

        // Presenting the system Manage Subscriptions sheet opens interactive system UI that cannot be automated in
        // StoreKitTest; verify the exact live UIWindowScene + RawRepresentable call shape here.
        let openManageSubscriptions: @MainActor () async throws -> Void = {
            try await AppStore.showManageSubscriptions(
                in: windowScene,
                subscriptionGroupID: HostSubscriptionGroup.pro
            )
        }
        _ = openManageSubscriptions
    }

    @Test("PaywallPresenter skips presentation when the feature is already entitled")
    @MainActor
    func paywallPresenterSkipsPresentationWhenAlreadyEntitled() async throws {
        let context = try await captureHostedUIKitContext()
        let presenter = ControlledPresentationViewController()
        let authority = makeHostAuthority(cachedEntitlements: .completed(.success([.lifetime])))
        let paywallPresenter = PaywallPresenter()

        try await withTemporaryWindow(rootViewController: presenter, in: context) { _ in
            var presented = false
            paywallPresenter.presentUpgradeSheet(
                for: HostFeature.export,
                from: presenter,
                authority: authority,
                animated: false,
                onPresented: { presented = true }
            )

            #expect(!presented)
            #expect(presenter.presentedViewController == nil)
        }
    }

    @Test("PaywallPresenter defers dismissal until presentation completes when a grant arrives in flight")
    @MainActor
    func paywallPresenterDefersDismissalWhenGrantArrivesDuringPresentation() async throws {
        try await withStoreKitSession { _ in
            let context = try await captureHostedUIKitContext()
            let presenter = ControlledPresentationViewController()
            presenter.holdPresentationCompletion = true
            let authority = makeHostAuthority()
            await authority.refreshProducts()
            let paywallPresenter = PaywallPresenter()

            try await withTemporaryWindow(rootViewController: presenter, in: context) { _ in
                let presentedSignal = HostSignal()
                let dismissedSignal = HostSignal()
                presenter.onDismissCompleted = { dismissedSignal.signal() }

                paywallPresenter.presentUpgradeSheet(
                    for: HostFeature.export,
                    from: presenter,
                    authority: authority,
                    animated: false,
                    onPresented: { presentedSignal.signal() }
                )

                try #require(await presenter.uiKitPresentationFinished.wait())
                let sheet = try #require(presenter.presentedViewController)

                let purchaseResult = try await authority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.windowScene
                )
                try #require(await verifiedAndFinished(purchaseResult, productID: HostProductIdentifier.lifetime.id))

                // While presentation acknowledgment is still held, the tracked sheet remains presented.
                #expect(presenter.presentedViewController === sheet)

                presenter.releaseHeldPresentationCompletion()

                try #require(await presentedSignal.wait())
                try #require(await dismissedSignal.wait())
                #expect(presenter.presentedViewController == nil)
            }
        }
    }

    @Test("PaywallPresenter dismisses only its tracked sheet on grant after presentation and ignores later modals")
    @MainActor
    func paywallPresenterDismissesTrackedSheetAfterPresentation() async throws {
        try await withStoreKitSession { _ in
            let context = try await captureHostedUIKitContext()
            let presenter = ControlledPresentationViewController()
            let authority = makeHostAuthority(
                nonRenewingSubscriptionExpirationDate: { $0.purchaseDate.addingTimeInterval(3_600) }
            )
            await authority.refreshProducts()
            let paywallPresenter = PaywallPresenter()

            try await withTemporaryWindow(rootViewController: presenter, in: context) { _ in
                let presentedSignal = HostSignal()
                let dismissedSignal = HostSignal()
                presenter.onDismissCompleted = { dismissedSignal.signal() }

                paywallPresenter.presentUpgradeSheet(
                    for: HostFeature.export,
                    from: presenter,
                    authority: authority,
                    animated: false,
                    onPresented: { presentedSignal.signal() }
                )

                try #require(await presentedSignal.wait())
                #expect(presenter.presentedViewController != nil)

                let lifetimePurchase = try await authority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.windowScene
                )
                try #require(await verifiedAndFinished(lifetimePurchase, productID: HostProductIdentifier.lifetime.id))

                try #require(await dismissedSignal.wait())
                #expect(presenter.presentedViewController == nil)

                let unrelatedModal = UIViewController()
                await presentAndWait(unrelatedModal, from: presenter)
                #expect(presenter.presentedViewController === unrelatedModal)

                let seasonPurchase = try await authority.purchase(
                    HostEntitlement.season,
                    confirmIn: context.windowScene
                )
                try #require(await verifiedAndFinished(seasonPurchase, productID: HostProductIdentifier.season.id))

                #expect(presenter.presentedViewController === unrelatedModal)
            }
        }
    }

    @Test("PaywallPresenter cancels observation on interactive and programmatic manual dismissals")
    @MainActor
    func paywallPresenterCancelsObservationOnManualDismissal() async throws {
        try await withStoreKitSession { session in
            let context = try await captureHostedUIKitContext()
            let presenter = ControlledPresentationViewController()
            let paywallPresenter = PaywallPresenter()

            try await withTemporaryWindow(rootViewController: presenter, in: context) { _ in
                // Interactive dismissal via presentationControllerDidDismiss
                let interactiveAuthority = makeHostAuthority()
                await interactiveAuthority.refreshProducts()
                let interactivePresented = HostSignal()

                paywallPresenter.presentUpgradeSheet(
                    for: HostFeature.export,
                    from: presenter,
                    authority: interactiveAuthority,
                    animated: false,
                    onPresented: { interactivePresented.signal() }
                )

                try #require(await interactivePresented.wait())
                let interactiveSheet = try #require(presenter.presentedViewController)
                let presentationController = try #require(interactiveSheet.presentationController)

                await dismissAndWait(from: presenter)
                paywallPresenter.presentationControllerDidDismiss(presentationController)
                #expect(presenter.presentedViewController == nil)

                let modalAfterInteractive = UIViewController()
                await presentAndWait(modalAfterInteractive, from: presenter)

                let interactiveGrant = try await interactiveAuthority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.windowScene
                )
                try #require(await verifiedAndFinished(interactiveGrant, productID: HostProductIdentifier.lifetime.id))
                #expect(presenter.presentedViewController === modalAfterInteractive)

                await dismissAndWait(from: presenter)
                session.clearTransactions()

                // Programmatic dismissal via DismissTrackingHostingController.viewDidDisappear
                let programmaticAuthority = makeHostAuthority()
                await programmaticAuthority.refreshProducts()
                let programmaticPresented = HostSignal()

                paywallPresenter.presentUpgradeSheet(
                    for: HostFeature.export,
                    from: presenter,
                    authority: programmaticAuthority,
                    animated: false,
                    onPresented: { programmaticPresented.signal() }
                )

                try #require(await programmaticPresented.wait())
                #expect(presenter.presentedViewController != nil)

                await dismissAndWait(from: presenter)
                #expect(presenter.presentedViewController == nil)

                let modalAfterProgrammatic = UIViewController()
                await presentAndWait(modalAfterProgrammatic, from: presenter)

                let programmaticGrant = try await programmaticAuthority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.windowScene
                )
                try #require(await verifiedAndFinished(programmaticGrant, productID: HostProductIdentifier.lifetime.id))
                #expect(presenter.presentedViewController === modalAfterProgrammatic)
            }
        }
    }

    @Test("PaywallPresenter respects presenter readiness and replaces prior observation on a second presentation")
    @MainActor
    func paywallPresenterRespectsPresenterBoundaryAndReplacesPriorObservation() async throws {
        try await withStoreKitSession { _ in
            let context = try await captureHostedUIKitContext()
            let authority = makeHostAuthority()
            await authority.refreshProducts()
            let paywallPresenter = PaywallPresenter()

            // Detached presenter is a no-op.
            let detachedPresenter = UIViewController()
            paywallPresenter.presentUpgradeSheet(
                for: HostFeature.export,
                from: detachedPresenter,
                authority: authority,
                animated: false
            )
            #expect(detachedPresenter.presentedViewController == nil)

            let firstPresenter = ControlledPresentationViewController()
            let secondPresenter = ControlledPresentationViewController()

            try await withTemporaryWindow(rootViewController: firstPresenter, in: context) { _ in
                try await withTemporaryWindow(rootViewController: secondPresenter, in: context) { _ in
                    // Busy presenter preserves its existing modal.
                    let existingModal = UIViewController()
                    await presentAndWait(existingModal, from: firstPresenter)
                    paywallPresenter.presentUpgradeSheet(
                        for: HostFeature.export,
                        from: firstPresenter,
                        authority: authority,
                        animated: false
                    )
                    #expect(firstPresenter.presentedViewController === existingModal)
                    await dismissAndWait(from: firstPresenter)

                    // First presentation on firstPresenter, then second presentation on secondPresenter.
                    let firstPresented = HostSignal()
                    paywallPresenter.presentUpgradeSheet(
                        for: HostFeature.export,
                        from: firstPresenter,
                        authority: authority,
                        animated: false,
                        onPresented: { firstPresented.signal() }
                    )
                    try #require(await firstPresented.wait())
                    let firstSheet = try #require(firstPresenter.presentedViewController)

                    let secondPresented = HostSignal()
                    let secondDismissed = HostSignal()
                    secondPresenter.onDismissCompleted = { secondDismissed.signal() }
                    paywallPresenter.presentUpgradeSheet(
                        for: HostFeature.export,
                        from: secondPresenter,
                        authority: authority,
                        animated: false,
                        onPresented: { secondPresented.signal() }
                    )
                    try #require(await secondPresented.wait())
                    #expect(secondPresenter.presentedViewController != nil)

                    let purchaseResult = try await authority.purchase(
                        HostEntitlement.lifetime,
                        confirmIn: context.windowScene
                    )
                    try #require(await verifiedAndFinished(purchaseResult, productID: HostProductIdentifier.lifetime.id))

                    try #require(await secondDismissed.wait())
                    #expect(secondPresenter.presentedViewController == nil)
                    #expect(firstPresenter.presentedViewController === firstSheet)
                }
            }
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
        guard case let .productUnavailable(productName: actualProductName) = error else {
            Issue.record("Expected a product-unavailable error, got \(error).")
            return
        }
        #expect(actualProductName == productName)
    }
}

@MainActor
private struct HostedUIKitContext {
    let windowScene: UIWindowScene
    let window: UIWindow
    let rootViewController: UIViewController
}

@MainActor
private func captureHostedUIKitContext() async throws -> HostedUIKitContext {
    try #require(await waitForState(true) { currentHostedUIKitContext() != nil })
    return try #require(currentHostedUIKitContext())
}

@MainActor
private func currentHostedUIKitContext() -> HostedUIKitContext? {
    let activeScenes = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .filter { $0.activationState == .foregroundActive }
    for windowScene in activeScenes {
        if let window = windowScene.windows.first(where: {
            $0.isKeyWindow && !$0.isHidden && $0.rootViewController != nil
        }) ?? windowScene.windows.first(where: {
            !$0.isHidden && $0.rootViewController != nil
        }),
           let rootViewController = window.rootViewController
        {
            return HostedUIKitContext(
                windowScene: windowScene,
                window: window,
                rootViewController: rootViewController
            )
        }
    }
    return nil
}

@MainActor
private func withTemporaryWindow(
    rootViewController: UIViewController,
    in context: HostedUIKitContext,
    body: (UIWindow) async throws -> Void
) async throws {
    let window = UIWindow(windowScene: context.windowScene)
    window.frame = context.window.bounds
    window.rootViewController = rootViewController
    window.makeKeyAndVisible()
    window.layoutIfNeeded()

    var caughtError: (any Error)?
    do {
        try await body(window)
    } catch {
        caughtError = error
    }

    if rootViewController.presentedViewController != nil {
        await dismissAndWait(from: rootViewController)
    }
    window.isHidden = true
    window.rootViewController = nil
    context.window.makeKeyAndVisible()

    if let caughtError {
        throw caughtError
    }
}

@MainActor
private func presentAndWait(
    _ viewController: UIViewController,
    from presenter: UIViewController
) async {
    await withCheckedContinuation { continuation in
        presenter.present(viewController, animated: false) {
            continuation.resume()
        }
    }
}

@MainActor
private func dismissAndWait(from presenter: UIViewController) async {
    guard presenter.presentedViewController != nil else {
        return
    }
    await withCheckedContinuation { continuation in
        presenter.dismiss(animated: false) {
            continuation.resume()
        }
    }
}

@MainActor
private final class HostSignal {
    private var isSignalled = false
    private var waiters: [UUID: (continuation: CheckedContinuation<Bool, Never>, timeout: Task<Void, Never>)] = [:]

    func signal() {
        guard !isSignalled else {
            return
        }
        isSignalled = true
        let pending = waiters
        waiters.removeAll()
        for waiter in pending.values {
            waiter.timeout.cancel()
            waiter.continuation.resume(returning: true)
        }
    }

    func wait(timeout: Duration = .seconds(15)) async -> Bool {
        if isSignalled {
            return true
        }
        return await withCheckedContinuation { continuation in
            let id = UUID()
            let timeoutTask = Task { @MainActor [weak self] in
                do {
                    try await Task.sleep(for: timeout)
                } catch {
                    return
                }
                guard let self, let waiter = waiters.removeValue(forKey: id) else {
                    return
                }
                waiter.continuation.resume(returning: false)
            }
            waiters[id] = (continuation, timeoutTask)
        }
    }
}

@MainActor
private final class ObservationProbeViewController: UIViewController {
    private let entitlementAuthority: EntitlementAuthority<HostEntitlement>
    let exportButton = UIButton(configuration: .filled())

    let initialPropertiesUpdated = HostSignal()
    let unlockedPropertiesUpdated = HostSignal()
    let initialContentUnavailableUpdated = HostSignal()
    let unlockedContentUnavailableUpdated = HostSignal()
    let initialButtonConfigured = HostSignal()
    let unlockedButtonConfigured = HostSignal()

    private(set) var lastObservedEntitled = false
    private(set) var lastButtonEntitled = false

    init(entitlementAuthority: EntitlementAuthority<HostEntitlement>) {
        self.entitlementAuthority = entitlementAuthority
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is unavailable.")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        exportButton.translatesAutoresizingMaskIntoConstraints = false
        exportButton.configurationUpdateHandler = { [weak self] button in
            guard let self else {
                return
            }
            let entitled = entitlementAuthority.isEntitled(to: HostFeature.export)
            lastButtonEntitled = entitled
            var configuration = button.configuration ?? .filled()
            if entitled {
                configuration.title = "Export"
            } else if let price = entitlementAuthority.product(for: HostFeature.export)?.displayPrice {
                configuration.title = "Upgrade — \(price)"
            } else {
                configuration.title = "Upgrade"
            }
            button.configuration = configuration
            initialButtonConfigured.signal()
            if entitled {
                unlockedButtonConfigured.signal()
            }
        }
        view.addSubview(exportButton)
        NSLayoutConstraint.activate([
            exportButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            exportButton.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
    }

    override func updateProperties() {
        super.updateProperties()
        let entitled = entitlementAuthority.isEntitled(to: HostFeature.export)
        lastObservedEntitled = entitled
        exportButton.isHidden = !entitled
        exportButton.isEnabled = entitled
        initialPropertiesUpdated.signal()
        if entitled {
            unlockedPropertiesUpdated.signal()
        }
    }

    override func updateContentUnavailableConfiguration(using state: UIContentUnavailableConfigurationState) {
        let entitled = entitlementAuthority.isEntitled(to: HostFeature.export)
        if entitled {
            contentUnavailableConfiguration = nil
            initialContentUnavailableUpdated.signal()
            unlockedContentUnavailableUpdated.signal()
        } else {
            var configuration = UIContentUnavailableConfiguration.empty()
            configuration.text = "Export Requires Lifetime"
            contentUnavailableConfiguration = configuration
            initialContentUnavailableUpdated.signal()
        }
    }
}

@MainActor
private final class ControlledPresentationViewController: UIViewController {
    var holdPresentationCompletion = false
    let uiKitPresentationFinished = HostSignal()
    var onDismissCompleted: (@MainActor () -> Void)?

    private var heldCompletion: (() -> Void)?

    override func present(
        _ viewControllerToPresent: UIViewController,
        animated flag: Bool,
        completion: (() -> Void)? = nil
    ) {
        guard holdPresentationCompletion else {
            super.present(viewControllerToPresent, animated: flag, completion: completion)
            return
        }
        heldCompletion = completion
        super.present(viewControllerToPresent, animated: flag) { [weak self] in
            self?.uiKitPresentationFinished.signal()
        }
    }

    override func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
        super.dismiss(animated: flag) { [weak self] in
            completion?()
            self?.onDismissCompleted?()
        }
    }

    func releaseHeldPresentationCompletion() {
        let completion = heldCompletion
        heldCompletion = nil
        completion?()
    }
}
