//
//  Copyright © 2026 Kyle Hughes. All rights reserved.
//

public import Foundation
public import StoreKit

/// A snapshot of StoreKit subscription renewal status observed for one subscription group and ownership type.
///
/// `EntitlementAuthority` seeds these snapshots on `start()` from `Product.SubscriptionInfo.Status.all` and keeps them
/// current from `Product.SubscriptionInfo.Status.updates`. Each snapshot captures the subscription's renewal state,
/// product, ownership, and subscription group alongside verified renewal details in `renewalInfo` when StoreKit
/// provides them.
public struct EntitlementSubscriptionStatus<Entitlement>: Hashable, Sendable where Entitlement: StoreEntitlement {
    /// The entitlement granted by the subscription product.
    public let entitlement: Entitlement

    /// How the person holds this subscription, such as their own purchase or Family Sharing.
    public let ownershipType: Transaction.OwnershipType

    /// The typed product identifier for the subscription transaction that produced this status.
    public let productIdentifier: Entitlement.ProductIdentifier

    /// Verified renewal details from StoreKit, or `nil` when renewal info could not be verified.
    public let renewalInfo: RenewalInfo?

    /// The subscription's StoreKit renewal state.
    public let state: Product.SubscriptionInfo.RenewalState

    /// The subscription group identifier reported on the status transaction.
    public let subscriptionGroupID: String

    /// Whether the subscription is currently in a billing grace period.
    public var isInBillingGracePeriod: Bool {
        state == .inGracePeriod
    }

    /// Whether the subscription is scheduled to renew into a different product than `productIdentifier`.
    public var isPendingRenewalChange: Bool {
        guard let renewalInfo,
            renewalInfo.willAutoRenew,
            let nextProductID = renewalInfo.autoRenewPreferenceProductID,
            !nextProductID.isEmpty else {
            return false
        }
        return nextProductID != productIdentifier.rawValue
    }

    /// Creates a subscription status snapshot.
    ///
    /// - Parameter productIdentifier: The typed product identifier for the subscription.
    /// - Parameter entitlement: The entitlement granted by the subscription.
    /// - Parameter state: The StoreKit renewal state.
    /// - Parameter ownershipType: How the person holds the subscription. Defaults to `.purchased`.
    /// - Parameter subscriptionGroupID: The subscription group identifier.
    /// - Parameter renewalInfo: Verified renewal details from StoreKit, or `nil` when unverified. Defaults to `nil`.
    public init(
        productIdentifier: Entitlement.ProductIdentifier,
        entitlement: Entitlement,
        state: Product.SubscriptionInfo.RenewalState,
        ownershipType: Transaction.OwnershipType = .purchased,
        subscriptionGroupID: String,
        renewalInfo: RenewalInfo? = nil
    ) {
        self.entitlement = entitlement
        self.ownershipType = ownershipType
        self.productIdentifier = productIdentifier
        self.renewalInfo = renewalInfo
        self.state = state
        self.subscriptionGroupID = subscriptionGroupID
    }
}

extension EntitlementSubscriptionStatus {
    /// Verified renewal details reported by StoreKit for a subscription status.
    public struct RenewalInfo: Hashable, Sendable {
        /// The raw StoreKit product identifier that the subscription will renew into next, if reported.
        public let autoRenewPreferenceProductID: String?

        /// The reason the subscription expired, if StoreKit reported one.
        public let expirationReason: Product.SubscriptionInfo.RenewalInfo.ExpirationReason?

        /// The date the subscription's billing grace period expires, if StoreKit reported one.
        public let gracePeriodExpirationDate: Date?

        /// Whether StoreKit is currently attempting to recover a failed billing renewal.
        public let isInBillingRetry: Bool

        /// The scheduled renewal date, if available.
        public let renewalDate: Date?

        /// Whether the subscription is set to auto-renew.
        public let willAutoRenew: Bool

        /// The typed product identifier that the subscription will renew into next, when `autoRenewPreferenceProductID`
        /// matches a value of `Entitlement.ProductIdentifier`.
        public var autoRenewPreference: Entitlement.ProductIdentifier? {
            autoRenewPreferenceProductID.flatMap(Entitlement.ProductIdentifier.init(rawValue:))
        }

        /// Creates verified renewal details for a subscription status.
        ///
        /// - Parameter willAutoRenew: Whether the subscription is set to auto-renew.
        /// - Parameter autoRenewPreferenceProductID: The raw product identifier for the next renewal, if any. Defaults
        ///   to `nil`.
        /// - Parameter renewalDate: The scheduled renewal date, if any. Defaults to `nil`.
        /// - Parameter gracePeriodExpirationDate: The billing grace period expiration date, if any. Defaults to `nil`.
        /// - Parameter isInBillingRetry: Whether StoreKit is retrying billing for the subscription. Defaults to
        ///   `false`.
        /// - Parameter expirationReason: The reported expiration reason, if any. Defaults to `nil`.
        public init(
            willAutoRenew: Bool,
            autoRenewPreferenceProductID: String? = nil,
            renewalDate: Date? = nil,
            gracePeriodExpirationDate: Date? = nil,
            isInBillingRetry: Bool = false,
            expirationReason: Product.SubscriptionInfo.RenewalInfo.ExpirationReason? = nil
        ) {
            self.autoRenewPreferenceProductID = autoRenewPreferenceProductID
            self.expirationReason = expirationReason
            self.gracePeriodExpirationDate = gracePeriodExpirationDate
            self.isInBillingRetry = isInBillingRetry
            self.renewalDate = renewalDate
            self.willAutoRenew = willAutoRenew
        }

        init(_ info: Product.SubscriptionInfo.RenewalInfo) {
            autoRenewPreferenceProductID = info.autoRenewPreference
            expirationReason = info.expirationReason
            gracePeriodExpirationDate = info.gracePeriodExpirationDate
            isInBillingRetry = info.isInBillingRetry
            renewalDate = info.renewalDate
            willAutoRenew = info.willAutoRenew
        }
    }
}

extension EntitlementSubscriptionStatus {
    package init?<Base: EntitlementTransaction>(
        state: Product.SubscriptionInfo.RenewalState,
        transaction: VerificationResult<Base>,
        renewalInfo: RenewalInfo?,
        mapEntitlement: (Base) -> Entitlement?,
        mapProductIdentifier: (Base) -> Entitlement.ProductIdentifier?
    ) {
        guard case let .verified(verifiedTransaction) = transaction,
            let subscriptionGroupID = verifiedTransaction.subscriptionGroupID,
            let entitlement = mapEntitlement(verifiedTransaction),
            let productIdentifier = mapProductIdentifier(verifiedTransaction) else {
            return nil
        }
        self.init(
            productIdentifier: productIdentifier,
            entitlement: entitlement,
            state: state,
            ownershipType: verifiedTransaction.ownershipType,
            subscriptionGroupID: subscriptionGroupID,
            renewalInfo: renewalInfo
        )
    }

    init?(_ status: Product.SubscriptionInfo.Status) {
        let verifiedRenewalInfo: RenewalInfo? = switch status.renewalInfo {
        case let .verified(info): RenewalInfo(info)
        case .unverified: nil
        }
        self.init(
            state: status.state,
            transaction: status.transaction,
            renewalInfo: verifiedRenewalInfo,
            mapEntitlement: Entitlement.init(transaction:),
            mapProductIdentifier: Entitlement.ProductIdentifier.init(transaction:)
        )
    }
}
