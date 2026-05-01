//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Entitlements
import StoreKit
import SwiftUI

extension PurchaseAction {
    @_disfavoredOverload
    public func callAsFunction<Value, Entitlement>(
        _ resolver: Entitled<Value, Entitlement>.Resolver
    ) async -> EntitlementPurchaseResult where Value: EntitledFeature<Entitlement> {
        await self(resolver.value, with: resolver.entitlementAuthority)
    }

    public func callAsFunction<Value, Entitlement>(
        _ resolver: Entitled<Value, Entitlement>.Resolver
    ) async throws where Value: EntitledFeature<Entitlement> {
        try await self(resolver.value, with: resolver.entitlementAuthority)
    }

    @_disfavoredOverload
    @inlinable
    public func callAsFunction<Entitlement>(
        _ feature: some EntitledFeature<Entitlement>,
        with entitlementAuthority: EntitlementAuthority<Entitlement>
    ) async -> EntitlementPurchaseResult {
        await self(feature.idealEntitlement, with: entitlementAuthority)
    }

    @inlinable
    public func callAsFunction<Entitlement>(
        _ feature: some EntitledFeature<Entitlement>,
        with entitlementAuthority: EntitlementAuthority<Entitlement>
    ) async throws {
        try await self(feature.idealEntitlement, with: entitlementAuthority)
    }

    @_disfavoredOverload
    @inlinable
    public func callAsFunction<Entitlement>(
        _ entitlement: Entitlement,
        with entitlementAuthority: EntitlementAuthority<Entitlement>
    ) async -> EntitlementPurchaseResult where Entitlement: StoreEntitlement {
        await self(entitlement.idealProductIdentifier, with: entitlementAuthority)
    }

    @inlinable
    public func callAsFunction<Entitlement>(
        _ entitlement: Entitlement,
        with entitlementAuthority: EntitlementAuthority<Entitlement>
    ) async throws where Entitlement: StoreEntitlement {
        try await self(entitlement.idealProductIdentifier, with: entitlementAuthority)
    }

    @_disfavoredOverload
    @inlinable
    public func callAsFunction<Entitlement>(
        _ productIdentifier: Entitlement.ProductIdentifier,
        with entitlementAuthority: EntitlementAuthority<Entitlement>
    ) async -> EntitlementPurchaseResult where Entitlement: StoreEntitlement {
        guard let product = entitlementAuthority.product(for: productIdentifier) else {
            return .success(nil)
        }
        do {
            let result = try await self(product)
            entitlementAuthority.process(result)
            return .success(result)
        } catch let error as Product.PurchaseError {
            return .failure(.storeKit(.productPurchaseError(error)))
        } catch let error as StoreKitError {
            return .failure(.storeKit(.storeKitError(error)))
        } catch {
            return .failure(.unknown)
        }
    }

    @inlinable
    public func callAsFunction<Entitlement>(
        _ productIdentifier: Entitlement.ProductIdentifier,
        with entitlementAuthority: EntitlementAuthority<Entitlement>
    ) async throws where Entitlement: StoreEntitlement {
        guard let product = entitlementAuthority.product(for: productIdentifier) else {
            return
        }
        try await entitlementAuthority.process(self(product))
    }
}
