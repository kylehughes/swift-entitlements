//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import Observation
import StoreKit
import Synchronization
import Testing

@MainActor
@Suite("Entitlement Authority Product Loading", .timeLimit(.minutes(1)))
struct EntitlementAuthorityProductLoadingTests {
    @Test("Refreshing products requests all configured identifiers and publishes the loaded result")
    func refreshProductsRequestsAllConfiguredIdentifiers() async {
        let requestedIDs = Mutex<Set<String>>([])
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }),
            store: makeStoreBoundary(loadProducts: { ids in
                requestedIDs.withLock { $0 = ids }
                return []
            })
        )

        await authority.refreshProducts()

        #expect(requestedIDs.withLock { $0 } == TestProductIdentifier.allIDs)
        #expect(authority.products.isSuccess)
    }

    @Test("A failed initial product refresh records the thrown error")
    func failedInitialProductRefreshRecordsFailure() async {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }),
            store: makeStoreBoundary(loadProducts: { _ in
                throw TestFailure()
            })
        )

        await authority.refreshProducts()

        switch authority.products {
        case let .completed(.failure(error)):
            #expect(error is TestFailure)
        default:
            Issue.record("Expected product loading to fail with TestFailure.")
        }
        #expect(authority.product(for: TestProductIdentifier.monthly) == nil)
    }

    @Test("A failed product refresh preserves previously loaded products without writing product state")
    func failedProductRefreshPreservesPreviouslyLoadedProducts() async {
        let state = Mutex((shouldFail: false, calls: 0))
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }),
            store: makeStoreBoundary(loadProducts: { _ in
                let shouldFail = state.withLock { current -> Bool in
                    current.calls += 1
                    return current.shouldFail
                }
                if shouldFail {
                    throw TestFailure()
                }
                return []
            })
        )

        await authority.refreshProducts()
        #expect(authority.products.isSuccess)

        let didWriteProducts = Mutex(false)
        withObservationTracking {
            _ = authority.products
        } onChange: {
            didWriteProducts.withLock { $0 = true }
        }

        state.withLock { $0.shouldFail = true }
        await authority.refreshProducts()

        #expect(state.withLock { $0.calls } == 2)
        #expect(authority.products.isSuccess)
        #expect(!didWriteProducts.withLock { $0 })
    }

    @Test("Cancelling an in-flight product refresh leaves product state unchanged")
    func cancelledProductRefreshLeavesProductStateUnchanged() async throws {
        let entered = TestSignal()
        let gate = ProductLoadGate(entered: entered)
        let callIndex = Mutex(0)
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }),
            store: makeStoreBoundary(loadProducts: { _ in
                let index = callIndex.withLock { value -> Int in
                    value += 1
                    return value
                }
                if index == 1 {
                    return try await gate.wait()
                }
                return []
            })
        )

        let didWriteProducts = Mutex(false)
        withObservationTracking {
            _ = authority.products
        } onChange: {
            didWriteProducts.withLock { $0 = true }
        }

        let refreshTask = Task { await authority.refreshProducts() }
        defer {
            refreshTask.cancel()
            gate.resolve(with: .failure(CancellationError()))
        }

        try #require(await entered.wait())
        refreshTask.cancel()
        await refreshTask.value

        #expect(authority.products.isInProgress)
        #expect(!didWriteProducts.withLock { $0 })

        await authority.refreshProducts()
        #expect(authority.products.isSuccess)
    }

    @Test("An older product refresh finishing after a newer refresh does not replace or rewrite the newer state")
    func olderProductRefreshDoesNotOverwriteNewerResult() async throws {
        let firstEntered = TestSignal()
        let secondEntered = TestSignal()
        let firstGate = ProductLoadGate(entered: firstEntered)
        let secondGate = ProductLoadGate(entered: secondEntered)
        let callIndex = Mutex(0)
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }),
            store: makeStoreBoundary(loadProducts: { _ in
                let index = callIndex.withLock { value -> Int in
                    value += 1
                    return value
                }
                return try await (index == 1 ? firstGate : secondGate).wait()
            })
        )

        let older = Task { await authority.refreshProducts() }
        var newer: Task<Void, Never>?
        defer {
            older.cancel()
            newer?.cancel()
            firstGate.resolve(with: .failure(CancellationError()))
            secondGate.resolve(with: .failure(CancellationError()))
        }

        try #require(await firstEntered.wait())

        let secondTask = Task { await authority.refreshProducts() }
        newer = secondTask
        try #require(await secondEntered.wait())

        secondGate.resolve(with: .failure(NewerProductFailure()))
        await secondTask.value

        let didWriteProducts = Mutex(false)
        withObservationTracking {
            _ = authority.products
        } onChange: {
            didWriteProducts.withLock { $0 = true }
        }

        firstGate.resolve(with: .success([]))
        await older.value

        switch authority.products {
        case let .completed(.failure(error)):
            #expect(error is NewerProductFailure)
        default:
            Issue.record("Expected the newer product failure to remain published.")
        }
        #expect(!didWriteProducts.withLock { $0 })
    }

    @Test("A cancelled newer product refresh does not block an older in-flight refresh from applying")
    func cancelledNewerProductRefreshDoesNotBlockOlderRefresh() async throws {
        let firstEntered = TestSignal()
        let secondEntered = TestSignal()
        let firstGate = ProductLoadGate(entered: firstEntered)
        let secondGate = ProductLoadGate(entered: secondEntered)
        let callIndex = Mutex(0)
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }),
            store: makeStoreBoundary(loadProducts: { _ in
                let index = callIndex.withLock { value -> Int in
                    value += 1
                    return value
                }
                return try await (index == 1 ? firstGate : secondGate).wait()
            })
        )

        let older = Task { await authority.refreshProducts() }
        var newer: Task<Void, Never>?
        defer {
            older.cancel()
            newer?.cancel()
            firstGate.resolve(with: .failure(CancellationError()))
            secondGate.resolve(with: .failure(CancellationError()))
        }

        try #require(await firstEntered.wait())

        let secondTask = Task { await authority.refreshProducts() }
        newer = secondTask
        try #require(await secondEntered.wait())

        secondTask.cancel()
        await secondTask.value
        #expect(authority.products.isInProgress)

        firstGate.resolve(with: .success([]))
        await older.value

        #expect(authority.products.isSuccess)
    }

    @Test("An already-cancelled product refresh skips StoreKit and does not supersede an in-flight load")
    func alreadyCancelledRefreshProductsSkipsStoreAndPreservesInFlightLoad() async throws {
        let firstEntered = TestSignal()
        let firstGate = ProductLoadGate(entered: firstEntered)
        let loadCalls = Mutex(0)
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }),
            store: makeStoreBoundary(loadProducts: { _ in
                let call = loadCalls.withLock { count -> Int in
                    count += 1
                    return count
                }
                if call == 1 {
                    return try await firstGate.wait()
                }
                return []
            })
        )

        let inFlight = Task { await authority.refreshProducts() }
        defer {
            inFlight.cancel()
            firstGate.resolve(with: .failure(CancellationError()))
        }
        try #require(await firstEntered.wait())

        let cancelled = Task { await authority.refreshProducts() }
        cancelled.cancel()
        await cancelled.value

        #expect(loadCalls.withLock { $0 } == 1)
        #expect(authority.products.isInProgress)

        firstGate.resolve(with: .success([]))
        await inFlight.value
        #expect(authority.products.isSuccess)
    }

    @Test("A product refresh cancelled after starting still applies products it successfully returns")
    func refreshProductsCancelledAfterStartingStillAppliesReturnedProducts() async throws {
        let entered = TestSignal()
        let gate = ProductLoadGate(entered: entered, outcomeOnCancel: .success([]))
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }),
            store: makeStoreBoundary(loadProducts: { _ in
                try await gate.wait()
            })
        )

        let task = Task { await authority.refreshProducts() }
        defer {
            task.cancel()
            gate.resolve(with: .failure(CancellationError()))
        }
        try #require(await entered.wait())

        task.cancel()
        await task.value

        #expect(authority.products.isSuccess)
    }

    @Test("Ordered multi-product lookup returns empty before load, after initial failure, and for unloaded identifiers")
    func orderedMultiProductLookupReturnsEmptyWhenUnloaded() async {
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }),
            store: makeStoreBoundary(loadProducts: { _ in throw TestFailure() })
        )

        #expect(authority.product(for: TestProductIdentifier.yearly) == nil)
        #expect(authority.products(for: [TestProductIdentifier.yearly, .monthly, .lifetime]).isEmpty)
        #expect(authority.products(for: Set([TestProductIdentifier.monthly])).isEmpty)
        #expect(authority.products(for: [TestProductIdentifier]()).isEmpty)

        await authority.refreshProducts()

        #expect(authority.product(for: TestProductIdentifier.monthly) == nil)
        #expect(authority.products(for: [TestProductIdentifier.monthly, .yearly]).isEmpty)
    }

    @Test("Product and multi-product lookups participate in products observation without spurious failure notifications")
    func productLookupsParticipateInProductsObservation() async {
        let state = Mutex((shouldFail: false, calls: 0))
        let authority = EntitlementAuthority(
            configuration: makeConfiguration(shouldLoadCurrentEntitlementsFromStoreKit: { false }),
            store: makeStoreBoundary(loadProducts: { _ in
                let shouldFail = state.withLock { current -> Bool in
                    current.calls += 1
                    return current.shouldFail
                }
                if shouldFail {
                    throw TestFailure()
                }
                return []
            })
        )

        let singleLookupChanged = Mutex(false)
        withObservationTracking {
            _ = authority.product(for: TestProductIdentifier.yearly)
        } onChange: {
            singleLookupChanged.withLock { $0 = true }
        }

        let multiLookupChanged = Mutex(false)
        withObservationTracking {
            _ = authority.products(for: [TestProductIdentifier.yearly, .monthly])
        } onChange: {
            multiLookupChanged.withLock { $0 = true }
        }

        await authority.refreshProducts()

        #expect(singleLookupChanged.withLock { $0 })
        #expect(multiLookupChanged.withLock { $0 })
        #expect(authority.products(for: [TestProductIdentifier.yearly, .monthly]).isEmpty)

        let singleChangedOnFailure = Mutex(false)
        withObservationTracking {
            _ = authority.product(for: TestProductIdentifier.yearly)
        } onChange: {
            singleChangedOnFailure.withLock { $0 = true }
        }

        let multiChangedOnFailure = Mutex(false)
        withObservationTracking {
            _ = authority.products(for: [TestProductIdentifier.yearly, .monthly])
        } onChange: {
            multiChangedOnFailure.withLock { $0 = true }
        }

        state.withLock { $0.shouldFail = true }
        await authority.refreshProducts()

        #expect(!singleChangedOnFailure.withLock { $0 })
        #expect(!multiChangedOnFailure.withLock { $0 })
    }
}

private struct NewerProductFailure: Error {
}

private final class ProductLoadGate: Sendable {
    private struct State: Sendable {
        var continuation: CheckedContinuation<[Product], any Error>?
        var outcome: Result<[Product], any Error>?
    }

    private let entered: TestSignal
    private let outcomeOnCancel: Result<[Product], any Error>
    private let state = Mutex(State())

    init(
        entered: TestSignal,
        outcomeOnCancel: Result<[Product], any Error> = .failure(CancellationError())
    ) {
        self.entered = entered
        self.outcomeOnCancel = outcomeOnCancel
    }

    func wait() async throws -> [Product] {
        entered.signal()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let immediate: Result<[Product], any Error>? = state.withLock { state in
                    if let outcome = state.outcome {
                        return outcome
                    }
                    if Task.isCancelled {
                        state.outcome = outcomeOnCancel
                        return outcomeOnCancel
                    }
                    state.continuation = continuation
                    return nil
                }
                if let immediate {
                    continuation.resume(with: immediate)
                }
            }
        } onCancel: {
            resolve(with: outcomeOnCancel)
        }
    }

    func resolve(with outcome: Result<[Product], any Error>) {
        let continuation: CheckedContinuation<[Product], any Error>? = state.withLock { state in
            guard state.outcome == nil else {
                return nil
            }
            state.outcome = outcome
            let pending = state.continuation
            state.continuation = nil
            return pending
        }
        continuation?.resume(with: outcome)
    }
}
