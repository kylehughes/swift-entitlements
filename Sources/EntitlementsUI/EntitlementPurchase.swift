//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import StoreKit

@MainActor
enum EntitlementPurchase {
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
