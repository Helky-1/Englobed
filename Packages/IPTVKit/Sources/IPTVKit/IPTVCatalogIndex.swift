import Foundation

/// Empreinte contenu catalogue : count + digest des 64 premiers / derniers ids.
/// Évite de ré-appliquer un snapshot identique (pas de bump `catalogRevision`).
public struct IPTVCatalogContentFingerprint: Hashable, Sendable, Equatable {
    public var channelCount: Int
    public var headDigest: UInt64
    public var tailDigest: UInt64

    public init(channelCount: Int, headDigest: UInt64, tailDigest: UInt64) {
        self.channelCount = channelCount
        self.headDigest = headDigest
        self.tailDigest = tailDigest
    }

    public static func make(channelIds: [String]) -> IPTVCatalogContentFingerprint {
        let count = channelIds.count
        let head = Array(channelIds.prefix(64))
        let tail = Array(channelIds.suffix(64))
        return IPTVCatalogContentFingerprint(
            channelCount: count,
            headDigest: fnv1a64(head),
            tailDigest: fnv1a64(tail)
        )
    }

    public static func make(snapshot: IPTVCatalogSnapshot) -> IPTVCatalogContentFingerprint {
        make(channelIds: snapshot.channels.map(\.id))
    }

    private static func fnv1a64(_ strings: [String]) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        let prime: UInt64 = 0x100_0000_01b3
        for string in strings {
            for byte in string.utf8 {
                hash ^= UInt64(byte)
                hash = hash &* prime
            }
            hash ^= 0xff
            hash = hash &* prime
        }
        return hash
    }
}

/// Index catalogue prêt à fusionner (construit hors MainActor).
public struct IPTVIndex: Sendable, Equatable {
    public var channelsById: [String: IPTVChannel]
    public var channelsByCategoryId: [String: [String]]
    public var orderedIds: [String]
    public var orderedIndexById: [String: Int]
    public var categories: [IPTVCategory]
    public var contentFingerprint: IPTVCatalogContentFingerprint

    public init(
        channelsById: [String: IPTVChannel],
        channelsByCategoryId: [String: [String]],
        orderedIds: [String],
        orderedIndexById: [String: Int],
        categories: [IPTVCategory],
        contentFingerprint: IPTVCatalogContentFingerprint
    ) {
        self.channelsById = channelsById
        self.channelsByCategoryId = channelsByCategoryId
        self.orderedIds = orderedIds
        self.orderedIndexById = orderedIndexById
        self.categories = categories
        self.contentFingerprint = contentFingerprint
    }

    /// Construction pure — safe hors MainActor / `Task.detached`.
    public static func build(snapshot: IPTVCatalogSnapshot) -> IPTVIndex {
        var byId: [String: IPTVChannel] = [:]
        byId.reserveCapacity(snapshot.channels.count)
        var ordered: [String] = []
        ordered.reserveCapacity(snapshot.channels.count)
        var byCategory: [String: [String]] = [:]
        byCategory.reserveCapacity(max(snapshot.channelIdsByCategory.count, 64))

        for channel in snapshot.channels {
            byId[channel.id] = channel
            ordered.append(channel.id)
        }

        if snapshot.channelIdsByCategory.isEmpty {
            byCategory = IPTVCatalogSnapshot.buildCategoryIndex(channels: snapshot.channels)
        } else {
            byCategory = snapshot.channelIdsByCategory
        }

        var indexById: [String: Int] = [:]
        indexById.reserveCapacity(ordered.count)
        for (i, id) in ordered.enumerated() {
            indexById[id] = i
        }

        return IPTVIndex(
            channelsById: byId,
            channelsByCategoryId: byCategory,
            orderedIds: ordered,
            orderedIndexById: indexById,
            categories: snapshot.categories,
            contentFingerprint: IPTVCatalogContentFingerprint.make(channelIds: ordered)
        )
    }
}
