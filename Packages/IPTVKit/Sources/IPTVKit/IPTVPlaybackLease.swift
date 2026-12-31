public struct IPTVPlaybackLease: Equatable, Sendable {
    public struct Owner: Hashable, Sendable {
        public let rawValue: UInt64

        public init(rawValue: UInt64) {
            self.rawValue = rawValue
        }
    }

    public private(set) var owner: Owner?
    public private(set) var providerId: String?
    public private(set) var holdsSlot: Bool
    public private(set) var isOpening: Bool

    public init() {
        owner = nil
        providerId = nil
        holdsSlot = false
        isOpening = false
    }

    public enum Begin: Equatable, Sendable {
        case needsOpen
        case alreadyHeld
        case alreadyOpening
        case transfer
        case replace(previousProviderId: String?)
        case providerMismatch
        case superseded
    }

    public mutating func begin(owner: Owner, providerId: String) -> Begin {
        if let currentOwner = self.owner {
            if currentOwner.rawValue > owner.rawValue { return .superseded }
            if currentOwner == owner {
                guard self.providerId == providerId else { return .providerMismatch }
                return holdsSlot ? .alreadyHeld : .alreadyOpening
            }
            if holdsSlot, self.providerId == providerId {
                self.owner = owner
                isOpening = false
                return .transfer
            }
            let previousProviderId = holdsSlot ? self.providerId : nil
            self.owner = owner
            self.providerId = providerId
            holdsSlot = false
            isOpening = true
            return .replace(previousProviderId: previousProviderId)
        }
        self.owner = owner
        self.providerId = providerId
        holdsSlot = false
        isOpening = true
        return .needsOpen
    }

    public mutating func didOpen(owner: Owner, providerId: String) -> Bool {
        guard isOpening, self.owner == owner, self.providerId == providerId, !holdsSlot else {
            return false
        }
        holdsSlot = true
        isOpening = false
        return true
    }

    public mutating func end(owner: Owner) -> String? {
        guard self.owner == owner else { return nil }
        let releasedProviderId = holdsSlot ? providerId : nil
        self.owner = nil
        providerId = nil
        holdsSlot = false
        isOpening = false
        return releasedProviderId
    }

    public func isCurrentOwner(_ owner: Owner) -> Bool {
        self.owner == owner
    }

    public func canReopen(owner: Owner, latestOwner: Owner?) -> Bool {
        guard latestOwner == owner else { return false }
        return self.owner == nil || isCurrentOwner(owner)
    }

    public func isCurrent(
        acquisition: IPTVPlaybackAcquisition,
        latestOwner: Owner?
    ) -> Bool {
        guard latestOwner == acquisition.owner,
              isCurrentOwner(acquisition.owner),
              holdsSlot,
              providerId == acquisition.providerId
        else {
            return false
        }
        return true
    }
}

public struct IPTVPlaybackAcquisition: Equatable, Sendable {
    public let owner: IPTVPlaybackLease.Owner
    public let providerId: String

    public init(owner: IPTVPlaybackLease.Owner, providerId: String) {
        self.owner = owner
        self.providerId = providerId
    }
}

public struct IPTVPlaybackReopenResult: Equatable, Sendable {
    public let owner: IPTVPlaybackLease.Owner?
    public let acquisition: IPTVPlaybackAcquisition?

    public init(
        owner: IPTVPlaybackLease.Owner?,
        acquisition: IPTVPlaybackAcquisition?
    ) {
        self.owner = owner
        self.acquisition = acquisition
    }
}

extension IPTVPlaybackReopenResult {
    public func isAcquisitionCurrent(
        lease: IPTVPlaybackLease,
        latestOwner: IPTVPlaybackLease.Owner?
    ) -> Bool {
        guard let acquisition else { return false }
        return lease.isCurrent(
            acquisition: acquisition,
            latestOwner: latestOwner
        )
    }

    public func isFailureCurrent(
        lease: IPTVPlaybackLease,
        latestOwner: IPTVPlaybackLease.Owner?,
        previousOwner: IPTVPlaybackLease.Owner?
    ) -> Bool {
        if let owner {
            return latestOwner == owner
        }
        guard let previousOwner else { return false }
        return lease.canReopen(
            owner: previousOwner,
            latestOwner: latestOwner
        )
    }
}

public struct IPTVPlaybackOwnerGenerator: Sendable {
    private var rawValue: UInt64 = 0

    public init() {}

    public mutating func next() -> IPTVPlaybackLease.Owner {
        rawValue &+= 1
        return IPTVPlaybackLease.Owner(rawValue: rawValue)
    }
}

public enum IPTVPlaybackResetPolicy: Sendable {
    public static func preservesLease(
        keepBarriersIfPlaying: Bool,
        lease: IPTVPlaybackLease
    ) -> Bool {
        keepBarriersIfPlaying && lease.owner != nil
    }

    public static func shouldResetBarrier(
        resetBarrier: Bool,
        leaseProviderId: String?,
        providerId: String
    ) -> Bool {
        resetBarrier && leaseProviderId != providerId
    }
}
