import EnglobeDCore
import IPTVKit
import SwiftUI
// MARK: - Channel grid

struct LiveTVChannelGrid: View, Equatable {
    let phase: ContentPhase
    let channelIds: [String]
    let errorMessage: String?
    let indexById: [String: Int]
    /// Chaîne focalisée à l'entrée dans la grille : dernière chaîne focalisée,
    /// sinon dernière regardée, sinon première.
    let focusSeedChannelId: String?
    let prefetchBusy: Bool
    /// 3 colonnes menu des catégories affiché, 4 menu masqué.
    let columnCount: Int
    /// Porté par le parent : le menu masquable doit rendre le focus à la dernière chaîne.
    let focusedChannelId: FocusState<String?>.Binding
    let onPlay: (String) -> Void
    let onTileAppear: (Int) -> Void
    let onRetry: () -> Void
    let onRetryGuide: () -> Void

    /// Pas de `indexById` ni de binding de focus : dictionnaire O(n) et binding non Equatable.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.phase == rhs.phase
            && lhs.channelIds == rhs.channelIds
            && lhs.errorMessage == rhs.errorMessage
            && lhs.focusSeedChannelId == rhs.focusSeedChannelId
            && lhs.prefetchBusy == rhs.prefetchBusy
            && lhs.columnCount == rhs.columnCount
    }

    /// Colonnes `.flexible()` — aucune largeur calculée sur 1920 en dur.
    private var columns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: LiveTVStyle.gridSpacing),
            count: max(1, columnCount)
        )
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
                spacing: LiveTVStyle.gridSpacing
            ) {
                ForEach(0..<8, id: \.self) { _ in
                    ChannelGridSkeletonCell()
                }
            }
            .padding(.vertical, EnglobedDesign.space24)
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
                spacing: LiveTVStyle.gridSpacing
            ) {
                ForEach(channelIds, id: \.self) { id in
                    let snapshot = ChannelNowTileSnapshot.make(channelId: id)
                    LiveTVChannelCard(
                        snapshot: snapshot,
                        prefetchBusy: prefetchBusy,
                        onRetryGuide: onRetryGuide,
                        focus: focusedChannelId
                    ) {
                        onPlay(id)
                    }
                    .onAppear {
                        guard let index = indexById[id] else { return }
                        onTileAppear(index)
                    }
                }
            }
            .padding(.vertical, EnglobedDesign.space24)
        }
        .scrollClipDisabled()
        .focusSection()
        .defaultFocus(focusedChannelId, focusSeedChannelId ?? channelIds.first)
        .onAppear { seedInitialFocus() }
        .onChange(of: channelIds) { _, _ in restoreFocusAfterWindowSlide() }
    }

    /// À l'arrivée : dernière chaîne regardée, sinon première.
    private func seedInitialFocus() {
        guard focusedChannelId.wrappedValue == nil else { return }
        focusedChannelId.wrappedValue = focusSeedChannelId ?? channelIds.first
    }

    /// Glissement de la fenêtre (`channelIds`) : la chaîne focalisée reste la même
    /// si elle est toujours rendue — le focus ne revient **pas** à la chaîne préférée.
    /// Ne vole jamais le focus à un autre composant (menu, en-tête).
    private func restoreFocusAfterWindowSlide() {
        guard let current = focusedChannelId.wrappedValue else { return }
        guard !channelIds.contains(current) else { return }
        focusedChannelId.wrappedValue = focusSeedChannelId ?? channelIds.first
    }
}

struct ChannelGridSkeletonCell: View {
    var body: some View {
        RoundedRectangle(cornerRadius: LiveTVStyle.cardCornerRadius, style: .continuous)
            .fill(EnglobedDesign.skeletonSurface)
            .frame(maxWidth: .infinity, minHeight: LiveTVStyle.cardMinHeight)
            .accessibilityHidden(true)
    }
}

func channelAccessibilityLabel(
    number: String?,
    name: String?,
    quality: String? = nil,
    programme: String?,
    remainingMinutes: Int?,
    isGuideLoading: Bool = false
) -> String {
    var parts: [String] = []
    if let number { parts.append(L("Chaîne %@", number)) }
    if let name, !name.isEmpty { parts.append(name) }
    if let quality, !quality.isEmpty { parts.append(quality) }
    if let programme, !programme.isEmpty { parts.append(programme) }
    if isGuideLoading { parts.append(L("Chargement du guide")) }
    if let remainingMinutes, remainingMinutes > 0 {
        parts.append(L("reste %ld minutes", remainingMinutes))
    }
    return parts.joined(separator: ", ")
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
            VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
                RoundedRectangle(cornerRadius: EnglobedDesign.badgeRadius)
                    .fill(EnglobedDesign.skeletonSurface)
                    .frame(height: 25)
                RoundedRectangle(cornerRadius: EnglobedDesign.badgeRadius)
                    .fill(EnglobedDesign.skeletonSurface)
                    .frame(width: 120, height: 23)
            }
            .englobedLoadingAccessibility(Text(L("Chargement du guide")))
        case .unavailable(.noMatch):
            Text(L("Pas de guide pour cette chaîne"))
                .font(EnglobedDesign.font(.caption1))
                .foregroundStyle(EnglobedDesign.tertiaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .unavailable(.downloadFailed(let minutes)):
            VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
                Text(L("Guide indisponible, nouvel essai dans %ld min", minutes))
                    .font(EnglobedDesign.font(.caption1))
                    .foregroundStyle(EnglobedDesign.tertiaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let onRetry {
                    Button(action: onRetry) {
                        Text(L("Réessayer"))
                            .font(EnglobedDesign.font(.caption1, .semibold))
                            .padding(.horizontal, EnglobedDesign.space24)
                            .padding(.vertical, EnglobedDesign.space8)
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
                VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
                    Text(pair.now?.title ?? L("Live"))
                        .font(EnglobedDesign.font(.body))
                        .foregroundStyle(EnglobedDesign.secondaryText)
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
                                ? EnglobedDesign.opaqueSurface
                                : EnglobedDesign.progressTrack,
                            fillColor: EnglobedDesign.accent
                        )
                        .accessibilityHidden(false)
                        .accessibilityValue(Text("\(Int((fraction * 100).rounded())) %"))
                    }
                }
            }
        }
    }
}
