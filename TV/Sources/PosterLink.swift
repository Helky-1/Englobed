import EnglobeDCore
import StremioKit
import SwiftUI

/// A title's poster, 168 × 252, with its name and year under it, as the web app's TV rows show;
/// with `wide`, a still instead.
struct PosterLink: View {
    @Environment(\.cardFocusedAction) private var cardFocused
    @Environment(\.cardChrome) private var chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.performanceProfile) private var performance
    @FocusState private var focused: Bool
    let item: Item
    var wide: Bool = false
    /// Opens into a card preview when focus rests on it (Settings > Interface > Card previews).
    var previews = false
    @State private var opened = false

    /// A poster's width at the web app's Poster size: small, medium or large.
    static func width(_ size: String) -> CGFloat {
        Theme.px(size == "small" ? 136 : size == "large" ? 200 : 168)
    }

    private var stillWide: Bool { wide || item.isEpisode }
    private var posterSize: CGSize {
        let width = Self.width(chrome.posterSize)
        return stillWide ? WideCard.size : CGSize(width: width, height: width * 1.5)
    }
    /// Preview 16:9 — même hauteur que le poster, largeur élargie pour pousser le rail.
    private var previewSize: CGSize {
        CGSize(width: posterSize.height * 16 / 9, height: posterSize.height)
    }
    private var layoutSize: CGSize {
        opened ? previewSize : posterSize
    }

    /// Movies, shows and episodes preview; a collection's card already shows all it has.
    /// Désactivé en thermal `.serious` / `.critical` (pas de trailer auto).
    private var previewable: Bool {
        previews
            && chrome.cardPreviews
            && performance.cardPreviews
            && (item.type == "Movie" || item.isSeries || item.isEpisode)
    }

    private var imageURL: URL? {
        stillWide
            ? ArtURL.still(item, height: Int(posterSize.height * 2))
            : ArtURL.poster(item, height: Int(posterSize.height * 2))
    }

    /// Série commencée mais pas entièrement vue (vs checkmark = terminée).
    private var seriesInProgress: Bool {
        guard item.isSeries, item.userData?.played != true else { return false }
        if let left = item.userData?.unplayedItemCount, left > 0 { return true }
        if let pct = item.userData?.playedPercentage, pct > 0 { return true }
        return item.userData?.lastPlayedDate != nil
    }

    private var previewAnimation: Animation {
        Motion.cardPreview(reduceMotion: reduceMotion)
    }

    /// Insertion douce (scale léger) ; fermeture en fondu seul — pas de bounce.
    private var previewTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .asymmetric(
                insertion: .opacity.combined(with: .scale(scale: 0.97, anchor: .leading)),
                removal: .opacity
              )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            NavigationLink(value: Route.item(item)) {
                ZStack(alignment: .topLeading) {
                    ZStack(alignment: .topTrailing) {
                        RemoteImage(url: imageURL, targetSize: posterSize)
                            .frame(width: posterSize.width, height: posterSize.height)
                        PosterCardBadges(item: item, seriesInProgress: seriesInProgress)
                            .allowsHitTesting(false)
                    }
                    .overlay(alignment: .bottom) {
                        if let progress = item.userData?.playedPercentage, progress > 0, item.userData?.played != true {
                            PlaybackProgressBar(progress: progress)
                        }
                    }
                    .frame(width: posterSize.width, height: posterSize.height)
                    .opacity(opened ? 0 : 1)

                    if opened {
                        CardPreview(item: item, size: previewSize)
                            .frame(width: previewSize.width, height: previewSize.height)
                            .transition(previewTransition)
                    }
                }
                .frame(width: layoutSize.width, height: layoutSize.height, alignment: .leading)
                .clipShape(.rect(cornerRadius: Theme.px(8)))
            }
            .buttonStyle(CardStyle())
            .focused($focused)
            .onChange(of: focused) { _, on in
                if on { cardFocused(item) }
                if !on {
                    withAnimation(previewAnimation) { opened = false }
                }
            }
            // Focus resting on it opens it out, as the web app's TV layout does.
            .task(id: focused) {
                guard focused, previewable else { return }
                try? await Task.sleep(for: CardPreviewTiming.rest)
                guard !Task.isCancelled, focused, PerformanceRuntime.profile.cardPreviews else { return }
                withAnimation(previewAnimation) { opened = true }
            }
            .itemMenu(item)
            // What the web app's Poster text asks for: the title, the year, both or neither.
            VStack(alignment: .leading, spacing: Theme.px(2)) {
                if posterLines.contains("title") {
                    Text(item.isEpisode ? (item.seriesName ?? item.displayTitle) : (item.name ?? ""))
                        .font(Theme.font(Theme.sm, .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                let second = item.isEpisode ? item.displayTitle : item.productionYear.map(String.init)
                if posterLines.contains("year"), let second {
                    Text(second)
                        .font(Theme.font(Theme.xs))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
            .padding(.horizontal, Theme.px(2))
            .frame(width: layoutSize.width, alignment: .leading)
            .opacity(opened ? 0.55 : 1)
            .animation(previewAnimation, value: opened)
        }
        // Au-dessus des voisines pendant l’élargissement + focusLift.
        .zIndex(opened ? 1 : 0)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(posterAccessibilityLabel))
    }

    private var posterLines: Set<String> {
        stillWide ? ["title", "year"] : chrome.posterLines
    }

    private var posterAccessibilityLabel: String {
        var parts: [String] = []
        if posterLines.contains("title") {
            parts.append(item.isEpisode ? (item.seriesName ?? item.displayTitle) : (item.name ?? ""))
        }
        if posterLines.contains("year") {
            if item.isEpisode {
                parts.append(item.displayTitle)
            } else if let year = item.productionYear {
                parts.append(String(year))
            }
        }
        if let progress = item.userData?.playedPercentage, progress > 0, item.userData?.played != true {
            parts.append("\(Int(progress.rounded())) %")
        }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// Badges vu / en cours sur une carte poster.
private struct PosterCardBadges: View {
    let item: Item
    let seriesInProgress: Bool

    var body: some View {
        if item.userData?.played == true {
            Image(systemName: "checkmark.circle.fill")
                .font(Theme.symbol(18))
                .foregroundStyle(.white, Theme.brand500)
                .padding(Theme.px(8))
        } else if item.isSeries, seriesInProgress {
            if let left = item.userData?.unplayedItemCount, left > 0 {
                Text(left, format: .number.precision(.fractionLength(0)))
                    .font(Theme.font(Theme.xs, .semibold))
                    .padding(.horizontal, Theme.px(8))
                    .padding(.vertical, Theme.px(2))
                    .background(Theme.brand500, in: Capsule())
                    .padding(Theme.px(8))
            } else {
                Image(systemName: "play.circle.fill")
                    .font(Theme.symbol(18))
                    .foregroundStyle(.white, Theme.brand500)
                    .padding(Theme.px(8))
            }
        }
    }
}

