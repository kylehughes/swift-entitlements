//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

extension Result {
    @inlinable
    public var error: Failure? {
        switch self {
        case let .failure(error): error
        case .success: nil
        }
    }
}
