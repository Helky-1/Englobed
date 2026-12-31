import Foundation
import Testing
@testable import EnglobeDCore

@MainActor
private final class SearchDebouncerProbe {
    private(set) var values: [String] = []
    private var didStart = false
    private var didFinish = false
    private var startContinuation: CheckedContinuation<Void, Never>?
    private var finishContinuation: CheckedContinuation<Void, Never>?

    func append(_ value: String) {
        values.append(value)
    }

    func start(_ value: String) {
        values.append(value)
        didStart = true
        startContinuation?.resume()
        startContinuation = nil
    }

    func finish(_ value: String) {
        values.append(value)
        didFinish = true
        finishContinuation?.resume()
        finishContinuation = nil
    }

    func waitForStart() async {
        guard !didStart else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            startContinuation = continuation
        }
    }

    func waitForFinish() async {
        guard !didFinish else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            finishContinuation = continuation
        }
    }
}

@Test @MainActor func searchDebouncerRunsOnlyLatestScheduledOperation() async {
    let debouncer = SearchDebouncer()
    let probe = SearchDebouncerProbe()

    let first = debouncer.schedule(after: .milliseconds(40)) { _ in
        probe.append("first")
    }
    let second = debouncer.schedule(after: .milliseconds(10)) { _ in
        probe.finish("second")
    }

    #expect(!debouncer.isCurrent(first))
    await probe.waitForFinish()
    #expect(probe.values == ["second"])
    #expect(debouncer.isCurrent(second))
    debouncer.cancel()
}

@Test @MainActor func searchDebouncerCancelPreventsPendingOperation() async throws {
    let debouncer = SearchDebouncer()
    let probe = SearchDebouncerProbe()

    let token = debouncer.schedule(after: .milliseconds(10)) { _ in
        probe.append("cancelled")
    }
    debouncer.cancel()

    #expect(!debouncer.isCurrent(token))
    try await Task.sleep(for: .milliseconds(50))
    #expect(probe.values.isEmpty)
}

@Test @MainActor func searchDebouncerRejectsStaleResultAfterNewSchedule() async {
    let debouncer = SearchDebouncer()
    let probe = SearchDebouncerProbe()

    let first = debouncer.schedule(after: .zero) { token in
        probe.start("started")
        try? await Task.sleep(for: .milliseconds(50))
        guard !Task.isCancelled, debouncer.isCurrent(token) else { return }
        probe.finish("stale")
    }
    await probe.waitForStart()
    let second = debouncer.schedule(after: .zero) { _ in
        probe.finish("fresh")
    }

    #expect(!debouncer.isCurrent(first))
    await probe.waitForFinish()
    #expect(probe.values == ["started", "fresh"])
    #expect(debouncer.isCurrent(second))
    debouncer.cancel()
}
