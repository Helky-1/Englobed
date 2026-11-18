/// Snapshot léger de navigation UI (UserDefaults) — jamais de secrets / tokens.
public struct ShellStateSnapshot: Equatable, Sendable {
    /// Onglet courant (`home`, `discover`, `live`, …).
    public var place: String
    /// Catégorie IPTV (`live.group`).
    public var iptvCategory: String?
    /// Dernière chaîne consultée / jouée (id catalogue, pas un secret).
    public var lastChannelId: String?
    /// Id de la dernière carte focalisée par rail principal (clé = id de rail).
    public var railFocusByRow: [String: String]

    public init(
        place: String,
        iptvCategory: String? = nil,
        lastChannelId: String? = nil,
        railFocusByRow: [String: String] = [:]
    ) {
        self.place = place
        self.iptvCategory = iptvCategory
        self.lastChannelId = lastChannelId
        self.railFocusByRow = railFocusByRow
    }
}

/// Clés UserDefaults et (dé)sérialisation du snapshot shell.
public enum ShellStateRestore: Sendable {
    public static let placeKey = "shell.currentPlace"
    public static let iptvCategoryKey = "live.group"
    public static let lastChannelKey = "live.lastChannel"
    public static let railFocusKey = "shell.railFocus"

    /// Places autorisées (évite de restaurer une valeur inconnue / corrompue).
    public static let allowedPlaces: Set<String> = [
        "home", "discover", "twitch", "search", "calendar", "live", "settings", "account",
    ]

    public static func sanitizedPlace(_ raw: String?, fallback: String = "home") -> String {
        guard let raw, allowedPlaces.contains(raw) else { return fallback }
        return raw
    }

    public static func load(
        string: (String) -> String?,
        stringArray: (String) -> [String]?,
        dictionary: (String) -> [String: String]?
    ) -> ShellStateSnapshot {
        let place = sanitizedPlace(string(placeKey) ?? string("app.startPage"))
        let category = string(iptvCategoryKey)
        let channel = string(lastChannelKey)
        let rails = dictionary(railFocusKey) ?? [:]
        return ShellStateSnapshot(
            place: place,
            iptvCategory: category,
            lastChannelId: channel,
            railFocusByRow: rails
        )
    }

    /// Applique le snapshot via callbacks d’écriture (testable sans UserDefaults).
    public static func save(
        _ snapshot: ShellStateSnapshot,
        setString: (String?, String) -> Void,
        setDictionary: ([String: String], String) -> Void
    ) {
        setString(sanitizedPlace(snapshot.place), placeKey)
        if let category = snapshot.iptvCategory, !category.isEmpty {
            setString(category, iptvCategoryKey)
        }
        if let channel = snapshot.lastChannelId, !channel.isEmpty {
            setString(channel, lastChannelKey)
        }
        setDictionary(snapshot.railFocusByRow, railFocusKey)
    }

    public static func railFocus(in map: [String: String], rowId: String) -> String? {
        map[rowId]
    }

    public static func notingRailFocus(_ map: [String: String], rowId: String, itemId: String?) -> [String: String] {
        var next = map
        if let itemId, !itemId.isEmpty {
            next[rowId] = itemId
        } else {
            next.removeValue(forKey: rowId)
        }
        // Borne légère : pas de croissance illimitée.
        if next.count > 64 {
            let keys = next.keys.sorted()
            for key in keys.prefix(next.count - 64) {
                next.removeValue(forKey: key)
            }
        }
        return next
    }
}
