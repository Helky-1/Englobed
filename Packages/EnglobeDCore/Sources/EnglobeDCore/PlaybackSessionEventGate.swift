import Foundation

public struct PlaybackSessionEventContext<RequestID: Equatable & Sendable, Owner: Equatable & Sendable>: Equatable, Sendable {
    public let generation: UInt64
    public let requestID: RequestID
    public let owner: Owner?
    public let committedGeneration: UInt64
    public let stopped: Bool
    public let ownerIsValid: Bool

    public init(
        generation: UInt64,
        requestID: RequestID,
        owner: Owner?,
        committedGeneration: UInt64,
        stopped: Bool,
        ownerIsValid: Bool
    ) {
        self.generation = generation
        self.requestID = requestID
        self.owner = owner
        self.committedGeneration = committedGeneration
        self.stopped = stopped
        self.ownerIsValid = ownerIsValid
    }
}

public struct PlaybackSessionEventGate<RequestID: Equatable & Sendable, Owner: Equatable & Sendable>: Equatable, Sendable {
    public let generation: UInt64
    public let requestID: RequestID
    public let owner: Owner?
    public let requiresCommit: Bool

    public init(
        generation: UInt64,
        requestID: RequestID,
        owner: Owner?,
        requiresCommit: Bool
    ) {
        self.generation = generation
        self.requestID = requestID
        self.owner = owner
        self.requiresCommit = requiresCommit
    }

    public func accepts(
        _ context: PlaybackSessionEventContext<RequestID, Owner>?,
        cancelled: Bool = false
    ) -> Bool {
        guard !cancelled,
              let context,
              !context.stopped,
              generation == context.generation,
              requestID == context.requestID,
              owner == context.owner,
              context.ownerIsValid
        else {
            return false
        }
        if requiresCommit {
            guard context.generation > 0,
                  context.committedGeneration == context.generation
            else {
                return false
            }
        }
        return true
    }
}

public func allowsPlaybackStaleLoadEngineCleanup<RequestID: Equatable & Sendable, Owner: Equatable & Sendable>(
    gate: PlaybackSessionEventGate<RequestID, Owner>,
    context: PlaybackSessionEventContext<RequestID, Owner>?,
    cancelled: Bool,
    hasActiveReplacementLease: Bool
) -> Bool {
    guard !gate.accepts(context, cancelled: cancelled),
          let context,
          !context.stopped,
          gate.generation == context.generation,
          gate.requestID == context.requestID,
          !hasActiveReplacementLease
    else {
        return false
    }
    return true
}
