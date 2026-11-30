//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import EntitlementsUI
import Testing

@MainActor
@Suite("Module Re-exports")
struct ReexportImportTests {
    @Test("Importing only EntitlementsUI exposes Entitlements and AsyncResult under MemberImportVisibility")
    func importingEntitlementsUIExposesCoreAndAsyncResult() {
        let authority = EntitlementAuthority<TestEntitlement>()

        #expect(authority.entitlements.isInProgress)
        #expect(authority.products.isInProgress)

        switch authority.entitlements {
        case .inProgress:
            break
        case .completed(.success):
            Issue.record("Expected initial ephemeral entitlements to be in progress.")
        }

        if case .inProgress = authority.products {
            // Expected.
        } else {
            Issue.record("Expected initial products to be in progress.")
        }
    }
}
