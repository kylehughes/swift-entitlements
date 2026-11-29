//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Foundation
import StoreKit

/// Describes a purchase failure in terms suitable for SwiftUI, UIKit, and AppKit error presentation.
public enum EntitlementPurchaseError {
    /// The requested entitlement-backed product is not loaded.
    ///
    /// - Parameter productName: The product name interpolated into the localized failure reason. Uses the
    ///   entitlement's `title` for entitlement or feature purchases, or the raw identifier for product-identifier
    ///   purchases.
    case productUnavailable(productName: String)

    /// A StoreKit-specific purchase failure.
    ///
    /// `LocalizedError` properties forward from the wrapped StoreKit error.
    case storeKit(StoreKitFailure)

    /// A purchase failure that cannot be classified more specifically.
    ///
    /// Preserves the unrecognized error thrown during purchase so apps can log or inspect it. Localized presentation
    /// uses a generic title with no failure reason, help anchor, or recovery suggestion.
    case unknown(any Error)
}

extension EntitlementPurchaseError: LocalizedError {
    /// A localized description of the purchase error.
    ///
    /// Returns a localized title for `.productUnavailable` and `.unknown`. For `.storeKit`, forwards the underlying
    /// StoreKit error's `errorDescription`, which may be `nil`. Alert helpers fall back to the generic localized title
    /// when `errorDescription` is `nil`.
    public var errorDescription: String? {
        switch self {
        case .productUnavailable: String.productUnavailableTitle
        case let .storeKit(error): error.errorDescription
        case .unknown: String.somethingWentWrongTitle
        }
    }

    /// A localized failure reason for the purchase error.
    ///
    /// Interpolates `productName` for `.productUnavailable`, forwards from StoreKit for `.storeKit`, and returns `nil`
    /// for `.unknown`.
    public var failureReason: String? {
        switch self {
        case let .productUnavailable(productName): String.productUnavailableReason(productName: productName)
        case let .storeKit(error): error.failureReason
        case .unknown: nil
        }
    }

    /// A localized help anchor for the purchase error.
    ///
    /// Forwards from StoreKit for `.storeKit` and returns `nil` for `.productUnavailable` and `.unknown`.
    public var helpAnchor: String? {
        switch self {
        case .productUnavailable: nil
        case let .storeKit(error): error.helpAnchor
        case .unknown: nil
        }
    }

    /// A localized recovery suggestion for the purchase error.
    ///
    /// Returns a localized retry suggestion for `.productUnavailable`, forwards from StoreKit for `.storeKit`, and
    /// returns `nil` for `.unknown`.
    public var recoverySuggestion: String? {
        switch self {
        case .productUnavailable: String.productUnavailableRecoverySuggestion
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

    /// Describes StoreKit errors that can occur while purchasing an entitlement-backed product.
    public enum StoreKitFailure {
        /// A StoreKit product purchase error.
        case purchase(Product.PurchaseError)

        /// A general StoreKit error.
        case store(StoreKitError)
    }
}

extension EntitlementPurchaseError.StoreKitFailure: LocalizedError {
    /// A localized description of the StoreKit purchase error.
    public var errorDescription: String? {
        switch self {
        case let .purchase(error): error.errorDescription
        case let .store(error): error.errorDescription
        }
    }

    /// A localized failure reason for the StoreKit purchase error.
    public var failureReason: String? {
        switch self {
        case let .purchase(error): error.failureReason
        case let .store(error): error.failureReason
        }
    }

    /// A localized help anchor for the StoreKit purchase error.
    public var helpAnchor: String? {
        switch self {
        case let .purchase(error): error.helpAnchor
        case let .store(error): error.helpAnchor
        }
    }

    /// A localized recovery suggestion for the StoreKit purchase error.
    public var recoverySuggestion: String? {
        switch self {
        case let .purchase(error): error.recoverySuggestion
        case let .store(error): error.recoverySuggestion
        }
    }
}

extension String {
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

    fileprivate static func productUnavailableReason(productName: String) -> String {
        String(
            localized: "\(productName) is not available for purchase right now.",
            bundle: .module,
            comment: "Failure reason shown when an in-app purchase is unavailable. The placeholder is the product or entitlement name (such as Pro), or a raw product identifier when buying by ID."
        )
    }
}
