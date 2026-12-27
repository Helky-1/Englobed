import EnglobeDCore
import Foundation
import Network

final class PairingSession: @unchecked Sendable {
    private let lock = NSLock()
    private var token = ""
    private var kind: LocalPairingServer.Kind = .tmdb
    private var exportData: Data?
    private var attempts = PairingAttemptLimiter()

    func reset(
        kind: LocalPairingServer.Kind,
        token: String,
        exportData: Data? = nil
    ) {
        lock.withLock {
            self.kind = kind
            self.token = token
            self.exportData = exportData
            self.attempts.reset()
        }
    }

    func clear() {
        lock.withLock {
            token = ""
            exportData = nil
            attempts.reset()
        }
    }

    func tokenSnapshot() -> String {
        lock.withLock { token }
    }

    func kindSnapshot() -> LocalPairingServer.Kind {
        lock.withLock { kind }
    }

    func exportDataSnapshot() -> Data? {
        lock.withLock { exportData }
    }

    func matches(_ submitted: String) -> Bool {
        lock.withLock {
            !submitted.isEmpty && !token.isEmpty && ConstantTime.equal(submitted, token)
        }
    }

    func consume(_ submitted: String) {
        lock.withLock {
            guard ConstantTime.equal(submitted, token) else { return }
            token = ""
            exportData = nil
        }
    }

    func recordInvalidToken() -> Bool {
        lock.withLock { attempts.recordInvalidToken() }
    }
}

final class PairingConnectionGate: @unchecked Sendable {
    private let lock = NSLock()
    private let max: Int
    private var active = 0

    init(max: Int) {
        self.max = max
    }

    func tryEnter() -> Bool {
        lock.withLock {
            guard active < max else { return false }
            active += 1
            return true
        }
    }

    func leave() {
        lock.withLock {
            active = Swift.max(0, active - 1)
        }
    }
}

final class PairingConnectionFinisher: @unchecked Sendable {
    private let lock = NSLock()
    private let gate: PairingConnectionGate
    private var done = false
    var idle: Task<Void, Never>?

    init(gate: PairingConnectionGate) {
        self.gate = gate
    }

    func finish(_ connection: NWConnection) {
        let shouldLeave: Bool = lock.withLock {
            guard !done else { return false }
            done = true
            return true
        }
        guard shouldLeave else { return }
        idle?.cancel()
        gate.leave()
        connection.cancel()
    }
}
