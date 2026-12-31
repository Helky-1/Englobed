import Combine

public extension Publisher {
    func playbackSessionEvents<RequestID: Equatable & Sendable, Owner: Equatable & Sendable>(
        gate: PlaybackSessionEventGate<RequestID, Owner>,
        context: @escaping () -> PlaybackSessionEventContext<RequestID, Owner>?
    ) -> AnyPublisher<Output, Failure> {
        filter { _ in gate.accepts(context()) }
            .eraseToAnyPublisher()
    }
}
