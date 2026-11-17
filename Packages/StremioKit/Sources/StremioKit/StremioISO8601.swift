import Foundation

/// ISO-8601 with fractional seconds on write; on read also plain ISO or epoch numbers
/// (ms if > 1e12, else seconds) — annexe A.7.
public enum StremioISO8601 {
    // Configured once, never mutated afterward; `ISO8601DateFormatter` is not Sendable.
    nonisolated(unsafe) private static let withFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    nonisolated(unsafe) private static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    public static func string(from date: Date) -> String {
        withFraction.string(from: date)
    }

    public static func date(from string: String) -> Date? {
        withFraction.date(from: string) ?? plain.date(from: string)
    }

    public static func date(from number: Double) -> Date {
        number > 1e12 ? Date(timeIntervalSince1970: number / 1000) : Date(timeIntervalSince1970: number)
    }
}

/// Decodes ISO string or epoch number into `Date`.
public struct FlexibleDate: Codable, Hashable, Sendable {
    public var date: Date

    public init(_ date: Date) { self.date = date }

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) {
            // Stremio envoie parfois `""` (tests core / vieux clients) — ne pas faire échouer tout le pull.
            if s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                date = Date(timeIntervalSince1970: 0)
                return
            }
            if let d = StremioISO8601.date(from: s) {
                date = d
                return
            }
        }
        if let n = try? c.decode(Double.self) {
            date = StremioISO8601.date(from: n)
            return
        }
        throw DecodingError.dataCorruptedError(in: c, debugDescription: "Expected ISO-8601 date or epoch")
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(StremioISO8601.string(from: date))
    }
}
