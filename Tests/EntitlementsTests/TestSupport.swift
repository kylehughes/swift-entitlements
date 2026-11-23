//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import AsyncResult
import Entitlements
import EntitlementsUI
import Foundation
import StoreKit
import Synchronization

enum TestProductIdentifier: String, CaseIterable, StoreProductIdentifier {
    case lifetime = "com.example.entitlements.lifetime"
    case monthly = "com.example.entitlements.monthly"
    case yearly = "com.example.entitlements.yearly"
}

enum TestEntitlement: String, StoreEntitlement {
    case lifetime
    case pro

    init?(transaction: Transaction) {
        switch TestProductIdentifier(transaction: transaction) {
        case .some(.lifetime):
            self = .lifetime
        case .some(.monthly), .some(.yearly):
            self = .pro
        case .none:
            return nil
        }
    }

    var preferredProductIdentifier: TestProductIdentifier {
        switch self {
        case .lifetime: .lifetime
        case .pro: .yearly
        }
    }

    var title: String {
        switch self {
        case .lifetime: "Lifetime"
        case .pro: "Pro"
        }
    }
}

enum TestFeature: EntitlementFeature {
    typealias AlternativeCondition = Bool
    typealias Entitlement = TestEntitlement

    case export
    case sync

    var entitlementRequirement: EntitlementRequirement<TestEntitlement> {
        switch self {
        case .export: .init(preferredEntitlement: .lifetime, entitlements: [.pro])
        case .sync: .init(.pro)
        }
    }

    func isAlternativelyEntitled(basedOn alternativeCondition: Bool) -> Bool {
        alternativeCondition
    }
}

enum StoreOnlyFeature: EntitlementFeature {
    typealias Entitlement = TestEntitlement

    case archive

    var entitlementRequirement: EntitlementRequirement<TestEntitlement> {
        .init(.lifetime)
    }
}

struct InferredFeature: EntitlementFeature {
    typealias Entitlement = TestEntitlement

    var entitlementRequirement: EntitlementRequirement<TestEntitlement> {
        .init(.pro)
    }
}

extension EntitlementFeature where Self == InferredFeature {
    static var inferredFeature: Self {
        Self()
    }
}

enum EmptyProductIdentifier: String, StoreProductIdentifier {
    case unused = "com.example.entitlements.unused"

    static var allIDs: Set<String> {
        []
    }
}

enum EmptyEntitlement: StoreEntitlement {
    case placeholder

    init?(transaction _: Transaction) {
        nil
    }

    var preferredProductIdentifier: EmptyProductIdentifier {
        .unused
    }

    var title: String {
        "Placeholder"
    }
}

struct TestFailure: Error {
}

struct TransactionFixture: EntitlementTransaction {
    var expirationDate: Date?
    var id: UInt64 = 1
    var isUpgraded = false
    var onFinish: @MainActor @Sendable () -> Void = {}
    var ownershipType: Transaction.OwnershipType = .purchased
    var productID = TestProductIdentifier.monthly.id
    var productType: Product.ProductType = .nonConsumable
    var purchaseDate = Date(timeIntervalSince1970: 100)
    var revocationDate: Date?
    /// Overrides the signing date, which otherwise follows the latest of the purchase and revocation dates.
    var signedDateOverride: Date?

    var signedDate: Date {
        signedDateOverride ?? max(purchaseDate, revocationDate ?? purchaseDate)
    }

    func finish() async {
        await onFinish()
    }
}

extension Transaction.OwnershipType {
    /// An ownership type the package must not count as a personal purchase, spelled by raw value so the test target
    /// builds with SDKs that predate the `assigned` symbol.
    static let assignedForTesting = Self(rawValue: "ASSIGNED")
}

@MainActor
final class EntitlementStateRecorder {
    private(set) var values: [EntitlementAuthority<TestEntitlement>.EntitlementState] = []

    func append(_ value: EntitlementAuthority<TestEntitlement>.EntitlementState) {
        values.append(value)
    }
}

extension EntitlementAuthority<TestEntitlement>.EntitlementState {
    var completedEntitlements: Set<TestEntitlement>? {
        switch self {
        case let .completed(.success(entitlements)): entitlements
        case .completed(.failure), .inProgress: nil
        }
    }
}

@MainActor
func makeConfiguration(
    cachedEntitlements: EntitlementAuthority<TestEntitlement>.EntitlementState = .completed(.success([])),
    recorder: EntitlementStateRecorder = EntitlementStateRecorder(),
    shouldLoadCurrentEntitlementsFromStoreKit: @escaping @MainActor () -> Bool = { true },
    logDebug: @escaping @MainActor (String) -> Void = { _ in },
    syncPurchasesWithAppStore: @escaping @MainActor () async throws -> Void = {}
) -> EntitlementAuthority<TestEntitlement>.Configuration {
    .init(
        loadCachedEntitlements: { cachedEntitlements },
        storeCachedEntitlements: { recorder.append($0) },
        shouldLoadCurrentEntitlementsFromStoreKit: shouldLoadCurrentEntitlementsFromStoreKit,
        logDebug: logDebug,
        syncPurchasesWithAppStore: syncPurchasesWithAppStore
    )
}

@MainActor
func makeAuthority(
    holding entitlements: Set<TestEntitlement> = [],
    recorder: EntitlementStateRecorder = EntitlementStateRecorder(),
    shouldLoadCurrentEntitlementsFromStoreKit: @escaping @MainActor () -> Bool = { true },
    logDebug: @escaping @MainActor (String) -> Void = { _ in }
) -> EntitlementAuthority<TestEntitlement> {
    EntitlementAuthority(
        configuration: makeConfiguration(
            cachedEntitlements: .completed(.success(entitlements)),
            recorder: recorder,
            shouldLoadCurrentEntitlementsFromStoreKit: shouldLoadCurrentEntitlementsFromStoreKit,
            logDebug: logDebug
        )
    )
}

@MainActor
func makeEmptyConfiguration(
    cachedEntitlements: EntitlementAuthority<EmptyEntitlement>.EntitlementState = .completed(.success([])),
    shouldLoadCurrentEntitlementsFromStoreKit: @escaping @MainActor () -> Bool = { false },
    logDebug: @escaping @MainActor (String) -> Void = { _ in },
    syncPurchasesWithAppStore: @escaping @MainActor () async throws -> Void = {}
) -> EntitlementAuthority<EmptyEntitlement>.Configuration {
    .init(
        loadCachedEntitlements: { cachedEntitlements },
        storeCachedEntitlements: { _ in },
        shouldLoadCurrentEntitlementsFromStoreKit: shouldLoadCurrentEntitlementsFromStoreKit,
        logDebug: logDebug,
        syncPurchasesWithAppStore: syncPurchasesWithAppStore
    )
}

@MainActor
func makeResolver<Value>(
    for value: Value,
    unlockedWith entitlements: Set<TestEntitlement> = []
) -> Entitled<Value, TestEntitlement>.Resolver {
    .init(
        entitlementAuthority: makeAuthority(holding: entitlements),
        value: value
    )
}

final class TestSignal: Sendable {
    private struct State: Sendable {
        var isSignalled = false
        var waiters: [UUID: (continuation: CheckedContinuation<Bool, Never>, timeout: Task<Void, Never>)] = [:]
    }

    private let state = Mutex(State())

    func signal() {
        let pending = state.withLock {
            $0.isSignalled = true
            let waiters = $0.waiters
            $0.waiters.removeAll()
            return waiters
        }
        for waiter in pending.values {
            waiter.timeout.cancel()
            waiter.continuation.resume(returning: true)
        }
    }

    func wait(timeout: Duration = .seconds(30)) async -> Bool {
        await withCheckedContinuation { continuation in
            state.withLock { state in
                if state.isSignalled {
                    continuation.resume(returning: true)
                    return
                }
                let id = UUID()
                let timeoutTask = Task {
                    do {
                        try await Task.sleep(for: timeout)
                    } catch {
                        return
                    }
                    let waiter = self.state.withLock { $0.waiters.removeValue(forKey: id) }
                    waiter?.continuation.resume(returning: false)
                }
                state.waiters[id] = (continuation, timeoutTask)
            }
        }
    }
}

struct TransactionCheckpoint: Error, CustomStringConvertible {
    var description: String { "transaction-checkpoint" }
}

typealias TestTransactionResult = EntitlementTransactionResult<TestEntitlement>

func transactionResults(_ results: [TestTransactionResult]) -> AsyncStream<TestTransactionResult> {
    AsyncStream { continuation in
        for result in results {
            continuation.yield(result)
        }
        continuation.finish()
    }
}

func makeStoreBoundary<Entitlement: StoreEntitlement>(
    currentEntitlements: @escaping @Sendable () -> EntitlementAuthority<Entitlement>.StoreBoundary.EntitlementStream = {
        AsyncStream { $0.finish() }
    },
    loadProducts: @escaping @Sendable (Set<String>) async throws -> [Product] = { _ in [] },
    statusUpdates: @escaping @Sendable () -> EntitlementAuthority<Entitlement>.StoreBoundary.StatusStream = {
        AsyncStream { $0.finish() }
    },
    transactionUpdates: @escaping @Sendable () -> EntitlementAuthority<Entitlement>.StoreBoundary.TransactionUpdateStream = {
        AsyncStream { $0.finish() }
    }
) -> EntitlementAuthority<Entitlement>.StoreBoundary {
    .init(
        currentEntitlements: currentEntitlements,
        loadProducts: loadProducts,
        statusUpdates: statusUpdates,
        transactionUpdates: transactionUpdates
    )
}

/// An async sequence that delivers yielded elements even after task cancellation and signals iterator attachment and exit.
final class GatedAsyncSequence<Element: Sendable>: AsyncSequence, Sendable {
    typealias Failure = Never

    private struct State: Sendable {
        var buffer: [Element] = []
        var isFinished = false
        var waitingContinuation: CheckedContinuation<Element?, Never>?
    }

    private enum NextAction {
        case resume(Element?)
        case suspend
    }

    private let onConsumerWaiting: @Sendable () -> Void
    private let onIteratorDeinit: @Sendable () -> Void
    private let state = Mutex(State())

    init(
        onConsumerWaiting: @escaping @Sendable () -> Void = {},
        onIteratorDeinit: @escaping @Sendable () -> Void = {}
    ) {
        self.onConsumerWaiting = onConsumerWaiting
        self.onIteratorDeinit = onIteratorDeinit
    }

    struct AsyncIterator: AsyncIteratorProtocol {
        fileprivate let lifetime: IteratorLifetime
        fileprivate let sequence: GatedAsyncSequence<Element>

        func next() async -> Element? {
            await sequence.nextElement()
        }
    }

    func makeAsyncIterator() -> AsyncIterator {
        AsyncIterator(lifetime: IteratorLifetime(onDeinit: onIteratorDeinit), sequence: self)
    }

    func yield(_ element: Element) {
        let continuation: CheckedContinuation<Element?, Never>? = state.withLock { state in
            guard !state.isFinished else {
                return nil
            }
            if let waiting = state.waitingContinuation {
                state.waitingContinuation = nil
                return waiting
            }
            state.buffer.append(element)
            return nil
        }
        continuation?.resume(returning: element)
    }

    func finish() {
        let continuation: CheckedContinuation<Element?, Never>? = state.withLock { state in
            state.isFinished = true
            let waiting = state.waitingContinuation
            state.waitingContinuation = nil
            return waiting
        }
        continuation?.resume(returning: nil)
    }

    private func nextElement() async -> Element? {
        await withCheckedContinuation { continuation in
            let action: NextAction = state.withLock { state in
                if !state.buffer.isEmpty {
                    return .resume(state.buffer.removeFirst())
                }
                if state.isFinished {
                    return .resume(nil)
                }
                precondition(state.waitingContinuation == nil, "GatedAsyncSequence supports one consumer at a time.")
                state.waitingContinuation = continuation
                return .suspend
            }
            switch action {
            case let .resume(element):
                continuation.resume(returning: element)
            case .suspend:
                onConsumerWaiting()
            }
        }
    }
}

private final class IteratorLifetime: Sendable {
    private let onDeinit: @Sendable () -> Void

    init(onDeinit: @escaping @Sendable () -> Void) {
        self.onDeinit = onDeinit
    }

    deinit {
        onDeinit()
    }
}
