//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import StoreKit

@MainActor
enum EntitlementPurchase {
    static func purchase<Entitlement>(
        _ productIdentifier: Entitlement.ProductIdentifier,
        with entitlementAuthority: EntitlementAuthority<Entitlement>,
        productName: String,
        perform purchase: (Product) async throws -> Product.PurchaseResult
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult where Entitlement: StoreEntitlement {
        guard let product = entitlementAuthority.product(for: productIdentifier) else {
            throw .productUnavailable(productName: productName)
        }
        return try await perform(
            { try await purchase(product) },
            processingWith: { await entitlementAuthority.process($0) }
        )
    }

    static func perform(
        _ purchase: () async throws -> Product.PurchaseResult,
        processingWith process: (Product.PurchaseResult) async -> Void
    ) async throws(EntitlementPurchaseError) -> Product.PurchaseResult {
        do {
            let result = try await purchase()
            await process(result)
            return result
        } catch StoreKitError.userCancelled {
            // Some platforms throw `StoreKitError.userCancelled` instead of returning
            // `Product.PurchaseResult.userCancelled` when the payment sheet is dismissed.
            return .userCancelled
        } catch let error as Product.PurchaseError {
            throw .storeKit(.purchase(error))
        } catch let error as StoreKitError {
            throw .storeKit(.store(error))
        } catch {
            throw .unknown(error)
        }
    }

    static func result(
        of purchase: () async throws(EntitlementPurchaseError) -> Product.PurchaseResult
    ) async -> EntitlementPurchaseResult {
        do {
            return .success(try await purchase())
        } catch {
            return .failure(error)
        }
    }
}
