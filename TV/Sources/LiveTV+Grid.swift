import EnglobeDCore
import IPTVKit
import SwiftUI
// MARK: - Channel grid

struct LiveTVChannelGrid: View, Equatable {
    let phase: ContentPhase
    let channelIds: [String]
    let errorMessage: String?
    let indexById: [String: Int]
    let preferredChannelId: String?
    let prefetchBusy: Bool
    let onPlay: (String) -> Void
    let onTileAppear: (Int) -> Void
    let onRetry: () -> Void
    let onRetryGuide: () -> Void

    @FocusState private var focusedChannelId: String?

    /// Pas de `indexById` : dictionnaire O(n) à chaque invalidation Equatable parent.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.phase == rhs.phase
            && lhs.channelIds == rhs.channelIds
            && lhs.errorMessage == rhs.errorMessage
            && lhs.preferredChannelId == rhs.preferredChannelId
            && lhs.prefetchBusy == rhs.prefetchBusy
    }

    private var columns: [GridItem] {
        [
            GridItem(
                .adaptive(
                    minimum: EnglobedTheme.Design.gridWidth4,
                    maximum: EnglobedTheme.Design.gridWidth4
                ),
                spacing: EnglobedTheme.Design.columnSpacing
            )
        ]
    }

    var body: some View {
        EnglobedContentStateView(
            phase: phase,
            hasCachedContent: !channelIds.isEmpty,
            emptyMessage: L("No channels in this group."),
            errorMessage: errorMessage ?? L("Something went wrong."),
            offlineMessage: L("You're offline. Check the network and try again."),
            retryTitle: L("Try again"),
            onRetry: onRetry,
            skeleton: { loadingGrid },
            content: { contentGrid }
        )
    }

    private var loadingGrid: some View {
        ScrollView {
            LazyVGrid(
                columns: columns,
                alignment: .leading,
                spacing: EnglobedTheme.Design.rowSpacing
            ) {
                ForEach(0..<8, id: \.self) { _ in
                    ChannelGridSkeletonCell()
                }
            }
            .padding(.vertical, EnglobedTheme.Design.space40)
        }
        .scrollDisabled(true)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private var contentGrid: some View {
        ScrollView {
            LazyVGrid(
                columns: columns,
                alignment: .leading,
                spacing: EnglobedTheme.Design.rowSpacing
            ) {
                ForEach(channelIds, id: \.self) { id in
                    let snapshot = ChannelNowTileSnapshot.make(channelId: id)
                    ChannelNowTile(
                        snapshot: snapshot,
                        prefetchBusy: prefetchBusy,
                        onRetryGuide: onRetryGuide,
                        focus: $focusedChannelId
                    ) {
                        onPlay(id)
                    }
                    .onAppear {
                        guard let index = indexById[id] else { return }
                        onTileAppear(index)
                    }
                }
            }
            .padding(.vertical, EnglobedTheme.Design.space40)
        }
        .scrollClipDisabled()
        .focusSection()
        .defaultFocus($focusedChannelId, preferredChannelId ?? channelIds.first)
        .onAppear { restoreFocus() }
        .onChange(of: channelIds) { _, _ in restoreFocus() }
        .onChange(of: preferredChannelId) { _, _ in restoreFocus() }
    }

    private func restoreFocus() {
        focusedChannelId = preferredChannelId ?? channelIds.first
    }
}

struct ChannelGridSkeletonCell: View {
    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
            EnglobedSkeletonView(
                style: .videoCard,
                width: EnglobedTheme.Design.gridWidth4
            )
            RoundedRectangle(cornerRadius: EnglobedTheme.Design.badgeRadius)
                .fill(EnglobedTheme.Design.opaqueSurface)
                .frame(width: EnglobedTheme.Design.gridWidth4, height: 29)
        }
        .frame(width: EnglobedTheme.Design.gridWidth4, alignment: .leading)
        .accessibilityHidden(true)
    }
}

/// Tuile compacte — identité / logo via snapshot ; EPG via signal local.
struct ChannelNowTile: View {
    @Bindable private var epg = IPTVEPGSignal.shared
    let snapshot: ChannelNowTileSnapshot
    var prefetchBusy: Bool = false
    var onRetryGuide: (() -> Void)? = nil
    var focus: FocusState<String?>.Binding
    let play: () -> Void

    var body: some View {
        let _ = epg.revision
        let pair = IPTVStore.shared.nowAndNext(for: snapshot.id, at: Date())
        let remaining = pair.now.map { ZapProgress.remainingMinutes(end: $0.end, now: Date()) }
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
            MediaCard(
                title: snapshot.name,
                subtitle: "",
                systemImage: "tv",
                artworkURL: ChannelArtwork.url(for: snapshot.item),
                shape: .video169,
                width: EnglobedTheme.Design.gridWidth4,
                progressColor: EnglobedTheme.Design.accent,
                progressAccessibilityLabel: remaining.map { L("reste %ld minutes", $0) },
                badgeText: L("LIVE"),
                topTrailingBadgeText: snapshot.badge,
                isLive: true,
                artworkContentMode: .fit,
                artworkPlaceholderColor: ChannelArtwork.placeholderColor(for: snapshot.name),
                artworkImagePadding: EnglobedTheme.Design.space16,
                artworkOverlay: AnyView(ChannelNowTileProgress(channelId: snapshot.id)),
                accessibilityLabelText: channelAccessibilityLabel(
                    number: snapshot.item.channelNumber,
                    name: snapshot.name,
                    programme: pair.now?.title,
                    remainingMinutes: remaining
                ),
                action: play
            )
            .focused(focus, equals: snapshot.id)
            .accessibilityHint(pair.next.map { L("Next: %@", $0.title) } ?? "")
            ChannelNowTileEPG(
                channelId: snapshot.id,
                prefetchBusy: prefetchBusy,
                onRetryGuide: onRetryGuide
            )
        }
        .frame(width: EnglobedTheme.Design.gridWidth4, alignment: .leading)
    }
}

private struct ChannelNowTileProgress: View {
    let channelId: String
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let pair = IPTVStore.shared.nowAndNext(for: channelId, at: context.date)
            let fraction = pair.now.map {
                airedShare(from: $0.start, to: $0.end, now: context.date)
            } ?? 0
            RefonteProgressBar(
                progress: fraction,
                height: 7,
                trackColor: reduceTransparency
                    ? EnglobedTheme.Design.opaqueSurface
                    : EnglobedTheme.Design.progressTrack,
                fillColor: EnglobedTheme.Design.accent
            )
            .frame(maxWidth: .infinity)
            .padding(.horizontal, EnglobedTheme.Design.space16)
            .padding(.bottom, 10)
            .opacity(pair.now == nil ? 0 : 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}

func channelAccessibilityLabel(
    number: String?,
    name: String?,
    programme: String?,
    remainingMinutes: Int?
) -> String {
    var parts: [String] = []
    if let number { parts.append(L("Chaîne %@", number)) }
    if let name, !name.isEmpty { parts.append(name) }
    if let programme, !programme.isEmpty { parts.append(programme) }
    if let remainingMinutes, remainingMinutes > 0 {
        parts.append(L("reste %ld minutes", remainingMinutes))
    }
    return parts.joined(separator: ", ")
}

/// Programme en cours + progression — `TimelineView` isolé sous la tuile.
struct ChannelNowTileEPG: View {
    let channelId: String
    let prefetchBusy: Bool
    var onRetryGuide: (() -> Void)? = nil

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let state = IPTVStore.shared.epgRowState(
                for: channelId,
                minProgrammes: 1,
                isPrefetching: prefetchBusy,
                now: now
            )
            EPGRowStatusView(
                state: state,
                nowChannelId: channelId,
                at: now,
                onRetry: onRetryGuide,
                showsProgress: false
            )
        }
    }
}

/// Rendu des 3 états guide (squelette / message / programme).
struct EPGRowStatusView: View {
    let state: EPGRowState
    var nowChannelId: String? = nil
    var at: Date = Date()
    var onRetry: (() -> Void)? = nil
    var showsProgress = true
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        switch state {
        case .loading:
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                RoundedRectangle(cornerRadius: EnglobedTheme.Design.badgeRadius)
                    .fill(EnglobedTheme.Design.opaqueSurface)
                    .frame(height: 25)
                RoundedRectangle(cornerRadius: EnglobedTheme.Design.badgeRadius)
                    .fill(EnglobedTheme.Design.opaqueSurface)
                    .frame(width: 120, height: 23)
            }
            .accessibilityLabel(L("Chargement du guide"))
        case .unavailable(.noMatch):
            Text(L("Pas de guide pour cette chaîne"))
                .font(EnglobedTheme.Design.font(.caption1))
                .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .unavailable(.downloadFailed(let minutes)):
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                Text(L("Guide indisponible, nouvel essai dans %ld min", minutes))
                    .font(EnglobedTheme.Design.font(.caption1))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let onRetry {
                    Button(action: onRetry) {
                        Text(L("Réessayer"))
                            .font(EnglobedTheme.Design.font(.caption1, .semibold))
                            .padding(.horizontal, EnglobedTheme.Design.space24)
                            .padding(.vertical, EnglobedTheme.Design.space8)
                    }
                    .buttonStyle(
                        RefonteCommandButtonStyle(
                            shape: .capsule,
                            appearance: .glass,
                            showsBorder: false
                        )
                    )
                }
            }
        case .loaded:
            if let id = nowChannelId {
                let pair = IPTVStore.shared.nowAndNext(for: id, at: at)
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                    Text(pair.now?.title ?? L("Live"))
                        .font(EnglobedTheme.Design.font(.body))
                        .foregroundStyle(EnglobedTheme.Design.secondaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if showsProgress {
                        let fraction = airedShare(
                            from: pair.now?.start,
                            to: pair.now?.end,
                            now: at
                        )
                        RefonteProgressBar(
                            progress: fraction,
                            height: 7,
                            trackColor: reduceTransparency
                                ? EnglobedTheme.Design.opaqueSurface
                                : EnglobedTheme.Design.progressTrack,
                            fillColor: EnglobedTheme.Design.accent
                        )
                        .accessibilityHidden(false)
                        .accessibilityValue(Text("\(Int((fraction * 100).rounded())) %"))
                    }
                }
            }
        }
    }
}
