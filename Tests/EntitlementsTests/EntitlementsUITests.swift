//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
@testable import EntitlementsUI
import Foundation
import StoreKit
import SwiftUI
import Testing

@MainActor
@Suite("Entitlements UI", .timeLimit(.minutes(1)))
struct EntitlementsUITests {
    @Test("Entitlement resolvers report the authority state")
    func entitlementResolversReportAuthorityState() {
        let resolver = makeResolver(for: TestEntitlement.pro, unlockedWith: [.pro])

        #expect(resolver.isEntitled())
        #expect(!resolver.isNotEntitled())
    }

    @Test("Feature resolvers can include alternative entitlement conditions")
    func featureResolversIncludeAlternativeEntitlementConditions() {
        let resolver = makeResolver(for: TestFeature.sync)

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
        let resolver = makeResolver(for: StoreOnlyFeature.archive, unlockedWith: [.lifetime])

        #expect(resolver.isEntitled())
        #expect(!resolver.isNotEntitled())
    }

    @Test("Unavailable product errors describe the missing entitlement-backed product")
    func unavailableProductErrorsDescribeMissingProduct() {
        let error = EntitlementPurchaseError.productUnavailable(productName: "Pro")

        #expect(error.errorDescription == "Product Unavailable")
        #expect(error.failureReason == "Pro is not available for purchase right now.")
        #expect(error.helpAnchor == nil)
        #expect(error.recoverySuggestion == "Try again in a moment.")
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

    @Test("Shared alert content formats product-unavailable, StoreKit, and unknown purchase errors")
    func sharedAlertContentFormatsPurchaseErrors() {
        let unavailableError = EntitlementPurchaseError.productUnavailable(productName: "Pro")
        #expect(unavailableError.alertTitle == "Product Unavailable")
        #expect(
            unavailableError.alertMessage == "Pro is not available for purchase right now. Try again in a moment."
        )

        let unknownError = EntitlementPurchaseError.unknown(CancellationError())
        #expect(unknownError.alertTitle == "Something Went Wrong")
        #expect(unknownError.alertMessage == nil)

        let storeKitErrors: [EntitlementPurchaseError] = [
            .storeKit(.purchase(.productUnavailable)),
            .storeKit(.purchase(.purchaseNotAllowed)),
            .storeKit(.store(.unknown)),
            .storeKit(.store(.networkError(URLError(.notConnectedToInternet)))),
        ]
        for error in storeKitErrors {
            let expectedTitle = error.errorDescription ?? "Something Went Wrong"
            let expectedComponents = [error.failureReason, error.recoverySuggestion]
                .compactMap(\.self)
                .filter { !$0.isEmpty }
            let expectedMessage = expectedComponents.isEmpty ? nil : expectedComponents.joined(separator: " ")

            #expect(error.alertTitle == expectedTitle)
            #expect(error.alertMessage == expectedMessage)
        }
    }

    @Test("Error alert presentation binding reflects error presence and clears on dismissal")
    func errorAlertPresentationBindingReflectsPresenceAndClearsOnDismissal() {
        var currentError: EntitlementPurchaseError?
        let errorBinding = Binding(
            get: { currentError },
            set: { currentError = $0 }
        )
        let isPresented = errorBinding.isPresentingPurchaseError

        #expect(!isPresented.wrappedValue)

        isPresented.wrappedValue = true
        #expect(currentError == nil)

        currentError = .productUnavailable(productName: "Pro")
        #expect(isPresented.wrappedValue)

        isPresented.wrappedValue = true
        if case let .productUnavailable(productName: productName) = currentError {
            #expect(productName == "Pro")
        } else {
            Issue.record("Setting presentation to true must preserve the current purchase error.")
        }

        isPresented.wrappedValue = false
        #expect(currentError == nil)
        #expect(!isPresented.wrappedValue)
    }

    @Test("Result alert error binding exposes only failures and clears on dismissal")
    func resultAlertErrorBindingExposesOnlyFailuresAndClearsOnDismissal() throws {
        var currentResult: EntitlementPurchaseResult?
        let resultBinding = Binding(
            get: { currentResult },
            set: { currentResult = $0 }
        )
        let errorBinding = resultBinding.purchaseError
        let isPresented = errorBinding.isPresentingPurchaseError

        #expect(errorBinding.wrappedValue == nil)
        #expect(!isPresented.wrappedValue)

        currentResult = .success(.pending)
        #expect(errorBinding.wrappedValue == nil)
        #expect(!isPresented.wrappedValue)

        currentResult = .success(.userCancelled)
        #expect(errorBinding.wrappedValue == nil)
        #expect(!isPresented.wrappedValue)

        currentResult = .failure(.productUnavailable(productName: "Lifetime"))
        let presentedError = try #require(errorBinding.wrappedValue)
        if case let .productUnavailable(productName: productName) = presentedError {
            #expect(productName == "Lifetime")
        } else {
            Issue.record("Expected the result binding to expose the failed purchase error.")
        }
        #expect(isPresented.wrappedValue)

        errorBinding.wrappedValue = .unknown(CancellationError())
        if case let .failure(.productUnavailable(productName: productName)) = currentResult {
            #expect(productName == "Lifetime")
        } else {
            Issue.record("Writing a non-nil error must leave the original purchase result intact.")
        }

        isPresented.wrappedValue = true
        #expect(currentResult != nil)

        isPresented.wrappedValue = false
        #expect(currentResult == nil)
        #expect(errorBinding.wrappedValue == nil)
        #expect(!isPresented.wrappedValue)
    }

    @Test(
        "Purchase operation awaits authority processing before returning non-success outcomes",
        arguments: NonSuccessPurchaseOutcome.allCases
    )
    func purchaseOperationAwaitsAuthorityProcessingBeforeReturning(
        outcome: NonSuccessPurchaseOutcome
    ) async throws {
        let processEntered = TestSignal()
        let releaseProcess = TestSignal()
        var processCount = 0
        var processedResult: Product.PurchaseResult?
        var purchaseReturned = false

        let purchaseTask = Task { @MainActor in
            let result = try await EntitlementPurchase.perform(
                { outcome.purchaseResult },
                processingWith: { result in
                    processCount += 1
                    processedResult = result
                    processEntered.signal()
                    _ = await releaseProcess.wait()
                }
            )
            purchaseReturned = true
            return result
        }

        defer {
            releaseProcess.signal()
            purchaseTask.cancel()
        }

        #expect(await processEntered.wait())
        #expect(!purchaseReturned)
        releaseProcess.signal()

        let result = try await purchaseTask.value
        #expect(processCount == 1)
        #expect(outcome.matches(result))
        #expect(outcome.matches(processedResult))
    }

    @Test("Pending and user-cancelled purchase results leave authority state unchanged")
    func pendingAndCancelledPurchaseResultsLeaveAuthorityStateUnchanged() async throws {
        let recorder = EntitlementStateRecorder()
        let authority = makeAuthority(holding: [.pro], recorder: recorder)

        let pendingResult = try await EntitlementPurchase.perform(
            { .pending },
            processingWith: { await authority.process($0) }
        )
        let cancelledResult = try await EntitlementPurchase.perform(
            { .userCancelled },
            processingWith: { await authority.process($0) }
        )

        guard case .pending = pendingResult else {
            Issue.record("Expected a pending purchase result.")
            return
        }
        guard case .userCancelled = cancelledResult else {
            Issue.record("Expected a user-cancelled purchase result.")
            return
        }
        #expect(authority.entitlements.completedEntitlements == [.pro])
        #expect(recorder.values.isEmpty)
    }

    @Test("Purchase operation normalizes thrown StoreKit user cancellation without processing")
    func purchaseOperationNormalizesThrownStoreKitUserCancellation() async throws {
        var didProcess = false

        let result = try await EntitlementPurchase.perform(
            { throw StoreKitError.userCancelled },
            processingWith: { _ in didProcess = true }
        )

        guard case .userCancelled = result else {
            Issue.record("Expected thrown StoreKitError.userCancelled to normalize to .userCancelled.")
            return
        }
        #expect(!didProcess)
    }

    @Test(
        "Purchase operation maps Product.PurchaseError failures without processing",
        arguments: [
            Product.PurchaseError.productUnavailable,
            Product.PurchaseError.purchaseNotAllowed,
            Product.PurchaseError.ineligibleForOffer,
        ]
    )
    func purchaseOperationMapsProductPurchaseErrors(expectedError: Product.PurchaseError) async {
        var didProcess = false

        do {
            _ = try await EntitlementPurchase.perform(
                { throw expectedError },
                processingWith: { _ in didProcess = true }
            )
            Issue.record("Expected Product.PurchaseError to be mapped and thrown.")
        } catch {
            guard case let .storeKit(.purchase(actualError)) = error else {
                Issue.record("Expected .storeKit(.purchase), got \(error).")
                return
            }
            #expect(actualError == expectedError)
            #expect(!didProcess)
        }
    }

    @Test(
        "Purchase operation maps StoreKitError failures without processing",
        arguments: ExpectedStoreKitError.allCases
    )
    func purchaseOperationMapsStoreKitErrors(expectedError: ExpectedStoreKitError) async {
        var didProcess = false

        do {
            _ = try await EntitlementPurchase.perform(
                { throw expectedError.storeKitError },
                processingWith: { _ in didProcess = true }
            )
            Issue.record("Expected StoreKitError to be mapped and thrown.")
        } catch {
            guard case let .storeKit(.store(actualError)) = error else {
                Issue.record("Expected .storeKit(.store), got \(error).")
                return
            }
            #expect(expectedError.matches(actualError))
            #expect(!didProcess)
        }
    }

    @Test("Purchase operation maps unrecognized errors to unknown while preserving identity")
    func purchaseOperationMapsUnrecognizedErrorsToUnknown() async throws {
        struct UnrecognizedPurchaseError: Error, Equatable {
            let code: Int
        }

        let expectedError = UnrecognizedPurchaseError(code: 42)
        var didProcess = false

        do {
            _ = try await EntitlementPurchase.perform(
                { throw expectedError },
                processingWith: { _ in didProcess = true }
            )
            Issue.record("Expected unrecognized error to be wrapped in .unknown.")
        } catch {
            guard case let .unknown(wrappedError) = error else {
                Issue.record("Expected .unknown error, got \(error).")
                return
            }
            let actualError = try #require(wrappedError as? UnrecognizedPurchaseError)
            #expect(actualError == expectedError)
            #expect(!didProcess)
        }
    }

    @Test("Shared purchase helper throws productUnavailable without invoking StoreKit when the product is missing")
    func sharedPurchaseHelperThrowsProductUnavailableWhenMissing() async {
        let authority = makeAuthority()
        var didInvokePurchase = false

        do {
            _ = try await EntitlementPurchase.purchase(
                TestProductIdentifier.yearly,
                with: authority,
                productName: "Pro"
            ) { _ in
                didInvokePurchase = true
                return .pending
            }
            Issue.record("Expected missing product to throw .productUnavailable.")
        } catch {
            guard case .productUnavailable(productName: "Pro") = error else {
                Issue.record("Expected .productUnavailable(productName: \"Pro\"), got \(error).")
                return
            }
            #expect(!didInvokePurchase)
        }
    }

    @Test("StoreKit view completion helper forwards non-success outcomes without errors", arguments: NonSuccessPurchaseOutcome.allCases)
    func storeKitViewCompletionHelperForwardsNonSuccessOutcomes(outcome: NonSuccessPurchaseOutcome) async {
        var processedResult: Product.PurchaseResult?

        let result = await EntitlementPurchase.process(.success(outcome.purchaseResult)) { purchaseResult in
            processedResult = purchaseResult
        }

        #expect(outcome.matches(processedResult))
        guard case let .success(purchaseResult) = result else {
            Issue.record("Expected .success, got \(result).")
            return
        }
        #expect(outcome.matches(purchaseResult))
    }

    @Test("StoreKit view completion helper normalizes StoreKitError.userCancelled without processing")
    func storeKitViewCompletionHelperNormalizesUserCancelled() async {
        var didProcess = false

        let result = await EntitlementPurchase.process(.failure(StoreKitError.userCancelled)) { _ in
            didProcess = true
        }

        #expect(!didProcess)
        guard case .success(.userCancelled) = result else {
            Issue.record("Expected .success(.userCancelled), got \(result).")
            return
        }
    }

    @Test(
        "StoreKit view completion helper maps Product.PurchaseError failures without processing",
        arguments: [
            Product.PurchaseError.invalidQuantity,
            .productUnavailable,
            .purchaseNotAllowed,
            .ineligibleForOffer,
            .invalidOfferIdentifier,
            .invalidOfferPrice,
            .invalidOfferSignature,
            .missingOfferParameters,
        ]
    )
    func storeKitViewCompletionHelperMapsProductPurchaseErrors(expectedError: Product.PurchaseError) async {
        var didProcess = false

        let result = await EntitlementPurchase.process(.failure(expectedError)) { _ in
            didProcess = true
        }

        #expect(!didProcess)
        guard case let .failure(.storeKit(.purchase(actualError))) = result else {
            Issue.record("Expected .failure(.storeKit(.purchase)), got \(result).")
            return
        }
        #expect(actualError == expectedError)
    }

    @Test(
        "StoreKit view completion helper maps StoreKitError failures without processing",
        arguments: ExpectedStoreKitError.allCases
    )
    func storeKitViewCompletionHelperMapsStoreKitErrors(expectedError: ExpectedStoreKitError) async {
        var didProcess = false

        let result = await EntitlementPurchase.process(.failure(expectedError.storeKitError)) { _ in
            didProcess = true
        }

        #expect(!didProcess)
        guard case let .failure(.storeKit(.store(actualError))) = result else {
            Issue.record("Expected .failure(.storeKit(.store)), got \(result).")
            return
        }
        #expect(expectedError.matches(actualError))
    }

    @Test("StoreKit view completion helper maps unrecognized errors to unknown without processing")
    func storeKitViewCompletionHelperMapsUnrecognizedErrors() async throws {
        struct UnrecognizedViewPurchaseError: Error, Equatable {
            let code: Int
        }

        let expectedError = UnrecognizedViewPurchaseError(code: 7)
        var didProcess = false

        let result = await EntitlementPurchase.process(.failure(expectedError)) { _ in
            didProcess = true
        }

        #expect(!didProcess)
        guard case let .failure(.unknown(wrappedError)) = result else {
            Issue.record("Expected .failure(.unknown), got \(result).")
            return
        }
        let actualError = try #require(wrappedError as? UnrecognizedViewPurchaseError)
        #expect(actualError == expectedError)
    }
}

enum NonSuccessPurchaseOutcome: CaseIterable, Sendable {
    case pending
    case userCancelled

    var purchaseResult: Product.PurchaseResult {
        switch self {
        case .pending: .pending
        case .userCancelled: .userCancelled
        }
    }

    func matches(_ result: Product.PurchaseResult?) -> Bool {
        switch (self, result) {
        case (.pending, .some(.pending)), (.userCancelled, .some(.userCancelled)):
            true
        default:
            false
        }
    }
}

enum ExpectedStoreKitError: CaseIterable, Sendable {
    case unknown
    case notEntitled
    case notAvailableInStorefront
    case networkError

    var storeKitError: StoreKitError {
        switch self {
        case .unknown: .unknown
        case .notEntitled: .notEntitled
        case .notAvailableInStorefront: .notAvailableInStorefront
        case .networkError: .networkError(URLError(.notConnectedToInternet))
        }
    }

    func matches(_ actual: StoreKitError) -> Bool {
        switch (self, actual) {
        case (.unknown, .unknown),
            (.notEntitled, .notEntitled),
            (.notAvailableInStorefront, .notAvailableInStorefront):
            true
        case let (.networkError, .networkError(urlError)):
            urlError.code == .notConnectedToInternet
        default:
            false
        }
    }
}
