import Foundation
import YouTubeKit

struct YouTubeDiagnosticLogEntry: Codable, Equatable, Identifiable {
    let id: UUID
    let date: Date
    let text: String
}

final class YouTubeDiagnosticsStore: YouTubePlaybackReporting, @unchecked Sendable {
    static let shared = YouTubeDiagnosticsStore()

    private let lock = NSLock()
    private var attempts: [YouTubePlaybackAttempt] = []
    private var configurations: [UUID: YouTubeConfigurationSnapshot] = [:]
    private var configurationOrder: [UUID] = []
    private var entries: [YouTubeDiagnosticLogEntry] = []
    private let attemptLimit = 60
    private let configurationLimit = 20
    private let entryLimit = 200
    private let journalURL: URL
    private let formatter: ISO8601DateFormatter

    init(journalURL: URL? = nil) {
        if let journalURL {
            self.journalURL = journalURL
        } else {
            let directory = FileManager.default.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            ).first ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            self.journalURL = directory
                .appendingPathComponent("EnglobeD", isDirectory: true)
                .appendingPathComponent("YouTubeDiagnostics", isDirectory: true)
                .appendingPathComponent("journal.json")
        }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        self.formatter = formatter
        if let data = try? Data(contentsOf: self.journalURL),
           let decoded = try? JSONDecoder().decode([YouTubeDiagnosticLogEntry].self, from: data) {
            entries = decoded.prefix(entryLimit).map {
                YouTubeDiagnosticLogEntry(id: $0.id, date: $0.date, text: Self.redacted($0.text))
            }
        }
    }

    func begin(resolutionID: UUID, configuration: YouTubeConfigurationSnapshot) {
        lock.lock()
        configurations[resolutionID] = configuration
        configurationOrder.append(resolutionID)
        if configurationOrder.count > configurationLimit {
            let removed = configurationOrder.removeFirst()
            configurations.removeValue(forKey: removed)
        }
        lock.unlock()
        record(event: YouTubeDiagnosticEvent(
            resolutionID: resolutionID,
            stage: "configuration",
            message: "version=\(configuration.configuration.version) clients=\(configuration.configuration.clients.count)"
        ))
    }

    func record(_ attempt: YouTubePlaybackAttempt) {
        lock.lock()
        attempts.append(attempt)
        if attempts.count > attemptLimit {
            attempts.removeFirst(attempts.count - attemptLimit)
        }
        lock.unlock()
        let level = attempt.succeeded ? "success" : "failure"
        let poToken = attempt.poTokenRequired.map { $0 ? "yes" : "no" } ?? "unknown"
        let message = Self.redacted("playback client=\(attempt.clientName) endpoint=\(attempt.endpoint) result=\(level) requestedHeight=\(attempt.requestedMaximumHeight.map(String.init) ?? "auto") selectedHeight=\(attempt.selectedHeight.map(String.init) ?? "unknown") kind=\(attempt.kind?.rawValue ?? "unknown") poTokenRequired=\(poToken) error=\(attempt.error?.localizedDescription ?? "none")")
        if attempt.succeeded {
            AppLog.info("youtube", message)
        } else {
            AppLog.warn("youtube", message)
        }
    }

    func record(event: YouTubeDiagnosticEvent) {
        lock.lock()
        let entry = YouTubeDiagnosticLogEntry(
            id: UUID(),
            date: event.date,
            text: format(event)
        )
        entries.insert(entry, at: 0)
        if entries.count > entryLimit {
            entries.removeLast(entries.count - entryLimit)
        }
        persistLocked()
        lock.unlock()
        if event.stage.contains("failure") {
            AppLog.warn("youtube-diagnostic", entry.text)
        } else {
            AppLog.info("youtube-diagnostic", entry.text)
        }
    }

    func record(
        stage: String,
        resolutionID: UUID? = nil,
        videoID: String? = nil,
        clientName: String? = nil,
        clientVersion: String? = nil,
        duration: TimeInterval? = nil,
        message: String
    ) {
        record(event: YouTubeDiagnosticEvent(
            resolutionID: resolutionID,
            stage: stage,
            videoID: videoID,
            clientName: clientName,
            clientVersion: clientVersion,
            duration: duration,
            message: message
        ))
    }

    func snapshot() -> YouTubeDiagnosticSnapshot? {
        lock.lock()
        defer { lock.unlock() }
        guard let last = attempts.last, let configuration = configurations[last.resolutionID] else {
            return nil
        }
        let resolutionAttempts = attempts.filter { $0.resolutionID == last.resolutionID }
        return YouTubeDiagnosticSnapshot(
            configuration: configuration,
            attempts: resolutionAttempts
        )
    }

    func logEntries() -> [YouTubeDiagnosticLogEntry] {
        lock.lock()
        defer { lock.unlock() }
        return entries
    }

    func clear() {
        lock.lock()
        entries.removeAll()
        attempts.removeAll()
        configurations.removeAll()
        configurationOrder.removeAll()
        persistLocked()
        lock.unlock()
    }

    static func redacted(_ message: String) -> String {
        var result = message
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
        if let regex = try? NSRegularExpression(pattern: #"(?:https?|file)://[^\s\"']+"#) {
            result = regex.stringByReplacingMatches(
                in: result,
                range: NSRange(result.startIndex..<result.endIndex, in: result),
                withTemplate: "[URL redacted]"
            )
        }
        if let regex = try? NSRegularExpression(
            pattern: #"(?i)\b(visitorData|poToken|token|cookie|sig|signature)(=|:|\s+)[^\s,&;]+"#
        ) {
            result = regex.stringByReplacingMatches(
                in: result,
                range: NSRange(result.startIndex..<result.endIndex, in: result),
                withTemplate: "$1$2[redacted]"
            )
        }
        return AppLog.redact(result)
    }

    private func format(_ event: YouTubeDiagnosticEvent) -> String {
        var fields = [formatter.string(from: event.date), event.stage]
        if let resolutionID = event.resolutionID { fields.append("resolution=\(resolutionID.uuidString)") }
        if let videoID = event.videoID { fields.append("videoID=\(videoID)") }
        if let clientName = event.clientName { fields.append("client=\(clientName)") }
        if let clientVersion = event.clientVersion { fields.append("clientVersion=\(clientVersion)") }
        if let duration = event.duration { fields.append(String(format: "duration=%.3fs", duration)) }
        if let httpStatus = event.httpStatus { fields.append("httpStatus=\(httpStatus)") }
        if let status = event.playabilityStatus { fields.append("status=\(status)") }
        if let reason = event.playabilityReason { fields.append("reason=\(reason)") }
        if let present = event.visitorDataPresent { fields.append("visitorDataPresent=\(present)") }
        if let present = event.streamingDataPresent { fields.append("streamingDataPresent=\(present)") }
        if let present = event.hlsManifestURLPresent { fields.append("hlsManifestURLPresent=\(present)") }
        if let count = event.formatCount { fields.append("formats=\(count)") }
        if let height = event.selectedHeight { fields.append("selectedHeight=\(height)") }
        if let kind = event.streamKind { fields.append("kind=\(kind.rawValue)") }
        if let message = event.message { fields.append(message) }
        return Self.redacted(fields.joined(separator: " "))
    }

    private func persistLocked() {
        do {
            let directory = journalURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var mutableDirectory = directory
            try mutableDirectory.setResourceValues(values)
            let data = try JSONEncoder().encode(entries)
            try data.write(to: journalURL, options: .atomic)
        } catch {
            AppLog.warn("youtube-diagnostic", Self.redacted("journal write failed: \(String(describing: error))"))
        }
    }
}
