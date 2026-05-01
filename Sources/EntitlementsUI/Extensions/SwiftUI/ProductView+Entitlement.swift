//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import StoreKit
import SwiftUI

extension ProductView where Icon == EmptyView, PlaceholderIcon == EmptyView {
    @inlinable
    public init<Entitlement>(for entitlement: Entitled<Entitlement, Entitlement>.Resolver)
    where Entitlement: StoreEntitlement {
        self.init(for: entitlement.value)
    }

    @inlinable
    public init<Entitlement>(for entitlement: Entitlement) where Entitlement: StoreEntitlement {
        self.init(id: entitlement.idealProductIdentifier.id)
    }
}
