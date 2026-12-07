import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TVServices
// MARK: - Wide rows / cards

struct TitleLogo: View {
    let item: Item
    let maxHeight: CGFloat
    let maxWidth: CGFloat
    let titleSize: CGFloat

    var body: some View {
        if let url = ArtURL.logo(item, width: Int(maxWidth * 2)) {
            CachedImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: .fit)
                        .frame(maxWidth: maxWidth, maxHeight: maxHeight, alignment: .leading)
                case .failure:
                    title
                case .empty:
                    Color.clear.frame(width: maxWidth, height: maxHeight)
                }
            }
        } else {
            title
        }
    }

    private var title: some View {
        Text(item.isEpisode ? (item.seriesName ?? item.displayTitle) : (item.name ?? ""))
            .font(Theme.font(titleSize, .bold))
            .lineLimit(2)
            .frame(maxWidth: Theme.px(640), alignment: .leading)
    }
}

/// `2025 • ★ 8.3 • Drama, Crime`, or an episode's code and name for the first part.
struct HeroMeta: View {
    let item: Item

    var body: some View {
        var chips: [MetaChip] = []
        if item.isEpisode {
            chips.append(.text(item.displayTitle))
        } else if let year = item.productionYear {
            chips.append(.text(String(year)))
        }
        if let score = item.communityRating, score > 0 {
            chips.append(.star(score))
        }
        if let genres = item.genres, !genres.isEmpty {
            chips.append(.text(genres.prefix(3).joined(separator: ", ")))
        }
        return MetaLine(chips: chips)
            .font(Theme.font(Theme.sm))
            .foregroundStyle(Theme.gray200)
    }
}

// MARK: - Rows

/// What's under way, as stills that play from the row: the web app's EpisodeRow.
/// `seriesArtwork` = cartes Logo & Artwork EngloB (Up Next / Continue Watching).
struct WideRow<Action: View>: View {
    let title: String
    let items: [Item]
    /// Cards with the day each airs, and how long until then.
    var upcoming = false
    /// Backdrop série + logo sur la carte (pas de légende sous la vignette).
    var seriesArtwork = false
    var rowId: String? = nil
    let play: (Item) -> Void
    @ViewBuilder let action: () -> Action
    @Namespace private var rowScope
    /// Lu une fois hors `body` (PrefKey `shell.railFocus`).
    @State private var restoredId: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            HStack {
                Text(title).font(Theme.font(Theme.xl, .semibold))
                Spacer()
                action()
            }
            .pagePadding()
            .focusSection()
            ScrollView(.horizontal) {
                let indexById: [String: Int] = {
                    var map = [String: Int](minimumCapacity: items.count)
                    for (index, item) in items.enumerated() { map[item.id] = index }
                    return map
                }()
                LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                    ForEach(items) { item in
                        WideCard(
                            item: item,
                            upcoming: upcoming,
                            seriesArtwork: seriesArtwork,
                            onFocused: {
                                guard let rowId else { return }
                                RailFocusMemory.note(rowId: rowId, itemId: item.id)
                            }
                        ) { play(item) }
                        .prefersDefaultFocus(item.id == restoredId, in: rowScope)
                        .onAppear {
                            PosterPrefetch.near(items: items, around: indexById[item.id] ?? 0, wide: true)
                        }
                    }
                }
                .pagePadding()
                .padding(.vertical, Theme.px(8))
            }
            .edgeToEdge()
            .focusScope(rowScope)
        }
        .focusSection()
        .onAppear { hydrateRailFocus() }
        .onChange(of: items.map(\.id)) { _, _ in hydrateRailFocus() }
    }

    private func hydrateRailFocus() {
        guard let rowId else {
            restoredId = items.first?.id
            return
        }
        let map = Preferences.stringDictionary(.shellRailFocus)
        let id = ShellStateRestore.railFocus(in: map, rowId: rowId)
        if let id, items.contains(where: { $0.id == id }) {
            restoredId = id
        } else {
            restoredId = items.first?.id
        }
    }
}

/// A 304 × 171 still with how far it got, its name and time left, and the episode or year under it.
/// Avec `seriesArtwork` : format EngloB Up Next (fond série, logo, chip SxxExx, barre de progression).
struct WideCard: View {
    @Environment(\.cardFocusedAction) private var cardFocused
    @Environment(\.cardChrome) private var chrome
    @FocusState private var focused: Bool
    let item: Item
    /// Not out yet: the air day over the still, and how long until it beside the name.
    var upcoming = false
    var seriesArtwork = false
    var onFocused: (() -> Void)? = nil
    let action: () -> Void

    private var airs: Date? { upcoming ? parseDate(item.premiereDate) : nil }
    /// Spoiler blur: an episode not started, until it has focus.
    private var hidden: Bool { chrome.blurSpoilers && item.unstarted && !focused && !seriesArtwork }

    static let size = CGSize(width: Theme.px(304), height: Theme.px(171))
    /// Un peu plus haut que 16:9 pour laisser la bande logo / chip (EngloB ~0.80 width scale).
    static let seriesSize = CGSize(width: Theme.px(280), height: Theme.px(196))

    private var cardSize: CGSize { seriesArtwork ? Self.seriesSize : Self.size }

    private var wideCardDetail: String {
        if item.isEpisode { return item.displayTitle }
        if let count = item.childCount, count > 0 { return L("%ld titles", count) }
        return item.productionYear.map(String.init) ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Button(action: action) {
                ZStack(alignment: .bottom) {
                    artwork
                        .frame(width: cardSize.width, height: cardSize.height)
                        .blur(radius: hidden ? Theme.px(12) : 0, opaque: true)
                        .animation(Motion.ease(Motion.base), value: hidden)
                        .overlay(alignment: .topLeading) {
                            if let airs {
                                Text(airs.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().locale(AppLanguage.locale)))
                                    .font(Theme.font(Theme.xs, .semibold))
                                    .padding(.horizontal, Theme.px(8))
                                    .padding(.vertical, Theme.px(3))
                                    .background(Capsule().fill(.black.opacity(0.75)))
                                    .padding(Theme.px(8))
                            }
                        }
                    if seriesArtwork {
                        seriesChrome
                    }
                    if let progress = item.userData?.playedPercentage, progress > 0, item.userData?.played != true {
                        PlaybackProgressBar(progress: progress)
                    }
                }
                .frame(width: cardSize.width, height: cardSize.height)
                .clipShape(RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous))
            }
            .buttonStyle(CardStyle())
            .focused($focused)
            .onChange(of: focused) { _, on in
                if on {
                    cardFocused(item)
                    onFocused?()
                }
            }
            .itemMenu(item)
            if !seriesArtwork {
                VStack(alignment: .leading, spacing: Theme.px(2)) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(item.isEpisode ? (item.seriesName ?? "") : (item.name ?? ""))
                            .font(Theme.font(Theme.sm, .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Spacer(minLength: Theme.px(8))
                        if let until = airs.map(untilLabel) ?? item.timeLeft {
                            Text(until).font(Theme.font(Theme.xs)).foregroundStyle(Theme.gray400)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                    }
                    Text(wideCardDetail)
                        .font(Theme.font(Theme.xs))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .blur(radius: hidden ? Theme.px(5) : 0)
                        .animation(Motion.ease(Motion.base), value: hidden)
                }
                .padding(.horizontal, Theme.px(2))
                .frame(width: cardSize.width, alignment: .leading)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(wideCardAccessibilityLabel))
    }

    private var wideCardAccessibilityLabel: String {
        var parts: [String] = []
        if item.isEpisode {
            if let series = item.seriesName, !series.isEmpty { parts.append(series) }
            parts.append(item.displayTitle)
        } else if let name = item.name, !name.isEmpty {
            parts.append(name)
        }
        if let until = airs.map(untilLabel) ?? item.timeLeft { parts.append(until) }
        if let progress = item.userData?.playedPercentage, progress > 0, item.userData?.played != true {
            parts.append("\(Int(progress.rounded())) %")
        }
        return parts.joined(separator: ", ")
    }

    private var artwork: some View {
        RemoteImage(
            url: seriesArtwork
                ? ArtURL.seriesArtwork(item, height: Int(cardSize.height * 2))
                : ArtURL.still(item, height: Int(cardSize.height * 2)),
            targetSize: cardSize
        )
    }

    /// Logo + chip épisode / temps restant, sur scrim bas (EngloB Continue Watching).
    private var seriesChrome: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.55),
                    .init(color: .black.opacity(0.55), location: 0.82),
                    .init(color: .black.opacity(0.78), location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(spacing: Theme.px(8)) {
                if let logo = ArtURL.logo(item, width: Int(cardSize.width * 1.4)) {
                    CachedImage(url: logo) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().aspectRatio(contentMode: .fit)
                                .frame(maxWidth: cardSize.width * 0.72, maxHeight: Theme.px(44))
                        default:
                            seriesTitleFallback
                        }
                    }
                } else {
                    seriesTitleFallback
                }
                HStack(spacing: Theme.px(8)) {
                    Image(systemName: "play.fill")
                        .font(Theme.symbol(11, weight: .semibold))
                    if let count = item.childCount, count > 1 {
                        Text(L("%ld titles", count)).font(Theme.font(Theme.xs, .semibold))
                    } else if let code = item.episodeCode {
                        Text(code).font(Theme.font(Theme.xs, .semibold))
                    } else if let year = item.productionYear {
                        Text(String(year)).font(Theme.font(Theme.xs, .semibold))
                    }
                    if let left = item.timeLeft {
                        Text("·").font(Theme.font(Theme.xs))
                        Text(left).font(Theme.font(Theme.xs, .medium))
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.white.opacity(0.92))
                .padding(.horizontal, Theme.px(10))
            }
            .padding(.horizontal, Theme.px(10))
            .padding(.bottom, Theme.px(14))
        }
        .allowsHitTesting(false)
    }

    private var seriesTitleFallback: some View {
        Text(item.isEpisode ? (item.seriesName ?? item.name ?? "") : (item.name ?? ""))
            .font(Theme.font(Theme.base, .bold))
            .foregroundStyle(.white)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .frame(maxWidth: cardSize.width * 0.85)
    }
}
