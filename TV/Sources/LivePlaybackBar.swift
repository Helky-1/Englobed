import EnglobeDCore
import IPTVKit
import SwiftUI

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

    @Bindable private var epg = IPTVEPGSignal.shared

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
                .background(Color.red.opacity(0.9), in: Capsule())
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
