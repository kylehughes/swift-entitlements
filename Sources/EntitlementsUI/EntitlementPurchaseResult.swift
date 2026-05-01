//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import StoreKit

/// The result of attempting to purchase an entitlement-backed product.
public typealias EntitlementPurchaseResult = Result<Product.PurchaseResult?, EntitlementPurchaseError>
