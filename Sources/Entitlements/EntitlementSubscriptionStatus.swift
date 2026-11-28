//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

import Foundation
import StoreKit

/// A snapshot of StoreKit subscription renewal status observed for one subscription group and ownership type.
///
/// `EntitlementAuthority` populates these snapshots passively from `Product.SubscriptionInfo.Status.updates` without
/// performing extra StoreKit status queries. A snapshot captures the subscription's renewal state, product, ownership,
/// and subscription group alongside verified renewal details when StoreKit provides them.
public struct EntitlementSubscriptionStatus<Entitlement>: Equatable, Hashable, Sendable
where Entitlement: StoreEntitlement {
    /// The raw StoreKit product identifier that the subscription will renew into next, if verified renewal info
    /// reported one.
    public let autoRenewPreferenceProductID: String?

    /// The entitlement granted by the subscription product.
    public let entitlement: Entitlement

    /// The reason the subscription expired, if StoreKit reported one in verified renewal info.
    public let expirationReason: Product.SubscriptionInfo.RenewalInfo.ExpirationReason?

    /// The date the subscription's billing grace period expires, if StoreKit reported one in verified renewal info.
    public let gracePeriodExpirationDate: Date?

    /// Whether StoreKit is currently attempting to recover a failed billing renewal.
    ///
    /// Populated from verified renewal info when available; falls back to `state == .inBillingRetryPeriod` when
    /// renewal info is unverified.
    public let isInBillingRetry: Bool

    /// How the person holds this subscription, such as their own purchase or Family Sharing.
    public let ownershipType: Transaction.OwnershipType

    /// The typed product identifier for the subscription transaction that produced this status.
    public let productIdentifier: Entitlement.ProductIdentifier

    /// The scheduled renewal date from verified renewal info, if available.
    public let renewalDate: Date?

    /// The subscription's StoreKit renewal state.
    public let state: Product.SubscriptionInfo.RenewalState

    /// The subscription group identifier reported on the status transaction, if available.
    public let subscriptionGroupID: String?

    /// Whether the subscription is set to auto-renew, or `nil` when renewal info was unverified.
    public let willAutoRenew: Bool?

    /// Whether the subscription is currently in a billing grace period.
    public var isInBillingGracePeriod: Bool {
        state == .inGracePeriod
    }

    /// Whether the subscription is scheduled to renew into a different product than `productIdentifier`.
    public var isPendingRenewalChange: Bool {
        willAutoRenew == true
            && autoRenewPreferenceProductID != nil
            && autoRenewPreferenceProductID != productIdentifier.id
    }

    /// Creates a subscription status snapshot with a raw auto-renew preference product identifier.
    ///
    /// - Parameter productIdentifier: The typed product identifier for the subscription.
    /// - Parameter entitlement: The entitlement granted by the subscription.
    /// - Parameter state: The StoreKit renewal state.
    /// - Parameter ownershipType: How the person holds the subscription. Defaults to `.purchased`.
    /// - Parameter subscriptionGroupID: The subscription group identifier, if available. Defaults to `nil`.
    /// - Parameter willAutoRenew: Whether the subscription is set to auto-renew, or `nil` when unavailable.
    /// - Parameter autoRenewPreferenceProductID: The raw product identifier for the next renewal, if any.
    /// - Parameter renewalDate: The scheduled renewal date, if any.
    /// - Parameter gracePeriodExpirationDate: The billing grace period expiration date, if any.
    /// - Parameter isInBillingRetry: Whether StoreKit is retrying billing for the subscription.
    /// - Parameter expirationReason: The reported expiration reason, if any.
    public init(
        productIdentifier: Entitlement.ProductIdentifier,
        entitlement: Entitlement,
        state: Product.SubscriptionInfo.RenewalState,
        ownershipType: Transaction.OwnershipType = .purchased,
        subscriptionGroupID: String? = nil,
        willAutoRenew: Bool? = nil,
        autoRenewPreferenceProductID: String? = nil,
        renewalDate: Date? = nil,
        gracePeriodExpirationDate: Date? = nil,
        isInBillingRetry: Bool = false,
        expirationReason: Product.SubscriptionInfo.RenewalInfo.ExpirationReason? = nil
    ) {
        self.productIdentifier = productIdentifier
        self.entitlement = entitlement
        self.state = state
        self.ownershipType = ownershipType
        self.subscriptionGroupID = subscriptionGroupID
        self.willAutoRenew = willAutoRenew
        self.autoRenewPreferenceProductID = autoRenewPreferenceProductID
        self.renewalDate = renewalDate
        self.gracePeriodExpirationDate = gracePeriodExpirationDate
        self.isInBillingRetry = isInBillingRetry
        self.expirationReason = expirationReason
    }

    /// Creates a subscription status snapshot with a typed auto-renew preference product identifier.
    ///
    /// - Parameter productIdentifier: The typed product identifier for the subscription.
    /// - Parameter entitlement: The entitlement granted by the subscription.
    /// - Parameter state: The StoreKit renewal state.
    /// - Parameter ownershipType: How the person holds the subscription. Defaults to `.purchased`.
    /// - Parameter subscriptionGroupID: The subscription group identifier, if available. Defaults to `nil`.
    /// - Parameter willAutoRenew: Whether the subscription is set to auto-renew, or `nil` when unavailable.
    /// - Parameter autoRenewPreference: The typed product identifier for the next renewal, if any.
    /// - Parameter renewalDate: The scheduled renewal date, if any.
    /// - Parameter gracePeriodExpirationDate: The billing grace period expiration date, if any.
    /// - Parameter isInBillingRetry: Whether StoreKit is retrying billing for the subscription.
    /// - Parameter expirationReason: The reported expiration reason, if any.
    public init(
        productIdentifier: Entitlement.ProductIdentifier,
        entitlement: Entitlement,
        state: Product.SubscriptionInfo.RenewalState,
        ownershipType: Transaction.OwnershipType = .purchased,
        subscriptionGroupID: String? = nil,
        willAutoRenew: Bool? = nil,
        autoRenewPreference: Entitlement.ProductIdentifier?,
        renewalDate: Date? = nil,
        gracePeriodExpirationDate: Date? = nil,
        isInBillingRetry: Bool = false,
        expirationReason: Product.SubscriptionInfo.RenewalInfo.ExpirationReason? = nil
    ) {
        self.init(
            productIdentifier: productIdentifier,
            entitlement: entitlement,
            state: state,
            ownershipType: ownershipType,
            subscriptionGroupID: subscriptionGroupID,
            willAutoRenew: willAutoRenew,
            autoRenewPreferenceProductID: autoRenewPreference?.id,
            renewalDate: renewalDate,
            gracePeriodExpirationDate: gracePeriodExpirationDate,
            isInBillingRetry: isInBillingRetry,
            expirationReason: expirationReason
        )
    }
}

extension EntitlementSubscriptionStatus
where Entitlement.ProductIdentifier: RawRepresentable, Entitlement.ProductIdentifier.RawValue == String {
    /// The typed product identifier that the subscription will renew into next, when `autoRenewPreferenceProductID`
    /// matches a case of `Entitlement.ProductIdentifier`.
    public var autoRenewPreference: Entitlement.ProductIdentifier? {
        autoRenewPreferenceProductID.flatMap(Entitlement.ProductIdentifier.init(rawValue:))
    }
}

/// A subscription status update delivered through the StoreKit boundary.
package struct EntitlementSubscriptionStatusUpdate<Entitlement>: Sendable where Entitlement: StoreEntitlement {
    /// Verified renewal details extracted from `Product.SubscriptionInfo.RenewalInfo` for testability.
    package struct RenewalInfoSnapshot: Sendable {
        package let autoRenewPreference: String?
        package let expirationReason: Product.SubscriptionInfo.RenewalInfo.ExpirationReason?
        package let gracePeriodExpirationDate: Date?
        package let isInBillingRetry: Bool
        package let renewalDate: Date?
        package let willAutoRenew: Bool

        package init(
            willAutoRenew: Bool,
            autoRenewPreference: String? = nil,
            renewalDate: Date? = nil,
            gracePeriodExpirationDate: Date? = nil,
            isInBillingRetry: Bool = false,
            expirationReason: Product.SubscriptionInfo.RenewalInfo.ExpirationReason? = nil
        ) {
            self.willAutoRenew = willAutoRenew
            self.autoRenewPreference = autoRenewPreference
            self.renewalDate = renewalDate
            self.gracePeriodExpirationDate = gracePeriodExpirationDate
            self.isInBillingRetry = isInBillingRetry
            self.expirationReason = expirationReason
        }

        init(_ info: Product.SubscriptionInfo.RenewalInfo) {
            willAutoRenew = info.willAutoRenew
            autoRenewPreference = info.autoRenewPreference
            renewalDate = info.renewalDate
            gracePeriodExpirationDate = info.gracePeriodExpirationDate
            isInBillingRetry = info.isInBillingRetry
            expirationReason = info.expirationReason
        }
    }

    /// The mapped subscription status snapshot, or `nil` when the status transaction was unverified or unmapped.
    package let status: EntitlementSubscriptionStatus<Entitlement>?

    package init(status: EntitlementSubscriptionStatus<Entitlement>? = nil) {
        self.status = status
    }

    init(_ status: Product.SubscriptionInfo.Status) {
        let verifiedRenewalInfo: RenewalInfoSnapshot? = switch status.renewalInfo {
        case let .verified(info): RenewalInfoSnapshot(info)
        case .unverified: nil
        }
        self.init(
            state: status.state,
            transaction: status.transaction,
            verifiedRenewalInfo: verifiedRenewalInfo,
            mapEntitlement: Entitlement.init(transaction:),
            mapProductIdentifier: Entitlement.ProductIdentifier.init(transaction:)
        )
    }

    package init<Base: EntitlementTransaction>(
        state: Product.SubscriptionInfo.RenewalState,
        transaction: VerificationResult<Base>,
        verifiedRenewalInfo: RenewalInfoSnapshot?,
        mapEntitlement: (Base) -> Entitlement?,
        mapProductIdentifier: (Base) -> Entitlement.ProductIdentifier?
    ) {
        guard case let .verified(verifiedTransaction) = transaction,
            let entitlement = mapEntitlement(verifiedTransaction),
            let productIdentifier = mapProductIdentifier(verifiedTransaction) else {
            status = nil
            return
        }
        if let info = verifiedRenewalInfo {
            status = EntitlementSubscriptionStatus(
                productIdentifier: productIdentifier,
                entitlement: entitlement,
                state: state,
                ownershipType: verifiedTransaction.ownershipType,
                subscriptionGroupID: verifiedTransaction.subscriptionGroupID,
                willAutoRenew: info.willAutoRenew,
                autoRenewPreferenceProductID: info.autoRenewPreference,
                renewalDate: info.renewalDate,
                gracePeriodExpirationDate: info.gracePeriodExpirationDate,
                isInBillingRetry: info.isInBillingRetry,
                expirationReason: info.expirationReason
            )
        } else {
            status = EntitlementSubscriptionStatus(
                productIdentifier: productIdentifier,
                entitlement: entitlement,
                state: state,
                ownershipType: verifiedTransaction.ownershipType,
                subscriptionGroupID: verifiedTransaction.subscriptionGroupID,
                willAutoRenew: nil,
                autoRenewPreferenceProductID: nil,
                renewalDate: nil,
                gracePeriodExpirationDate: nil,
                isInBillingRetry: state == .inBillingRetryPeriod,
                expirationReason: nil
            )
        }
    }
}
