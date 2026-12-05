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
        return String(format: "%d h %02d", parts.hour ?? 0, parts.minute ?? 0)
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
private struct ZapBannerSnapshot {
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

private struct ZapNeighborSnapshot {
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

    @ObservedObject private var phases = ZapPhaseModel.shared
    @ObservedObject private var epg = IPTVEPGSignal.shared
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
private enum ZapBannerMetrics {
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

private struct ZapBannerLayout: View {
    let content: ZapBannerSnapshot
    let phase: ZapPhase
    let now: Date

    var body: some View {
        let statusKey = ZapPhaseLabel.text(for: phase)
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [.black.opacity(0), .black.opacity(0.55), .black.opacity(0.82)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 640)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 18) {
                if let statusKey {
                    ZapStatusPill(title: L(statusKey))
                        .accessibilityHidden(true)
                }
                bannerCard(status: statusKey.map { L($0) })
            }
            .padding(.horizontal, ZapBannerMetrics.marginH)
            .padding(.bottom, ZapBannerMetrics.marginBottom)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)

            if content.previous != nil || content.next != nil {
                VStack(spacing: 12) {
                    if let previous = content.previous {
                        ZapNeighborCard(neighbor: previous, upcoming: false)
                    }
                    if let next = content.next {
                        ZapNeighborCard(neighbor: next, upcoming: true)
                    }
                }
                .padding(.trailing, ZapBannerMetrics.marginH)
                .padding(.bottom, ZapBannerMetrics.neighborBottom)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .focusable(false)
    }

    private func bannerCard(status: String?) -> some View {
        HStack(alignment: .center, spacing: ZapBannerMetrics.columnGap) {
            numberColumn
            logoTile(content.logo, size: ZapBannerMetrics.logo, radius: ZapBannerMetrics.logoRadius)
            textColumn
        }
        .padding(.horizontal, ZapBannerMetrics.padH)
        .padding(.vertical, ZapBannerMetrics.padV)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: ZapBannerMetrics.bannerRadius, style: .continuous)
                .fill(Theme.background.opacity(0.88))
        )
        .overlay(
            RoundedRectangle(cornerRadius: ZapBannerMetrics.bannerRadius, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText(status: status))
    }

    private var numberColumn: some View {
        VStack(spacing: 0) {
            Text(L("CH"))
                .font(Theme.font(ZapBannerMetrics.css(24), .bold))
                .tracking(2.4)
                .foregroundStyle(Theme.brand500)
            Text(content.number ?? "")
                .font(Theme.font(ZapBannerMetrics.css(112), .extrabold))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.35)
                .lineLimit(1)
                .monospacedDigit()
        }
        .frame(width: ZapBannerMetrics.numberWidth)
    }

    private var textColumn: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Text(content.name)
                    .font(Theme.font(ZapBannerMetrics.css(30), .semibold))
                    .foregroundStyle(Theme.gray200)
                    .lineLimit(1)
                ForEach(content.badges, id: \.self) { badge in
                    Text(badge)
                        .font(Theme.font(ZapBannerMetrics.css(24), .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                }
            }
            if content.hasGuide, let title = content.nowTitle {
                Text(title)
                    .font(Theme.font(ZapBannerMetrics.css(56), .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                if let start = content.nowStart, let end = content.nowEnd {
                    progressLine(start: start, end: end)
                }
                if let nextTitle = content.nextTitle, !nextTitle.isEmpty {
                    nextLine(title: nextTitle, start: content.nextStart)
                }
            } else {
                Text(L("Guide indisponible"))
                    .font(Theme.font(ZapBannerMetrics.css(56)))
                    .italic()
                    .foregroundStyle(Theme.gray300)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func progressLine(start: Date, end: Date) -> some View {
        let fraction = ZapBannerFormat.fraction(start: start, end: end, now: now)
        let remaining = ZapBannerFormat.remainingMinutes(end: end, now: now)
        return HStack(spacing: 14) {
            Text(ZapBannerFormat.clock(start))
                .font(Theme.font(ZapBannerMetrics.css(26)))
                .foregroundStyle(Theme.gray300)
                .monospacedDigit()
            ZapTrack(fraction: fraction)
            Text(ZapBannerFormat.clock(end))
                .font(Theme.font(ZapBannerMetrics.css(26)))
                .foregroundStyle(Theme.gray300)
                .monospacedDigit()
            Text(L("Reste %ld min", remaining))
                .font(Theme.font(ZapBannerMetrics.css(26), .bold))
                .foregroundStyle(.white)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: ZapBannerMetrics.remainingWidth, alignment: .trailing)
        }
    }

    private func nextLine(title: String, start: Date?) -> some View {
        HStack(spacing: 14) {
            Text(L("À SUIVRE"))
                .font(Theme.font(ZapBannerMetrics.css(24), .bold))
                .tracking(2.4)
                .foregroundStyle(Theme.brand500)
            Text(nextDetail(title: title, start: start))
                .font(Theme.font(ZapBannerMetrics.css(30)))
                .foregroundStyle(Theme.gray200)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    private func nextDetail(title: String, start: Date?) -> String {
        guard let start else { return title }
        return "\(ZapBannerFormat.clock(start)) · \(title)"
    }

    private func accessibilityText(status: String?) -> String {
        let remaining: Int?
        if let end = content.nowEnd, content.hasGuide {
            remaining = ZapBannerFormat.remainingMinutes(end: end, now: now)
        } else {
            remaining = nil
        }
        let spoken: String?
        if content.hasGuide, let start = content.nextStart, content.nextTitle != nil {
            spoken = ZapBannerFormat.spokenClock(start)
        } else {
            spoken = nil
        }
        let nowTitle = content.hasGuide ? content.nowTitle : L("Guide indisponible")
        return ZapBannerFormat.accessibilityLabel(
            number: content.number,
            name: content.name,
            nowTitle: nowTitle,
            remainingMinutes: remaining,
            nextTitle: content.hasGuide ? content.nextTitle : nil,
            nextSpokenTime: spoken,
            status: status
        )
    }

    private func logoTile(_ item: Item, size: CGSize, radius: CGFloat) -> some View {
        ChannelLogo(channel: item, targetSize: size)
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Color.white.opacity(0.14), lineWidth: 1)
            )
    }
}

private struct ZapTrack: View {
    var fraction: Double

    var body: some View {
        Capsule()
            .fill(Color.white.opacity(0.16))
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(Theme.brand500)
                    .scaleEffect(x: CGFloat(min(max(fraction, 0), 1)), anchor: .leading)
            }
            .clipShape(Capsule())
            .frame(maxWidth: .infinity)
            .frame(height: ZapBannerMetrics.trackHeight)
    }
}

private struct ZapStatusPill: View {
    let title: String

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Theme.brand500)
                .frame(width: 14, height: 14)
            Text(title)
                .font(Theme.font(ZapBannerMetrics.css(28), .semibold))
                .foregroundStyle(Theme.brand500)
                .lineLimit(1)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .background(Capsule().fill(Theme.brand500.opacity(0.18)))
        .overlay(Capsule().stroke(Theme.brand500, lineWidth: 2))
    }
}

private struct ZapNeighborCard: View {
    let neighbor: ZapNeighborSnapshot
    /// `false` = chaîne précédente (chevron haut).
    let upcoming: Bool

    var body: some View {
        HStack(spacing: 16) {
            Text(upcoming ? "▼" : "▲")
                .font(Theme.font(ZapBannerMetrics.css(28), .semibold))
                .foregroundStyle(Theme.gray300)
                .frame(width: 32)
            if let number = neighbor.number {
                Text(number)
                    .font(Theme.font(ZapBannerMetrics.css(30), .bold))
                    .foregroundStyle(Theme.gray300)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: 72, alignment: .leading)
            }
            ChannelLogo(channel: neighbor.logo, targetSize: ZapBannerMetrics.neighborLogo)
                .frame(width: ZapBannerMetrics.neighborLogo.width, height: ZapBannerMetrics.neighborLogo.height)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(neighbor.name)
                    .font(Theme.font(ZapBannerMetrics.css(26), .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let program = neighbor.program, !program.isEmpty {
                    Text(program)
                        .font(Theme.font(ZapBannerMetrics.css(24)))
                        .foregroundStyle(Theme.gray300)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(width: ZapBannerMetrics.neighborWidth, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: ZapBannerMetrics.neighborRadius, style: .continuous)
                .fill(Theme.background.opacity(0.88))
        )
    }
}

struct LivePlaybackSnapshot: Equatable {
    var number: String?
    var name: String
    var logo: Item
    var nowTitle: String?
    var nowStart: Date?
    var nowEnd: Date?
    var nextTitle: String?
    var nextStart: Date?

    var hasGuide: Bool {
        guard let nowTitle, !nowTitle.isEmpty, nowStart != nil, nowEnd != nil else { return false }
        return true
    }

    @MainActor
    static func live(channelId: String, itemChannelNumber: String?, now: Date) -> LivePlaybackSnapshot {
        let store = IPTVStore.shared
        let channel = store.channel(id: channelId)
        let pair = store.nowAndNext(for: channelId, at: now)
        let preferred = itemChannelNumber?.trimmingCharacters(in: .whitespacesAndNewlines)
        let number = (preferred?.isEmpty == false ? preferred : nil)
            ?? store.catalogChannelNumber(for: channelId).map(String.init)
        let name = channel?.name ?? ""
        var logo = channel?.asItem(now: pair.now) ?? Item(id: channelId, name: name, type: "TvChannel")
        logo.channelNumber = number
        return LivePlaybackSnapshot(
            number: number,
            name: name,
            logo: logo,
            nowTitle: pair.now?.title,
            nowStart: pair.now?.start,
            nowEnd: pair.now?.end,
            nextTitle: pair.next?.title,
            nextStart: pair.next?.start
        )
    }
}

/// Barre inférieure du direct IPTV. Pas d’observation du catalogue : signal EPG + `nowAndNext` O(1).
struct LivePlaybackBar: View {
    let channelId: String
    var itemChannelNumber: String? = nil
    var previewSnapshot: LivePlaybackSnapshot? = nil

    @ObservedObject private var epg = IPTVEPGSignal.shared

    var body: some View {
        let _ = epg.revision
        if let previewSnapshot {
            LivePlaybackBarLayout(snapshot: previewSnapshot, now: Date())
        } else {
            TimelineView(.periodic(from: .now, by: 15)) { timeline in
                LivePlaybackBarLayout(
                    snapshot: LivePlaybackSnapshot.live(
                        channelId: channelId,
                        itemChannelNumber: itemChannelNumber,
                        now: timeline.date
                    ),
                    now: timeline.date
                )
            }
        }
    }
}

private struct LivePlaybackBarLayout: View {
    let snapshot: LivePlaybackSnapshot
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(6)) {
            HStack(spacing: Theme.px(12)) {
                HStack(spacing: Theme.px(6)) {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                    Text(L("EN DIRECT"))
                }
                .font(Theme.font(Theme.sm, .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, Theme.px(10))
                .padding(.vertical, Theme.px(4))
                .background(Capsule().fill(Color.red.opacity(0.9)))
                .accessibilityLabel(Text(L("EN DIRECT")))
                ChannelLogo(channel: snapshot.logo, targetSize: CGSize(width: 56, height: 32))
                if let number = snapshot.number, !number.isEmpty {
                    Text(number)
                        .font(Theme.font(Theme.sm, .semibold))
                        .lineLimit(1)
                }
                Text(snapshot.name)
                    .font(Theme.font(Theme.sm, .medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            if snapshot.hasGuide, let title = snapshot.nowTitle, let start = snapshot.nowStart, let end = snapshot.nowEnd {
                Text(title)
                    .font(Theme.font(Theme.xl, .semibold))
                    .lineLimit(1)
                let fraction = ZapBannerFormat.fraction(start: start, end: end, now: now)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.25))
                    Capsule().fill(Theme.brand500)
                        .scaleEffect(x: CGFloat(min(max(fraction, 0), 1)), y: 1, anchor: .leading)
                }
                .frame(height: 6)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(Text(L("Reste %ld min", ZapBannerFormat.remainingMinutes(end: end, now: now))))
                Text(L("Reste %ld min", ZapBannerFormat.remainingMinutes(end: end, now: now)))
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Theme.gray300)
                if let nextTitle = snapshot.nextTitle, !nextTitle.isEmpty, let nextStart = snapshot.nextStart {
                    Text(L("À SUIVRE %@ · %@", ZapBannerFormat.clock(nextStart), nextTitle))
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray300)
                        .lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
private enum ZapBannerPreviewData {
    static let now = Date(timeIntervalSince1970: 1_700_000_000)

    static func item(_ number: String, _ name: String) -> Item {
        var item = Item(id: "preview-\(number)", name: name, type: "TvChannel")
        item.channelNumber = number
        return item
    }

    static var normal: ZapBannerSnapshot {
        let start = now.addingTimeInterval(-43 * 60)
        let end = now.addingTimeInterval(17 * 60)
        return ZapBannerSnapshot(
            number: "12",
            name: "Info Plus",
            badges: [],
            logo: item("12", "Info Plus"),
            nowTitle: "Le journal de 20 heures",
            nowStart: start,
            nowEnd: end,
            nextTitle: "Météo et sport",
            nextStart: end,
            previous: ZapNeighborSnapshot(
                number: "11",
                name: "France 3",
                logo: item("11", "France 3"),
                program: "Documentaire"
            ),
            next: ZapNeighborSnapshot(
                number: "13",
                name: "Arte",
                logo: item("13", "Arte"),
                program: "Cinéma"
            )
        )
    }

    static var withoutGuide: ZapBannerSnapshot {
        var sample = normal
        sample.nowTitle = nil
        sample.nowStart = nil
        sample.nowEnd = nil
        sample.nextTitle = nil
        sample.nextStart = nil
        return sample
    }

    static var neighborsWithoutGuide: ZapBannerSnapshot {
        var sample = normal
        if var previous = sample.previous {
            previous.program = nil
            sample.previous = previous
        }
        if var next = sample.next {
            next.program = nil
            sample.next = next
        }
        return sample
    }
}

#Preview("Bandeau") {
    ZapBannerLayout(content: ZapBannerPreviewData.normal, phase: .idle, now: ZapBannerPreviewData.now)
        .background(Color.black)
}

#Preview("Sans EPG") {
    ZapBannerLayout(content: ZapBannerPreviewData.withoutGuide, phase: .idle, now: ZapBannerPreviewData.now)
        .background(Color.black)
}

#Preview("Libération") {
    ZapBannerLayout(
        content: ZapBannerPreviewData.normal,
        phase: .releasing(secondsLeft: 2),
        now: ZapBannerPreviewData.now
    )
    .background(Color.black)
}

#Preview("Mémoire tampon") {
    ZapBannerLayout(content: ZapBannerPreviewData.normal, phase: .buffering, now: ZapBannerPreviewData.now)
        .background(Color.black)
}

#Preview("Voisines sans EPG") {
    ZapBannerLayout(
        content: ZapBannerPreviewData.neighborsWithoutGuide,
        phase: .idle,
        now: ZapBannerPreviewData.now
    )
    .background(Color.black)
}

#Preview("Barre live avec EPG") {
    LivePlaybackBar(
        channelId: "preview",
        previewSnapshot: LivePlaybackSnapshot(
            number: "12",
            name: "Info Plus",
            logo: ZapBannerPreviewData.item("12", "Info Plus"),
            nowTitle: "Le journal de 20 heures",
            nowStart: ZapBannerPreviewData.now.addingTimeInterval(-20 * 60),
            nowEnd: ZapBannerPreviewData.now.addingTimeInterval(25 * 60),
            nextTitle: "Météo",
            nextStart: ZapBannerPreviewData.now.addingTimeInterval(25 * 60)
        )
    )
    .padding()
    .background(Color.black)
}

#Preview("Barre live sans EPG") {
    LivePlaybackBar(
        channelId: "preview",
        previewSnapshot: LivePlaybackSnapshot(
            number: "4",
            name: "TF1",
            logo: ZapBannerPreviewData.item("4", "TF1"),
            nowTitle: nil,
            nowStart: nil,
            nowEnd: nil,
            nextTitle: nil,
            nextStart: nil
        )
    )
    .padding()
    .background(Color.black)
}
#endif
