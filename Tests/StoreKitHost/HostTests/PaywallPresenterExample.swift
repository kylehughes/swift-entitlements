//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import EntitlementsUI
import StoreKit
import SwiftUI
import UIKit

/// Presents a hosted `ProductView` upgrade sheet from UIKit and dismisses it automatically when an entitlement grant
/// unlocks the feature.
///
/// The caller (such as a scene coordinator or owning view controller) owns scene routing and presenter readiness:
/// invoke `presentUpgradeSheet(for:from:authority:animated:onPresented:)` only from a presenter attached to a window
/// that is not already presenting another modal. `PaywallPresenter` never walks the presentation stack or dismisses
/// modals it did not present.
@MainActor
final class PaywallPresenter: NSObject, UISheetPresentationControllerDelegate {
    private final class ActivePresentation {
        weak var sheet: UIViewController?
        weak var presenter: UIViewController?
        var cancelObservation: (@MainActor () -> Void)?
        var isPresenting = true
        var didHandleGrant = false
        var shouldDismissWhenPresented = false

        init(sheet: UIViewController, presenter: UIViewController) {
            self.sheet = sheet
            self.presenter = presenter
        }
    }

    private var activePresentation: ActivePresentation?

    /// Presents a hosted `ProductView` sheet for `feature` from `presenter` and observes `authority` to dismiss the
    /// sheet once `feature` becomes entitled.
    ///
    /// Does nothing if `feature` is already entitled, `presenter` is not in a window, or `presenter` is already
    /// presenting another view controller.
    func presentUpgradeSheet<Feature: EntitlementFeature>(
        for feature: Feature,
        from presenter: UIViewController,
        authority: EntitlementAuthority<Feature.Entitlement>,
        animated: Bool = true,
        onPresented: (@MainActor () -> Void)? = nil
    ) {
        // Account for `observeState(_:)`'s synchronous initial call so an already-entitled feature never creates or
        // presents a paywall.
        guard authority.isNotEntitled(to: feature) else {
            return
        }
        guard presenter.viewIfLoaded?.window != nil,
              presenter.presentedViewController == nil
        else {
            return
        }

        // Release any prior observation before starting a second presentation.
        releaseActivePresentation()

        // Use `.environment(authority)`, never `.entitlementAuthority(authority)`, so the UIKit app keeps single
        // start/stop lifecycle ownership.
        let sheet = DismissTrackingHostingController(
            rootView: ProductView(for: feature)
                .padding()
                .environment(authority)
        )
        sheet.sizingOptions = [.intrinsicContentSize]
        if let sheetPresentation = sheet.sheetPresentationController {
            sheetPresentation.detents = [.medium()]
            sheetPresentation.delegate = self
        } else {
            sheet.presentationController?.delegate = self
        }

        let presentation = ActivePresentation(sheet: sheet, presenter: presenter)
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
        guard presenter.presentedViewController === sheet else {
            releasePresentation(presentation)
            return
        }

        let observation = authority.observeState { [weak self, weak presentation] authority in
            guard authority.isEntitled(to: feature), let presentation else {
                return
            }
            self?.handleEntitlementGrant(for: presentation, animated: animated)
        }
        if activePresentation === presentation, !presentation.didHandleGrant {
            presentation.cancelObservation = {
                observation.cancel()
            }
        } else {
            observation.cancel()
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
        presentation.isPresenting = false
        if presentation.shouldDismissWhenPresented {
            dismissTrackedSheet(presentation, animated: animated)
        }
    }

    private func handleEntitlementGrant(for presentation: ActivePresentation, animated: Bool) {
        guard activePresentation === presentation else {
            return
        }
        presentation.didHandleGrant = true
        presentation.cancelObservation?()
        presentation.cancelObservation = nil
        if presentation.isPresenting {
            presentation.shouldDismissWhenPresented = true
        } else {
            dismissTrackedSheet(presentation, animated: animated)
        }
    }

    private func dismissTrackedSheet(_ presentation: ActivePresentation, animated: Bool) {
        guard activePresentation === presentation else {
            return
        }
        releasePresentation(presentation)
        guard let sheet = presentation.sheet,
              let presenter = presentation.presenter,
              sheet.presentingViewController === presenter,
              presenter.presentedViewController === sheet,
              !sheet.isBeingDismissed
        else {
            return
        }
        presenter.dismiss(animated: animated)
    }

    private func releasePresentation(_ presentation: ActivePresentation) {
        guard activePresentation === presentation else {
            return
        }
        presentation.cancelObservation?()
        presentation.cancelObservation = nil
        activePresentation = nil
    }

    private func releaseActivePresentation() {
        guard let presentation = activePresentation else {
            return
        }
        releasePresentation(presentation)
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
