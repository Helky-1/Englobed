import EnglobeDCore
import StremioKit
import SwiftUI

/// Rail d’épisodes isolé — `@FocusState` local (ne reconstruit pas toute la fiche Detail).
struct EpisodeRail: View {
    let episodes: [Item]
    @Binding var pendingFocus: String?
    let onPlay: (Item) -> Void
    @FocusState private var focusedEpisodeID: String?
    @State private var focusTask: Task<Void, Never>?

    /// Marge viewport gauche : place pour `focusLift` + anneau. Contrairement à `pagePadding`,
    /// elle ne défile pas — un `scrollTo(..., .leading)` ne colle plus la still au rail.
    private static var leadingFocusMargin: CGFloat {
        let scaleBleed = WideCard.size.width * (Motion.cardFocusScale - 1) / 2
        let ringBleed = Theme.ringOffset + Theme.ringWidth
        return max(pageInset, scaleBleed + ringBleed)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                    ForEach(episodes) { episode in
                        EpisodeCard(focusedID: $focusedEpisodeID, episode: episode) {
                            onPlay(episode)
                        }
                        .id(episode.id)
                    }
                }
                .padding(.vertical, Theme.px(8))
            }
            // Marges scroll stables (pas de padding contenu) : le focus scale reste hors du menu.
            .contentMargins(.leading, Self.leadingFocusMargin, for: .scrollContent)
            .contentMargins(.trailing, pageMargin, for: .scrollContent)
            .edgeToEdge()
            .focusSection()
            .onChange(of: pendingFocus) { _, id in
                guard let id else { return }
                proxy.scrollTo(id, anchor: .leading)
                focusTask?.cancel()
                focusTask = Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(80))
                    guard !Task.isCancelled else { return }
                    focusedEpisodeID = id
                    pendingFocus = nil
                }
            }
            .onDisappear {
                focusTask?.cancel()
                focusTask = nil
            }
            // Pas de scrollTo à chaque focus : collait l’épisode au bord gauche et faisait
            // déborder l’image (scale 1.06) sur le menu. tvOS ramène déjà la carte visible.
        }
    }
}
