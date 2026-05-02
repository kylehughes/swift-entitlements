//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import StoreKit
import SwiftUI

extension ProductView where Icon == EmptyView, PlaceholderIcon == EmptyView {
    /// Creates a product view for an entitlement resolver.
    ///
    /// - Parameter entitlement: The entitlement resolver whose preferred product should be displayed.
    @inlinable
    public init<Entitlement>(for entitlement: Entitled<Entitlement, Entitlement>.Resolver)
    where Entitlement: StoreEntitlement {
        self.init(for: entitlement.value)
    }

    /// Creates a product view for an entitlement's preferred product.
    ///
    /// - Parameter entitlement: The entitlement whose preferred product should be displayed.
    @inlinable
    public init<Entitlement>(for entitlement: Entitlement) where Entitlement: StoreEntitlement {
        self.init(id: entitlement.idealProductIdentifier.id)
    }
}
