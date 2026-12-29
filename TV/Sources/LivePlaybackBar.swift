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
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            HStack(spacing: EnglobedTheme.Design.space16) {
                HStack(spacing: EnglobedTheme.Design.space8) {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(EnglobedTheme.Design.icon(30, .bold))
                    Text(L("EN DIRECT"))
                        .lineLimit(1)
                        .fixedSize()
                }
                .font(EnglobedTheme.Design.font(.caption1, .bold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
                .padding(.horizontal, EnglobedTheme.Design.space16)
                .padding(.vertical, EnglobedTheme.Design.space8)
                .background(EnglobedTheme.Design.live, in: Capsule())
                .accessibilityLabel(Text(L("EN DIRECT")))
                ChannelLogo(channel: snapshot.logo, targetSize: CGSize(width: 64, height: 36))
                if let number = snapshot.number, !number.isEmpty {
                    Text(number)
                        .font(EnglobedTheme.Design.font(.body, .semibold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                        .lineLimit(1)
                }
                Text(snapshot.name)
                    .font(EnglobedTheme.Design.font(.body, .medium))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            if snapshot.hasGuide, let title = snapshot.nowTitle, let start = snapshot.nowStart, let end = snapshot.nowEnd {
                Text(title)
                    .font(EnglobedTheme.Design.font(.headline, .bold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .lineLimit(1)
                let fraction = ZapBannerFormat.fraction(start: start, end: end, now: now)
                RefonteProgressBar(
                    progress: fraction,
                    height: 12,
                    trackColor: Color.white.opacity(0.30),
                    fillColor: EnglobedTheme.Design.primaryText
                )
                .frame(maxWidth: .infinity)
                .accessibilityHidden(false)
                .accessibilityLabel(Text(L("Reste %ld min", ZapBannerFormat.remainingMinutes(end: end, now: now))))
                Text(L("Reste %ld min", ZapBannerFormat.remainingMinutes(end: end, now: now)))
                    .font(EnglobedTheme.Design.font(.caption1))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
                if let nextTitle = snapshot.nextTitle, !nextTitle.isEmpty, let nextStart = snapshot.nextStart {
                    Text(L("À SUIVRE %@ · %@", ZapBannerFormat.clock(nextStart), nextTitle))
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.secondaryText)
                        .lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
