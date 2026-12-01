//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

@testable import Entitlements
import EntitlementsUI
import Observation
import StoreKit
import SwiftUI
import Testing

@MainActor
@Suite("Entitlement Capability")
struct EntitlementCapabilityTests {
    @Test("Authority resolves capabilities across loading, empty, single, and multiple entitlements")
    func authorityResolvesCapabilitiesAcrossEntitlementStates() {
        let inProgress = EntitlementAuthority<TestEntitlement>(configuration: .ephemeral())
        let empty = makeAuthority(holding: [])
        let pro = makeAuthority(holding: [.pro])
        let lifetime = makeAuthority(holding: [.lifetime])
        let both = makeAuthority(holding: [.pro, .lifetime])

        #expect(inProgress.value(for: ProjectQuotaCapability.maxProjects) == 3)
        #expect(empty.value(for: ProjectQuotaCapability.maxProjects) == 3)
        #expect(pro.value(for: ProjectQuotaCapability.maxProjects) == 100)
        #expect(lifetime.value(for: ProjectQuotaCapability.maxProjects) == nil)
        #expect(both.value(for: ProjectQuotaCapability.maxProjects) == nil)

        #expect(inProgress.value(for: TierCapability(isBetaTester: false)) == .free)
        #expect(inProgress.value(for: TierCapability(isBetaTester: true)) == .beta)
        #expect(empty.value(for: TierCapability(isBetaTester: false)) == .free)
        #expect(empty.value(for: TierCapability(isBetaTester: true)) == .beta)
        #expect(pro.value(for: TierCapability(isBetaTester: false)) == .pro)
        #expect(pro.value(for: TierCapability(isBetaTester: true)) == .pro)
        #expect(lifetime.value(for: TierCapability(isBetaTester: false)) == .lifetime)
        #expect(both.value(for: TierCapability(isBetaTester: true)) == .lifetime)
    }

    @Test("EntitledCapability resolves values directly from the environment authority across replacements")
    func entitledCapabilityResolvesEnvironmentAuthorityStateAcrossReplacements() throws {
        let locked = makeAuthority(holding: [])
        let pro = makeAuthority(holding: [.pro])
        let lifetime = makeAuthority(holding: [.lifetime])
        var snapshots: [CapabilityResolutionSnapshot] = []

        func makeContent(for authority: EntitlementAuthority<TestEntitlement>) -> some View {
            CapabilityResolutionProbe { snapshots.append($0) }
                .environment(authority)
        }

        let renderer = ImageRenderer(content: makeContent(for: locked))
        _ = try #require(renderer.cgImage)
        let lockedSnapshot = try #require(snapshots.last)
        #expect(lockedSnapshot.maxProjects == 3)
        #expect(lockedSnapshot.standardTier == .free)
        #expect(lockedSnapshot.betaTier == .beta)

        renderer.content = makeContent(for: pro)
        _ = try #require(renderer.cgImage)
        let proSnapshot = try #require(snapshots.last)
        #expect(proSnapshot.maxProjects == 100)
        #expect(proSnapshot.standardTier == .pro)
        #expect(proSnapshot.betaTier == .pro)

        renderer.content = makeContent(for: lifetime)
        _ = try #require(renderer.cgImage)
        let lifetimeSnapshot = try #require(snapshots.last)
        #expect(lifetimeSnapshot.maxProjects == nil)
        #expect(lifetimeSnapshot.standardTier == .lifetime)
        #expect(lifetimeSnapshot.betaTier == .lifetime)
    }

    @Test("Labeled EntitledCapability initializer lets constrained app extensions avoid infinite recursion")
    func labeledCapabilityInitializerSupportsConstrainedAppExtensions() throws {
        let pro = makeAuthority(holding: [.pro])
        var resolvedValue: Int??
        let renderer = ImageRenderer(
            content: ConstrainedCapabilityProbe { resolvedValue = $0 }
                .environment(pro)
        )
        _ = try #require(renderer.cgImage)
        #expect(resolvedValue == .some(100))
    }

    @Test("Reading capability values inside Observations tracks entitlement changes")
    func readingCapabilityValuesInsideObservationsTracksEntitlementChanges() async throws {
        let authority = makeAuthority(holding: [], shouldLoadCurrentEntitlementsFromStoreKit: { false })
        let initialSeen = TestSignal()
        let updated = TestSignal()
        var observedQuotas: [Int?] = []

        let task = Task { @MainActor in
            for await quota in Observations({ authority.value(for: ProjectQuotaCapability.maxProjects) }) {
                observedQuotas.append(quota)
                if observedQuotas.count == 1 {
                    initialSeen.signal()
                } else if observedQuotas.count == 2 {
                    updated.signal()
                    break
                }
            }
        }
        do {
            try #require(await initialSeen.wait())
            #expect(observedQuotas == [3])

            authority.resolve(
                TransactionFixture(productID: TestProductIdentifier.monthly.id),
                mappedTo: .pro
            )

            try #require(await updated.wait())
            #expect(observedQuotas == [3, 100])
            task.cancel()
            await task.value
        } catch {
            task.cancel()
            await task.value
            throw error
        }
    }
}

private enum ProjectQuotaCapability: EntitlementCapability {
    typealias Entitlement = TestEntitlement
    typealias Value = Int?

    case maxProjects

    func value(for entitlements: Set<TestEntitlement>) -> Int? {
        if entitlements.contains(.lifetime) {
            return nil
        }
        if entitlements.contains(.pro) {
            return 100
        }
        return 3
    }
}

private enum AccessTier: Equatable, Sendable {
    case beta
    case free
    case lifetime
    case pro
}

private struct TierCapability: EntitlementCapability {
    let isBetaTester: Bool

    func value(for entitlements: Set<TestEntitlement>) -> AccessTier {
        if entitlements.contains(.lifetime) {
            return .lifetime
        }
        if entitlements.contains(.pro) {
            return .pro
        }
        return isBetaTester ? .beta : .free
    }
}

private struct CapabilityResolutionSnapshot {
    let maxProjects: Int?
    let standardTier: AccessTier
    let betaTier: AccessTier
}

@MainActor
private struct CapabilityResolutionProbe: View {
    let onRead: @MainActor (CapabilityResolutionSnapshot) -> Void

    @EntitledCapability(ProjectQuotaCapability.maxProjects)
    private var maxProjects

    @EntitledCapability(TierCapability(isBetaTester: false))
    private var standardTier

    @EntitledCapability(TierCapability(isBetaTester: true))
    private var betaTier

    var body: some View {
        let _ = onRead(
            CapabilityResolutionSnapshot(
                maxProjects: maxProjects,
                standardTier: standardTier,
                betaTier: betaTier
            )
        )
        Color.black.frame(width: 1, height: 1)
    }
}

extension EntitledCapability where Capability == ProjectQuotaCapability {
    fileprivate init(_ capability: ProjectQuotaCapability = .maxProjects) {
        self.init(capability: capability)
    }
}

@MainActor
private struct ConstrainedCapabilityProbe: View {
    let onRead: @MainActor (Int?) -> Void

    @EntitledCapability(.maxProjects)
    private var maxProjects

    var body: some View {
        let _ = onRead(maxProjects)
        Color.black.frame(width: 1, height: 1)
    }
}
