//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import EntitlementsUI
import Foundation
import os
import StoreKit
import StoreKitTest
import Testing
import UIKit

extension StoreKitIntegrationTests {
    @Suite("UIKit StoreKit Integration", .serialized)
    struct UIKit {}
}

extension StoreKitIntegrationTests.UIKit {
    @Test("UIKit purchases publish access, attribute purchases, and write cache before returning, then finish, with observation off")
    @MainActor
    func uiKitPurchasesPublishAndCacheBeforeReturnWithObservationStopped() async throws {
        try await withStoreKitSession { session in
            let context = try await captureHostedUIKitContext()

            var controllerCachedSnapshots: [Set<HostEntitlement>] = []
            let controllerAuthority = await makeLoadedHostAuthority(
                clearing: session,
                storeCachedEntitlements: { controllerCachedSnapshots.append($0) }
            )
            #expect(!controllerAuthority.isStarted)
            #expect(!controllerAuthority.has(.lifetime))
            #expect(controllerCachedSnapshots.isEmpty)

            let controllerResult = try await controllerAuthority.purchase(
                HostEntitlement.lifetime,
                confirmIn: context.rootViewController
            )

            let controllerTransaction = try requireVerifiedTransaction(
                controllerResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(HostProductIdentifier(transaction: controllerTransaction) == .lifetime)
            #expect(HostEntitlement(transaction: controllerTransaction) == .lifetime)
            #expect(!controllerAuthority.isStarted)
            #expect(controllerAuthority.has(.lifetime))
            #expect(controllerAuthority.hasActivePurchase(of: .lifetime))
            #expect(controllerCachedSnapshots.count == 1)
            #expect(controllerCachedSnapshots.last == [.lifetime])
            try #require(await waitForFinishedTransaction(controllerTransaction.id))

            var sceneCachedSnapshots: [Set<HostEntitlement>] = []
            let sceneAuthority = await makeLoadedHostAuthority(
                clearing: session,
                storeCachedEntitlements: { sceneCachedSnapshots.append($0) }
            )
            #expect(!sceneAuthority.isStarted)
            #expect(!sceneAuthority.has(.lifetime))
            #expect(sceneCachedSnapshots.isEmpty)

            let sceneResult = try await sceneAuthority.purchase(
                HostEntitlement.lifetime,
                confirmIn: context.windowScene
            )

            let sceneTransaction = try requireVerifiedTransaction(
                sceneResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(!sceneAuthority.isStarted)
            #expect(sceneAuthority.has(.lifetime))
            #expect(sceneAuthority.hasActivePurchase(of: .lifetime))
            #expect(sceneCachedSnapshots.count == 1)
            #expect(sceneCachedSnapshots.last == [.lifetime])
            try #require(await waitForFinishedTransaction(sceneTransaction.id))
        }
    }

    @Test("UIKit purchases without loaded products throw productUnavailable with the product ID on a live scene")
    @MainActor
    func uiKitScenePurchasesWithoutLoadedProductsReportExpectedProductIDs() async throws {
        let context = try await captureHostedUIKitContext()
        var cachedSnapshots: [Set<HostEntitlement>] = []
        let authority = makeHostAuthority(storeCachedEntitlements: { cachedSnapshots.append($0) })
        let options: Set<Product.PurchaseOption> = [.appAccountToken(UUID())]

        do {
            try await authority.purchase(HostFeature.export, confirmIn: context.windowScene)
            Issue.record("Expected feature purchase without loaded products to throw.")
        } catch {
            expectProductUnavailable(error, productID: HostProductIdentifier.lifetime.id)
        }

        do {
            try await authority.purchase(HostEntitlement.pro, confirmIn: context.windowScene, options: options)
            Issue.record("Expected entitlement purchase without loaded products to throw.")
        } catch {
            expectProductUnavailable(error, productID: HostProductIdentifier.yearly.id)
        }

        do {
            try await authority.purchase(
                HostProductIdentifier.yearly,
                confirmIn: context.windowScene,
                options: options
            )
            Issue.record("Expected product purchase without loaded products to throw.")
        } catch {
            expectProductUnavailable(error, productID: HostProductIdentifier.yearly.id)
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

            let sceneFeatureAuthority = await makeLoadedHostAuthority(clearing: session)
            let sceneFeatureResult = try await sceneFeatureAuthority.purchase(
                HostFeature.export,
                confirmIn: context.windowScene
            )
            try await requireVerifiedAndFinished(sceneFeatureResult, productID: HostProductIdentifier.lifetime.id)
            #expect(sceneFeatureAuthority.isEntitled(to: HostFeature.export))
            #expect(sceneFeatureAuthority.hasActivePurchase(of: .lifetime))

            let vcFeatureAuthority = await makeLoadedHostAuthority(clearing: session)
            let vcFeatureResult = try await vcFeatureAuthority.purchase(
                HostFeature.export,
                confirmIn: context.rootViewController
            )
            try await requireVerifiedAndFinished(vcFeatureResult, productID: HostProductIdentifier.lifetime.id)
            #expect(vcFeatureAuthority.isEntitled(to: HostFeature.export))
            #expect(vcFeatureAuthority.hasActivePurchase(of: .lifetime))

            let proEntitlementAuthority = await makeLoadedHostAuthority(clearing: session)
            let proEntitlementResult = try await proEntitlementAuthority.purchase(
                HostEntitlement.pro,
                confirmIn: context.windowScene
            )
            try await requireVerifiedAndFinished(proEntitlementResult, productID: HostProductIdentifier.yearly.id)
            #expect(proEntitlementAuthority.has(.pro))
            #expect(proEntitlementAuthority.hasActivePurchase(of: .yearly))

            let vcEntitlementAuthority = await makeLoadedHostAuthority(clearing: session)
            let vcEntitlementResult = try await vcEntitlementAuthority.purchase(
                HostEntitlement.pro,
                confirmIn: context.rootViewController
            )
            try await requireVerifiedAndFinished(vcEntitlementResult, productID: HostProductIdentifier.yearly.id)
            #expect(vcEntitlementAuthority.has(.pro))
            #expect(vcEntitlementAuthority.hasActivePurchase(of: .yearly))

            let vcToken = UUID()
            let vcProductAuthority = await makeLoadedHostAuthority(clearing: session)
            let vcProductResult = try await vcProductAuthority.purchase(
                HostProductIdentifier.lifetime,
                confirmIn: context.rootViewController,
                options: [.appAccountToken(vcToken)]
            )
            let vcTransaction = try await requireVerifiedAndFinished(
                vcProductResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(vcTransaction.appAccountToken == vcToken)
            #expect(vcProductAuthority.has(.lifetime))
            #expect(vcProductAuthority.hasActivePurchase(of: .lifetime))

            let sceneToken = UUID()
            let sceneProductAuthority = await makeLoadedHostAuthority(clearing: session)
            let sceneProductResult = try await sceneProductAuthority.purchase(
                HostProductIdentifier.lifetime,
                confirmIn: context.windowScene,
                options: [.appAccountToken(sceneToken)]
            )
            let sceneTransaction = try await requireVerifiedAndFinished(
                sceneProductResult,
                productID: HostProductIdentifier.lifetime.id
            )
            #expect(sceneTransaction.appAccountToken == sceneToken)
            #expect(sceneProductAuthority.has(.lifetime))
            #expect(sceneProductAuthority.hasActivePurchase(of: .lifetime))
        }
    }

    @Test("UIKit purchases handle Ask to Buy pending outcomes and map simulated StoreKit errors across both contexts")
    @MainActor
    func uiKitPurchasesHandlePendingAndMapSimulatedErrorsAcrossContexts() async throws {
        try await withStoreKitSession { session in
            let context = try await captureHostedUIKitContext()
            var cachedSnapshots: [Set<HostEntitlement>] = []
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
            session.clearTransactions()

            let scenePendingResult = try await authority.purchase(
                HostEntitlement.lifetime,
                confirmIn: context.windowScene
            )
            guard case .pending = scenePendingResult else {
                Issue.record("Expected .pending from scene purchase, got \(scenePendingResult).")
                return
            }
            #expect(!authority.has(.lifetime))
            #expect(cachedSnapshots.isEmpty)
            session.askToBuyEnabled = false
            session.clearTransactions()

            try await withSimulatedError(.generic(.userCancelled), forAPI: .purchase, in: session) {
                let vcResult = try await authority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.rootViewController
                )
                guard case .userCancelled = vcResult else {
                    Issue.record("Expected .userCancelled from view controller, got \(vcResult).")
                    return
                }

                let sceneResult = try await authority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.windowScene
                )
                guard case .userCancelled = sceneResult else {
                    Issue.record("Expected .userCancelled from scene, got \(sceneResult).")
                    return
                }
            }
            #expect(!authority.has(.lifetime))

            try await withSimulatedError(.purchase(.productUnavailable), forAPI: .purchase, in: session) {
                await #expect {
                    try await authority.purchase(
                        HostEntitlement.lifetime,
                        confirmIn: context.rootViewController
                    )
                } throws: { error in
                    guard case .purchase(.productUnavailable) = error as? EntitlementPurchaseError else {
                        return false
                    }
                    return true
                }

                await #expect {
                    try await authority.purchase(
                        HostEntitlement.lifetime,
                        confirmIn: context.windowScene
                    )
                } throws: { error in
                    guard case .purchase(.productUnavailable) = error as? EntitlementPurchaseError else {
                        return false
                    }
                    return true
                }
            }
            #expect(!authority.has(.lifetime))

            try await withSimulatedError(
                .generic(.networkError(URLError(.notConnectedToInternet))),
                forAPI: .purchase,
                in: session
            ) {
                await #expect {
                    try await authority.purchase(
                        HostEntitlement.lifetime,
                        confirmIn: context.rootViewController
                    )
                } throws: { error in
                    guard case let .storeKit(.networkError(urlError)) = error as? EntitlementPurchaseError else {
                        return false
                    }
                    return urlError.code == .notConnectedToInternet
                }

                await #expect {
                    try await authority.purchase(
                        HostEntitlement.lifetime,
                        confirmIn: context.windowScene
                    )
                } throws: { error in
                    guard case let .storeKit(.networkError(urlError)) = error as? EntitlementPurchaseError else {
                        return false
                    }
                    return urlError.code == .notConnectedToInternet
                }
            }
            #expect(!authority.has(.lifetime))
            #expect(cachedSnapshots.isEmpty)
        }
    }

    @Test("iOS 26 automatic UIKit observation reruns updateProperties, content-unavailable configuration, and button configuration after purchase")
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
                try #require(await probe.initialObservedButtonConfigured.wait())

                #expect(!probe.lastObservedEntitled)
                #expect(probe.contentUnavailableConfiguration != nil)
                #expect(probe.exportButton.isHidden)
                #expect(!probe.exportButton.isEnabled)
                #expect(!probe.observedButton.isHidden)
                #expect(probe.observedButton.isEnabled)
                #expect(!probe.lastObservedButtonEntitled)
                #expect(probe.observedButton.configuration?.title != "Export")

                let purchaseResult = try await authority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: probe
                )
                try await requireVerifiedAndFinished(purchaseResult, productID: HostProductIdentifier.lifetime.id)

                try #require(await probe.unlockedPropertiesUpdated.wait())
                try #require(await probe.unlockedContentUnavailableUpdated.wait())
                try #require(await probe.unlockedObservedButtonConfigured.wait())

                #expect(probe.lastObservedEntitled)
                #expect(probe.contentUnavailableConfiguration == nil)
                #expect(!probe.exportButton.isHidden)
                #expect(probe.exportButton.isEnabled)
                #expect(!probe.observedButton.isHidden)
                #expect(probe.observedButton.isEnabled)
                #expect(probe.lastObservedButtonEntitled)
                #expect(probe.observedButton.configuration?.title == "Export")
            }
        }
    }

    @Test("Live purchase error alert presentation presents localized failure alerts")
    @MainActor
    func livePurchaseErrorAlertPresentationHandlesFailures() async throws {
        let context = try await captureHostedUIKitContext()
        let presenter = ControlledPresentationViewController()

        try await withTemporaryWindow(rootViewController: presenter, in: context) { _ in
            let unavailableAlert = presenter.presentPurchaseError(
                .productUnavailable(productID: HostProductIdentifier.lifetime.id),
                animated: false
            )
            try #require(await presenter.waitForPresentation(of: unavailableAlert))
            #expect(presenter.presentedViewController === unavailableAlert)
            #expect(unavailableAlert.title == "Product Unavailable")
            #expect(
                unavailableAlert.message == "This purchase isn't available right now. Try again in a moment."
            )
            #expect(unavailableAlert.actions.map(\.title) == ["OK"])

            try await dismissAndWait(from: presenter)
            #expect(presenter.presentedViewController == nil)

            let unknownAlert = presenter.presentPurchaseError(
                .unknown(CancellationError()),
                animated: false
            )
            try #require(await presenter.waitForPresentation(of: unknownAlert))
            #expect(presenter.presentedViewController === unknownAlert)
            #expect(unknownAlert.title == "Something Went Wrong")
            #expect(unknownAlert.message == nil)
            #expect(unknownAlert.actions.map(\.title) == ["OK"])

            try await dismissAndWait(from: presenter)
            #expect(presenter.presentedViewController == nil)
        }
    }

    @Test("Typed AppStore subscription management compiles against the live window scene and catalog group ID")
    @MainActor
    func typedSubscriptionManagementCallShapeMatchesLiveWindowScene() async throws {
        let context = try await captureHostedUIKitContext()
        let windowScene = context.windowScene

        #expect(HostSubscriptionGroup.pro.rawValue == "20000001")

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
        let authority = makeHostAuthority(cachedEntitlements: [.lifetime])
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
                defer { presenter.releaseAllHeldPresentationCompletions() }

                let presentedSignal = HostSignal()

                paywallPresenter.presentUpgradeSheet(
                    for: HostFeature.export,
                    from: presenter,
                    authority: authority,
                    animated: false,
                    onPresented: { presentedSignal.signal() }
                )

                let sheet = try #require(presenter.presentedViewController)
                try #require(await presenter.waitForPresentation(of: sheet))

                let purchaseResult = try await authority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.windowScene
                )
                try await requireVerifiedAndFinished(purchaseResult, productID: HostProductIdentifier.lifetime.id)

                #expect(presenter.presentedViewController === sheet)

                presenter.releaseHeldPresentationCompletion(for: sheet)

                try #require(await presentedSignal.wait())
                try #require(await presenter.waitForDismissal(of: sheet))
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

                paywallPresenter.presentUpgradeSheet(
                    for: HostFeature.export,
                    from: presenter,
                    authority: authority,
                    animated: false,
                    onPresented: { presentedSignal.signal() }
                )

                try #require(await presentedSignal.wait())
                let sheet = try #require(presenter.presentedViewController)

                let lifetimePurchase = try await authority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.windowScene
                )
                try await requireVerifiedAndFinished(lifetimePurchase, productID: HostProductIdentifier.lifetime.id)

                try #require(await presenter.waitForDismissal(of: sheet))
                #expect(presenter.presentedViewController == nil)

                let unrelatedModal = UIViewController()
                try await presentAndWait(unrelatedModal, from: presenter)
                #expect(presenter.presentedViewController === unrelatedModal)

                let seasonPurchase = try await authority.purchase(
                    HostEntitlement.season,
                    confirmIn: context.windowScene
                )
                try await requireVerifiedAndFinished(seasonPurchase, productID: HostProductIdentifier.season.id)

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
                weak var weakInteractiveAuthority: EntitlementAuthority<HostEntitlement>?
                do {
                    let interactiveAuthority = await makeLoadedHostAuthority(clearing: session)
                    weakInteractiveAuthority = interactiveAuthority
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
                    #expect(presentationController.delegate === paywallPresenter)

                    paywallPresenter.presentationControllerDidDismiss(presentationController)

                    let interactiveGrantObserved = ObservationWaiter(authority: interactiveAuthority) {
                        $0.has(.lifetime) && $0.hasActivePurchase(of: .lifetime)
                    }
                    let interactiveGrant = try await interactiveAuthority.purchase(
                        HostEntitlement.lifetime,
                        confirmIn: context.windowScene
                    )
                    try await requireVerifiedAndFinished(interactiveGrant, productID: HostProductIdentifier.lifetime.id)
                    try #require(await interactiveGrantObserved.wait())
                    await Task.yield()

                    #expect(presenter.presentedViewController === interactiveSheet)
                    #expect(!interactiveSheet.isBeingDismissed)

                    try await dismissAndWait(from: presenter)
                    #expect(presenter.presentedViewController == nil)
                }

                try #require(await waitForState(true) { weakInteractiveAuthority == nil })
                withExtendedLifetime(paywallPresenter) {}

                weak var weakProgrammaticAuthority: EntitlementAuthority<HostEntitlement>?
                do {
                    let programmaticAuthority = await makeLoadedHostAuthority(clearing: session)
                    weakProgrammaticAuthority = programmaticAuthority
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

                    try await dismissAndWait(from: presenter)
                    #expect(presenter.presentedViewController == nil)

                    let modalAfterProgrammatic = UIViewController()
                    try await presentAndWait(modalAfterProgrammatic, from: presenter)

                    let programmaticGrantObserved = ObservationWaiter(authority: programmaticAuthority) {
                        $0.has(.lifetime) && $0.hasActivePurchase(of: .lifetime)
                    }
                    let programmaticGrant = try await programmaticAuthority.purchase(
                        HostEntitlement.lifetime,
                        confirmIn: context.windowScene
                    )
                    try await requireVerifiedAndFinished(
                        programmaticGrant,
                        productID: HostProductIdentifier.lifetime.id
                    )
                    try #require(await programmaticGrantObserved.wait())
                    await Task.yield()
                    #expect(presenter.presentedViewController === modalAfterProgrammatic)

                    try await dismissAndWait(from: presenter)
                    #expect(presenter.presentedViewController == nil)
                }

                try #require(await waitForState(true) { weakProgrammaticAuthority == nil })
                withExtendedLifetime(paywallPresenter) {}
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
                    let existingModal = UIViewController()
                    try await presentAndWait(existingModal, from: firstPresenter)
                    paywallPresenter.presentUpgradeSheet(
                        for: HostFeature.export,
                        from: firstPresenter,
                        authority: authority,
                        animated: false
                    )
                    #expect(firstPresenter.presentedViewController === existingModal)
                    try await dismissAndWait(from: firstPresenter)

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
                    paywallPresenter.presentUpgradeSheet(
                        for: HostFeature.export,
                        from: secondPresenter,
                        authority: authority,
                        animated: false,
                        onPresented: { secondPresented.signal() }
                    )
                    try #require(await secondPresented.wait())
                    let secondSheet = try #require(secondPresenter.presentedViewController)

                    let purchaseResult = try await authority.purchase(
                        HostEntitlement.lifetime,
                        confirmIn: context.windowScene
                    )
                    try await requireVerifiedAndFinished(purchaseResult, productID: HostProductIdentifier.lifetime.id)

                    try #require(await secondPresenter.waitForDismissal(of: secondSheet))
                    #expect(secondPresenter.presentedViewController == nil)
                    #expect(firstPresenter.presentedViewController === firstSheet)
                }
            }
        }
    }

    @Test("PaywallPresenter dismisses a tracked sheet presented from a UINavigationController child on grant")
    @MainActor
    func paywallPresenterDismissesTrackedSheetPresentedFromNavigationControllerChild() async throws {
        try await withStoreKitSession { session in
            let context = try await captureHostedUIKitContext()
            let authority = await makeLoadedHostAuthority(clearing: session)
            let paywallPresenter = PaywallPresenter()

            let childViewController = UIViewController()
            let navigationController = ControlledPresentationNavigationController(
                rootViewController: childViewController
            )

            try await withTemporaryWindow(rootViewController: navigationController, in: context) { _ in
                let existingModal = UIViewController()
                try await presentAndWait(existingModal, from: navigationController)
                paywallPresenter.presentUpgradeSheet(
                    for: HostFeature.export,
                    from: childViewController,
                    authority: authority,
                    animated: false
                )
                #expect(navigationController.presentedViewController === existingModal)
                try await dismissAndWait(from: navigationController)

                let presentedSignal = HostSignal()
                paywallPresenter.presentUpgradeSheet(
                    for: HostFeature.export,
                    from: childViewController,
                    authority: authority,
                    animated: false,
                    onPresented: { presentedSignal.signal() }
                )

                try #require(await presentedSignal.wait())
                let sheet = try #require(childViewController.presentedViewController)
                #expect(navigationController.presentedViewController === sheet)
                #expect(sheet.presentingViewController === navigationController)

                let purchaseResult = try await authority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.windowScene
                )
                try await requireVerifiedAndFinished(purchaseResult, productID: HostProductIdentifier.lifetime.id)

                try #require(await navigationController.waitForDismissal(of: sheet))
                #expect(navigationController.presentedViewController == nil)
                #expect(childViewController.presentedViewController == nil)
            }
        }
    }

    @Test("PaywallPresenter preserves an unrelated modal displayed atop or instead of a tracked sheet")
    @MainActor
    func paywallPresenterPreservesUnrelatedModalAtopOrInsteadOfTrackedSheet() async throws {
        try await withStoreKitSession { session in
            let context = try await captureHostedUIKitContext()
            let presenter = ControlledPresentationViewController()
            let paywallPresenter = PaywallPresenter()

            try await withTemporaryWindow(rootViewController: presenter, in: context) { _ in
                let topModalAuthority = await makeLoadedHostAuthority(clearing: session)
                let topPresented = HostSignal()
                paywallPresenter.presentUpgradeSheet(
                    for: HostFeature.export,
                    from: presenter,
                    authority: topModalAuthority,
                    animated: false,
                    onPresented: { topPresented.signal() }
                )

                try #require(await topPresented.wait())
                let trackedSheet = try #require(presenter.presentedViewController)

                let unrelatedTopModal = UIViewController()
                try await presentAndWait(unrelatedTopModal, from: trackedSheet)
                #expect(trackedSheet.presentedViewController === unrelatedTopModal)

                let topGrantObserved = ObservationWaiter(authority: topModalAuthority) {
                    $0.has(.lifetime) && $0.hasActivePurchase(of: .lifetime)
                }
                let topGrant = try await topModalAuthority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.windowScene
                )
                try await requireVerifiedAndFinished(topGrant, productID: HostProductIdentifier.lifetime.id)
                try #require(await topGrantObserved.wait())
                await Task.yield()

                #expect(presenter.presentedViewController === trackedSheet)
                #expect(trackedSheet.presentedViewController === unrelatedTopModal)
                #expect(!unrelatedTopModal.isBeingDismissed)

                try await dismissAndWait(from: presenter)
                #expect(presenter.presentedViewController == nil)

                let replacedAuthority = await makeLoadedHostAuthority(clearing: session)
                presenter.holdPresentationCompletion = true
                defer {
                    presenter.holdPresentationCompletion = false
                    presenter.releaseAllHeldPresentationCompletions()
                }

                paywallPresenter.presentUpgradeSheet(
                    for: HostFeature.export,
                    from: presenter,
                    authority: replacedAuthority,
                    animated: false
                )

                let replacedSheet = try #require(presenter.presentedViewController)
                try #require(await presenter.waitForPresentation(of: replacedSheet))

                let replacedGrantObserved = ObservationWaiter(authority: replacedAuthority) {
                    $0.has(.lifetime) && $0.hasActivePurchase(of: .lifetime)
                }
                let replacedGrant = try await replacedAuthority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.windowScene
                )
                try await requireVerifiedAndFinished(replacedGrant, productID: HostProductIdentifier.lifetime.id)
                try #require(await replacedGrantObserved.wait())

                presenter.holdPresentationCompletion = false
                try await dismissAndWait(from: presenter)
                let unrelatedReplacementModal = UIViewController()
                try await presentAndWait(unrelatedReplacementModal, from: presenter)

                presenter.releaseHeldPresentationCompletion(for: replacedSheet)
                await Task.yield()

                #expect(presenter.presentedViewController === unrelatedReplacementModal)
                #expect(!unrelatedReplacementModal.isBeingDismissed)
            }
        }
    }

    @Test("Temporary window harness restores host window on thrown and cancelled paths and rejects declined presentations")
    @MainActor
    func temporaryWindowRestoresOnThrownAndCancelledPathsAndDeclinedPresentationFailsCleanly() async throws {
        enum ExpectedFailure: Error {
            case simulated
        }

        let context = try await captureHostedUIKitContext()

        let detachedPresenter = UIViewController()
        await #expect(throws: HostTransitionError.presentationDeclined) {
            try await presentAndWait(UIViewController(), from: detachedPresenter)
        }

        let throwingPresenter = ControlledPresentationViewController()
        throwingPresenter.holdPresentationCompletion = true
        await #expect(throws: ExpectedFailure.simulated) {
            try await withTemporaryWindow(rootViewController: throwingPresenter, in: context) { _ in
                throwingPresenter.present(UIViewController(), animated: false)
                throw ExpectedFailure.simulated
            }
        }
        #expect(context.window.isKeyWindow)
        #expect(throwingPresenter.presentedViewController == nil)

        let cancellingPresenter = ControlledPresentationViewController()
        let cancellingTask = Task { @MainActor in
            try await withTemporaryWindow(rootViewController: cancellingPresenter, in: context) { _ in
                try await presentAndWait(UIViewController(), from: cancellingPresenter)
                withUnsafeCurrentTask { $0?.cancel() }
                try Task.checkCancellation()
            }
        }
        await #expect(throws: CancellationError.self) {
            try await cancellingTask.value
        }
        #expect(context.window.isKeyWindow)
    }

    @Test("UIKit purchases track in-flight purchase state and publish confirmation, ownership, and expiration provenance")
    @MainActor
    func uiKitPurchasesTrackInFlightStateAndPublishConfirmationAndProvenance() async throws {
        try await withStoreKitSession { session in
            let context = try await captureHostedUIKitContext()

            let unloadedAuthority = makeHostAuthority()
            let didNotifyMissing = OSAllocatedUnfairLock(initialState: false)
            withObservationTracking {
                _ = unloadedAuthority.isPurchasing
                _ = unloadedAuthority.isPurchasing(HostProductIdentifier.lifetime)
            } onChange: {
                didNotifyMissing.withLock { $0 = true }
            }

            do throws(EntitlementPurchaseError) {
                try await unloadedAuthority.purchase(
                    HostEntitlement.lifetime,
                    confirmIn: context.windowScene
                )
                Issue.record("Expected unloaded product purchase to throw.")
            } catch {
                expectProductUnavailable(error, productID: HostProductIdentifier.lifetime.id)
            }
            #expect(!didNotifyMissing.withLock { $0 })
            #expect(!unloadedAuthority.isPurchasing)
            #expect(!unloadedAuthority.isPurchasing(HostProductIdentifier.lifetime))

            var observedInFlightLifetime = false
            var observedInFlightMonthly = false
            let authorityReference = AuthorityReference<HostEntitlement>()
            let authority = makeHostAuthority(
                shouldLoadCurrentEntitlementsFromStoreKit: {
                    if let current = authorityReference.authority {
                        if current.isPurchasing(HostProductIdentifier.lifetime) {
                            observedInFlightLifetime = current.isPurchasing
                                && current.isPurchasing(HostEntitlement.lifetime)
                                && current.isPurchasing(HostFeature.export)
                                && !current.isPurchasing(HostProductIdentifier.monthly)
                        }
                        if current.isPurchasing(HostProductIdentifier.monthly) {
                            observedInFlightMonthly = current.isPurchasing
                                && !current.isPurchasing(HostProductIdentifier.lifetime)
                        }
                    }
                    return true
                }
            )
            authorityReference.authority = authority
            await authority.refreshProducts()
            #expect(!authority.hasConfirmedEntitlements)

            let didNotifyVCPurchase = OSAllocatedUnfairLock(initialState: false)
            withObservationTracking {
                _ = authority.isPurchasing
            } onChange: {
                didNotifyVCPurchase.withLock { $0 = true }
            }
            let lifetimeResult = try await authority.purchase(
                HostEntitlement.lifetime,
                confirmIn: context.rootViewController
            )
            try await requireVerifiedAndFinished(lifetimeResult, productID: HostProductIdentifier.lifetime.id)
            #expect(didNotifyVCPurchase.withLock { $0 })
            #expect(observedInFlightLifetime)
            #expect(!authority.isPurchasing)
            #expect(!authority.isPurchasing(HostProductIdentifier.lifetime))
            #expect(authority.hasConfirmedEntitlements)
            #expect(authority.ownershipTypes(for: HostProductIdentifier.lifetime) == [.purchased])
            #expect(authority.ownershipTypes(for: HostEntitlement.lifetime) == [.purchased])
            #expect(!authority.isFamilyShared(.lifetime))
            #expect(authority.expirationDate(for: .lifetime) == nil)

            let didNotifyScenePurchase = OSAllocatedUnfairLock(initialState: false)
            withObservationTracking {
                _ = authority.isPurchasing
            } onChange: {
                didNotifyScenePurchase.withLock { $0 = true }
            }
            let monthlyResult = try await authority.purchase(
                HostProductIdentifier.monthly,
                confirmIn: context.windowScene
            )
            let monthlyTransaction = try await requireVerifiedAndFinished(
                monthlyResult,
                productID: HostProductIdentifier.monthly.id
            )
            #expect(didNotifyScenePurchase.withLock { $0 })
            #expect(observedInFlightMonthly)
            #expect(!authority.isPurchasing)
            #expect(!authority.isPurchasing(HostProductIdentifier.monthly))
            #expect(authority.ownershipTypes(for: HostProductIdentifier.monthly) == [.purchased])
            #expect(authority.ownershipTypes(for: HostEntitlement.pro) == [.purchased])
            #expect(!authority.isFamilyShared(.pro))
            #expect(authority.expirationDate(for: .monthly) == monthlyTransaction.expirationDate)

            try await withSimulatedError(.generic(.userCancelled), forAPI: .purchase, in: session) {
                let cancelled = try await authority.purchase(
                    HostProductIdentifier.yearly,
                    confirmIn: context.windowScene
                )
                if case .userCancelled = cancelled {
                    // Expected
                } else {
                    Issue.record("Expected .userCancelled, got \(cancelled).")
                }
            }
            #expect(!authority.isPurchasing)
            #expect(!authority.isPurchasing(HostProductIdentifier.yearly))

            try await withSimulatedError(.purchase(.productUnavailable), forAPI: .purchase, in: session) {
                await #expect {
                    try await authority.purchase(
                        HostProductIdentifier.yearly,
                        confirmIn: context.rootViewController
                    )
                } throws: { error in
                    guard case .purchase(.productUnavailable) = error as? EntitlementPurchaseError else {
                        return false
                    }
                    return true
                }
            }
            #expect(!authority.isPurchasing)
            #expect(!authority.isPurchasing(HostProductIdentifier.yearly))
        }
    }

    private func expectProductUnavailable(_ error: EntitlementPurchaseError, productID: String) {
        guard case let .productUnavailable(productID: actualProductID) = error else {
            Issue.record("Expected a product-unavailable error, got \(error).")
            return
        }
        #expect(actualProductID == productID)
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

private enum HostTransitionError: Error {
    case presentationDeclined
    case presentationTimedOut
    case dismissalTimedOut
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

    defer {
        if let controlled = rootViewController as? ControlledPresentationViewController {
            controlled.releaseAllHeldPresentationCompletions()
        }
        window.isHidden = true
        window.rootViewController = nil
        context.window.makeKeyAndVisible()
    }

    var caughtError: (any Error)?
    do {
        try await body(window)
    } catch {
        caughtError = error
    }

    if let controlled = rootViewController as? ControlledPresentationViewController {
        controlled.releaseAllHeldPresentationCompletions()
    }

    if rootViewController.presentedViewController != nil {
        if Task.isCancelled {
            rootViewController.dismiss(animated: false)
        } else {
            do {
                try await dismissAndWait(from: rootViewController, timeout: .seconds(5))
            } catch {
                rootViewController.dismiss(animated: false)
            }
        }
    }

    if let caughtError {
        throw caughtError
    }
}

@MainActor
private func isTransitioning(_ viewController: UIViewController) -> Bool {
    if viewController.isBeingPresented
        || viewController.isBeingDismissed
        || viewController.transitionCoordinator != nil
    {
        return true
    }
    if let presented = viewController.presentedViewController {
        return presented.isBeingPresented
            || presented.isBeingDismissed
            || presented.transitionCoordinator != nil
    }
    return false
}

@MainActor
private func waitForTransitionIdle(
    on viewController: UIViewController,
    timeout: Duration = .seconds(15)
) async -> Bool {
    if !isTransitioning(viewController) {
        return true
    }
    if let coordinator = viewController.transitionCoordinator
        ?? viewController.presentedViewController?.transitionCoordinator
    {
        let completed = HostSignal()
        let accepted = coordinator.animate(alongsideTransition: nil) { _ in
            completed.signal()
        }
        if accepted {
            _ = await completed.wait(timeout: timeout)
        }
    }
    return (try? await waitForState(false, timeout: timeout, pollInterval: .milliseconds(20)) {
        isTransitioning(viewController)
    }) ?? false
}

@MainActor
private func presentAndWait(
    _ viewController: UIViewController,
    from presenter: UIViewController,
    timeout: Duration = .seconds(15)
) async throws {
    try Task.checkCancellation()
    guard await waitForTransitionIdle(on: presenter, timeout: timeout) else {
        if Task.isCancelled {
            throw CancellationError()
        }
        throw HostTransitionError.presentationTimedOut
    }

    let completed = HostSignal()
    presenter.present(viewController, animated: false) {
        completed.signal()
    }

    guard presenter.presentedViewController === viewController || viewController.presentingViewController != nil else {
        throw HostTransitionError.presentationDeclined
    }

    guard await completed.wait(timeout: timeout) else {
        if Task.isCancelled {
            throw CancellationError()
        }
        throw HostTransitionError.presentationTimedOut
    }
}

@MainActor
private func dismissAndWait(
    from presenter: UIViewController,
    timeout: Duration = .seconds(15)
) async throws {
    try Task.checkCancellation()
    guard await waitForTransitionIdle(on: presenter, timeout: timeout) else {
        if Task.isCancelled {
            throw CancellationError()
        }
        throw HostTransitionError.dismissalTimedOut
    }

    guard presenter.presentedViewController != nil else {
        return
    }

    let completed = HostSignal()
    presenter.dismiss(animated: false) {
        completed.signal()
    }

    guard await completed.wait(timeout: timeout) else {
        if Task.isCancelled {
            throw CancellationError()
        }
        if presenter.presentedViewController == nil {
            return
        }
        throw HostTransitionError.dismissalTimedOut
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
        if Task.isCancelled {
            return false
        }
        let id = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if isSignalled {
                    continuation.resume(returning: true)
                    return
                }
                if Task.isCancelled {
                    continuation.resume(returning: false)
                    return
                }
                let timeoutTask = Task { @MainActor [weak self] in
                    do {
                        try await Task.sleep(for: timeout)
                    } catch {
                        return
                    }
                    self?.resolveWaiter(id: id, matched: false)
                }
                waiters[id] = (continuation, timeoutTask)
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.resolveWaiter(id: id, matched: false)
            }
        }
    }

    private func resolveWaiter(id: UUID, matched: Bool) {
        guard let waiter = waiters.removeValue(forKey: id) else {
            return
        }
        waiter.timeout.cancel()
        waiter.continuation.resume(returning: matched)
    }
}

@MainActor
private final class ObservationProbeViewController: UIViewController {
    private let entitlementAuthority: EntitlementAuthority<HostEntitlement>
    let exportButton = UIButton(configuration: .filled())
    let observedButton = UIButton(configuration: .filled())

    let initialPropertiesUpdated = HostSignal()
    let unlockedPropertiesUpdated = HostSignal()
    let initialContentUnavailableUpdated = HostSignal()
    let unlockedContentUnavailableUpdated = HostSignal()
    let initialObservedButtonConfigured = HostSignal()
    let unlockedObservedButtonConfigured = HostSignal()

    private(set) var lastObservedEntitled = false
    private(set) var lastObservedButtonEntitled = false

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
        observedButton.translatesAutoresizingMaskIntoConstraints = false

        observedButton.configurationUpdateHandler = { [weak self] button in
            guard let self else {
                return
            }
            let entitled = entitlementAuthority.isEntitled(to: HostFeature.export)
            lastObservedButtonEntitled = entitled
            var configuration = button.configuration ?? .filled()
            if entitled {
                configuration.title = "Export"
            } else if let price = entitlementAuthority.product(for: HostFeature.export)?.displayPrice {
                configuration.title = "Upgrade — \(price)"
            } else {
                configuration.title = "Upgrade"
            }
            button.configuration = configuration
            initialObservedButtonConfigured.signal()
            if entitled {
                unlockedObservedButtonConfigured.signal()
            }
        }

        view.addSubview(exportButton)
        view.addSubview(observedButton)
        NSLayoutConstraint.activate([
            exportButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            exportButton.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            observedButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            observedButton.topAnchor.constraint(equalTo: exportButton.bottomAnchor, constant: 16),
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

    private var presentationSignals: [ObjectIdentifier: HostSignal] = [:]
    private var dismissalSignals: [ObjectIdentifier: HostSignal] = [:]
    private var heldCompletions: [ObjectIdentifier: () -> Void] = [:]

    override func present(
        _ viewControllerToPresent: UIViewController,
        animated flag: Bool,
        completion: (() -> Void)? = nil
    ) {
        let key = ObjectIdentifier(viewControllerToPresent)
        let signal = presentationSignal(for: key)
        guard holdPresentationCompletion else {
            super.present(viewControllerToPresent, animated: flag) {
                completion?()
                signal.signal()
            }
            return
        }
        heldCompletions[key] = completion
        super.present(viewControllerToPresent, animated: flag) {
            signal.signal()
        }
    }

    override func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
        let dismissedKey = presentedViewController.map(ObjectIdentifier.init)
        let signal = dismissedKey.map { dismissalSignal(for: $0) }
        super.dismiss(animated: flag) {
            completion?()
            signal?.signal()
        }
    }

    func waitForPresentation(of viewController: UIViewController, timeout: Duration = .seconds(15)) async -> Bool {
        await presentationSignal(for: ObjectIdentifier(viewController)).wait(timeout: timeout)
    }

    func waitForDismissal(of viewController: UIViewController, timeout: Duration = .seconds(15)) async -> Bool {
        await dismissalSignal(for: ObjectIdentifier(viewController)).wait(timeout: timeout)
    }

    func releaseHeldPresentationCompletion(for viewController: UIViewController) {
        let completion = heldCompletions.removeValue(forKey: ObjectIdentifier(viewController))
        completion?()
    }

    func releaseAllHeldPresentationCompletions() {
        let completions = Array(heldCompletions.values)
        heldCompletions.removeAll()
        for completion in completions {
            completion()
        }
    }

    private func presentationSignal(for key: ObjectIdentifier) -> HostSignal {
        if let existing = presentationSignals[key] {
            return existing
        }
        let signal = HostSignal()
        presentationSignals[key] = signal
        return signal
    }

    private func dismissalSignal(for key: ObjectIdentifier) -> HostSignal {
        if let existing = dismissalSignals[key] {
            return existing
        }
        let signal = HostSignal()
        dismissalSignals[key] = signal
        return signal
    }
}

@MainActor
private final class ControlledPresentationNavigationController: UINavigationController {
    private var dismissalSignals: [ObjectIdentifier: HostSignal] = [:]

    override func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
        let dismissedKey = presentedViewController.map(ObjectIdentifier.init)
        let signal = dismissedKey.map { dismissalSignal(for: $0) }
        super.dismiss(animated: flag) {
            completion?()
            signal?.signal()
        }
    }

    func waitForDismissal(of viewController: UIViewController, timeout: Duration = .seconds(15)) async -> Bool {
        await dismissalSignal(for: ObjectIdentifier(viewController)).wait(timeout: timeout)
    }

    private func dismissalSignal(for key: ObjectIdentifier) -> HostSignal {
        if let existing = dismissalSignals[key] {
            return existing
        }
        let signal = HostSignal()
        dismissalSignals[key] = signal
        return signal
    }
}
