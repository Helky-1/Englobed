import Foundation

/// Validation / normalisation des segments IntroDB.
public enum IntroDBValidate {
    public static let maxIntroRecapDuration: Double = 20 * 60
    public static let maxOutroPreviewDuration: Double = 40 * 60
    /// Décalage interne (logo studio, etc.) — 0 par défaut, pas d’UI.
    /// `nonisolated(unsafe)` : écrit rare via `IntroDB.introOffset` ; lecture au normalize (#MutableGlobalVariable).
    nonisolated(unsafe) public static var introOffset: Double = 0

    public struct Result: Sendable {
        public var segments: [IntroDBSegment]
        public var rejected: Int
        public var warnings: [String]

        public init(segments: [IntroDBSegment], rejected: Int, warnings: [String]) {
            self.segments = segments
            self.rejected = rejected
            self.warnings = warnings
        }
    }

    public static func normalize(
        _ raw: [IntroDBSegment],
        duration: Double?,
        offset: Double = introOffset
    ) -> Result {
        var warnings: [String] = []
        var rejected = 0
        var accepted: [IntroDBSegment] = []

        for var seg in raw {
            // Timestamps probablement en ms lus comme secondes.
            if let duration, duration > 0, seg.start > duration * 10 || seg.end > duration * 10 {
                warnings.append("timestamps look like ms for \(seg.type) (start=\(seg.start) end=\(seg.end) dur=\(duration))")
                rejected += 1
                continue
            }

            seg.start += offset
            seg.end += offset

            if seg.start < 0 {
                rejected += 1
                continue
            }
            if seg.end <= seg.start {
                rejected += 1
                continue
            }

            let span = seg.end - seg.start
            let maxDur: Double = (seg.type == "Outro" || seg.type == "Preview")
                ? maxOutroPreviewDuration
                : maxIntroRecapDuration
            if span > maxDur {
                rejected += 1
                continue
            }

            if let duration, duration > 0 {
                if seg.start >= duration {
                    rejected += 1
                    continue
                }
                seg.end = min(seg.end, duration)
                if seg.end <= seg.start {
                    rejected += 1
                    continue
                }
            }

            accepted.append(seg)
        }

        accepted.sort { $0.start < $1.start }
        accepted = mergeOverlaps(accepted, rejected: &rejected)
        return Result(segments: accepted, rejected: rejected, warnings: warnings)
    }

    /// Fusion / élimination des chevauchements : pour Intro/Recap garde le plus court.
    public static func mergeOverlaps(_ segments: [IntroDBSegment], rejected: inout Int) -> [IntroDBSegment] {
        guard !segments.isEmpty else { return [] }
        var byType: [String: [IntroDBSegment]] = [:]
        for seg in segments {
            byType[seg.type, default: []].append(seg)
        }
        var out: [IntroDBSegment] = []
        for (_, group) in byType {
            let sorted = group.sorted { $0.start < $1.start }
            var kept: [IntroDBSegment] = []
            for seg in sorted {
                if let last = kept.last, overlaps(last, seg) {
                    let preferShort = seg.type == "Intro" || seg.type == "Recap"
                    if preferShort {
                        let shorter = (last.end - last.start) <= (seg.end - seg.start) ? last : seg
                        kept[kept.count - 1] = shorter
                    } else {
                        // Outro/Preview : étend jusqu’au max end, start du premier.
                        kept[kept.count - 1] = IntroDBSegment(
                            type: last.type,
                            start: min(last.start, seg.start),
                            end: max(last.end, seg.end)
                        )
                    }
                    rejected += 1
                } else {
                    kept.append(seg)
                }
            }
            out.append(contentsOf: kept)
        }
        return out.sorted { $0.start < $1.start }
    }

    private static func overlaps(_ a: IntroDBSegment, _ b: IntroDBSegment) -> Bool {
        a.start < b.end && b.start < a.end
    }

    /// Fusion IntroDB + chapitres : priorité IntroDB, fallback chapitres, dédoublonnage ±5 s.
    public static func mergeSources(
        introDB: [IntroDBSegment],
        chapters: [IntroDBSegment],
        includeChapters: Bool,
        tolerance: Double = 5
    ) -> [IntroDBSegment] {
        var combined = introDB
        guard includeChapters else {
            return combined.sorted { $0.start < $1.start }
        }
        for chapter in chapters {
            let covered = combined.contains { existing in
                existing.type == chapter.type
                    && abs(existing.start - chapter.start) <= tolerance
                    && abs(existing.end - chapter.end) <= tolerance
            }
            let sameType = combined.contains { $0.type == chapter.type }
            if covered || sameType { continue }
            combined.append(chapter)
        }
        return combined.sorted { $0.start < $1.start }
    }
}
