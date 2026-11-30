//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import EntitlementsUI
import Observation
import StoreKit
import SwiftUI
import UIKit

/// Presents a hosted `ProductView` upgrade sheet from UIKit and dismisses it automatically when an entitlement grant
/// unlocks the feature.
///
/// The caller, such as a scene coordinator or owning view controller, owns scene routing and presenter readiness.
/// Call `presentUpgradeSheet(for:from:authority:animated:onPresented:)` only from a presenter attached to a window
/// when neither the presenter nor an ancestor presentation owner is already presenting another modal. Presenting
/// from a child view controller inside a `UINavigationController` or `UITabBarController` is supported.
/// `PaywallPresenter` tracks UIKit's actual presentation owner, dismisses only that sheet while it remains presented
/// with no modal above it, and never walks the presentation stack or dismisses modals it did not present.
@MainActor
final class PaywallPresenter: NSObject, UISheetPresentationControllerDelegate {
    private final class ActivePresentation {
        enum Phase {
            case presenting
            case presentingPendingDismissal
            case presented
        }

        weak var sheet: UIViewController?
        weak var presentationOwner: UIViewController?
        weak var window: UIWindow?
        var observationTask: Task<Void, Never>?
        var phase: Phase = .presenting

        init(sheet: UIViewController, window: UIWindow) {
            self.sheet = sheet
            self.window = window
        }

        deinit {
            observationTask?.cancel()
        }
    }

    var onEntitlementGrantHandled: (@MainActor () -> Void)?
    var onObservationEnded: (@MainActor () -> Void)?

    private var activePresentation: ActivePresentation?

    /// Presents a hosted `ProductView` sheet for `feature` from `presenter` and observes `authority` to dismiss the
    /// sheet once `feature` becomes entitled.
    ///
    /// Does nothing if `feature` is already entitled, `presenter` is not in a window, or `presenter` (or an ancestor
    /// presentation owner) is already presenting another view controller.
    func presentUpgradeSheet<Feature: EntitlementFeature>(
        for feature: Feature,
        from presenter: UIViewController,
        authority: EntitlementAuthority<Feature.Entitlement>,
        animated: Bool = true,
        onPresented: (@MainActor () -> Void)? = nil
    ) where Feature.AlternativeCondition == Never {
        guard !authority.isEntitled(to: feature) else {
            return
        }
        guard let window = presenter.viewIfLoaded?.window,
              presenter.presentedViewController == nil
        else {
            return
        }

        // Release any prior observation before starting a second presentation.
        if let activePresentation {
            releasePresentation(activePresentation)
        }

        // Use `.environment(authority)`, never `.entitlementAuthority(authority)`, so the UIKit app keeps single
        // start/stop lifecycle ownership.
        let sheet = DismissTrackingHostingController(
            rootView: ProductView(for: feature)
                .padding()
                .onInAppPurchaseCompletion(with: authority)
                .environment(authority)
        )
        if let sheetPresentation = sheet.sheetPresentationController {
            sheetPresentation.detents = [.medium()]
            sheetPresentation.delegate = self
        } else {
            sheet.presentationController?.delegate = self
        }

        let presentation = ActivePresentation(sheet: sheet, window: window)
        sheet.onDismissed = { [weak self, weak presentation] in
            guard let presentation else {
                return
            }
            self?.releasePresentation(presentation)
        }
        activePresentation = presentation

        presenter.present(sheet, animated: animated) { [weak self, weak presentation] in
            onPresented?()
            guard let presentation else {
                return
            }
            self?.handlePresentationCompleted(presentation, animated: animated)
        }

        // If UIKit declined presentation, clear state immediately without retaining an observation.
        // Record UIKit's actual presentation owner because presenting from a child view controller (such as inside a
        // `UINavigationController` or `UITabBarController`) forwards ownership to an ancestor.
        guard presenter.presentedViewController === sheet,
              let presentationOwner = sheet.presentingViewController,
              presentationOwner.presentedViewController === sheet,
              presentationOwner.viewIfLoaded?.window === window
        else {
            releasePresentation(presentation)
            return
        }
        guard activePresentation === presentation else {
            return
        }
        presentation.presentationOwner = presentationOwner

        presentation.observationTask = Task { @MainActor [weak self, weak presentation, weak authority] in
            defer { self?.onObservationEnded?() }
            for await isEntitled in Observations({
                authority?.isEntitled(to: feature) ?? false
            }) {
                guard !Task.isCancelled, authority != nil, let presentation else {
                    return
                }
                if isEntitled {
                    self?.handleEntitlementGrant(for: presentation, animated: animated)
                    return
                }
            }
        }
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        guard let presentation = activePresentation,
              presentation.sheet === presentationController.presentedViewController
        else {
            return
        }
        releasePresentation(presentation)
    }

    private func handlePresentationCompleted(_ presentation: ActivePresentation, animated: Bool) {
        guard activePresentation === presentation else {
            return
        }
        switch presentation.phase {
        case .presenting:
            presentation.phase = .presented
        case .presentingPendingDismissal:
            dismissTrackedSheet(presentation, animated: animated)
        case .presented:
            break
        }
    }

    private func handleEntitlementGrant(for presentation: ActivePresentation, animated: Bool) {
        guard activePresentation === presentation else {
            return
        }
        presentation.observationTask?.cancel()
        presentation.observationTask = nil
        switch presentation.phase {
        case .presenting:
            presentation.phase = .presentingPendingDismissal
        case .presentingPendingDismissal:
            break
        case .presented:
            dismissTrackedSheet(presentation, animated: animated)
        }
        onEntitlementGrantHandled?()
    }

    private func dismissTrackedSheet(_ presentation: ActivePresentation, animated: Bool) {
        guard activePresentation === presentation else {
            return
        }
        releasePresentation(presentation)
        guard let sheet = presentation.sheet,
              let presentationOwner = presentation.presentationOwner,
              let window = presentation.window,
              presentationOwner.viewIfLoaded?.window === window,
              sheet.presentingViewController === presentationOwner,
              presentationOwner.presentedViewController === sheet,
              sheet.presentedViewController == nil,
              !sheet.isBeingDismissed
        else {
            return
        }
        presentationOwner.dismiss(animated: animated)
    }

    private func releasePresentation(_ presentation: ActivePresentation) {
        guard activePresentation === presentation else {
            return
        }
        presentation.observationTask?.cancel()
        presentation.observationTask = nil
        activePresentation = nil
    }
}

@MainActor
private final class DismissTrackingHostingController<Content: View>: UIHostingController<Content> {
    var onDismissed: (@MainActor () -> Void)?

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed {
            onDismissed?()
        }
    }
}
