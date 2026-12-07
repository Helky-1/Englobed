import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TVServices
// MARK: - Live channel rows

func untilLabel(_ date: Date) -> String {
    let calendar = Calendar.current
    let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()), to: calendar.startOfDay(for: date)).day ?? 0
    switch days {
    case ..<1: return L("today")
    case 1: return L("tomorrow")
    case ..<14: return L("in %ld days", days)
    default: return L("in %ld weeks", Int((Double(days) / 7).rounded()))
    }
}

/// Channels as wide cards: the logo over a dark tile, the channel's name and what's on, with how far
/// through it is. Selecting one plays it live.
struct LiveRow<Action: View>: View {
    let channels: [Item]
    let airing: [String: Item]
    let play: (Item) -> Void
    @ViewBuilder let action: () -> Action

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            HStack {
                Text(L("Live TV")).font(Theme.font(Theme.xl, .semibold))
                Spacer()
                action()
            }
            .pagePadding()
            .focusSection()
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                    ForEach(channels) { channel in
                        ChannelCard(channel: channel, airing: airing[channel.id]) { play(channel) }
                    }
                }
                .pagePadding()
                .padding(.vertical, Theme.px(8))
            }
            .edgeToEdge()
        }
        .focusSection()
    }
}

struct ChannelCard: View {
    let channel: Item
    let airing: Item?
    let action: () -> Void

    /// What's on: from the guide, else what the channel list sent along.
    private var programme: (name: String, start: Date?, end: Date?)? {
        if let airing { return (airing.name ?? "", airing.starts, airing.ends) }
        if let current = channel.currentProgram { return (current.name ?? "", current.starts, current.ends) }
        return nil
    }

    private var providerBadge: String? {
        channel.isChannel ? IPTVStore.shared.providerBadge(for: channel.id) : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Button(action: action) {
                ZStack(alignment: .bottom) {
                    ZStack(alignment: .topTrailing) {
                        Theme.gray900
                        ChannelLogo(channel: channel, targetSize: CGSize(width: Theme.px(160), height: Theme.px(90)))
                            .frame(width: Theme.px(160), height: Theme.px(90))
                        if let providerBadge {
                            IPTVProviderBadge(title: providerBadge)
                                .padding(Theme.px(6))
                        }
                    }
                    .frame(width: WideCard.size.width, height: WideCard.size.height)
                    if let programme {
                        PlaybackProgressBar(
                            progress: airedShare(from: programme.start, to: programme.end, now: Date()) * 100
                        )
                    }
                }
                .frame(width: WideCard.size.width, height: WideCard.size.height)
                .clipShape(RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous))
            }
            .buttonStyle(CardStyle())
            VStack(alignment: .leading, spacing: Theme.px(2)) {
                HStack(spacing: Theme.px(6)) {
                    if let number = channel.channelNumber {
                        Text(number).foregroundStyle(Theme.gray400).monospacedDigit()
                    }
                    Text(channel.name ?? "").lineLimit(1)
                }
                .font(Theme.font(Theme.sm, .semibold))
                Text(programme?.name ?? L("Live"))
                    .font(Theme.font(Theme.xs))
                    .foregroundStyle(Theme.gray400)
                    .lineLimit(1)
            }
            .padding(.horizontal, Theme.px(2))
            .frame(width: WideCard.size.width, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(channelCardAccessibilityLabel))
    }

    private var channelCardAccessibilityLabel: String {
        var parts: [String] = []
        if let number = channel.channelNumber { parts.append(L("Chaîne %@", number)) }
        if let name = channel.name, !name.isEmpty { parts.append(name) }
        if let programmeName = programme?.name, !programmeName.isEmpty { parts.append(programmeName) }
        if let end = programme?.end {
            let remaining = ZapProgress.remainingMinutes(end: end, now: Date())
            if remaining > 0 { parts.append(L("reste %ld minutes", remaining)) }
        }
        return parts.joined(separator: ", ")
    }
}

/// Pastille multi-source (nom provider) — visible seulement si ≥2 IPTV enabled.
struct IPTVProviderBadge: View {
    let title: String

    var body: some View {
        Text(title)
            .font(Theme.font(Theme.xs, .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, Theme.px(6))
            .padding(.vertical, Theme.px(3))
            .background(Capsule().fill(.black.opacity(0.55)))
    }
}
