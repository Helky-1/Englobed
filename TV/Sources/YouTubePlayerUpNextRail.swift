import SwiftUI

struct YouTubePlayerUpNextRail: View {
    let items: [Item]
    let counting: Bool
    let countdownLeft: Double
    let focus: FocusState<PlayerFocus?>.Binding
    let play: (Item) -> Void
    let playNext: (Item) -> Void
    let addToQueue: (Item) -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MediaTheme.compactSpacing) {
            Text(L("Up next"))
                .font(MediaTheme.font(.sectionTitle, .semibold))
                .foregroundStyle(MediaTheme.textPrimary)
            ScrollView(.horizontal) {
                LazyHStack(spacing: MediaTheme.contentSpacing) {
                    ForEach(items) { item in
                        YouTubePlayerUpNextCard(
                            item: item,
                            isFirst: items.first?.id == item.id,
                            counting: counting,
                            countdownLeft: countdownLeft,
                            focus: focus,
                            play: play
                        )
                        .focusedValue(\.youTubeItem, item)
                    }
                }
                .scrollTargetLayout()
                .padding(MediaTheme.focusReserve)
            }
            .scrollTargetBehavior(.viewAligned)
            .frame(height: 370)
            .youTubePlayerQueueMenu(playNext: playNext, addToQueue: addToQueue)
            if counting {
                Button(L("Cancel"), action: cancel)
                    .buttonStyle(SoftPillStyle())
                    .focused(focus, equals: .cancelAutoplay)
            }
        }
        .padding(MediaTheme.contentSpacing)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(white: 17 / 255).opacity(0.95), in: .rect(cornerRadius: MediaTheme.cardCornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: MediaTheme.cardCornerRadius)
                .stroke(MediaTheme.border, lineWidth: 1)
        }
    }
}

private struct YouTubePlayerUpNextCard: View {
    static let imageSize = CGSize(width: 320, height: 180)

    let item: Item
    let isFirst: Bool
    let counting: Bool
    let countdownLeft: Double
    let focus: FocusState<PlayerFocus?>.Binding
    let play: (Item) -> Void

    @Environment(\.youTubeItemMenuPresented) private var menuPresented

    private var channelText: String? {
        let value = item.channelName ?? item.overview
        guard let value, !value.isEmpty else { return nil }
        return value
    }

    private var durationText: String? {
        guard let ticks = item.runTimeTicks, ticks > 0 else { return nil }
        return PlayButtonInfoBuilder.clock(Double(ticks) / 10_000)
    }

    private var countdownText: String? {
        guard isFirst, counting else { return nil }
        return L("Playing in %@s", "\(max(1, Int(countdownLeft.rounded(.up))))")
    }

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: MediaTheme.compactSpacing) {
                ZStack(alignment: .bottomTrailing) {
                    RemoteImage(url: ArtURL.still(item, height: 360), targetSize: Self.imageSize)
                        .frame(width: Self.imageSize.width, height: Self.imageSize.height)
                    if let durationText {
                        Text(durationText)
                            .font(MediaTheme.font(.metadata, .medium))
                            .foregroundStyle(MediaTheme.textPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(.black.opacity(0.78), in: .rect(cornerRadius: MediaTheme.badgeCornerRadius))
                            .padding(MediaTheme.compactSpacing)
                    }
                }
                .frame(width: Self.imageSize.width, height: Self.imageSize.height)
                .clipShape(.rect(cornerRadius: MediaTheme.cardCornerRadius))
                Text(item.displayTitle)
                    .font(MediaTheme.font(.body, .medium))
                    .foregroundStyle(MediaTheme.textPrimary)
                    .lineLimit(2)
                    .frame(width: Self.imageSize.width, height: 68, alignment: .topLeading)
                Text(channelText ?? "")
                    .font(MediaTheme.font(.metadata))
                    .foregroundStyle(MediaTheme.textTertiary)
                    .lineLimit(1)
                    .frame(width: Self.imageSize.width, height: 30, alignment: .leading)
                if let countdownText {
                    Text(countdownText)
                        .font(MediaTheme.font(.metadata, .medium))
                        .foregroundStyle(MediaTheme.textPrimary)
                        .monospacedDigit()
                }
            }
        }
        .buttonStyle(MediaCardStyle())
        .frame(width: Self.imageSize.width)
        .focused(focus, equals: .nextItem(item.id))
        .accessibilityLabel(Text(L("Play %@", item.displayTitle)))
    }

    private func open() {
        guard !menuPresented else { return }
        play(item)
    }
}
