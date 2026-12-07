import EnglobeDCore
import IPTVKit
import SwiftUI

/// Heures, accessibilité et délégation vers `ZapProgress` — sans `DateFormatter` ni travail dans `body`.
enum ZapBannerFormat {
    static func fraction(start: Date, end: Date, now: Date) -> Double {
        ZapProgress.fraction(start: start, end: end, now: now)
    }

    static func remainingMinutes(end: Date, now: Date) -> Int {
        ZapProgress.remainingMinutes(end: end, now: now)
    }

    /// 24 h, selon la locale. `Date.FormatStyle` (pas un `DateFormatter` recréé dans `body`).
    static func clock(_ date: Date, locale: Locale = AppLanguage.locale) -> String {
        date.formatted(
            Date.FormatStyle(date: .omitted, time: .shortened)
                .hour(.twoDigits(amPM: .omitted))
                .minute(.twoDigits)
                .locale(locale)
        )
    }

    /// « 20 h 45 » pour le label d’accessibilité.
    static func spokenClock(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0
        let minute = (parts.minute ?? 0).formatted(.number.precision(.integerLength(2)))
        return "\(hour) h \(minute)"
    }

    static func accessibilityLabel(
        number: String?,
        name: String,
        nowTitle: String?,
        remainingMinutes: Int?,
        nextTitle: String?,
        nextSpokenTime: String?,
        status: String?
    ) -> String {
        var parts: [String] = []
        if let number, !number.isEmpty {
            parts.append(L("Chaîne %@", number))
        }
        if !name.isEmpty {
            parts.append(name)
        }
        if let nowTitle, !nowTitle.isEmpty {
            parts.append(nowTitle)
        }
        if let remainingMinutes {
            if remainingMinutes > 1 {
                parts.append(L("reste %ld minutes", remainingMinutes))
            } else {
                parts.append(L("reste %ld minute", remainingMinutes))
            }
        }
        if let nextTitle, !nextTitle.isEmpty {
            if let nextSpokenTime, !nextSpokenTime.isEmpty {
                parts.append(L("ensuite %@ à %@", nextTitle, nextSpokenTime))
            } else {
                parts.append(L("ensuite %@", nextTitle))
            }
        }
        if let status, !status.isEmpty {
            parts.append(status)
        }
        return parts.joined(separator: ", ")
    }
}

/// Données déjà résolues (lookups O(1)) pour le bandeau et les previews.
struct ZapBannerSnapshot {
    var number: String?
    var name: String
    var badges: [String]
    var logo: Item
    var nowTitle: String?
    var nowStart: Date?
    var nowEnd: Date?
    var nextTitle: String?
    var nextStart: Date?
    var previous: ZapNeighborSnapshot?
    var next: ZapNeighborSnapshot?

    var hasGuide: Bool { nowTitle != nil }

    @MainActor
    static func live(
        channelId: String,
        itemChannelNumber: String?,
        now: Date,
        liveWidth: Int = 0,
        liveHeight: Int = 0,
        liveCodec: String? = nil
    ) -> ZapBannerSnapshot {
        let store = IPTVStore.shared
        guard let channel = store.channel(id: channelId) else {
            return ZapBannerSnapshot(
                number: nil,
                name: "",
                badges: [],
                logo: Item(id: channelId, name: "", type: "TvChannel"),
                nowTitle: nil,
                nowStart: nil,
                nowEnd: nil,
                nextTitle: nil,
                nextStart: nil,
                previous: nil,
                next: nil
            )
        }
        let pair = store.nowAndNext(for: channelId, at: now)
        let neighbors = store.peekNeighbors(from: channelId)
        let number = Self.numberLabel(channelId: channelId, preferred: itemChannelNumber)
        var logo = channel.asItem(now: pair.now)
        logo.channelNumber = number
        let previous: ZapNeighborSnapshot?
        if let previousChannel = neighbors.previous {
            previous = Self.neighbor(previousChannel, at: now)
        } else {
            previous = nil
        }
        let nextNeighbor: ZapNeighborSnapshot?
        if let nextChannel = neighbors.next {
            nextNeighbor = Self.neighbor(nextChannel, at: now)
        } else {
            nextNeighbor = nil
        }
        return ZapBannerSnapshot(
            number: number,
            name: channel.name,
            badges: Self.badges(
                for: channelId,
                channelName: channel.name,
                liveWidth: liveWidth,
                liveHeight: liveHeight,
                liveCodec: liveCodec
            ),
            logo: logo,
            nowTitle: pair.now?.title,
            nowStart: pair.now?.start,
            nowEnd: pair.now?.end,
            nextTitle: pair.next?.title,
            nextStart: pair.next?.start,
            previous: previous,
            next: nextNeighbor
        )
    }

    @MainActor
    private static func neighbor(_ channel: IPTVChannel, at date: Date) -> ZapNeighborSnapshot {
        let nowTitle = IPTVStore.shared.nowAndNext(for: channel.id, at: date).now?.title
        let number = numberLabel(channelId: channel.id, preferred: nil)
        var logo = channel.asItem()
        logo.channelNumber = number
        return ZapNeighborSnapshot(
            number: number,
            name: channel.name,
            logo: logo,
            program: nowTitle
        )
    }

    /// `channelNumber` de l’`Item` s’il est renseigné, sinon la position catalogue. Jamais un numéro inventé.
    @MainActor
    private static func numberLabel(channelId: String, preferred: String?) -> String? {
        if let preferred {
            let trimmed = preferred.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return IPTVStore.shared.catalogChannelNumber(for: channelId).map(String.init)
    }

    /// Flux (4K / 1080p / codec) puis pastille fournisseur si connue.
    @MainActor
    private static func badges(
        for channelId: String,
        channelName: String,
        liveWidth: Int,
        liveHeight: Int,
        liveCodec: String?
    ) -> [String] {
        var list = IPTVStreamLabels.badges(
            channelName: channelName,
            width: liveWidth,
            height: liveHeight,
            codecName: liveCodec
        )
        if let badge = IPTVStore.shared.providerBadge(for: channelId)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !badge.isEmpty {
            list.append(badge)
        }
        return list
    }
}

struct ZapNeighborSnapshot {
    var number: String?
    var name: String
    var logo: Item
    var program: String?
}

/// Bandeau de zapping IPTV. N’observe pas `IPTVStore` (catalogue) — seulement la phase et le signal EPG.
struct ZapBanner: View {
    let channelId: String
    var itemChannelNumber: String? = nil
    /// Dimensions / codec du flux en cours (0 tant que le moteur n’a pas reporté).
    var liveWidth: Int = 0
    var liveHeight: Int = 0
    var liveCodec: String? = nil

    @Bindable private var phases = ZapPhaseModel.shared
    @Bindable private var epg = IPTVEPGSignal.shared
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let _ = epg.revision
        // Pendant un zap, les dims moteur peuvent encore être celles de la chaîne précédente.
        let liveReady = phases.phase == .idle && !IPTVStore.shared.isChangingChannel
        TimelineView(.periodic(from: .now, by: 15)) { timeline in
            ZapBannerLayout(
                content: ZapBannerSnapshot.live(
                    channelId: channelId,
                    itemChannelNumber: itemChannelNumber,
                    now: timeline.date,
                    liveWidth: liveReady ? liveWidth : 0,
                    liveHeight: liveReady ? liveHeight : 0,
                    liveCodec: liveReady ? liveCodec : nil
                ),
                phase: phases.phase,
                now: timeline.date
            )
        }
        .task(id: channelId) {
            let neighbors = IPTVStore.shared.peekNeighbors(from: channelId)
            let ids = [neighbors.previous?.id, neighbors.next?.id].compactMap { $0 }
            await ImageMemoryCache.prefetch(
                IPTVStore.shared.logoURLs(for: ids),
                maxPixelSize: ImageMemoryCache.maxPixelSize(
                    for: ZapBannerMetrics.neighborLogo,
                    scale: displayScale
                )
            )
        }
    }
}

/// Métriques bandeau — tailles CSS via `Theme.px` (rendu inchangé : anciens points ÷ scale).
enum ZapBannerMetrics {
    static let marginH = Theme.px(64 / Theme.scale)
    static let marginBottom = Theme.px(56 / Theme.scale)
    static let bannerRadius = Theme.px(32 / Theme.scale)
    static let padV = Theme.px(36 / Theme.scale)
    static let padH = Theme.px(48 / Theme.scale)
    static let columnGap = Theme.px(44 / Theme.scale)
    static let numberWidth = Theme.px(150 / Theme.scale)
    static let logo = CGSize(width: Theme.px(208 / Theme.scale), height: Theme.px(117 / Theme.scale))
    static let logoRadius = Theme.px(20 / Theme.scale)
    static let neighborWidth = Theme.px(560 / Theme.scale)
    static let neighborLogo = CGSize(width: Theme.px(76 / Theme.scale), height: Theme.px(44 / Theme.scale))
    static let neighborBottom = Theme.px(400 / Theme.scale)
    static let neighborRadius = Theme.px(20 / Theme.scale)
    static let trackHeight = Theme.px(10 / Theme.scale)
    static let remainingWidth = Theme.px(210 / Theme.scale)

    /// Anciennes tailles en points → CSS pour `Theme.font` (× 1,5 = même rendu).
    static func css(_ pointSize: CGFloat) -> CGFloat { pointSize / Theme.scale }
}
