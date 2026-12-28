import AetherEngineFeatures
import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit
/// Episodes played on by themselves since anyone last pressed anything, for "Are you still watching?".
@MainActor
enum UnattendedPlays {
    static var count = 0
}

/// Apparition immédiate, sortie en fondu (et léger déplacement sauf Reduce Motion).
struct ZapBannerSlot: View {
    let channelId: String
    var itemChannelNumber: String?
    var liveWidth: Int = 0
    var liveHeight: Int = 0
    var liveCodec: String? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZapBanner(
            channelId: channelId,
            itemChannelNumber: itemChannelNumber,
            liveWidth: liveWidth,
            liveHeight: liveHeight,
            liveCodec: liveCodec
        )
            .id(channelId)
            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            .allowsHitTesting(false)
            .focusable(false)
    }
}

/// Relie le bandeau aux `@Published` du moteur (résolution / codec du flux).
struct EngineZapBannerSlot: View {
    let channelId: String
    var itemChannelNumber: String?
    @ObservedObject var engine: AetherEngine

    var body: some View {
        ZapBannerSlot(
            channelId: channelId,
            itemChannelNumber: itemChannelNumber,
            liveWidth: Int(engine.sourceVideoWidth),
            liveHeight: Int(engine.sourceVideoHeight),
            liveCodec: engine.sourceVideoCodecName
        )
    }
}

/// Masque le bandeau 5 s après le retour à `idle` une fois la chaîne visée réellement en lecture.
struct ZapBannerLifetime: View {
    @Bindable var model: PlayerModel
    @Bindable private var phases = ZapPhaseModel.shared
    let channelId: String
    let press: UInt64
    let startupFailed: Bool
    let onHide: (Bool) -> Void

    @State private var task: Task<Void, Never>?

    private var playbackStarted: Bool {
        model.started && model.failure == nil && model.request.item.id == channelId
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear { evaluate() }
            .onDisappear { task?.cancel() }
            .onChange(of: phases.phase) { _, _ in evaluate() }
            .onChange(of: model.started) { _, _ in evaluate() }
            .onChange(of: model.failure) { _, _ in evaluate() }
            .onChange(of: channelId) { _, _ in task?.cancel() }
            .onChange(of: press) { _, _ in task?.cancel() }
            .onChange(of: startupFailed) { _, _ in evaluate() }
    }

    private func evaluate() {
        task?.cancel()
        task = nil
        if startupFailed || (model.failure != nil && model.request.item.id == channelId) {
            onHide(false)
            return
        }
        guard playbackStarted, phases.phase == .idle else { return }
        task = Task { @MainActor in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            onHide(true)
        }
    }
}

/// Overlay live léger : nom chaîne, badges flux, now/next, progression EPG (lookup O(1), tick 30 s).
struct ChannelLiveOverlay: View {
    @Bindable private var iptv = IPTVStore.shared
    @ObservedObject var engine: AetherEngine
    let channelId: String
    let item: Item
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let _ = iptv.catalogRevision
        let liveReady = !iptv.isChangingChannel
        let streamBadges = IPTVStreamLabels.badges(
            channelName: item.name ?? "",
            width: liveReady ? Int(engine.sourceVideoWidth) : 0,
            height: liveReady ? Int(engine.sourceVideoHeight) : 0,
            codecName: liveReady ? engine.sourceVideoCodecName : nil
        )
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let pair = iptv.nowAndNext(for: channelId, at: context.date)
            let nowTitle = pair.now?.title ?? item.currentProgram?.name
            let nextTitle = pair.next?.title
            let start = pair.now?.start ?? item.currentProgram?.starts
            let end = pair.now?.end ?? item.currentProgram?.ends
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
                HStack(alignment: .center, spacing: EnglobedTheme.Design.space16) {
                    Text(item.name ?? "")
                        .font(EnglobedTheme.Design.font(.body, .semibold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                        .lineLimit(1)
                    ForEach(streamBadges, id: \.self) { badge in
                        Text(badge)
                            .font(EnglobedTheme.Design.font(.caption2, .semibold))
                            .foregroundStyle(EnglobedTheme.Design.primaryText)
                            .lineLimit(1)
                            .padding(.horizontal, EnglobedTheme.Design.space8)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.16), in: Capsule())
                    }
                }
                Text(L("Now: %@", nowTitle ?? L("Live")))
                    .font(EnglobedTheme.Design.font(.body))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
                    .lineLimit(1)
                if let nextTitle {
                    Text(L("Next: %@", nextTitle))
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                        .lineLimit(1)
                }
                RefonteProgressBar(
                    progress: airedShare(from: start, to: end, now: context.date),
                    height: 12,
                    trackColor: Color.white.opacity(0.30),
                    fillColor: EnglobedTheme.Design.primaryText
                )
                .frame(width: 320)
            }
            .frame(maxWidth: 520, alignment: .leading)
            .transition(.opacity)
            .animation(EnglobedTheme.Design.animation(reduceMotion: reduceMotion), value: channelId)
        }
    }
}
