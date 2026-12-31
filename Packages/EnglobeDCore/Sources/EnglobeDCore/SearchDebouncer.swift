import Foundation

public struct SearchDebounceToken: Equatable, Sendable {
    fileprivate let rawValue: UInt64
}

@MainActor
public final class SearchDebouncer {
    private var task: Task<Void, Never>?
    private var generation: UInt64 = 0

    public init() {}

    @discardableResult
    public func schedule(
        after delay: Duration,
        operation: @escaping @MainActor (SearchDebounceToken) async -> Void
    ) -> SearchDebounceToken {
        cancel()
        let token = SearchDebounceToken(rawValue: generation)
        task = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
            guard self?.isCurrent(token) == true, !Task.isCancelled else { return }
            await operation(token)
            self?.complete(token)
        }
        return token
    }

    public func cancel() {
        generation &+= 1
        task?.cancel()
        task = nil
    }

    public func isCurrent(_ token: SearchDebounceToken) -> Bool {
        token.rawValue == generation
    }

    private func complete(_ token: SearchDebounceToken) {
        guard isCurrent(token) else { return }
        task = nil
    }
}
