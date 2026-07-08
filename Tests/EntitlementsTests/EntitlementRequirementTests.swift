//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

@testable import Entitlements
import Foundation
import Testing

@Suite("Entitlement Requirement")
struct EntitlementRequirementTests {
    @Test("Round-tripping a requirement through JSON preserves its value")
    func roundTripsThroughJSON() throws {
        let requirement = EntitlementRequirement<TestEntitlement>(
            preferredEntitlement: .lifetime,
            entitlements: [.lifetime, .pro]
        )

        let data = try JSONEncoder().encode(requirement)
        let decoded = try JSONDecoder().decode(EntitlementRequirement<TestEntitlement>.self, from: data)

        #expect(decoded == requirement)
    }

    @Test("Decoding a payload missing the preferred entitlement from its set repairs the invariant")
    func decodingRepairsMissingPreferredEntitlement() throws {
        let json = """
        {"preferredEntitlement":"lifetime","entitlements":["pro"]}
        """

        let decoded = try JSONDecoder().decode(
            EntitlementRequirement<TestEntitlement>.self,
            from: Data(json.utf8)
        )

        #expect(decoded.preferredEntitlement == .lifetime)
        #expect(decoded.entitlements.contains(.lifetime))
        #expect(decoded.entitlements.contains(.pro))
    }

    @Test("Decoding a payload with an empty entitlement set falls back to the preferred entitlement")
    func decodingEmptyEntitlementsFallsBackToPreferredEntitlement() throws {
        let json = """
        {"preferredEntitlement":"pro","entitlements":[]}
        """

        let decoded = try JSONDecoder().decode(
            EntitlementRequirement<TestEntitlement>.self,
            from: Data(json.utf8)
        )

        #expect(decoded.entitlements == [.pro])
    }
}
