//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

@testable import Entitlements
import Foundation
import StoreKit
import Testing

@Suite("Entitlement Transaction Result")
struct EntitlementTransactionResultTests {
    @Test("Verified non-renewing subscription applies cutoff, forwards metadata, and finishes the base transaction")
    @MainActor
    func verifiedNonRenewingSubscriptionNormalizesAndForwards() async {
        var didFinishBase = false
        let purchaseDate = Date(timeIntervalSince1970: 1_000)
        let revocationDate = Date(timeIntervalSince1970: 1_500)
        let signedDate = Date(timeIntervalSince1970: 1_800)
        let appCutoff = Date(timeIntervalSince1970: 5_000)
        let fixture = TransactionFixture(
            expirationDate: Date(timeIntervalSince1970: 999),
            id: 42,
            isUpgraded: true,
            onFinish: { didFinishBase = true },
            ownershipType: .familyShared,
            productID: TestProductIdentifier.monthly.id,
            productType: .nonRenewable,
            purchaseDate: purchaseDate,
            revocationDate: revocationDate,
            signedDateOverride: signedDate
        )

        var cutoffInputID: UInt64?
        let mapped = EntitlementTransactionResult<TestEntitlement>(
            VerificationResult.verified(fixture),
            nonRenewingSubscriptionExpirationDate: { transaction in
                cutoffInputID = transaction.id
                return appCutoff
            },
            mapEntitlement: { transaction in
                transaction.productID == TestProductIdentifier.monthly.id ? .pro : nil
            }
        )

        #expect(cutoffInputID == 42)
        guard case let .verified(normalized, mappedTo: entitlement) = mapped else {
            Issue.record("Expected verified result.")
            return
        }
        #expect(entitlement == .pro)
        #expect(normalized.expirationDate == appCutoff)
        #expect(normalized.id == 42)
        #expect(normalized.isUpgraded == true)
        #expect(normalized.ownershipType == .familyShared)
        #expect(normalized.productID == TestProductIdentifier.monthly.id)
        #expect(normalized.productType == .nonRenewable)
        #expect(normalized.purchaseDate == purchaseDate)
        #expect(normalized.revocationDate == revocationDate)
        #expect(normalized.signedDate == signedDate)

        #expect(!didFinishBase)
        await normalized.finish()
        #expect(didFinishBase)
    }

    @Test("Verified non-renewing subscription preserves a missing cutoff")
    func verifiedNonRenewingSubscriptionWithNilCutoff() {
        let fixture = TransactionFixture(
            expirationDate: Date.now.addingTimeInterval(3_600),
            id: 7,
            productID: TestProductIdentifier.monthly.id,
            productType: .nonRenewable
        )

        let mapped = EntitlementTransactionResult<TestEntitlement>(
            VerificationResult.verified(fixture),
            nonRenewingSubscriptionExpirationDate: { _ in nil },
            mapEntitlement: { _ in .pro }
        )

        guard case let .verified(normalized, mappedTo: entitlement) = mapped else {
            Issue.record("Expected verified result.")
            return
        }
        #expect(entitlement == .pro)
        #expect(normalized.expirationDate == nil)
        #expect(normalized.productType == .nonRenewable)
    }

    @Test(
        "Verified transactions outside non-renewing subscriptions bypass the cutoff hook",
        arguments: [Product.ProductType.nonConsumable, .autoRenewable, .consumable]
    )
    func verifiedNonRenewingHookSkippedForOtherProductTypes(productType: Product.ProductType) {
        let originalExpiration = Date(timeIntervalSince1970: 2_500)
        let fixture = TransactionFixture(
            expirationDate: originalExpiration,
            id: 11,
            productID: TestProductIdentifier.lifetime.id,
            productType: productType
        )
        var didInvokeCutoff = false

        let mappedKnown = EntitlementTransactionResult<TestEntitlement>(
            VerificationResult.verified(fixture),
            nonRenewingSubscriptionExpirationDate: { _ in
                didInvokeCutoff = true
                return Date(timeIntervalSince1970: 9_999)
            },
            mapEntitlement: { _ in .lifetime }
        )
        let mappedUnknown = EntitlementTransactionResult<TestEntitlement>(
            VerificationResult.verified(fixture),
            nonRenewingSubscriptionExpirationDate: { _ in
                didInvokeCutoff = true
                return nil
            },
            mapEntitlement: { _ in nil }
        )

        #expect(!didInvokeCutoff)
        guard case let .verified(knownTransaction, mappedTo: knownEntitlement) = mappedKnown else {
            Issue.record("Expected verified result for mapped product.")
            return
        }
        #expect(knownEntitlement == .lifetime)
        #expect(knownTransaction.expirationDate == originalExpiration)
        #expect(knownTransaction.productType == productType)

        guard case let .verified(_, mappedTo: unknownEntitlement) = mappedUnknown else {
            Issue.record("Expected verified result for unmapped product.")
            return
        }
        #expect(unknownEntitlement == nil)
    }

    @Test("Unverified transaction preserves verification error, maps entitlement, and skips cutoff")
    func unverifiedTransactionPreservesErrorAndSkipsCutoff() {
        let fixture = TransactionFixture(
            id: 99,
            productID: TestProductIdentifier.monthly.id,
            productType: .nonRenewable
        )
        var didInvokeCutoff = false

        let mappedKnown = EntitlementTransactionResult<TestEntitlement>(
            VerificationResult.unverified(fixture, .invalidSignature),
            nonRenewingSubscriptionExpirationDate: { _ in
                didInvokeCutoff = true
                return Date.now.addingTimeInterval(3_600)
            },
            mapEntitlement: { _ in .pro }
        )
        let mappedUnknown = EntitlementTransactionResult<TestEntitlement>(
            VerificationResult.unverified(fixture, .revokedCertificate),
            nonRenewingSubscriptionExpirationDate: { _ in
                didInvokeCutoff = true
                return nil
            },
            mapEntitlement: { _ in nil }
        )

        #expect(!didInvokeCutoff)
        guard case let .unverified(knownTransaction, mappedTo: knownEntitlement, error: knownError) = mappedKnown else {
            Issue.record("Expected unverified result for mapped product.")
            return
        }
        #expect(knownTransaction.id == 99)
        #expect(knownEntitlement == .pro)
        #expect(knownError as? VerificationResult<TransactionFixture>.VerificationError == .invalidSignature)

        guard case let .unverified(_, mappedTo: unknownEntitlement, error: unknownError) = mappedUnknown else {
            Issue.record("Expected unverified result for unmapped product.")
            return
        }
        #expect(unknownEntitlement == nil)
        #expect(unknownError as? VerificationResult<TransactionFixture>.VerificationError == .revokedCertificate)
    }

    @Test("Verified unmapped non-renewing subscription skips cutoff hook while mapped one invokes it")
    func verifiedUnmappedNonRenewingSubscriptionSkipsCutoffHook() {
        let originalExpiration = Date(timeIntervalSince1970: 2_500)
        let appCutoff = Date(timeIntervalSince1970: 5_000)
        let foreignFixture = TransactionFixture(
            expirationDate: originalExpiration,
            id: 21,
            productID: "com.example.foreign.pass",
            productType: .nonRenewable
        )
        let mappedFixture = TransactionFixture(
            expirationDate: originalExpiration,
            id: 22,
            productID: TestProductIdentifier.monthly.id,
            productType: .nonRenewable
        )
        var cutoffInputIDs: [UInt64] = []

        let unmapped = EntitlementTransactionResult<TestEntitlement>(
            VerificationResult.verified(foreignFixture),
            nonRenewingSubscriptionExpirationDate: { transaction in
                cutoffInputIDs.append(transaction.id)
                return appCutoff
            },
            mapEntitlement: { _ in nil }
        )
        let mapped = EntitlementTransactionResult<TestEntitlement>(
            VerificationResult.verified(mappedFixture),
            nonRenewingSubscriptionExpirationDate: { transaction in
                cutoffInputIDs.append(transaction.id)
                return appCutoff
            },
            mapEntitlement: { _ in .pro }
        )

        #expect(cutoffInputIDs == [22])
        guard case let .verified(unmappedTransaction, mappedTo: unmappedEntitlement) = unmapped else {
            Issue.record("Expected verified result for unmapped non-renewing subscription.")
            return
        }
        #expect(unmappedEntitlement == nil)
        #expect(unmappedTransaction.expirationDate == originalExpiration)

        guard case let .verified(mappedTransaction, mappedTo: mappedEntitlement) = mapped else {
            Issue.record("Expected verified result for mapped non-renewing subscription.")
            return
        }
        #expect(mappedEntitlement == .pro)
        #expect(mappedTransaction.expirationDate == appCutoff)
    }

    @Test("Authority processes normalized non-renewing subscription results for active and missing cutoffs")
    @MainActor
    func authorityProcessesNormalizedNonRenewingResults() async {
        var activeFinishCount = 0
        let activeFixture = TransactionFixture(
            id: 101,
            onFinish: { activeFinishCount += 1 },
            productID: TestProductIdentifier.monthly.id,
            productType: .nonRenewable
        )
        var missingCutoffFinishCount = 0
        let missingCutoffFixture = TransactionFixture(
            id: 102,
            onFinish: { missingCutoffFinishCount += 1 },
            productID: TestProductIdentifier.yearly.id,
            productType: .nonRenewable
        )
        let recorder = EntitlementStateRecorder()
        let authority = makeAuthority(
            recorder: recorder,
            shouldLoadCurrentEntitlementsFromStoreKit: { false }
        )

        let missingResult = EntitlementTransactionResult<TestEntitlement>(
            VerificationResult.verified(missingCutoffFixture),
            nonRenewingSubscriptionExpirationDate: { _ in nil },
            mapEntitlement: { _ in .pro }
        )
        let missingFinishTasks = await authority.processTransactionEvent(
            missingResult,
            refreshingWith: transactionResults([])
        )
        #expect(missingFinishTasks.isEmpty)
        #expect(missingCutoffFinishCount == 0)
        #expect(!authority.has(.pro))
        #expect(recorder.values.isEmpty)

        let activeResult = EntitlementTransactionResult<TestEntitlement>(
            VerificationResult.verified(activeFixture),
            nonRenewingSubscriptionExpirationDate: { $0.purchaseDate.addingTimeInterval(Date.now.timeIntervalSince1970 + 3_600) },
            mapEntitlement: { _ in .pro }
        )
        let activeFinishTasks = await authority.processTransactionEvent(
            activeResult,
            refreshingWith: transactionResults([])
        )
        for task in activeFinishTasks {
            await task.value
        }

        #expect(authority.has(.pro))
        #expect(authority.hasPurchased(.monthly))
        #expect(activeFinishTasks.count == 1)
        #expect(activeFinishCount == 1)
        #expect(recorder.values.last?.completedEntitlements == [.pro])
    }
}
