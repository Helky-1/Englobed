import Foundation

public struct IPTVCatalogSnapshot: Sendable {
    public var categories: [IPTVCategory]
    public var channels: [IPTVChannel]
    /// Index O(1) catégorie → ids (pas de filter O(n) à chaque rendu).
    public var channelIdsByCategory: [String: [String]]
    /// Programmes indexés par id de chaîne (déjà jointés, cache borné côté service).
    public var epgByChannel: [String: [IPTVEPGEntry]]
    public var kind: IPTVSourceKind
    /// Plafond Xtream `max_connections` (sinon 1).
    public var maxConnections: Int
    public var providerId: String
    /// Compte Xtream (expiry / status / cons) — `nil` pour M3U ou cache ancien.
    public var accountStatus: IPTVAccountStatus?

    public init(
        categories: [IPTVCategory],
        channels: [IPTVChannel],
        channelIdsByCategory: [String: [String]]? = nil,
        epgByChannel: [String: [IPTVEPGEntry]] = [:],
        kind: IPTVSourceKind,
        maxConnections: Int = 1,
        providerId: String = "",
        accountStatus: IPTVAccountStatus? = nil
    ) {
        self.categories = categories
        self.channels = channels
        self.channelIdsByCategory = channelIdsByCategory ?? Self.buildCategoryIndex(channels: channels)
        self.epgByChannel = epgByChannel
        self.kind = kind
        self.maxConnections = max(1, maxConnections)
        self.providerId = providerId
        self.accountStatus = accountStatus
    }

    public static func buildCategoryIndex(channels: [IPTVChannel]) -> [String: [String]] {
        var map: [String: [String]] = [:]
        map.reserveCapacity(64)
        for channel in channels {
            if let cat = channel.categoryId, !cat.isEmpty {
                map[cat, default: []].append(channel.id)
            }
        }
        return map
    }

    public func channelIds(inCategory categoryId: String?) -> [String] {
        guard let categoryId, categoryId != IPTVCatalogService.allCategoryId else {
            return channels.map(\.id)
        }
        return channelIdsByCategory[categoryId] ?? []
    }

    public func channels(inCategory categoryId: String?) -> [IPTVChannel] {
        guard let categoryId, categoryId != IPTVCatalogService.allCategoryId else { return channels }
        let ids = channelIdsByCategory[categoryId] ?? []
        if ids.isEmpty { return [] }
        let byId = Dictionary(channels.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { byId[$0] }
    }

    public func nowAndNext(for channelId: String, at date: Date = Date()) -> (now: IPTVEPGEntry?, next: IPTVEPGEntry?) {
        let list = epgByChannel[channelId] ?? []
        let now = list.first { $0.isAiring(at: date) }
        let next = list.first { entry in
            guard entry.id != now?.id else { return false }
            return entry.start >= (now?.end ?? date)
        }
        return (now, next)
    }

    /// Préfixe ids chaînes / catégories pour fusion multi-providers sans collision.
    public func namespaced(
        forProvider providerId: String,
        displayName: String,
        annotateCategories: Bool = true
    ) -> IPTVCatalogSnapshot {
        let channels = self.channels.map { $0.namespaced(forProvider: providerId) }
        let categories = self.categories.map { cat in
            let name = annotateCategories ? "\(cat.name) — \(displayName)" : cat.name
            return IPTVCategory(id: "\(providerId):\(cat.id)", name: name)
        }
        var epg: [String: [IPTVEPGEntry]] = [:]
        epg.reserveCapacity(epgByChannel.count)
        for (localId, list) in epgByChannel {
            let globalId = "\(providerId):\(localId)"
            epg[globalId] = list.map { entry in
                IPTVEPGEntry(
                    id: entry.id,
                    channelId: globalId,
                    title: entry.title,
                    start: entry.start,
                    end: entry.end,
                    summary: entry.summary
                )
            }
        }
        return IPTVCatalogSnapshot(
            categories: categories,
            channels: channels,
            epgByChannel: epg,
            kind: kind,
            maxConnections: maxConnections,
            providerId: providerId,
            accountStatus: accountStatus
        )
    }
}
