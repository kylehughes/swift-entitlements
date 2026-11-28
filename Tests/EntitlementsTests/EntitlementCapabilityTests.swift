//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

@testable import Entitlements
import EntitlementsUI
import SwiftUI
import Testing

@MainActor
@Suite("Entitlement Capability")
struct EntitlementCapabilityTests {
    @Test("Authority resolves capabilities across loading, failed, empty, single, and multiple entitlements")
    func authorityResolvesCapabilitiesAcrossEntitlementStates() {
        let inProgress = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .inProgress)
        )
        let failed = EntitlementAuthority(
            configuration: makeConfiguration(cachedEntitlements: .completed(.failure(TestFailure())))
        )
        let empty = makeAuthority(holding: [])
        let pro = makeAuthority(holding: [.pro])
        let lifetime = makeAuthority(holding: [.lifetime])
        let both = makeAuthority(holding: [.pro, .lifetime])

        #expect(inProgress.value(for: ProjectQuotaCapability.maxProjects) == 3)
        #expect(failed.value(for: ProjectQuotaCapability.maxProjects) == 3)
        #expect(empty.value(for: ProjectQuotaCapability.maxProjects) == 3)
        #expect(pro.value(for: ProjectQuotaCapability.maxProjects) == 100)
        #expect(lifetime.value(for: ProjectQuotaCapability.maxProjects) == nil)
        #expect(both.value(for: ProjectQuotaCapability.maxProjects) == nil)

        #expect(inProgress.value(for: TierCapability.tier) == .free)
        #expect(inProgress.value(for: TierCapability.tier, given: false) == .free)
        #expect(inProgress.value(for: TierCapability.tier, given: true) == .beta)

        #expect(failed.value(for: TierCapability.tier) == .free)
        #expect(failed.value(for: TierCapability.tier, given: false) == .free)
        #expect(failed.value(for: TierCapability.tier, given: true) == .beta)

        #expect(empty.value(for: TierCapability.tier) == .free)
        #expect(empty.value(for: TierCapability.tier, given: false) == .free)
        #expect(empty.value(for: TierCapability.tier, given: true) == .beta)

        #expect(pro.value(for: TierCapability.tier) == .pro)
        #expect(pro.value(for: TierCapability.tier, given: false) == .pro)
        #expect(pro.value(for: TierCapability.tier, given: true) == .pro)

        #expect(lifetime.value(for: TierCapability.tier) == .lifetime)
        #expect(lifetime.value(for: TierCapability.tier, given: false) == .lifetime)
        #expect(lifetime.value(for: TierCapability.tier, given: true) == .lifetime)

        #expect(both.value(for: TierCapability.tier) == .lifetime)
        #expect(both.value(for: TierCapability.tier, given: false) == .lifetime)
        #expect(both.value(for: TierCapability.tier, given: true) == .lifetime)
    }

    @Test("EntitledCapability resolves environment authority state across replacements")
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
        #expect(lockedSnapshot.quotaCapability == .maxProjects)
        #expect(lockedSnapshot.maxProjects == 3)
        #expect(lockedSnapshot.tierCapability == .tier)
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

    @Test("Reading capability values inside observeState tracks entitlement changes")
    func readingCapabilityValuesInsideObserveStateTracksEntitlementChanges() async {
        let authority = makeAuthority(holding: [], shouldLoadCurrentEntitlementsFromStoreKit: { false })
        let updated = TestSignal()
        var observedQuotas: [Int?] = []

        let observation = authority.observeState { authority in
            let quota = authority.value(for: ProjectQuotaCapability.maxProjects)
            observedQuotas.append(quota)
            if observedQuotas.count == 2 {
                updated.signal()
            }
        }
        defer { observation.cancel() }

        #expect(observedQuotas == [3])

        authority.resolve(
            TransactionFixture(productID: TestProductIdentifier.monthly.id),
            mappedTo: .pro
        )

        #expect(await updated.wait())
        #expect(observedQuotas == [3, 100])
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

private enum TierCapability: EntitlementCapability {
    typealias AlternativeCondition = Bool
    typealias Entitlement = TestEntitlement
    typealias Value = AccessTier

    case tier

    func value(for entitlements: Set<TestEntitlement>) -> AccessTier {
        if entitlements.contains(.lifetime) {
            return .lifetime
        }
        if entitlements.contains(.pro) {
            return .pro
        }
        return .free
    }

    func value(for entitlements: Set<TestEntitlement>, given isBetaTester: Bool) -> AccessTier {
        let storeTier = value(for: entitlements)
        if storeTier != .free {
            return storeTier
        }
        return isBetaTester ? .beta : .free
    }
}

private struct CapabilityResolutionSnapshot {
    let quotaCapability: ProjectQuotaCapability
    let maxProjects: Int?
    let tierCapability: TierCapability
    let standardTier: AccessTier
    let betaTier: AccessTier
}

@MainActor
private struct CapabilityResolutionProbe: View {
    let onRead: @MainActor (CapabilityResolutionSnapshot) -> Void

    @EntitledCapability(ProjectQuotaCapability.maxProjects)
    private var maxProjects

    @EntitledCapability(capability: TierCapability.tier)
    private var tier

    var body: some View {
        let _ = onRead(
            CapabilityResolutionSnapshot(
                quotaCapability: maxProjects.capability,
                maxProjects: maxProjects.value(),
                tierCapability: tier.capability,
                standardTier: tier.value(given: false),
                betaTier: tier.value(given: true)
            )
        )
        Color.black.frame(width: 1, height: 1)
    }
}
