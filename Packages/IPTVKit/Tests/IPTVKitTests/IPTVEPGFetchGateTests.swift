import Foundation
import Testing
@testable import IPTVKit

private actor GateProbe {
    private(set) var acquired = 0
    private(set) var released = 0

    func markAcquired() { acquired += 1 }
    func markReleased() { released += 1 }
}

@Test func gateImmediateAcquisitionWhenSlotFree() async {
    let gate = IPTVEPGFetchGate(maxConcurrent: 2)
    await gate.acquire()
    await gate.acquire()
    await gate.release()
    await gate.release()
}

@Test func gateSecondTaskWaitsUntilRelease() async {
    let gate = IPTVEPGFetchGate(maxConcurrent: 1)
    let probe = GateProbe()
    await gate.acquire()

    let waiter = Task {
        await gate.acquire()
        await probe.markAcquired()
        await gate.release()
        await probe.markReleased()
    }

    try? await Task.sleep(for: .milliseconds(50))
    #expect(await probe.acquired == 0)

    await gate.release()
    await waiter.value
    #expect(await probe.acquired == 1)
    #expect(await probe.released == 1)
}

@Test func gateReleaseAfterAcquisitionRestoresCapacity() async {
    let gate = IPTVEPGFetchGate(maxConcurrent: 1)
    await gate.acquire()
    await gate.release()
    await gate.acquire()
    await gate.release()
}

@Test func gateMultipleWaitersAllResumeAndRelease() async {
    let gate = IPTVEPGFetchGate(maxConcurrent: 1)
    let probe = GateProbe()
    await gate.acquire()

    let waiters = (0..<3).map { _ in
        Task {
            await gate.acquire()
            await probe.markAcquired()
            await gate.release()
            await probe.markReleased()
        }
    }

    try? await Task.sleep(for: .milliseconds(50))
    #expect(await probe.acquired == 0)

    await gate.release()
    for waiter in waiters {
        await waiter.value
    }
    #expect(await probe.acquired == 3)
    #expect(await probe.released == 3)
}

@Test func gateCancelledWaiterStillResumesAndReleasesAfterGateRelease() async {
    let gate = IPTVEPGFetchGate(maxConcurrent: 1)
    let probe = GateProbe()
    await gate.acquire()

    let waiter = Task {
        await gate.acquire()
        await probe.markAcquired()
        await gate.release()
        await probe.markReleased()
    }

    try? await Task.sleep(for: .milliseconds(50))
    waiter.cancel()

    await gate.release()
    await waiter.value

    #expect(await probe.acquired == 1)
    #expect(await probe.released == 1)
}

@Test func gateNoDoubleResumeOnRepeatedRelease() async {
    let gate = IPTVEPGFetchGate(maxConcurrent: 2)
    let probe = GateProbe()
    await gate.acquire()
    await gate.acquire()

    let waiter = Task {
        await gate.acquire()
        await probe.markAcquired()
        await gate.release()
    }

    try? await Task.sleep(for: .milliseconds(50))
    await gate.release()
    await gate.release()

    await waiter.value
    #expect(await probe.acquired == 1)
}
