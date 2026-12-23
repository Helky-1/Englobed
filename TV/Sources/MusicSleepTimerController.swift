import Foundation
import Observation
import YouTubeMusicKit

@Observable
@MainActor
final class MusicSleepTimerController {
    private var task: Task<Void, Never>?
    private var generation: UInt64 = 0

    private(set) var deadline: Date?
    private(set) var minutes: Int?
    @ObservationIgnored var onFire: (() -> Void)?

    var remainingSeconds: TimeInterval {
        YouTubeMusicSleepTimerPolicy.remainingSeconds(deadline: deadline, now: .now)
    }

    func start(minutes: Int?) {
        generation &+= 1
        let currentGeneration = generation
        task?.cancel()
        task = nil
        guard let minutes,
              let deadline = YouTubeMusicSleepTimerPolicy.deadline(minutes: minutes, now: .now) else {
            self.deadline = nil
            self.minutes = nil
            return
        }
        self.deadline = deadline
        self.minutes = minutes
        let delay = YouTubeMusicSleepTimerPolicy.remainingSeconds(deadline: deadline, now: .now)
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self,
                  self.generation == currentGeneration,
                  !Task.isCancelled else { return }
            self.deadline = nil
            self.minutes = nil
            self.task = nil
            self.onFire?()
        }
    }

    func cancel() {
        generation &+= 1
        task?.cancel()
        task = nil
        deadline = nil
        minutes = nil
    }
}
