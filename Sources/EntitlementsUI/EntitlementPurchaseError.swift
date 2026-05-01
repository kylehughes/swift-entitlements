//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import StoreKit

/// Describes a purchase failure in terms suitable for SwiftUI error presentation.
public enum EntitlementPurchaseError {
    case storeKit(StoreKit)
    case unknown
}

extension EntitlementPurchaseError: LocalizedError {
    @inlinable
    public var errorDescription: String? {
        switch self {
        case let .storeKit(error): error.errorDescription
        case .unknown: String.somethingWentWrongTitle
        }
    }

    @inlinable
    public var failureReason: String? {
        switch self {
        case let .storeKit(error): error.failureReason
        case .unknown: nil
        }
    }

    @inlinable
    public var helpAnchor: String? {
        switch self {
        case let .storeKit(error): error.helpAnchor
        case .unknown: nil
        }
    }

    @inlinable
    public var recoverySuggestion: String? {
        switch self {
        case let .storeKit(error): error.recoverySuggestion
        case .unknown: nil
        }
    }
}

extension EntitlementPurchaseError {
    public enum StoreKit {
        case productPurchaseError(Product.PurchaseError)
        case storeKitError(StoreKitError)
    }
}

extension EntitlementPurchaseError.StoreKit: LocalizedError {
    @inlinable
    public var errorDescription: String? {
        switch self {
        case let .productPurchaseError(error): error.errorDescription
        case let .storeKitError(error): error.errorDescription
        }
    }

    @inlinable
    public var failureReason: String? {
        switch self {
        case let .productPurchaseError(error): error.failureReason
        case let .storeKitError(error): error.failureReason
        }
    }

    @inlinable
    public var helpAnchor: String? {
        switch self {
        case let .productPurchaseError(error): error.helpAnchor
        case let .storeKitError(error): error.helpAnchor
        }
    }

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
    static let somethingWentWrongTitle = String(
        localized: "Something Went Wrong",
        bundle: .module,
        comment: "Title of generic purchase error alert or message."
    )
}
