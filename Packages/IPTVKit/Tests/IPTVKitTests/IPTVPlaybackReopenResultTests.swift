import Foundation
import Testing
@testable import IPTVKit

private func makeOwner(_ value: UInt64) -> IPTVPlaybackLease.Owner {
    IPTVPlaybackLease.Owner(rawValue: value)
}

private func openLease(
    owner: IPTVPlaybackLease.Owner,
    providerId: String
) -> IPTVPlaybackLease {
    var lease = IPTVPlaybackLease()
    _ = lease.begin(owner: owner, providerId: providerId)
    _ = lease.didOpen(owner: owner, providerId: providerId)
    return lease
}

@Test func validReopenAcquisitionIsCurrent() {
    let owner = makeOwner(2)
    let lease = openLease(owner: owner, providerId: "a")
    let acquisition = IPTVPlaybackAcquisition(owner: owner, providerId: "a")
    let result = IPTVPlaybackReopenResult(owner: owner, acquisition: acquisition)
    #expect(result.isAcquisitionCurrent(lease: lease, latestOwner: owner))
}

@Test func invalidationDuringReopenRejectsAcquisitionAndFailure() {
    let previousOwner = makeOwner(1)
    let owner = makeOwner(2)
    let invalidatingOwner = makeOwner(3)
    var lease = openLease(owner: owner, providerId: "a")
    let acquisition = IPTVPlaybackAcquisition(owner: owner, providerId: "a")
    let result = IPTVPlaybackReopenResult(owner: owner, acquisition: acquisition)
    _ = lease.end(owner: owner)

    #expect(!result.isAcquisitionCurrent(lease: lease, latestOwner: invalidatingOwner))
    #expect(!result.isFailureCurrent(
        lease: lease,
        latestOwner: invalidatingOwner,
        previousOwner: previousOwner
    ))
}

@Test func legitimateReopenFailureRemainsDisplayable() {
    let previousOwner = makeOwner(1)
    let owner = makeOwner(2)
    let lease = IPTVPlaybackLease()
    let result = IPTVPlaybackReopenResult(owner: owner, acquisition: nil)
    #expect(!result.isAcquisitionCurrent(lease: lease, latestOwner: owner))
    #expect(result.isFailureCurrent(
        lease: lease,
        latestOwner: owner,
        previousOwner: previousOwner
    ))
}

@Test func reopenAcquisitionRejectsProviderMismatch() {
    let owner = makeOwner(2)
    let lease = openLease(owner: owner, providerId: "b")
    let acquisition = IPTVPlaybackAcquisition(owner: owner, providerId: "a")
    let result = IPTVPlaybackReopenResult(owner: owner, acquisition: acquisition)
    #expect(!result.isAcquisitionCurrent(lease: lease, latestOwner: owner))
}

@Test func missingProviderFailureRequiresPreviousOwnerToRemainCurrent() {
    let previousOwner = makeOwner(1)
    let lease = IPTVPlaybackLease()
    let result = IPTVPlaybackReopenResult(owner: nil, acquisition: nil)
    #expect(result.isFailureCurrent(
        lease: lease,
        latestOwner: previousOwner,
        previousOwner: previousOwner
    ))
    #expect(!result.isFailureCurrent(
        lease: lease,
        latestOwner: makeOwner(2),
        previousOwner: previousOwner
    ))
}
