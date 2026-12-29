import EnglobeDCore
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
        VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
            Text(L("Up next"))
                .font(EnglobedDesign.font(.headline, .bold))
                .foregroundStyle(EnglobedDesign.primaryText)
            ScrollView(.horizontal) {
                LazyHStack(spacing: EnglobedDesign.columnSpacing) {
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
                .padding(.horizontal, EnglobedDesign.space24)
                .padding(.vertical, EnglobedDesign.space40)
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollClipDisabled()
            .youTubePlayerQueueMenu(playNext: playNext, addToQueue: addToQueue)
            if counting {
                PlayerCapsuleButton(label: L("Cancel"), action: cancel)
                    .focused(focus, equals: .cancelAutoplay)
            }
        }
        .padding(EnglobedDesign.space24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EnglobedDesign.opaqueSurface, in: .rect(cornerRadius: EnglobedDesign.panelRadius))
        .overlay {
            RoundedRectangle(cornerRadius: EnglobedDesign.panelRadius)
                .stroke(EnglobedDesign.border, lineWidth: 1)
        }
    }
}

private struct YouTubePlayerUpNextCard: View {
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
        MediaCard(
            title: item.displayTitle,
            subtitle: channelText ?? "",
            footnote: countdownText,
            systemImage: "play.rectangle",
            artworkURL: ArtURL.still(item, height: 512),
            shape: .video169,
            width: EnglobedDesign.gridWidth5,
            badgeText: durationText,
            accessibilityLabelText: L("Play %@", item.displayTitle),
            action: open
        )
        .focused(focus, equals: .nextItem(item.id))
    }

    private func open() {
        guard !menuPresented else { return }
        play(item)
    }
}
