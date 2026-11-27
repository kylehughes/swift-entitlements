//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import StoreKit

/// The result of attempting to purchase an entitlement-backed product.
///
/// Successful values carry StoreKit's `Product.PurchaseResult`, including unverified transactions, `.pending`, and
/// `.userCancelled`. Failed values carry an `EntitlementPurchaseError`.
public typealias EntitlementPurchaseResult = Result<Product.PurchaseResult, EntitlementPurchaseError>
