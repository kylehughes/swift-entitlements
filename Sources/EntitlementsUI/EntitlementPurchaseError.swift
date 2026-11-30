//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

public import Foundation
public import StoreKit

/// Describes a purchase failure in terms suitable for SwiftUI, UIKit, and AppKit error presentation.
public enum EntitlementPurchaseError: LocalizedError {
    /// The requested product is not loaded in the authority.
    ///
    /// `productID` is intended for logging and diagnostics, not user-facing display.
    ///
    /// - Parameter productID: The raw StoreKit product identifier that was not loaded.
    case productUnavailable(productID: String)

    /// A StoreKit product purchase error.
    case purchase(Product.PurchaseError)

    /// A general StoreKit error.
    case storeKit(StoreKitError)

    /// A purchase failure that cannot be classified more specifically.
    ///
    /// Preserves the unrecognized error thrown during purchase so apps can log or inspect it. Localized presentation
    /// uses a generic title with no failure reason, help anchor, or recovery suggestion.
    case unknown(any Error)

    /// A localized description of the purchase error.
    public var errorDescription: String? {
        switch self {
        case .productUnavailable: String.productUnavailableTitle
        case let .purchase(error): error.errorDescription
        case let .storeKit(error): error.errorDescription
        case .unknown: String.somethingWentWrongTitle
        }
    }

    /// A localized failure reason for the purchase error.
    public var failureReason: String? {
        switch self {
        case .productUnavailable: String.productUnavailableReason
        case let .purchase(error): error.failureReason
        case let .storeKit(error): error.failureReason
        case .unknown: nil
        }
    }

    /// A localized help anchor for the purchase error.
    public var helpAnchor: String? {
        switch self {
        case .productUnavailable: nil
        case let .purchase(error): error.helpAnchor
        case let .storeKit(error): error.helpAnchor
        case .unknown: nil
        }
    }

    /// A localized recovery suggestion for the purchase error.
    public var recoverySuggestion: String? {
        switch self {
        case .productUnavailable: String.productUnavailableRecoverySuggestion
        case let .purchase(error): error.recoverySuggestion
        case let .storeKit(error): error.recoverySuggestion
        case .unknown: nil
        }
    }
}

extension EntitlementPurchaseError {
    var alertTitle: String {
        errorDescription ?? String.somethingWentWrongTitle
    }

    var alertMessage: String? {
        switch (failureReason, recoverySuggestion) {
        case let (reason?, suggestion?) where !reason.isEmpty && !suggestion.isEmpty:
            "\(reason) \(suggestion)"
        case let (reason?, _) where !reason.isEmpty:
            reason
        case let (_, suggestion?) where !suggestion.isEmpty:
            suggestion
        default:
            nil
        }
    }
}

extension String {
    fileprivate static let productUnavailableReason = String(
        localized: "This purchase isn't available right now.",
        bundle: .module,
        comment: "Failure reason shown when an in-app purchase is unavailable."
    )

    fileprivate static let productUnavailableRecoverySuggestion = String(
        localized: "Try again in a moment.",
        bundle: .module,
        comment: "Recovery suggestion shown when an in-app purchase is unavailable."
    )

    fileprivate static let productUnavailableTitle = String(
        localized: "Product Unavailable",
        bundle: .module,
        comment: "Alert title shown when an in-app purchase is unavailable."
    )

    fileprivate static let somethingWentWrongTitle = String(
        localized: "Something Went Wrong",
        bundle: .module,
        comment: "Fallback alert title shown when a purchase fails without a specific error description."
    )
}
