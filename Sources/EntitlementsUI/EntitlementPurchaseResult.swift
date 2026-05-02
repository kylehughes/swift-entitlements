//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import StoreKit

/// The result of attempting to purchase an entitlement-backed product.
///
/// A `nil` success means no loaded product was available for the requested entitlement or feature.
public typealias EntitlementPurchaseResult = Result<Product.PurchaseResult?, EntitlementPurchaseError>
