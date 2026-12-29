import Foundation
import StremioKit

/// Libellés courts de flux pour le player TV en Direct (pas Stremio / Twitch).
enum IPTVStreamLabels {
    /// Hauteur (ou largeur UHD) → `4K` / `1080p` / …
    static func resolutionBadge(width: Int, height: Int) -> String? {
        guard width > 0, height > 0 else { return nil }
        if height >= 2160 || width >= 3840 { return "4K" }
        if height >= 1440 { return "1440p" }
        if height >= 1080 { return "1080p" }
        if height >= 720 { return "720p" }
        if height >= 576 { return "576p" }
        if height >= 480 { return "480p" }
        return "\(height)p"
    }

    /// Codec moteur → pastille courte ; ignore les libellés obscurs.
    static func codecBadge(_ name: String?) -> String? {
        guard let raw = name?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let s = raw.lowercased()
        if s.contains("hevc") || s.contains("h265") || s.contains("h.265") { return "HEVC" }
        if s.contains("av1") { return "AV1" }
        if s.contains("avc") || s.contains("h264") || s.contains("h.264") { return "AVC" }
        return nil
    }

    /// Résolution (+ codec / HDR) : dimensions live si connues, sinon tokens du nom de chaîne.
    static func badges(
        channelName: String,
        width: Int = 0,
        height: Int = 0,
        codecName: String? = nil
    ) -> [String] {
        let meta = StreamTriage.parse(channelName)
        var out: [String] = []
        if let live = resolutionBadge(width: width, height: height) {
            out.append(live)
        } else if let badge = meta.resolution.badge {
            out.append(badge)
        } else {
            out.append(contentsOf: bareNameResolution(channelName))
        }
        if let codec = codecBadge(codecName) {
            out.append(codec)
        } else if let encode = meta.encode.badge {
            out.append(encode)
        }
        if let hdr = meta.hdr.badge {
            out.append(hdr)
        }
        return out
    }

    // MARK: - Nom de chaîne (listes IPTV : FHD, 4K, HD, …)

    private static func bareNameResolution(_ name: String) -> [String] {
        let s = name.lowercased()
        if s.range(of: #"\bhd\b"#, options: .regularExpression) != nil { return ["HD"] }
        if s.range(of: #"\bsd\b"#, options: .regularExpression) != nil { return ["SD"] }
        return []
    }
}
