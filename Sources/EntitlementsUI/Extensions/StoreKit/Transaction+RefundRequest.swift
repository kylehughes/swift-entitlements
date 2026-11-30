//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(iOS) || os(visionOS)

public import Entitlements
public import StoreKit
public import UIKit

@available(macOS, unavailable)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
extension Transaction {
    /// Presents the system refund request sheet for the latest verified transaction of a typed product identifier.
    ///
    /// Available on iOS, iPadOS, Mac Catalyst, and visionOS 26.0+. Resolves `Transaction.verifiedLatest(for:)` and
    /// forwards its transaction ID to StoreKit's `Transaction.beginRefundRequest(for:in:)`. Returns `nil` without
    /// presenting UI when no verified transaction exists for the product.
    ///
    /// - Parameter productIdentifier: The product identifier whose latest verified transaction should be refunded.
    /// - Parameter scene: The window scene in which StoreKit presents the refund request sheet.
    /// - Returns: StoreKit's `Transaction.RefundRequestStatus`, or `nil` if no verified transaction exists.
    /// - Throws: A StoreKit error if the refund request cannot be initiated.
    @MainActor
    public static func beginRefundRequest<ProductIdentifier>(
        for productIdentifier: ProductIdentifier,
        in scene: UIWindowScene
    ) async throws -> Transaction.RefundRequestStatus? where ProductIdentifier: StoreProductIdentifier {
        guard let transaction = await verifiedLatest(for: productIdentifier) else {
            return nil
        }
        return try await beginRefundRequest(for: transaction.id, in: scene)
    }
}

#elseif os(macOS)

public import AppKit
public import Entitlements
public import StoreKit

@available(iOS, unavailable)
@available(macCatalyst, unavailable)
@available(tvOS, unavailable)
@available(watchOS, unavailable)
@available(visionOS, unavailable)
extension Transaction {
    /// Presents the system refund request sheet for the latest verified transaction of a typed product identifier.
    ///
    /// Available on native macOS 26.0+. Resolves `Transaction.verifiedLatest(for:)` and forwards its transaction ID to
    /// StoreKit's `Transaction.beginRefundRequest(for:in:)`. Returns `nil` without presenting UI when no verified
    /// transaction exists for the product.
    ///
    /// - Parameter productIdentifier: The product identifier whose latest verified transaction should be refunded.
    /// - Parameter viewController: The view controller in which StoreKit presents the refund request sheet.
    /// - Returns: StoreKit's `Transaction.RefundRequestStatus`, or `nil` if no verified transaction exists.
    /// - Throws: A StoreKit error if the refund request cannot be initiated.
    @MainActor
    public static func beginRefundRequest<ProductIdentifier>(
        for productIdentifier: ProductIdentifier,
        in viewController: NSViewController
    ) async throws -> Transaction.RefundRequestStatus? where ProductIdentifier: StoreProductIdentifier {
        guard let transaction = await verifiedLatest(for: productIdentifier) else {
            return nil
        }
        return try await beginRefundRequest(for: transaction.id, in: viewController)
    }
}

#endif
