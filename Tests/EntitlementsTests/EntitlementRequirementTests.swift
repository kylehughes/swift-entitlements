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
        let requirement = EntitlementRequirement<TestEntitlement>(.lifetime, or: [.pro])

        let data = try JSONEncoder().encode(requirement)
        let decoded = try JSONDecoder().decode(EntitlementRequirement<TestEntitlement>.self, from: data)

        #expect(decoded == requirement)
    }

    @Test("Decoding fixed historical JSON payloads preserves singleton and multi-entitlement requirements")
    func decodingFixedHistoricalPayloadsPreservesRequirements() throws {
        let singletonJSON = #"{"preferredEntitlement":"pro","entitlements":["pro"]}"#
        let multiJSON = #"{"preferredEntitlement":"lifetime","entitlements":["lifetime","pro"]}"#

        let decodedSingleton = try JSONDecoder().decode(
            EntitlementRequirement<TestEntitlement>.self,
            from: Data(singletonJSON.utf8)
        )
        let decodedMulti = try JSONDecoder().decode(
            EntitlementRequirement<TestEntitlement>.self,
            from: Data(multiJSON.utf8)
        )

        #expect(decodedSingleton == EntitlementRequirement(.pro))
        #expect(decodedSingleton.allEntitlements == nil)
        #expect(decodedMulti == EntitlementRequirement(.lifetime, or: [.pro]))
        #expect(decodedMulti.allEntitlements == [.lifetime, .pro])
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
        #expect(decoded == EntitlementRequirement(.pro))
        #expect(decoded.allEntitlements == nil)
    }

    @Test("Single-entitlement initializers preserve equality, hashing, contains, and nil set storage")
    func singletonInitializersShareEqualityHashingAndRepresentation() {
        let single = EntitlementRequirement<TestEntitlement>(.pro)
        let fromEmpty = EntitlementRequirement<TestEntitlement>(.pro, or: [])
        let fromSingleSet = EntitlementRequirement<TestEntitlement>(.pro, or: [.pro])

        #expect(single == fromEmpty)
        #expect(single == fromSingleSet)
        #expect(fromEmpty == fromSingleSet)
        #expect(single.hashValue == fromEmpty.hashValue)
        #expect(single.hashValue == fromSingleSet.hashValue)
        #expect(Set([single, fromEmpty, fromSingleSet]).count == 1)

        #expect(single.allEntitlements == nil)
        #expect(fromEmpty.allEntitlements == nil)
        #expect(fromSingleSet.allEntitlements == nil)
        #expect(single.preferredEntitlement == .pro)
        #expect(single.entitlements == [.pro])
        #expect(single.contains(.pro))
        #expect(!single.contains(.lifetime))
    }

    @Test("Multi-entitlement initializers preserve equality, hashing, preferred entitlement, and contains")
    func multiEntitlementInitializersShareEqualityHashingAndPreference() {
        let implicitPreferred = EntitlementRequirement<TestEntitlement>(.lifetime, or: [.pro])
        let explicitPreferred = EntitlementRequirement<TestEntitlement>(.lifetime, or: [.lifetime, .pro])
        let reversedPreference = EntitlementRequirement<TestEntitlement>(.pro, or: [.lifetime])

        #expect(implicitPreferred == explicitPreferred)
        #expect(implicitPreferred.hashValue == explicitPreferred.hashValue)
        #expect(Set([implicitPreferred, explicitPreferred]).count == 1)
        #expect(implicitPreferred != reversedPreference)
        #expect(implicitPreferred.allEntitlements == [.lifetime, .pro])
        #expect(implicitPreferred.entitlements == [.lifetime, .pro])
        #expect(implicitPreferred.contains(.lifetime))
        #expect(implicitPreferred.contains(.pro))
    }

    @Test("Encoding a single-entitlement requirement preserves the exact JSON wire format and round-trips")
    func singletonEncodingMatchesPreviousWireFormatAndRoundTrips() throws {
        let requirement = EntitlementRequirement<TestEntitlement>(.pro)

        let data = try JSONEncoder().encode(requirement)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])

        #expect(Set(object.keys) == ["entitlements", "preferredEntitlement"])
        #expect(object["preferredEntitlement"] as? String == "pro")
        #expect(object["entitlements"] as? [String] == ["pro"])

        let decoded = try JSONDecoder().decode(EntitlementRequirement<TestEntitlement>.self, from: data)
        #expect(decoded == requirement)
        #expect(decoded.allEntitlements == nil)
    }

    @Test("Decoding fails when a required coding key is missing")
    func decodingRequiresBothCodingKeys() {
        let missingEntitlements = Data(#"{"preferredEntitlement":"pro"}"#.utf8)
        let missingPreferred = Data(#"{"entitlements":["pro"]}"#.utf8)

        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(EntitlementRequirement<TestEntitlement>.self, from: missingEntitlements)
        }
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(EntitlementRequirement<TestEntitlement>.self, from: missingPreferred)
        }
    }

    @Test("Public read-only key paths resolve entitlements and preferred entitlement")
    func publicReadOnlyKeyPathsResolveValues() {
        let entitlementsKeyPath: KeyPath<EntitlementRequirement<TestEntitlement>, Set<TestEntitlement>> = \.entitlements
        let preferredKeyPath: KeyPath<EntitlementRequirement<TestEntitlement>, TestEntitlement> = \.preferredEntitlement

        let singleton = EntitlementRequirement<TestEntitlement>(.pro)
        let multi = EntitlementRequirement<TestEntitlement>(.lifetime, or: [.pro])

        #expect(singleton[keyPath: entitlementsKeyPath] == [.pro])
        #expect(singleton[keyPath: preferredKeyPath] == .pro)
        #expect(multi[keyPath: entitlementsKeyPath] == [.pro, .lifetime])
        #expect(multi[keyPath: preferredKeyPath] == .lifetime)
    }
}
