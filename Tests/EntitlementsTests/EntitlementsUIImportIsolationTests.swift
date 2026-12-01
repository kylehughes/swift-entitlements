//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import EntitlementsUI
import SwiftUI
import Testing

// Verifies importing `EntitlementsUI` does not re-export `Entitlements.EntitlementAuthority` into top-level scope,
// so modular apps can define their own `EntitlementAuthority` typealias without colliding in SwiftUI view files.
private typealias EntitlementAuthority = Int

@MainActor
@Suite("EntitlementsUI Import Isolation")
struct EntitlementsUIImportIsolationTests {
    @Test("Importing EntitlementsUI does not shadow an app-defined EntitlementAuthority alias")
    func importingEntitlementsUIDoesNotShadowClientEntitlementAuthorityAlias() {
        let value: EntitlementAuthority = 42
        #expect(value == 42)
        _ = EmptyView().purchaseErrorAlert(for: .constant(nil as EntitlementPurchaseError?))
    }
}
