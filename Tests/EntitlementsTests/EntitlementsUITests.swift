//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import EntitlementsUI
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

        #expect(!resolver.isEntitled(including: false))
        #expect(resolver.isNotEntitled(including: false))
        #expect(resolver.isEntitled(including: true))
        #expect(!resolver.isNotEntitled(including: true))
    }

    @Test("Result error returns failures and hides successes")
    func resultErrorReturnsFailuresAndHidesSuccesses() throws {
        let failure: EntitlementPurchaseResult = .failure(.unknown)
        let successWithPurchaseResult: EntitlementPurchaseResult = .success(.userCancelled)
        let successWithoutPurchaseResult: EntitlementPurchaseResult = .success(nil)

        _ = try #require(failure.error)
        #expect(successWithPurchaseResult.error == nil)
        #expect(successWithoutPurchaseResult.error == nil)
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

    @Test("Unknown purchase errors provide the localized fallback title")
    func unknownPurchaseErrorsProvideLocalizedFallbackTitle() {
        let error = EntitlementPurchaseError.unknown

        #expect(error.errorDescription == "Something Went Wrong")
        #expect(error.failureReason == nil)
        #expect(error.helpAnchor == nil)
        #expect(error.recoverySuggestion == nil)
    }
}
