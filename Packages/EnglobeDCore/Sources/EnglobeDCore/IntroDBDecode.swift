import Foundation

/// Décodage du payload IntroDB (`start_sec`/`end_sec` ou `start_ms`/`end_ms`).
public enum IntroDBDecode {
    public struct Payload: Decodable, Sendable {
        public var intro: RawSegment?
        public var recap: RawSegment?
        public var outro: RawSegment?
        public var postCredits: RawSegment?

        enum CodingKeys: String, CodingKey {
            case intro, recap, outro
            case postCredits = "post_credits"
        }

        public init(intro: RawSegment? = nil, recap: RawSegment? = nil, outro: RawSegment? = nil, postCredits: RawSegment? = nil) {
            self.intro = intro
            self.recap = recap
            self.outro = outro
            self.postCredits = postCredits
        }

        public var rawSegments: [(type: String, start: Double, end: Double)] {
            [
                intro.map { ("Intro", $0.start, $0.end) },
                recap.map { ("Recap", $0.start, $0.end) },
                outro.map { ("Outro", $0.start, $0.end) },
                postCredits.map { ("Preview", $0.start, $0.end) },
            ].compactMap { $0 }
        }
    }

    public struct RawSegment: Decodable, Sendable {
        public var startSec: Double?
        public var endSec: Double?
        public var startMs: Double?
        public var endMs: Double?

        enum CodingKeys: String, CodingKey {
            case startSec = "start_sec"
            case endSec = "end_sec"
            case startMs = "start_ms"
            case endMs = "end_ms"
        }

        public init(startSec: Double? = nil, endSec: Double? = nil, startMs: Double? = nil, endMs: Double? = nil) {
            self.startSec = startSec
            self.endSec = endSec
            self.startMs = startMs
            self.endMs = endMs
        }

        public var start: Double {
            if let startSec { return startSec }
            if let startMs { return startMs / 1000 }
            return 0
        }

        public var end: Double {
            if let endSec { return endSec }
            if let endMs { return endMs / 1000 }
            return 0
        }
    }

    public static func decode(_ data: Data) throws -> [IntroDBSegment] {
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        return payload.rawSegments.map { IntroDBSegment(type: $0.type, start: $0.start, end: $0.end) }
    }
}
