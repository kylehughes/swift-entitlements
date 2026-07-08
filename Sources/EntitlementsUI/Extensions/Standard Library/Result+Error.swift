//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

extension Result where Failure == EntitlementPurchaseError {
    /// The failure value, or `nil` when the result is successful.
    @inlinable
    public var error: Failure? {
        switch self {
        case let .failure(error): error
        case .success: nil
        }
    }
}
