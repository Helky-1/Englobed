import EnglobeDCore
import StremioKit
import SwiftUI

struct EpisodeRail: View {
    let episodes: [Item]
    @Binding var pendingFocus: String?
    let onPlay: (Item) -> Void
    @FocusState private var focusedEpisodeID: String?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: EnglobedTheme.Design.columnSpacing) {
                    ForEach(episodes) { episode in
                        EpisodeCard(focusedID: $focusedEpisodeID, episode: episode) {
                            onPlay(episode)
                        }
                        .id(episode.id)
                    }
                }
                .padding(.vertical, EnglobedTheme.Design.space24)
            }
            .contentMargins(.trailing, EnglobedTheme.Design.focusReserve, for: .scrollContent)
            .scrollClipDisabled()
            .edgeToEdge()
            .focusSection()
            .onChange(of: pendingFocus) { _, id in
                guard let id else { return }
                proxy.scrollTo(id, anchor: .leading)
                focusedEpisodeID = id
                pendingFocus = nil
            }
        }
    }
}
