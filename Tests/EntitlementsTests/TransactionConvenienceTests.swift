//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import EntitlementsUI
import StoreKit
import Testing

#if os(iOS) || os(visionOS)
import UIKit
#endif

@MainActor
@Suite("Transaction Conveniences")
struct TransactionConvenienceTests {
    @Test("Typed transaction lookup helpers compile and match StoreKit return types")
    func typedTransactionLookupHelpersCompile() {
        let verifyTransactionLookups: @MainActor (
            EntitlementAuthority<TestEntitlement>
        ) async -> Void = { authority in
            let _: Transaction.Transactions = Transaction.all(for: TestProductIdentifier.yearly)
            let _: Transaction.Transactions = Transaction.currentEntitlements(for: TestProductIdentifier.yearly)
            let _: VerificationResult<Transaction>? = await Transaction.latest(for: TestProductIdentifier.yearly)
            let _: Transaction? = await Transaction.verifiedLatest(for: TestProductIdentifier.yearly)
            let _: Transaction? = await authority.latestTransaction(for: TestProductIdentifier.yearly)
            let _: Transaction? = await authority.latestTransaction(for: TestEntitlement.pro)
        }

        _ = verifyTransactionLookups
    }

    @Test("Typed transaction lookups return empty or nil in a hostless environment")
    func typedTransactionLookupsReturnNilOrEmptyInHostlessEnvironment() async {
        let authority = makeAuthority()

        var allCount = 0
        for await _ in Transaction.all(for: TestProductIdentifier.yearly) {
            allCount += 1
        }
        #expect(allCount == 0)

        var currentCount = 0
        for await _ in Transaction.currentEntitlements(for: TestProductIdentifier.yearly) {
            currentCount += 1
        }
        #expect(currentCount == 0)

        #expect(await Transaction.latest(for: TestProductIdentifier.yearly) == nil)
        #expect(await Transaction.verifiedLatest(for: TestProductIdentifier.yearly) == nil)
        #expect(await authority.latestTransaction(for: TestProductIdentifier.yearly) == nil)
        #expect(await authority.latestTransaction(for: TestEntitlement.pro) == nil)
    }

    #if os(iOS) || os(visionOS)
    @Test("Typed UIWindowScene refund request helper compiles with expected signature")
    func sceneRefundRequestHelperCompiles() {
        let verifyRefundRequest: @MainActor (
            UIWindowScene
        ) async throws -> Transaction.RefundRequestStatus? = { scene in
            try await Transaction.beginRefundRequest(for: TestProductIdentifier.yearly, in: scene)
        }

        _ = verifyRefundRequest
    }
    #endif
}
