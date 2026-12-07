import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TVServices
// MARK: - Home rows stack

struct HomeRowsStack: View {
    let merging: Bool
    let resume: [Item]
    let nextUp: [Item]
    let channels: [Item]
    let airing: [String: Item]
    let upcoming: [Item]
    let libraries: [HomeRow]
    let placeholders: [HomeCatalogPlaceholder]
    let play: (Item) -> Void
    let playChannel: (Item) -> Void
    let openShow: (Item) -> Void
    let openLive: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var libraryByID: [String: HomeRow] {
        Dictionary(libraries.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
    }

    /// Tant que les squelettes sont affichés, chaque catalogue garde sa place.
    /// Slots `unavailable` : retirés seulement s’ils n’ont pas de rangée (focus : pas de reorder des ids déjà chargés).
    private var catalogEntries: [HomeCatalogSlot] {
        if placeholders.isEmpty {
            return libraries.map { HomeCatalogSlot(id: $0.id, row: $0, placeholder: nil) }
        }
        return placeholders.compactMap { slot in
            if let row = libraryByID[slot.id] {
                return HomeCatalogSlot(id: slot.id, row: row, placeholder: slot)
            }
            if slot.unavailable { return nil }
            return HomeCatalogSlot(id: slot.id, row: nil, placeholder: slot)
        }
    }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: Theme.px(40)) {
            let continuing = merging ? mergeRows(resume, nextUp) : resume
            // Pas de bouton « Activity » ici — le rail / Continuer à regarder suffit.
            if !continuing.isEmpty {
                WideRow(title: L("Continue watching"), items: continuing, seriesArtwork: true, rowId: "home.continue", play: play) { EmptyView() }
                    .id("home.continue")
            }
            if !merging && !nextUp.isEmpty {
                WideRow(title: L("Next up"), items: nextUp, seriesArtwork: true, rowId: "home.nextup", play: play) { EmptyView() }
                    .id("home.nextup")
            }
            if !channels.isEmpty {
                HomeNowOnChannelsRow(channels: channels, play: playChannel) {
                    Button(action: openLive) {
                        Label(L("All channels"), systemImage: "play.tv")
                    }
                    .buttonStyle(SoftPillStyle())
                }
                .id("home.channels.now")
                LiveRow(channels: channels, airing: airing, play: playChannel) {
                    Button(action: openLive) {
                        Label(L("All channels"), systemImage: "play.tv")
                    }
                    .buttonStyle(SoftPillStyle())
                }
                .id("home.channels.live")
            }
            if !upcoming.isEmpty {
                WideRow(title: L("Upcoming"), items: upcoming, upcoming: true, play: openShow) { EmptyView() }
                    .id("home.upcoming")
            }
            ForEach(catalogEntries) { entry in
                catalogSlot(entry)
            }
        }
        // Même marge haute que `PageTitle` (Découvrir). Le shell décale déjà la page
        // sous la barre (`topBarInset`) et à droite du rail (`railInset`).
        .padding(.top, Theme.px(40))
        .padding(.bottom, Theme.px(64))
        .focusSection()
    }

    @ViewBuilder
    private func catalogSlot(_ entry: HomeCatalogSlot) -> some View {
        let loaded = entry.row != nil
        Group {
            if let row = entry.row {
                ItemRow(row: row)
                    .equatable()
            } else if let placeholder = entry.placeholder {
                SkeletonRow(title: placeholder.title, wide: placeholder.wide)
            }
        }
        .transition(.opacity)
        .animation(reduceMotion ? nil : Motion.ease(Motion.fast), value: loaded)
    }
}

/// Une place de catalogue : rangée réelle, ou squelette qui occupe la même position.
struct HomeCatalogSlot: Identifiable {
    var id: String
    var row: HomeRow?
    var placeholder: HomeCatalogPlaceholder?
}

/// Rangée « En ce moment sur vos chaînes » — `nowAndNext` O(1), pas de fetch dans `body`.
struct HomeNowOnChannelsRow<Action: View>: View {
    let channels: [Item]
    let play: (Item) -> Void
    @ViewBuilder let action: () -> Action
    @ObservedObject private var epg = IPTVEPGSignal.shared

    var body: some View {
        let _ = epg.revision
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            HStack {
                Text(L("En ce moment sur vos chaînes")).font(Theme.font(Theme.xl, .semibold))
                Spacer()
                action()
            }
            .pagePadding()
            .focusSection()
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Theme.px(16)) {
                    ForEach(channels) { channel in
                        HomeNowChannelCard(channel: channel) { play(channel) }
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

struct HomeNowChannelCard: View {
    let channel: Item
    let action: () -> Void

    private static let size = CGSize(width: Theme.px(280), height: Theme.px(120))

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let pair = IPTVStore.shared.nowAndNext(for: channel.id, at: now)
            let remaining = pair.now.map { ZapProgress.remainingMinutes(end: $0.end, now: now) }
            Button(action: action) {
                HStack(spacing: Theme.px(12)) {
                    ChannelLogo(channel: channel, targetSize: CGSize(width: Theme.px(96), height: Theme.px(54)))
                        .frame(width: Theme.px(96), height: Theme.px(54))
                    VStack(alignment: .leading, spacing: Theme.px(6)) {
                        Text(channel.name ?? "")
                            .font(Theme.font(Theme.sm, .semibold))
                            .lineLimit(1)
                        Text(pair.now?.title ?? L("Live"))
                            .font(Theme.font(Theme.xs))
                            .foregroundStyle(Theme.gray300)
                            .lineLimit(1)
                        PlaybackProgressBar(
                            progress: airedShare(from: pair.now?.start, to: pair.now?.end, now: now) * 100,
                            height: Theme.px(3),
                            capsule: true
                        )
                    }
                    Spacer(minLength: 0)
                }
                .padding(Theme.px(12))
                .frame(width: Self.size.width, height: Self.size.height, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(12), style: .continuous)
                        .fill(Theme.gray900.opacity(0.7))
                )
            }
            .buttonStyle(CardStyle(radius: Theme.px(12)))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text([
                channel.channelNumber.map { L("Chaîne %@", $0) },
                channel.name,
                pair.now?.title,
                remaining.map { L("reste %ld minutes", $0) },
            ].compactMap { $0 }.joined(separator: ", ")))
        }
    }
}
