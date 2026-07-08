//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import EntitlementsUI
import StoreKit
import Testing

@MainActor
@Suite("Entitlements UI")
struct EntitlementsUITests {
    @Test("Entitlement resolvers report the authority state")
    func entitlementResolversReportAuthorityState() {
        let authority = EntitlementAuthority<TestEntitlement>.unlocked(
            with: [.pro],
            configuration: makeConfiguration()
        )
        let resolver = Entitled<TestEntitlement, TestEntitlement>.Resolver(
            entitlementAuthority: authority,
            value: .pro
        )

        #expect(resolver.isEntitled())
        #expect(!resolver.isNotEntitled())
    }

    @Test("Feature resolvers can include alternative entitlement conditions")
    func featureResolversIncludeAlternativeEntitlementConditions() {
        let authority = EntitlementAuthority<TestEntitlement>.locked(configuration: makeConfiguration())
        let resolver = Entitled<TestFeature, TestEntitlement>.Resolver(
            entitlementAuthority: authority,
            value: .sync
        )

        #expect(!resolver.isEntitled(given: false))
        #expect(resolver.isNotEntitled(given: false))
        #expect(resolver.isEntitled(given: true))
        #expect(!resolver.isNotEntitled(given: true))
    }

    @Test("Result error returns failures and hides successes")
    func resultErrorReturnsFailuresAndHidesSuccesses() throws {
        let failure: EntitlementPurchaseResult = .failure(.unknown(CancellationError()))
        let successWithPurchaseResult: EntitlementPurchaseResult = .success(.userCancelled)

        _ = try #require(failure.error)
        #expect(successWithPurchaseResult.error == nil)
    }

    @Test("StoreKit errors forward localized presentation fields")
    func storeKitErrorsForwardLocalizedPresentationFields() {
        let error = EntitlementPurchaseError.storeKit(.store(.unknown))
        let wrappedError = EntitlementPurchaseError.StoreKitFailure.store(.unknown)

        #expect(error.errorDescription == wrappedError.errorDescription)
        #expect(error.failureReason == wrappedError.failureReason)
        #expect(error.helpAnchor == wrappedError.helpAnchor)
        #expect(error.recoverySuggestion == wrappedError.recoverySuggestion)
    }

    @Test("StoreKit purchase errors forward localized presentation fields")
    func storeKitPurchaseErrorsForwardLocalizedPresentationFields() {
        let error = EntitlementPurchaseError.storeKit(.purchase(.productUnavailable))
        let wrappedError = EntitlementPurchaseError.StoreKitFailure.purchase(.productUnavailable)

        #expect(error.errorDescription == wrappedError.errorDescription)
        #expect(error.failureReason == wrappedError.failureReason)
        #expect(error.helpAnchor == wrappedError.helpAnchor)
        #expect(error.recoverySuggestion == wrappedError.recoverySuggestion)
    }

    @Test("Store-only feature resolvers report the authority state")
    func storeOnlyFeatureResolversReportAuthorityState() {
        let authority = EntitlementAuthority<TestEntitlement>.unlocked(
            with: [.lifetime],
            configuration: makeConfiguration()
        )
        let resolver = Entitled<StoreOnlyFeature, TestEntitlement>.Resolver(
            entitlementAuthority: authority,
            value: .archive
        )

        #expect(resolver.isEntitled())
        #expect(!resolver.isNotEntitled())
    }

    @Test("Unavailable product errors describe the missing entitlement-backed product")
    func unavailableProductErrorsDescribeMissingProduct() {
        let error = EntitlementPurchaseError.productUnavailable(productName: "Pro")

        #expect(error.errorDescription == "Product Unavailable")
        #expect(error.failureReason == "No product is loaded for Pro.")
        #expect(error.helpAnchor == nil)
        #expect(error.recoverySuggestion == "Try again after product loading finishes.")
    }

    @Test("Unknown purchase errors provide the localized fallback title")
    func unknownPurchaseErrorsProvideLocalizedFallbackTitle() {
        let error = EntitlementPurchaseError.unknown(CancellationError())

        #expect(error.errorDescription == "Something Went Wrong")
        #expect(error.failureReason == nil)
        #expect(error.helpAnchor == nil)
        #expect(error.recoverySuggestion == nil)
    }

    @Test("Unknown purchase errors preserve the underlying error's identity")
    func unknownPurchaseErrorsPreserveUnderlyingErrorIdentity() throws {
        struct MarkerError: Error, Equatable {
            let identifier: String
        }

        let underlyingError = MarkerError(identifier: "marker")
        let error = EntitlementPurchaseError.unknown(underlyingError)

        guard case let .unknown(wrappedError) = error else {
            Issue.record("Expected an unknown purchase error.")
            return
        }

        let markerError = try #require(wrappedError as? MarkerError)

        #expect(markerError == underlyingError)
        #expect(error.errorDescription == "Something Went Wrong")
        #expect(error.failureReason == nil)
    }
}
