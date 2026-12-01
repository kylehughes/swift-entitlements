//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

#if os(macOS) || os(iOS)

#if os(macOS)
import AppKit
#endif
import Entitlements
@testable import EntitlementsUI
import Observation
import SwiftUI
import Testing

@MainActor
@Suite("Entitlement Authority View Lifecycle", .serialized, .timeLimit(.minutes(1)))
struct EntitlementAuthorityLifecycleTests {
    @Test("Visible authority replacements transfer lifecycle ownership without resetting content")
    func replacementsTransferOwnershipWithoutResettingContent() async throws {
        let fixture = try await LifecycleFixture.make()

        do {
            let originalIdentity = try await fixture.renderedIdentity(for: fixture.first, revision: 0)
            try await fixture.started(fixture.first)

            var baseline = fixture.events.count
            fixture.model.revision = 1
            let unchangedIdentity = try await fixture.renderedIdentity(for: fixture.first, revision: 1, after: baseline)
            #expect(unchangedIdentity == originalIdentity)
            #expect(fixture.first.isStarted)
            #expect(!fixture.second.isStarted)

            baseline = fixture.events.count
            fixture.model.authority = fixture.second
            let secondIdentity = try await fixture.renderedIdentity(for: fixture.second, revision: 1, after: baseline)
            try await fixture.started(fixture.second, after: baseline)
            #expect(!fixture.first.isStarted)
            #expect(secondIdentity == originalIdentity)

            baseline = fixture.events.count
            fixture.model.authority = fixture.first
            let returnedIdentity = try await fixture.renderedIdentity(for: fixture.first, revision: 1, after: baseline)
            try await fixture.started(fixture.first, after: baseline)
            #expect(!fixture.second.isStarted)
            #expect(returnedIdentity == originalIdentity)

            baseline = fixture.events.count
            fixture.model.isVisible = false
            try await fixture.stopped(fixture.first, after: baseline)
            try await fixture.hidden(after: baseline)

            baseline = fixture.events.count
            fixture.model.authority = fixture.second
            fixture.model.revision = 2
            try await fixture.hidden(revision: 2, after: baseline)
            #expect(!fixture.first.isStarted)
            #expect(!fixture.second.isStarted)

            baseline = fixture.events.count
            fixture.model.isVisible = true
            _ = try await fixture.renderedIdentity(for: fixture.second, revision: 2, after: baseline)
            try await fixture.started(fixture.second, after: baseline)
            #expect(!fixture.first.isStarted)

            baseline = fixture.events.count
            fixture.model.isVisible = false
            try await fixture.stopped(fixture.second, after: baseline)
        } catch {
            await fixture.close()
            throw error
        }

        await fixture.close()
    }

    @Test("Old suspended startups cannot stop an authority after it is installed again")
    func suspendedStartupsCannotStopNewOwnership() async throws {
        let fixture = try await LifecycleFixture.make(holdsStartupCompletions: true)
        let firstID = ObjectIdentifier(fixture.first)
        let secondID = ObjectIdentifier(fixture.second)

        do {
            let originalIdentity = try await fixture.renderedIdentity(for: fixture.first, revision: 0)
            try await fixture.startups.waitForEntry(authority: firstID, number: 1)

            var baseline = fixture.events.count
            fixture.model.authority = fixture.second
            let secondIdentity = try await fixture.renderedIdentity(for: fixture.second, revision: 0, after: baseline)
            try await fixture.startups.waitForEntry(authority: secondID, number: 1)
            #expect(!fixture.first.isStarted)
            #expect(fixture.second.isStarted)
            #expect(secondIdentity == originalIdentity)

            baseline = fixture.events.count
            fixture.model.authority = fixture.first
            let returnedIdentity = try await fixture.renderedIdentity(for: fixture.first, revision: 0, after: baseline)
            try await fixture.startups.waitForEntry(authority: firstID, number: 2)
            #expect(fixture.first.isStarted)
            #expect(!fixture.second.isStarted)
            #expect(returnedIdentity == originalIdentity)

            fixture.startups.release(authority: firstID, number: 1)
            fixture.startups.release(authority: secondID, number: 1)
            try await fixture.startups.waitForExit(authority: firstID, number: 1)
            try await fixture.startups.waitForExit(authority: secondID, number: 1)
            #expect(fixture.first.isStarted)
            #expect(!fixture.second.isStarted)

            baseline = fixture.events.count
            fixture.model.isVisible = false
            try await fixture.stopped(fixture.first, after: baseline)
            fixture.startups.release(authority: firstID, number: 2)
            try await fixture.startups.waitForExit(authority: firstID, number: 2)
            #expect(!fixture.first.isStarted)
        } catch {
            await fixture.close()
            throw error
        }

        await fixture.close()
    }

    @Test("Disappearing before a scheduled startup runs cancels it without starting")
    func disappearingBeforeScheduledStartupCancelsWithoutStarting() async throws {
        let authority = EntitlementAuthority<EmptyEntitlement>(
            configuration: makeEmptyConfiguration(),
            store: makeStoreBoundary()
        )
        let startupSettled = TestSignal()
        var appeared = false
        var disappeared = false
        var didStart = false

        do {
            let token = StartupReleaseToken {
                startupSettled.signal()
            }
            let renderer = ImageRenderer(
                content: AnyView(
                    Color.red
                        .frame(width: 1, height: 1)
                        .entitlementAuthority(authority) { _ in
                            withExtendedLifetime(token) {
                                didStart = true
                            }
                        }
                        .onAppear { appeared = true }
                        .onDisappear { disappeared = true }
                )
            )
            renderer.render { _, _ in }
            #expect(appeared)

            renderer.content = AnyView(Color.blue.frame(width: 1, height: 1))
            renderer.render { _, _ in }
            #expect(disappeared)
        }

        #expect(await startupSettled.wait())
        #expect(!didStart)
    }

    @Test("Counted lifecycle mounts keep a shared authority started until the last mount disappears")
    func countedLifecycleMountsSupportMultipleWindows() async throws {
        let authority = EntitlementAuthority<EmptyEntitlement>(
            configuration: makeEmptyConfiguration(),
            store: makeStoreBoundary()
        )
        let started = TestSignal()
        var startCount = 0

        authority.mountLifecycle { authority in
            startCount += 1
            await authority.start()
            started.signal()
        }
        authority.mountLifecycle { _ in
            startCount += 1
        }

        #expect(await started.wait())
        #expect(authority.isStarted)
        #expect(startCount == 1)

        // Unmounting the first window keeps the authority running for the second window.
        authority.unmountLifecycle()
        #expect(authority.isStarted)

        // Unmounting the final window stops the authority.
        authority.unmountLifecycle()
        #expect(!authority.isStarted)
    }

    @Test("Unmounting one of two mounts before startup runs still starts the authority for the remaining mount")
    func unmountingOneOfTwoMountsBeforeStartupStillStarts() async throws {
        let authority = EntitlementAuthority<EmptyEntitlement>(
            configuration: makeEmptyConfiguration(),
            store: makeStoreBoundary()
        )
        let started = TestSignal()

        authority.mountLifecycle { authority in
            await authority.start()
            started.signal()
        }
        authority.mountLifecycle { _ in }
        authority.unmountLifecycle()

        #expect(await started.wait())
        #expect(authority.isStarted)

        authority.unmountLifecycle()
        #expect(!authority.isStarted)
    }
}

@MainActor
private final class StartupReleaseToken {
    private let onRelease: @MainActor () -> Void

    init(onRelease: @escaping @MainActor () -> Void) {
        self.onRelease = onRelease
    }

    isolated deinit {
        onRelease()
    }
}

@MainActor
private final class HostedViewWindow {
    #if os(macOS)
    private let window: NSWindow
    #elseif os(iOS)
    private var renderer: ImageRenderer<AnyView>?
    #endif

    init<Content: View>(rootView: Content) {
        #if os(macOS)
        _ = NSApplication.shared
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: rootView)
        window.orderFront(nil)
        #elseif os(iOS)
        let renderer = ImageRenderer(content: AnyView(rootView))
        self.renderer = renderer
        renderer.render { _, _ in }
        #endif
    }

    func renderIfNeeded() {
        #if os(iOS)
        renderer?.render { _, _ in }
        #endif
    }

    func close() {
        #if os(macOS)
        window.orderOut(nil)
        window.contentView = nil
        window.close()
        #elseif os(iOS)
        renderer?.content = AnyView(EmptyView())
        renderer?.render { _, _ in }
        renderer = nil
        #endif
    }
}

private enum LifecycleEvent: Sendable {
    case hidden(revision: Int)
    case rendered(authority: ObjectIdentifier, revision: Int, identity: UUID)
    case started(authority: ObjectIdentifier, value: Bool)
    case startupEntered(authority: ObjectIdentifier, number: Int)
    case startupExited(authority: ObjectIdentifier, number: Int)
}

@MainActor
private final class LifecycleFixture {
    let events: LifecycleMailbox
    let first: EntitlementAuthority<EmptyEntitlement>
    let model: LifecycleModel
    let second: EntitlementAuthority<EmptyEntitlement>
    let startups: LifecycleStartups

    private var observationTasks: [Task<Void, Never>] = []
    private let host: HostedViewWindow

    private init(
        events: LifecycleMailbox,
        first: EntitlementAuthority<EmptyEntitlement>,
        second: EntitlementAuthority<EmptyEntitlement>,
        model: LifecycleModel,
        startups: LifecycleStartups,
        observationTasks: [Task<Void, Never>],
        host: HostedViewWindow
    ) {
        self.events = events
        self.first = first
        self.second = second
        self.model = model
        self.startups = startups
        self.observationTasks = observationTasks
        self.host = host
    }

    static func make(holdsStartupCompletions: Bool = false) async throws -> LifecycleFixture {
        let events = LifecycleMailbox()
        let first = EntitlementAuthority<EmptyEntitlement>(
            configuration: makeEmptyConfiguration(),
            store: makeStoreBoundary()
        )
        let second = EntitlementAuthority<EmptyEntitlement>(
            configuration: makeEmptyConfiguration(),
            store: makeStoreBoundary()
        )
        let model = LifecycleModel(authority: first)
        let startups = LifecycleStartups(authorities: [first, second], events: events)

        var observationTasks: [Task<Void, Never>] = []
        var initialSignals: [TestSignal] = []
        for authority in [first, second] {
            let identifier = ObjectIdentifier(authority)
            let attached = TestSignal()
            initialSignals.append(attached)
            observationTasks.append(
                Task { @MainActor in
                    var sawInitial = false
                    for await isStarted in Observations({ authority.isStarted }) {
                        events.record(.started(authority: identifier, value: isStarted))
                        if !sawInitial {
                            sawInitial = true
                            attached.signal()
                        }
                    }
                }
            )
        }
        for signal in initialSignals {
            let attached = await signal.wait()
            if !attached {
                for task in observationTasks {
                    task.cancel()
                }
                for task in observationTasks {
                    await task.value
                }
                try #require(attached)
            }
        }

        let start: (@MainActor (EntitlementAuthority<EmptyEntitlement>) async -> Void)?
        if holdsStartupCompletions {
            start = { @MainActor authority in
                await startups.start(authority)
            }
        } else {
            start = nil
        }
        let host = HostedViewWindow(rootView: LifecycleHarness(model: model, events: events, start: start))
        return LifecycleFixture(
            events: events,
            first: first,
            second: second,
            model: model,
            startups: startups,
            observationTasks: observationTasks,
            host: host
        )
    }

    func close() async {
        let baseline = events.count
        model.isVisible = false
        model.revision += 1
        do {
            try await hidden(revision: model.revision, after: baseline)
            for authority in [first, second] where authority.isStarted {
                try await stopped(authority, after: baseline)
            }
        } catch is CancellationError {
            // Cleanup can run after the test task is cancelled; continue tearing down synchronously.
        } catch {
            Issue.record("The hosted view did not disappear during cleanup: \(error)")
        }
        host.close()
        await startups.finish()
        first.stop()
        second.stop()
        let tasks = observationTasks
        observationTasks.removeAll()
        for task in tasks {
            task.cancel()
        }
        for task in tasks {
            await task.value
        }
        events.cancelWaiters()
    }

    func hidden(revision: Int = 1, after baseline: Int) async throws {
        host.renderIfNeeded()
        _ = try await events.wait(after: baseline) {
            if case let .hidden(revision: actualRevision) = $0 {
                return actualRevision == revision
            }
            return false
        }
    }

    func renderedIdentity(
        for authority: EntitlementAuthority<EmptyEntitlement>,
        revision: Int,
        after baseline: Int = 0
    ) async throws -> UUID {
        host.renderIfNeeded()
        let identifier = ObjectIdentifier(authority)
        let event = try await events.wait(after: baseline) {
            guard case let .rendered(authority: actualAuthority, revision: actualRevision, identity: _) = $0 else {
                return false
            }
            return actualAuthority == identifier && actualRevision == revision
        }
        guard case let .rendered(authority: _, revision: _, identity: identity) = event else {
            throw LifecycleWaitError.unexpectedEvent
        }
        return identity
    }

    func started(_ authority: EntitlementAuthority<EmptyEntitlement>, after baseline: Int = 0) async throws {
        let identifier = ObjectIdentifier(authority)
        _ = try await events.wait(after: baseline) {
            if case let .started(authority: actualAuthority, value: value) = $0 {
                return actualAuthority == identifier && value
            }
            return false
        }
    }

    func stopped(_ authority: EntitlementAuthority<EmptyEntitlement>, after baseline: Int) async throws {
        host.renderIfNeeded()
        let identifier = ObjectIdentifier(authority)
        _ = try await events.wait(after: baseline) {
            if case let .started(authority: actualAuthority, value: value) = $0 {
                return actualAuthority == identifier && !value
            }
            return false
        }
    }
}

@MainActor
private struct LifecycleHarness: View {
    let model: LifecycleModel
    let events: LifecycleMailbox
    let start: (@MainActor (EntitlementAuthority<EmptyEntitlement>) async -> Void)?

    var body: some View {
        if model.isVisible {
            if let start {
                LifecycleProbe(events: events, revision: model.revision)
                    .entitlementAuthority(model.authority, start: start)
            } else {
                LifecycleProbe(events: events, revision: model.revision)
                    .entitlementAuthority(model.authority)
            }
        } else {
            Color.clear
                .onChange(of: model.revision, initial: true) {
                    events.record(.hidden(revision: model.revision))
                }
        }
    }
}

@MainActor
private final class LifecycleMailbox {
    private var transcript: [LifecycleEvent] = []
    private var waiters: [UUID: Waiter] = [:]

    var count: Int {
        transcript.count
    }

    func cancelWaiters() {
        for identifier in Array(waiters.keys) {
            fail(identifier, error: CancellationError())
        }
    }

    func record(_ event: LifecycleEvent) {
        transcript.append(event)
        let matching = waiters.keys.filter { waiters[$0]?.matches(event) == true }
        for identifier in matching {
            guard let waiter = waiters.removeValue(forKey: identifier) else {
                continue
            }
            waiter.timeout.cancel()
            waiter.continuation.resume(returning: event)
        }
    }

    func wait(
        after baseline: Int = 0,
        matching matches: @escaping @MainActor (LifecycleEvent) -> Bool
    ) async throws -> LifecycleEvent {
        let identifier = UUID()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            if let event = transcript.dropFirst(baseline).first(where: matches) {
                return event
            }
            return try await withCheckedThrowingContinuation { continuation in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                let timeout = Task { @MainActor [weak self] in
                    do {
                        try await Task.sleep(for: .seconds(15))
                        self?.fail(identifier, error: LifecycleWaitError.timedOut)
                    } catch {
                        return
                    }
                }
                waiters[identifier] = Waiter(continuation: continuation, matches: matches, timeout: timeout)
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.fail(identifier, error: CancellationError())
            }
        }
    }

    private func fail(_ identifier: UUID, error: any Error) {
        guard let waiter = waiters.removeValue(forKey: identifier) else {
            return
        }
        waiter.timeout.cancel()
        waiter.continuation.resume(throwing: error)
    }

    private struct Waiter {
        let continuation: CheckedContinuation<LifecycleEvent, any Error>
        let matches: @MainActor (LifecycleEvent) -> Bool
        let timeout: Task<Void, Never>
    }
}

@MainActor
@Observable
private final class LifecycleModel {
    var authority: EntitlementAuthority<EmptyEntitlement>
    var isVisible = true
    var revision = 0

    init(authority: EntitlementAuthority<EmptyEntitlement>) {
        self.authority = authority
    }
}

@MainActor
private struct LifecycleProbe: View {
    let events: LifecycleMailbox
    let revision: Int

    @Environment(EntitlementAuthority<EmptyEntitlement>.self)
    private var authority

    @State private var identity = UUID()

    var body: some View {
        Text("Lifecycle probe \(revision)")
            .onChange(of: Snapshot(authority: ObjectIdentifier(authority), revision: revision), initial: true) {
                events.record(.rendered(authority: ObjectIdentifier(authority), revision: revision, identity: identity))
            }
    }

    private struct Snapshot: Equatable {
        let authority: ObjectIdentifier
        let revision: Int
    }
}

@MainActor
private final class LifecycleStartups {
    private let authorities: [EntitlementAuthority<EmptyEntitlement>]
    private let events: LifecycleMailbox
    private var gates: [ObjectIdentifier: [LifecycleStartupGate]] = [:]
    private var isClosing = false

    init(authorities: [EntitlementAuthority<EmptyEntitlement>], events: LifecycleMailbox) {
        self.authorities = authorities
        self.events = events
    }

    func finish() async {
        isClosing = true
        let pending = gates
        for gates in pending.values {
            for gate in gates {
                gate.release()
            }
        }
        for (authority, gates) in pending {
            for number in 1...gates.count {
                let exitWait = Task { @MainActor in
                    try await self.waitForExit(authority: authority, number: number)
                }
                do {
                    try await exitWait.value
                } catch {
                    Issue.record("A hosted startup did not finish during cleanup: \(error)")
                }
            }
        }
    }

    func release(authority: ObjectIdentifier, number: Int) {
        gates[authority]?[number - 1].release()
    }

    func start(_ authority: EntitlementAuthority<EmptyEntitlement>) async {
        guard !isClosing else {
            return
        }
        for previousAuthority in authorities where previousAuthority !== authority {
            #expect(!previousAuthority.isStarted)
        }
        let identifier = ObjectIdentifier(authority)
        let gate = LifecycleStartupGate()
        gates[identifier, default: []].append(gate)
        let number = gates[identifier, default: []].count
        await authority.start()
        events.record(.startupEntered(authority: identifier, number: number))
        await gate.wait()
        events.record(.startupExited(authority: identifier, number: number))
    }

    func waitForEntry(authority: ObjectIdentifier, number: Int) async throws {
        _ = try await events.wait {
            if case let .startupEntered(authority: actualAuthority, number: actualNumber) = $0 {
                return actualAuthority == authority && actualNumber == number
            }
            return false
        }
    }

    func waitForExit(authority: ObjectIdentifier, number: Int) async throws {
        _ = try await events.wait {
            if case let .startupExited(authority: actualAuthority, number: actualNumber) = $0 {
                return actualAuthority == authority && actualNumber == number
            }
            return false
        }
    }
}

@MainActor
private final class LifecycleStartupGate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var isReleased = false

    func release() {
        isReleased = true
        continuation?.resume()
        continuation = nil
    }

    func wait() async {
        guard !isReleased else {
            return
        }
        await withCheckedContinuation {
            continuation = $0
        }
    }
}

private enum LifecycleWaitError: Error {
    case timedOut
    case unexpectedEvent
}

#endif
