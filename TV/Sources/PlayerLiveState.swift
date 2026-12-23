import Foundation
import Observation

@Observable
@MainActor
final class PlayerLiveState {
    private(set) var range: ClosedRange<Double>?
    private(set) var position = 0.0
    private(set) var behindLiveSeconds = 0.0
    private(set) var isAtLiveEdge = false

    func setRange(_ value: ClosedRange<Double>?) {
        if range != value { range = value }
    }

    func setPosition(_ value: Double) {
        if position != value { position = value }
    }

    func setBehindLiveSeconds(_ value: Double) {
        if behindLiveSeconds != value { behindLiveSeconds = value }
    }

    func setAtLiveEdge(_ value: Bool) {
        if isAtLiveEdge != value { isAtLiveEdge = value }
    }

    func reset() {
        range = nil
        position = 0
        behindLiveSeconds = 0
        isAtLiveEdge = false
    }
}
