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
    @Namespace private var gridScope

    /// Pas de `indexById` : dictionnaire O(n) à chaque invalidation Equatable parent.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.phase == rhs.phase
            && lhs.channelIds == rhs.channelIds
            && lhs.errorMessage == rhs.errorMessage
            && lhs.preferredChannelId == rhs.preferredChannelId
            && lhs.prefetchBusy == rhs.prefetchBusy
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: Theme.px(16)), count: 4)
    }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, alignment: .center, spacing: Theme.px(20)) {
                switch phase {
                case .loading:
                    ForEach(0..<8, id: \.self) { _ in
                        ChannelGridSkeletonCell()
                            .redacted(reason: .placeholder)
                            .opacity(0.55)
                            .accessibilityHidden(true)
                            .allowsHitTesting(false)
                    }
                case .error, .offline:
                    ContentStateView(
                        phase: phase,
                        errorMessage: errorMessage,
                        emptyMessage: L("No channels in this group."),
                        onRetry: onRetry
                    ) { EmptyView() }
                    .gridCellColumns(4)
                case .empty:
                    ContentStateView(
                        phase: .empty,
                        emptyMessage: L("No channels in this group."),
                        onRetry: onRetry
                    ) { EmptyView() }
                    .gridCellColumns(4)
                case .content:
                    ForEach(channelIds, id: \.self) { id in
                        ChannelNowTile(
                            channelId: id,
                            prefetchBusy: prefetchBusy,
                            onRetryGuide: onRetryGuide
                        ) {
                            onPlay(id)
                        }
                        .focused($focusedChannelId, equals: id)
                        .prefersDefaultFocus(id == preferredChannelId, in: gridScope)
                        .onAppear {
                            guard let index = indexById[id] else { return }
                            onTileAppear(index)
                        }
                    }
                }
            }
            .padding(.leading, Theme.px(12))
            .padding(.trailing, pageMargin)
            .padding(.bottom, Theme.px(48))
        }
        .focusScope(gridScope)
        .focusSection()
        .onAppear { restoreFocus() }
        .onChange(of: channelIds) { _, _ in restoreFocus() }
        .onChange(of: preferredChannelId) { _, _ in restoreFocus() }
    }

    private func restoreFocus() {
        focusedChannelId = preferredChannelId ?? channelIds.first
    }
}

/// Squelette d’une tuile grille — même empreinte que `ChannelNowTile` (évite le saut de layout).
struct ChannelGridSkeletonCell: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous)
                .fill(Theme.gray800)
                .frame(maxWidth: .infinity)
                .frame(height: Theme.px(64))
            RoundedRectangle(cornerRadius: Theme.px(4), style: .continuous)
                .fill(Theme.gray800)
                .frame(height: Theme.px(14))
            RoundedRectangle(cornerRadius: Theme.px(4), style: .continuous)
                .fill(Theme.gray800)
                .frame(width: Theme.px(120), height: Theme.px(12))
            Capsule()
                .fill(Theme.gray800)
                .frame(height: Theme.px(3))
        }
        .padding(Theme.px(10))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Theme.px(12), style: .continuous)
                .fill(Theme.gray900.opacity(0.55))
        )
    }
}

/// Tuile compacte — EPG via signal local ; horloge dans une sous-vue (pas autour du Button).
struct ChannelNowTile: View {
    @Bindable private var epg = IPTVEPGSignal.shared
    let channelId: String
    var prefetchBusy: Bool = false
    var onRetryGuide: (() -> Void)? = nil
    let play: () -> Void

    private static let logoSize = CGSize(width: Theme.px(200), height: Theme.px(64))

    var body: some View {
        let _ = epg.revision
        let channel = IPTVStore.shared.channel(id: channelId)
        let pair = IPTVStore.shared.nowAndNext(for: channelId, at: Date())
        let item = channel?.asItem(now: pair.now)
        let badge = IPTVStore.shared.providerBadge(for: channelId)
        let remaining = pair.now.map { ZapProgress.remainingMinutes(end: $0.end, now: Date()) }
        Button(action: play) {
            VStack(alignment: .leading, spacing: Theme.px(8)) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        if let item {
                            ChannelLogo(channel: item, targetSize: Self.logoSize)
                        } else {
                            RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous)
                                .fill(Theme.gray800)
                                .frame(width: Self.logoSize.width, height: Self.logoSize.height)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: Self.logoSize.height)
                    if let badge {
                        IPTVProviderBadge(title: badge)
                    }
                }
                Text(channel?.name ?? "")
                    .font(Theme.font(Theme.sm, .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ChannelNowTileEPG(
                    channelId: channelId,
                    prefetchBusy: prefetchBusy,
                    onRetryGuide: onRetryGuide
                )
            }
            .padding(Theme.px(10))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.px(12), style: .continuous)
                    .fill(Theme.gray900.opacity(0.55))
            )
        }
        .buttonStyle(CardStyle(radius: Theme.px(12)))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(channelAccessibilityLabel(
            number: item?.channelNumber,
            name: channel?.name,
            programme: pair.now?.title,
            remainingMinutes: remaining
        ))
        .accessibilityHint(pair.next.map { L("Next: %@", $0.title) } ?? "")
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
            EPGRowStatusView(state: state, nowChannelId: channelId, at: now, onRetry: onRetryGuide)
        }
    }
}

/// Rendu des 3 états guide (squelette / message / programme).
struct EPGRowStatusView: View {
    let state: EPGRowState
    var nowChannelId: String? = nil
    var at: Date = Date()
    var onRetry: (() -> Void)? = nil

    var body: some View {
        switch state {
        case .loading:
            VStack(alignment: .leading, spacing: Theme.px(6)) {
                RoundedRectangle(cornerRadius: Theme.px(4), style: .continuous)
                    .fill(Theme.gray800)
                    .frame(height: Theme.px(14))
                RoundedRectangle(cornerRadius: Theme.px(4), style: .continuous)
                    .fill(Theme.gray800)
                    .frame(width: Theme.px(120), height: Theme.px(12))
            }
            .accessibilityLabel(L("Chargement du guide"))
        case .unavailable(.noMatch):
            Text(L("Pas de guide pour cette chaîne"))
                .font(Theme.font(Theme.xs))
                .foregroundStyle(Theme.gray400)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .unavailable(.downloadFailed(let minutes)):
            VStack(alignment: .leading, spacing: Theme.px(6)) {
                Text(L("Guide indisponible, nouvel essai dans %ld min", minutes))
                    .font(Theme.font(Theme.xs))
                    .foregroundStyle(Theme.gray400)
                    .lineLimit(2)
                if let onRetry {
                    Button(L("Réessayer"), action: onRetry)
                        .buttonStyle(SoftPillStyle())
                }
            }
        case .loaded:
            if let id = nowChannelId {
                let pair = IPTVStore.shared.nowAndNext(for: id, at: at)
                VStack(alignment: .leading, spacing: Theme.px(8)) {
                    Text(pair.now?.title ?? L("Live"))
                        .font(Theme.font(Theme.xs))
                        .foregroundStyle(Theme.gray300)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    PlaybackProgressBar(
                        progress: airedShare(
                            from: pair.now?.start,
                            to: pair.now?.end,
                            now: at
                        ) * 100,
                        height: Theme.px(3),
                        capsule: true
                    )
                }
            }
        }
    }
}
