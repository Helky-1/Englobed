import Foundation

/// Format d’ouverture d’un flux live Xtream.
///
/// `auto` construit une URL MPEG-TS (`.ts`) : démarrage plus court, pas de transcodage
/// déclenché par une requête `.m3u8`. Le repli HLS est décidé par l’app (`IPTVFormatFallback`).
/// M3U : l’URL de playlist est utilisée telle quelle, ce format ne la réécrit pas.
public enum IPTVStreamFormat: String, Codable, Sendable, Equatable, Hashable {
    case auto
    case ts
    case hls
}

/// Préférence globale `iptv.streamFormat` et format retenu par fournisseur `iptv.streamFormat.<id>`.
public enum IPTVStreamFormatStore {
    public static let globalKey = "iptv.streamFormat"

    public static func providerKey(_ providerId: String) -> String {
        "iptv.streamFormat.\(providerId)"
    }

    public static func preference(in defaults: UserDefaults = .standard) -> IPTVStreamFormat {
        guard let raw = defaults.string(forKey: globalKey),
              let format = IPTVStreamFormat(rawValue: raw) else { return .auto }
        return format
    }

    public static func setPreference(_ format: IPTVStreamFormat, in defaults: UserDefaults = .standard) {
        defaults.set(format.rawValue, forKey: globalKey)
    }

    /// `nil` si rien n’a encore marché, ou si la valeur stockée n’est pas `.ts` / `.hls`.
    public static func remembered(providerId: String, in defaults: UserDefaults = .standard) -> IPTVStreamFormat? {
        guard !providerId.isEmpty,
              let raw = defaults.string(forKey: providerKey(providerId)),
              let format = IPTVStreamFormat(rawValue: raw),
              format == .ts || format == .hls else { return nil }
        return format
    }

    public static func remember(
        _ format: IPTVStreamFormat,
        providerId: String,
        in defaults: UserDefaults = .standard
    ) {
        guard (format == .ts || format == .hls), !providerId.isEmpty else { return }
        defaults.set(format.rawValue, forKey: providerKey(providerId))
    }
}
