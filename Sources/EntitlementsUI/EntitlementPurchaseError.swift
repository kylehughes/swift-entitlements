//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Foundation
import StoreKit

/// Describes a purchase failure in terms suitable for SwiftUI error presentation.
public enum EntitlementPurchaseError {
    /// The requested entitlement-backed product is not loaded.
    case productUnavailable(String)

    /// A StoreKit-specific purchase failure.
    case storeKit(StoreKit)

    /// A purchase failure that cannot be classified more specifically.
    case unknown
}

extension EntitlementPurchaseError: LocalizedError {
    /// A localized description of the purchase error.
    @inlinable
    public var errorDescription: String? {
        switch self {
        case .productUnavailable: String.productUnavailableTitle
        case let .storeKit(error): error.errorDescription
        case .unknown: String.somethingWentWrongTitle
        }
    }

    /// A localized failure reason for the purchase error.
    @inlinable
    public var failureReason: String? {
        switch self {
        case let .productUnavailable(productName): String(format: String.productUnavailableReasonFormat, productName)
        case let .storeKit(error): error.failureReason
        case .unknown: nil
        }
    }

    /// A localized help anchor for the purchase error.
    @inlinable
    public var helpAnchor: String? {
        switch self {
        case .productUnavailable: nil
        case let .storeKit(error): error.helpAnchor
        case .unknown: nil
        }
    }

    /// A localized recovery suggestion for the purchase error.
    @inlinable
    public var recoverySuggestion: String? {
        switch self {
        case .productUnavailable: String.productUnavailableRecoverySuggestion
        case let .storeKit(error): error.recoverySuggestion
        case .unknown: nil
        }
    }
}

extension EntitlementPurchaseError {
    /// Describes StoreKit errors that can occur while purchasing an entitlement-backed product.
    public enum StoreKit {
        /// A StoreKit product purchase error.
        case productPurchaseError(Product.PurchaseError)

        /// A general StoreKit error.
        case storeKitError(StoreKitError)
    }
}

extension EntitlementPurchaseError.StoreKit: LocalizedError {
    /// A localized description of the StoreKit purchase error.
    @inlinable
    public var errorDescription: String? {
        switch self {
        case let .productPurchaseError(error): error.errorDescription
        case let .storeKitError(error): error.errorDescription
        }
    }

    /// A localized failure reason for the StoreKit purchase error.
    @inlinable
    public var failureReason: String? {
        switch self {
        case let .productPurchaseError(error): error.failureReason
        case let .storeKitError(error): error.failureReason
        }
    }

    /// A localized help anchor for the StoreKit purchase error.
    @inlinable
    public var helpAnchor: String? {
        switch self {
        case let .productPurchaseError(error): error.helpAnchor
        case let .storeKitError(error): error.helpAnchor
        }
    }

    /// A localized recovery suggestion for the StoreKit purchase error.
    @inlinable
    public var recoverySuggestion: String? {
        switch self {
        case let .productPurchaseError(error): error.recoverySuggestion
        case let .storeKitError(error): error.recoverySuggestion
        }
    }
}

extension String {
    @usableFromInline
    static let productUnavailableReasonFormat = String(
        localized: "No product is loaded for %@.",
        bundle: .module,
        comment: "Failure reason shown when an entitlement-backed product cannot be purchased."
    )

    @usableFromInline
    static let productUnavailableRecoverySuggestion = String(
        localized: "Try again after product loading finishes.",
        bundle: .module,
        comment: "Recovery suggestion shown when an entitlement-backed product cannot be purchased."
    )

    @usableFromInline
    static let productUnavailableTitle = String(
        localized: "Product Unavailable",
        bundle: .module,
        comment: "Title of purchase error shown when an entitlement-backed product cannot be purchased."
    )

    @usableFromInline
    static let somethingWentWrongTitle = String(
        localized: "Something Went Wrong",
        bundle: .module,
        comment: "Title of generic purchase error alert or message."
    )
}
