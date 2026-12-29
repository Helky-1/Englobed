import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TVServices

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

struct ChannelCard: View {
    let channel: Item
    let airing: Item?
    let action: () -> Void

    private var programme: (name: String, start: Date?, end: Date?)? {
        if let airing { return (airing.name ?? "", airing.starts, airing.ends) }
        if let current = channel.currentProgram { return (current.name ?? "", current.starts, current.ends) }
        return nil
    }

    private var providerBadge: String? {
        channel.isChannel ? IPTVStore.shared.providerBadge(for: channel.id) : nil
    }

    private var progress: Double? {
        guard let programme else { return nil }
        return airedShare(from: programme.start, to: programme.end, now: Date())
    }

    private var artworkURL: URL? {
        ArtURL.poster(channel, height: 180) ?? IPTVLogoURL.resolve(channel.tag("Primary"))
    }

    var body: some View {
        let progressValue = progress
        MediaCard(
            title: [channel.channelNumber, channel.name].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
            subtitle: programme?.name ?? L("Live"),
            systemImage: "play.tv",
            artworkURL: artworkURL,
            shape: .video169,
            width: EnglobedTheme.Design.gridWidth4,
            progress: progressValue,
            progressAccessibilityLabel: remainingLabel,
            badgeText: L("Direct"),
            topTrailingBadgeText: providerBadge,
            isLive: true,
            artworkContentMode: .fit,
            artworkPlaceholderColor: Color(
                hue: ChannelLogoTint.hue(forName: channel.name ?? ""),
                saturation: 0.42,
                brightness: 0.28
            ),
            artworkImagePadding: 6,
            accessibilityLabelText: channelCardAccessibilityLabel,
            action: action
        )
    }

    private var remainingLabel: String? {
        guard let end = programme?.end else { return nil }
        let remaining = ZapProgress.remainingMinutes(end: end, now: Date())
        return remaining > 0 ? L("reste %ld minutes", remaining) : nil
    }

    private var channelCardAccessibilityLabel: String {
        var parts: [String] = []
        if let number = channel.channelNumber { parts.append(L("Chaîne %@", number)) }
        if let name = channel.name, !name.isEmpty { parts.append(name) }
        if let programmeName = programme?.name, !programmeName.isEmpty { parts.append(programmeName) }
        if let remainingLabel { parts.append(remainingLabel) }
        return parts.joined(separator: ", ")
    }
}

struct IPTVProviderBadge: View {
    let title: String

    var body: some View {
        Text(title)
            .font(Theme.font(Theme.xs, .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, Theme.px(6))
            .padding(.vertical, Theme.px(3))
            .background(.black.opacity(0.55), in: Capsule())
    }
}
