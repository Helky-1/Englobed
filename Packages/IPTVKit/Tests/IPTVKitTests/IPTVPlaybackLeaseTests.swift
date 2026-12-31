import Foundation
import Testing
@testable import IPTVKit

private final class BarrierRecorder {
    var barrier: IPTVConnectionBarrier
    private(set) var openCalls = 0
    private(set) var closeCalls = 0

    init(maxConnections: Int = 1, releaseGrace: TimeInterval = 0) {
        barrier = IPTVConnectionBarrier(
            maxConnections: maxConnections,
            releaseGrace: releaseGrace
        )
    }

    func open(
        trigger: IPTVPlayTrigger = .confirmedSelection,
        now: Date
    ) -> Bool {
        openCalls += 1
        return barrier.open(trigger: trigger, now: now)
    }

    func close(now: Date) {
        closeCalls += 1
        barrier.close(now: now)
    }
}

private final class LeaseBox {
    var value = IPTVPlaybackLease()
}

private func makeOwner(_ rawValue: UInt64) -> IPTVPlaybackLease.Owner {
    IPTVPlaybackLease.Owner(rawValue: rawValue)
}

private func openLease(
    _ lease: LeaseBox,
    recorder: BarrierRecorder,
    owner: IPTVPlaybackLease.Owner,
    providerId: String,
    now: Date
) -> Bool {
    guard recorder.open(now: now) else { return false }
    return lease.value.didOpen(owner: owner, providerId: providerId)
}

private func endLease(
    _ lease: LeaseBox,
    recorder: BarrierRecorder,
    owner: IPTVPlaybackLease.Owner,
    now: Date
) -> String? {
    let providerId = lease.value.end(owner: owner)
    if providerId != nil { recorder.close(now: now) }
    return providerId
}

@Test func acquisitionSucceedsOnlyAfterOpen() {
    let now = Date(timeIntervalSince1970: 1_000)
    let owner = makeOwner(1)
    let lease = LeaseBox()
    let recorder = BarrierRecorder()

    #expect(lease.value.begin(owner: owner, providerId: "a") == .needsOpen)
    #expect(lease.value.isOpening)
    #expect(!lease.value.holdsSlot)
    #expect(openLease(lease, recorder: recorder, owner: owner, providerId: "a", now: now))
    #expect(lease.value.holdsSlot)
    #expect(!lease.value.isOpening)
    #expect(recorder.openCalls == 1)
    #expect(recorder.barrier.activeStreams == 1)
}

@Test func failedAcquisitionLeavesNoArtificialSlot() {
    let now = Date(timeIntervalSince1970: 1_000)
    let owner = makeOwner(1)
    let lease = LeaseBox()
    let recorder = BarrierRecorder()
    #expect(recorder.open(now: now))

    #expect(lease.value.begin(owner: owner, providerId: "a") == .needsOpen)
    #expect(!openLease(lease, recorder: recorder, owner: owner, providerId: "a", now: now))
    #expect(lease.value.isOpening)
    #expect(!lease.value.holdsSlot)
    #expect(endLease(lease, recorder: recorder, owner: owner, now: now) == nil)
    #expect(recorder.closeCalls == 0)
    #expect(recorder.barrier.activeStreams == 1)
}

@Test func normalReleaseClosesOwnedSlot() {
    let now = Date(timeIntervalSince1970: 1_000)
    let owner = makeOwner(1)
    let lease = LeaseBox()
    let recorder = BarrierRecorder()
    #expect(lease.value.begin(owner: owner, providerId: "a") == .needsOpen)
    #expect(openLease(lease, recorder: recorder, owner: owner, providerId: "a", now: now))

    #expect(endLease(lease, recorder: recorder, owner: owner, now: now) == "a")
    #expect(!lease.value.holdsSlot)
    #expect(lease.value.owner == nil)
    #expect(recorder.closeCalls == 1)
    #expect(recorder.barrier.activeStreams == 0)
}

@Test func doubleReleaseDoesNotCloseTwice() {
    let now = Date(timeIntervalSince1970: 1_000)
    let owner = makeOwner(1)
    let lease = LeaseBox()
    let recorder = BarrierRecorder(releaseGrace: 1)
    #expect(lease.value.begin(owner: owner, providerId: "a") == .needsOpen)
    #expect(openLease(lease, recorder: recorder, owner: owner, providerId: "a", now: now))
    #expect(endLease(lease, recorder: recorder, owner: owner, now: now) == "a")

    #expect(endLease(lease, recorder: recorder, owner: owner, now: now) == nil)
    #expect(recorder.closeCalls == 1)
    #expect(recorder.barrier.activeStreams == 0)
    #expect(recorder.barrier.heldSlots(now: now) == 1)
}

@Test func staleOwnerCannotReleaseTransferredLease() {
    let now = Date(timeIntervalSince1970: 1_000)
    let first = makeOwner(1)
    let second = makeOwner(2)
    let lease = LeaseBox()
    let recorder = BarrierRecorder()
    #expect(lease.value.begin(owner: first, providerId: "a") == .needsOpen)
    #expect(openLease(lease, recorder: recorder, owner: first, providerId: "a", now: now))

    #expect(lease.value.begin(owner: second, providerId: "a") == .transfer)
    #expect(endLease(lease, recorder: recorder, owner: first, now: now) == nil)
    #expect(recorder.closeCalls == 0)
    #expect(recorder.barrier.activeStreams == 1)
    #expect(lease.value.isCurrentOwner(second))
    #expect(endLease(lease, recorder: recorder, owner: second, now: now) == "a")
    #expect(recorder.closeCalls == 1)
}

@Test func concurrentAcquisitionsKeepSingleLogicalOwner() {
    let now = Date(timeIntervalSince1970: 1_000)
    let first = makeOwner(1)
    let second = makeOwner(2)
    let lease = LeaseBox()
    let recorder = BarrierRecorder(maxConnections: 2)

    #expect(lease.value.begin(owner: first, providerId: "a") == .needsOpen)
    #expect(lease.value.begin(owner: second, providerId: "a") == .replace(previousProviderId: nil))
    let didOpen = lease.value.didOpen(owner: first, providerId: "a")
    #expect(!didOpen)
    #expect(openLease(lease, recorder: recorder, owner: second, providerId: "a", now: now))
    #expect(recorder.openCalls == 1)
    #expect(recorder.barrier.activeStreams == 1)
    #expect(endLease(lease, recorder: recorder, owner: first, now: now) == nil)
    #expect(recorder.closeCalls == 0)
    #expect(endLease(lease, recorder: recorder, owner: second, now: now) == "a")
}

@Test func cancellationDuringAcquisitionReleasesPendingOnly() {
    let now = Date(timeIntervalSince1970: 1_000)
    let first = makeOwner(1)
    let second = makeOwner(2)
    let lease = LeaseBox()
    let recorder = BarrierRecorder()

    #expect(lease.value.begin(owner: first, providerId: "a") == .needsOpen)
    #expect(endLease(lease, recorder: recorder, owner: first, now: now) == nil)
    #expect(!lease.value.isOpening)
    #expect(recorder.openCalls == 0)
    #expect(recorder.closeCalls == 0)
    #expect(lease.value.begin(owner: second, providerId: "a") == .needsOpen)
    #expect(openLease(lease, recorder: recorder, owner: second, providerId: "a", now: now))
}

@Test func cancellationAfterAcquisitionClosesOwnedSlotOnce() {
    let now = Date(timeIntervalSince1970: 1_000)
    let owner = makeOwner(1)
    let lease = LeaseBox()
    let recorder = BarrierRecorder()
    #expect(lease.value.begin(owner: owner, providerId: "a") == .needsOpen)
    #expect(openLease(lease, recorder: recorder, owner: owner, providerId: "a", now: now))

    #expect(endLease(lease, recorder: recorder, owner: owner, now: now) == "a")
    #expect(endLease(lease, recorder: recorder, owner: owner, now: now) == nil)
    #expect(recorder.closeCalls == 1)
    #expect(recorder.barrier.activeStreams == 0)
}

@Test func validReconnectReusesExistingSlot() {
    let now = Date(timeIntervalSince1970: 1_000)
    let owner = makeOwner(1)
    let lease = LeaseBox()
    let recorder = BarrierRecorder()
    #expect(lease.value.begin(owner: owner, providerId: "a") == .needsOpen)
    #expect(openLease(lease, recorder: recorder, owner: owner, providerId: "a", now: now))

    #expect(lease.value.begin(owner: owner, providerId: "a") == .alreadyHeld)
    #expect(recorder.openCalls == 1)
    #expect(recorder.barrier.activeStreams == 1)
    #expect(lease.value.holdsSlot)
}

@Test func staleReconnectCannotReclaimLease() {
    let now = Date(timeIntervalSince1970: 1_000)
    let first = makeOwner(1)
    let second = makeOwner(2)
    let lease = LeaseBox()
    let recorder = BarrierRecorder()
    #expect(lease.value.begin(owner: first, providerId: "a") == .needsOpen)
    #expect(openLease(lease, recorder: recorder, owner: first, providerId: "a", now: now))
    #expect(lease.value.begin(owner: second, providerId: "a") == .transfer)

    #expect(lease.value.begin(owner: first, providerId: "a") == .superseded)
    let didOpen = lease.value.didOpen(owner: first, providerId: "a")
    #expect(!didOpen)
    #expect(recorder.openCalls == 1)
    #expect(recorder.barrier.activeStreams == 1)
    #expect(lease.value.isCurrentOwner(second))
}

@Test func fallbackDoesNotDoubleOpen() {
    let now = Date(timeIntervalSince1970: 1_000)
    let owner = makeOwner(1)
    let lease = LeaseBox()
    let recorder = BarrierRecorder()
    #expect(lease.value.begin(owner: owner, providerId: "a") == .needsOpen)
    #expect(openLease(lease, recorder: recorder, owner: owner, providerId: "a", now: now))

    #expect(lease.value.begin(owner: owner, providerId: "a") == .alreadyHeld)
    let didOpen = lease.value.didOpen(owner: owner, providerId: "a")
    #expect(!didOpen)
    #expect(recorder.openCalls == 1)
    #expect(recorder.barrier.activeStreams == 1)
}

@Test func maxConnectionRetryRespectsGraceAndOwner() {
    let start = Date(timeIntervalSince1970: 1_000)
    let ready = start.addingTimeInterval(3)
    let first = makeOwner(1)
    let retry = makeOwner(2)
    let lease = LeaseBox()
    let recorder = BarrierRecorder(releaseGrace: 3)
    #expect(lease.value.begin(owner: first, providerId: "a") == .needsOpen)
    #expect(openLease(lease, recorder: recorder, owner: first, providerId: "a", now: start))
    #expect(endLease(lease, recorder: recorder, owner: first, now: start) == "a")
    #expect(recorder.barrier.heldSlots(now: start) == 1)

    #expect(lease.value.begin(owner: retry, providerId: "a") == .needsOpen)
    #expect(!openLease(lease, recorder: recorder, owner: retry, providerId: "a", now: start))
    #expect(lease.value.isOpening)
    #expect(!lease.value.holdsSlot)
    let remaining = recorder.barrier.secondsUntilAvailable(now: start)
    #expect(remaining == 3)
    #expect(openLease(lease, recorder: recorder, owner: retry, providerId: "a", now: ready))
    #expect(lease.value.isCurrentOwner(retry))
    #expect(lease.value.holdsSlot)
    #expect(recorder.closeCalls == 1)
    #expect(recorder.barrier.activeStreams == 1)
}

@Test func zappingAtoCRejectsCancelledOwners() {
    let now = Date(timeIntervalSince1970: 1_000)
    let first = makeOwner(1)
    let second = makeOwner(2)
    let third = makeOwner(3)
    let lease = LeaseBox()
    let recorder = BarrierRecorder()
    #expect(lease.value.begin(owner: first, providerId: "a") == .needsOpen)
    #expect(openLease(lease, recorder: recorder, owner: first, providerId: "a", now: now))
    #expect(lease.value.begin(owner: second, providerId: "a") == .transfer)
    #expect(lease.value.begin(owner: third, providerId: "a") == .transfer)

    #expect(endLease(lease, recorder: recorder, owner: first, now: now) == nil)
    #expect(endLease(lease, recorder: recorder, owner: second, now: now) == nil)
    #expect(recorder.openCalls == 1)
    #expect(recorder.closeCalls == 0)
    #expect(recorder.barrier.activeStreams == 1)
    #expect(lease.value.isCurrentOwner(third))
    #expect(endLease(lease, recorder: recorder, owner: third, now: now) == "a")
    #expect(recorder.closeCalls == 1)
}

@Test func stopDuringReconnectCannotCloseNewOwner() {
    let now = Date(timeIntervalSince1970: 1_000)
    let first = makeOwner(1)
    let second = makeOwner(2)
    let lease = LeaseBox()
    let recorder = BarrierRecorder()
    #expect(lease.value.begin(owner: first, providerId: "a") == .needsOpen)
    #expect(openLease(lease, recorder: recorder, owner: first, providerId: "a", now: now))
    #expect(lease.value.begin(owner: second, providerId: "a") == .transfer)

    #expect(endLease(lease, recorder: recorder, owner: first, now: now) == nil)
    #expect(lease.value.begin(owner: second, providerId: "a") == .alreadyHeld)
    #expect(recorder.closeCalls == 0)
    #expect(recorder.barrier.activeStreams == 1)
    #expect(lease.value.isCurrentOwner(second))
}

@Test func catalogResetPolicyPreservesPendingAndOpenOwnership() {
    let now = Date(timeIntervalSince1970: 1_000)
    let owner = makeOwner(1)
    let lease = LeaseBox()
    let recorder = BarrierRecorder()
    #expect(lease.value.begin(owner: owner, providerId: "a") == .needsOpen)
    #expect(IPTVPlaybackResetPolicy.preservesLease(keepBarriersIfPlaying: true, lease: lease.value))
    #expect(openLease(lease, recorder: recorder, owner: owner, providerId: "a", now: now))
    #expect(IPTVPlaybackResetPolicy.preservesLease(keepBarriersIfPlaying: true, lease: lease.value))
    #expect(!IPTVPlaybackResetPolicy.preservesLease(keepBarriersIfPlaying: false, lease: lease.value))
    #expect(!IPTVPlaybackResetPolicy.shouldResetBarrier(
        resetBarrier: true,
        leaseProviderId: lease.value.providerId,
        providerId: "a"
    ))
    #expect(IPTVPlaybackResetPolicy.shouldResetBarrier(
        resetBarrier: true,
        leaseProviderId: lease.value.providerId,
        providerId: "b"
    ))
}

@Test func providerChangeClosesOnlyPreviousProvider() {
    let now = Date(timeIntervalSince1970: 1_000)
    let first = makeOwner(1)
    let second = makeOwner(2)
    let lease = LeaseBox()
    let firstRecorder = BarrierRecorder()
    let secondRecorder = BarrierRecorder()
    #expect(lease.value.begin(owner: first, providerId: "a") == .needsOpen)
    #expect(openLease(lease, recorder: firstRecorder, owner: first, providerId: "a", now: now))

    #expect(lease.value.begin(owner: second, providerId: "b") == .replace(previousProviderId: "a"))
    firstRecorder.close(now: now)
    #expect(openLease(lease, recorder: secondRecorder, owner: second, providerId: "b", now: now))
    #expect(endLease(lease, recorder: firstRecorder, owner: first, now: now) == nil)
    #expect(firstRecorder.closeCalls == 1)
    #expect(firstRecorder.barrier.activeStreams == 0)
    #expect(secondRecorder.closeCalls == 0)
    #expect(secondRecorder.barrier.activeStreams == 1)
    #expect(endLease(lease, recorder: secondRecorder, owner: second, now: now) == "b")
    #expect(secondRecorder.closeCalls == 1)
}

@Test func sameOwnerCannotDoubleBeginOrChangeProvider() {
    let owner = makeOwner(1)
    let lease = LeaseBox()
    #expect(lease.value.begin(owner: owner, providerId: "a") == .needsOpen)
    #expect(lease.value.begin(owner: owner, providerId: "a") == .alreadyOpening)
    #expect(lease.value.begin(owner: owner, providerId: "b") == .providerMismatch)
    #expect(lease.value.providerId == "a")
    #expect(lease.value.isOpening)
    #expect(!lease.value.holdsSlot)
    #expect(lease.value.end(owner: owner) == nil)
}

@Test func retryAfterReleaseRequiresLatestOwner() {
    let now = Date(timeIntervalSince1970: 1_000)
    let first = makeOwner(1)
    let second = makeOwner(2)
    let lease = LeaseBox()
    let recorder = BarrierRecorder()
    #expect(lease.value.begin(owner: first, providerId: "a") == .needsOpen)
    #expect(openLease(lease, recorder: recorder, owner: first, providerId: "a", now: now))
    #expect(endLease(lease, recorder: recorder, owner: first, now: now) == "a")
    #expect(lease.value.canReopen(owner: first, latestOwner: first))

    #expect(lease.value.begin(owner: second, providerId: "a") == .needsOpen)
    #expect(!lease.value.canReopen(owner: first, latestOwner: second))
    #expect(lease.value.canReopen(owner: second, latestOwner: second))
}

@Test func ownerGeneratorStaysMonotonicAcrossLeaseResets() {
    var generator = IPTVPlaybackOwnerGenerator()
    let first = generator.next()
    let lease = LeaseBox()
    #expect(lease.value.begin(owner: first, providerId: "a") == .needsOpen)
    #expect(lease.value.end(owner: first) == nil)
    lease.value = IPTVPlaybackLease()

    let second = generator.next()
    #expect(first.rawValue == 1)
    #expect(second.rawValue == 2)
    #expect(second.rawValue > first.rawValue)
}
