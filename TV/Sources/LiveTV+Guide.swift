import EnglobeDCore
import IPTVKit
import Observation
import os
import SwiftUI
// MARK: - Guide

/// Viewport guide sans `@State` Set — mute la classe ne reconstruit pas le LazyVStack.
final class GuideViewportTracker {
    private var visibleIndices: Set<Int> = []
    private var lastRange: (lo: Int, hi: Int)?

    func note(_ index: Int, appearing: Bool) -> (lo: Int, hi: Int, direction: Int)? {
        if appearing {
            visibleIndices.insert(index)
        } else {
            visibleIndices.remove(index)
        }
        guard let lo = visibleIndices.min(), let hi = visibleIndices.max() else {
            lastRange = nil
            return nil
        }
        if lastRange?.lo == lo, lastRange?.hi == hi { return nil }
        let direction = (lastRange.map { lo >= $0.lo } ?? true) ? 1 : -1
        lastRange = (lo, hi)
        return (lo, hi, direction)
    }
}

struct GuideFocusedProgram: Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let summary: String?
}

/// Sélection OK cellule → fiche détail (Identifiable pour `fullScreenCover`).
struct GuideProgramSelection: Identifiable, Hashable {
    var id: String { entry.id }
    let channelId: String
    let channelName: String
    let entry: IPTVEPGEntry
}

/// Pont focus guide → hero : propriétés observées seulement par le bandeau (pas la grille).
@Observable
@MainActor
final class GuideFocusBridge {
    var channelId: String?
    var program: GuideFocusedProgram?

    func focusChannel(_ id: String) {
        if channelId != id { channelId = id }
        if program != nil { program = nil }
    }

    func focusProgram(channelId: String, entry: IPTVEPGEntry) {
        if self.channelId != channelId { self.channelId = channelId }
        let next = GuideFocusedProgram(
            id: entry.id,
            title: entry.title,
            start: entry.start,
            end: entry.end,
            summary: entry.summary
        )
        if program != next { program = next }
    }
}

/// Guide virtualisé : hero info-only + `UICollectionView` sur `totalCount` (cache de pages).
/// Focus bridge : ↑↓ met à jour le bandeau sans reconstruire la liste (`.equatable()` enfant).
struct GuideView: View, Equatable {
    let totalCount: Int
    let categoryId: String?
    let preferredChannelId: String?
    let window: (start: Date, end: Date)
    var prefetchBusy: Bool = false
    let playId: (String) -> Void
    let onViewport: (_ first: Int, _ last: Int, _ direction: Int) -> Void
    let loadPage: (_ offset: Int, _ limit: Int) async -> [String]
    var onRetryGuide: (() -> Void)? = nil

    @State private var focusBridge = GuideFocusBridge()
    @State private var programDetail: GuideProgramSelection?
    @State private var playAfterDismiss: String?
    /// Largeur du panneau pour le pas horaire — `onGeometryChange`, pas de `GeometryReader` enveloppeur.
    @State private var containerWidth: CGFloat = 0

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.totalCount == rhs.totalCount
            && lhs.categoryId == rhs.categoryId
            && lhs.preferredChannelId == rhs.preferredChannelId
            && lhs.window.start == rhs.window.start
            && lhs.window.end == rhs.window.end
            && lhs.prefetchBusy == rhs.prefetchBusy
    }

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            GuideHeroBanner(focus: focusBridge, fallbackChannelId: preferredChannelId)

            GuideUIKitChannelList(
                totalCount: totalCount,
                categoryId: categoryId,
                preferredChannelId: preferredChannelId,
                window: window,
                prefetchBusy: prefetchBusy,
                playId: playId,
                onOpenProgram: openProgram,
                onViewport: onViewport,
                onRetryGuide: onRetryGuide,
                focusBridge: focusBridge,
                loadPage: loadPage,
                containerWidth: containerWidth
            )
            .equatable()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { width in
                if abs(containerWidth - width) >= 0.5 {
                    containerWidth = width
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: categoryId) {
            resetFocusForCategoryChange()
        }
        .task(id: preferredChannelId) {
            seedFocusIfNeeded()
        }
        .onChange(of: totalCount) { _, _ in
            seedFocusIfNeeded()
        }
        .fullScreenCover(item: $programDetail, onDismiss: dismissProgramDetail) { detail in
            GuideProgramDetailView(
                detail: detail,
                onPlay: { playProgram(detail) },
                onClose: closeProgramDetail
            )
        }
    }

    private func openProgram(_ selection: GuideProgramSelection) {
        programDetail = selection
    }

    private func seedFocusIfNeeded() {
        guard focusBridge.channelId == nil else { return }
        focusBridge.channelId = preferredChannelId
        focusBridge.program = nil
    }

    private func resetFocusForCategoryChange() {
        focusBridge.channelId = preferredChannelId
        focusBridge.program = nil
    }

    private func playProgram(_ detail: GuideProgramSelection) {
        playAfterDismiss = detail.channelId
        programDetail = nil
    }

    private func closeProgramDetail() {
        programDetail = nil
    }

    private func dismissProgramDetail() {
        if let id = playAfterDismiss {
            playAfterDismiss = nil
            playId(id)
        }
    }
}

/// Bandeau now/next/progress — info seule, **pas** de preview vidéo / 2ᵉ connexion.
/// Si une cellule programme est focusée : titre / horaires / extrait synopsis de cette cellule.
struct GuideHeroBanner: View {
    @Bindable var focus: GuideFocusBridge
    @Bindable private var epg = IPTVEPGSignal.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let fallbackChannelId: String?

    private var channelId: String? { focus.channelId ?? fallbackChannelId }
    private static let logoSize = CGSize(width: 160, height: 90)

    var body: some View {
        let _ = epg.revision
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let id = channelId
            let channel = id.flatMap { IPTVStore.shared.channel(id: $0) }
            let pair = id.map { IPTVStore.shared.nowAndNext(for: $0, at: now) }
            let focused = focus.program
            let item = channel.map { $0.asItem(now: pair?.now) }
            let programmeTitle: String = {
                if let focused { return focused.title }
                return pair?.now?.title ?? L("Live")
            }()
            let timeCaption: String = {
                if let focused {
                    return Self.timeRange.string(from: focused.start) + " – " + Self.timeRange.string(from: focused.end)
                }
                guard let entry = pair?.now else { return " " }
                return Self.timeRange.string(from: entry.start) + " – " + Self.timeRange.string(from: entry.end)
            }()
            let progressStart = focused?.start ?? pair?.now?.start
            let progressEnd = focused?.end ?? pair?.now?.end
            let showTimes = focused != nil || pair?.now != nil
            let footer: String = {
                if let summary = focused?.summary?.trimmingCharacters(in: .whitespacesAndNewlines), !summary.isEmpty {
                    return summary
                }
                if focused != nil { return " " }
                return pair?.next.map { L("Next: %@", $0.title) } ?? " "
            }()
            let footerVisible = focused?.summary?.isEmpty == false
                || (focused == nil && pair?.next != nil)

            HStack(alignment: .center, spacing: EnglobedTheme.Design.space24) {
                ZStack {
                    if let item {
                        ChannelLogo(channel: item, targetSize: Self.logoSize)
                    } else {
                        RoundedRectangle(cornerRadius: EnglobedTheme.Design.thumbnailRadius, style: .continuous)
                            .fill(EnglobedTheme.Design.opaqueSurface)
                    }
                }
                .frame(width: Self.logoSize.width, height: Self.logoSize.height)

                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                    Text(channel?.name ?? " ")
                        .font(EnglobedTheme.Design.font(.headline, .semibold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(focused == nil ? L("Now: %@", programmeTitle) : programmeTitle)
                        .font(EnglobedTheme.Design.font(.body))
                        .foregroundStyle(EnglobedTheme.Design.secondaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(timeCaption)
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                        .opacity(showTimes ? 1 : 0)

                    RefonteProgressBar(
                        progress: airedShare(from: progressStart, to: progressEnd, now: now),
                        height: 7,
                        trackColor: reduceTransparency
                            ? EnglobedTheme.Design.opaqueSurface
                            : EnglobedTheme.Design.progressTrack,
                        fillColor: EnglobedTheme.Design.accent
                    )
                    .frame(maxWidth: 420)
                    .opacity(showTimes ? 1 : 0.35)

                    Text(footer)
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(footerVisible ? 1 : 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, EnglobedTheme.Design.space16)
            .frame(maxWidth: .infinity, minHeight: 160, alignment: .leading)
            .animation(EnglobedTheme.Design.animation(reduceMotion: reduceMotion), value: id)
            .animation(EnglobedTheme.Design.animation(reduceMotion: reduceMotion), value: focused?.id)
        }
        .accessibilityElement(children: .combine)
    }

    private static let timeRange: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}

/// Grille guide isolée — `Equatable` ignore le pont focus (écritures seules depuis les rangées).
/// En-tête timeline épinglé (pane horaires) ; colonne chaînes contrastée à gauche.
