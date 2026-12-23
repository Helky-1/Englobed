import AetherEngineFeatures
import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit
import YouTubeKit

// The web app's player as a TV shows it: the title over the top, a purple progress bar with
// chapter marks, and a row of controls, which hide while the video plays. Hidden, the remote
// drives playback itself; shown, its buttons and the bar take focus.

struct PlayerScreen: View {
    let request: PlayRequest
    /// A player opened again from Picture in Picture, which carries on as it was.
    var existing: PlayerModel?
    let close: () -> Void
    /// Lists an episode's versions, for one whose next episode has none that carries on.
    var listVersions: (Item) -> Void = { _ in }
    var openYouTubeChannel: (YouTubeDiscoveryCollection) -> Void = { _ in }

    @Environment(Session.self) var session
    @Environment(Preferences.self) var prefs
    @Environment(\.scenePhase) private var scenePhase
    @State var model: PlayerModel?
    /// Échec de démarrage du moteur / flux (avant création du modèle).
    @State var startupFailure: String?
    /// Ancre zapping si le modèle a été libéré après une erreur de flux live.
    @State var zapAnchorId: String?
    /// The episode a version is being found for, to play on in.
    @State var finding: Item?
    /// Debounce zapping : seule la dernière sélection ouvre un flux.
    @State var zapTurn = IPTVZapTurn()
    @State var zapDebounceTask: Task<Void, Never>?
    @State var pendingZapItem: Item?
    /// URL résolue pendant le debounce (sans créneau) — prête au commit.
    @State var pendingZapRequest: PlayRequest?
    @State var zapPrefetchTask: Task<Void, Never>?
    /// EPG now/next du commit — une tâche, annulée au zap suivant.
    @State var zapEPGTask: Task<Void, Never>?
    /// Sous-titres addon : annulés si un autre `start` ou la fermeture arrivent avant.
    @State var subtitleTask: Task<Void, Never>?
    /// Bandeau visible dès l’appui, y compris pendant le debounce et le trou sans `PlayerModel`.
    @State var zapBannerChannelId: String?
    @State var zapBannerItemNumber: String?
    @State var zapBannerShown = false
    /// Incrémenté à chaque appui pour annuler le masquage en cours.
    @State var zapBannerPress: UInt64 = 0

    var body: some View {
        Group {
            if let model {
                PlayerChrome(
                    model: model,
                    close: finish,
                    playNext: { next in Task { await playOn(next) } },
                    openYouTubeChannel: { collection in
                        openYouTubeChannel(collection)
                        finish()
                    },
                    finding: finding,
                    changeChannel: { step in Task { await changeChannel(step) } },
                    previousChannel: { zapPreviousChannel() },
                    selectChannel: { id, categoryId in Task { await selectChannel(id, categoryId: categoryId) } },
                    zapBannerChannelId: zapBannerShown ? zapBannerChannelId : nil,
                    zapBannerItemNumber: zapBannerItemNumber
                )
                    // VOD : nouvel id remonte le chrome. IPTV : id stable pour garder le browser ouvert au zap.
                    .id(model.request.item.isChannel ? "iptv-live-player" : model.request.id.uuidString)
            } else if let startupFailure {
                let liveZap = zapAnchorId != nil
                let title = liveZap ? L("This channel didn't play") : L("This version didn't play")
                let parts = IPTVPlayFailureDisplay.split(startupFailure)
                let showDetail = PlayerChrome.shouldShowFailureDetail(parts.detail, title: title)
                ZStack {
                    Color.black
                    VStack(spacing: Theme.px(16)) {
                        Text(title)
                            .font(Theme.font(Theme.xl, .semibold))
                        if showDetail {
                            Text(parts.detail)
                                .font(Theme.font(Theme.sm))
                                .foregroundStyle(Theme.gray300)
                                .multilineTextAlignment(.center)
                        }
                        if let code = parts.code, !code.isEmpty {
                            Text(code)
                                .font(Theme.mono(16, weight: .medium))
                                .foregroundStyle(Theme.gray200)
                                .multilineTextAlignment(.center)
                        }
                        HStack(spacing: Theme.px(12)) {
                            Button(L("Try again")) {
                                Task { await start(request) }
                            }
                            .buttonStyle(SoftPillStyle())
                            Button(L("Back")) { finish() }
                                .buttonStyle(SoftPillStyle())
                        }
                        .focusSection()
                    }
                    .padding(Theme.px(32))
                    .frame(maxWidth: Theme.px(560))
                    .background(Color(white: 17 / 255).opacity(0.95), in: .rect(cornerRadius: Theme.px(16)))
                }
                .foregroundStyle(.white)
                .onExitCommand { finish() }
                .onMoveCommand { direction in
                    guard liveZap else { return }
                    switch direction {
                    case .up: Task { await changeChannel(-1) }
                    case .down: Task { await changeChannel(1) }
                    default: break
                    }
                }
            } else {
                // Pas d’écran noir sans issue : attente courte puis le timeout du modèle prend le relais.
                Color.black
                    .overlay { ProgressView().scaleEffect(1.4) }
                    .focusable()
            }
        }
        .ignoresSafeArea()
        .overlay {
            ZStack(alignment: .bottom) {
                if let finding, !finding.isChannel {
                    HStack(spacing: Theme.px(12)) {
                        ProgressView()
                        Text(
                            finding.isChannel || IPTVStore.shared.isChangingChannel
                                ? L("Changing channel…")
                                : L("Finding a version of %@…", "\(finding.displayTitle)")
                        )
                        .font(Theme.font(Theme.base, .medium))
                    }
                    .padding(.horizontal, Theme.px(20))
                    .padding(.vertical, Theme.px(12))
                    .background(Color(white: 17 / 255).opacity(0.95), in: Capsule())
                    .padding(.bottom, Theme.px(40))
                }
                // Le chrome est démonté pendant le commit : le bandeau reste sur cet overlay.
                if model == nil, zapBannerShown, let bannerId = zapBannerChannelId {
                    ZapBannerSlot(channelId: bannerId, itemChannelNumber: zapBannerItemNumber)
                }
            }
        }
        .background {
            if zapBannerShown, let model, let bannerId = zapBannerChannelId {
                ZapBannerLifetime(
                    model: model,
                    channelId: bannerId,
                    press: zapBannerPress,
                    startupFailed: startupFailure != nil,
                    onHide: { animated in dismissZapBanner(animated: animated) }
                )
            }
        }
        .onChange(of: startupFailure) { _, failure in
            if failure != nil {
                ZapPhaseModel.shared.set(.idle)
                dismissZapBanner(animated: false)
            }
        }
        .task {
            guard model == nil else { return }
            if let existing {
                model = existing
                TVPictureInPicture.shared.restored()
            } else {
                await start(request)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: YouTubeQueueCommand.notification)) { notification in
            guard finding == nil,
                  let requestID = notification.object as? UUID,
                  let current = model,
                  current.request.id == requestID,
                  let item = YouTubeQueueCommand.item(from: notification) else {
                return
            }
            finding = item
            Task { await playOnYouTube(item, from: current) }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .background else { return }
            if model?.request.isYouTubePlayback == true {
                model?.emitProgress(immediate: true)
            }
            if model?.request.isMusicPlayback == true, !prefs.youtubeMusicBackgroundAudio {
                model?.engine.pause()
                model?.setPaused(true)
            }
            let live = model?.request.item.isChannel == true || zapAnchorId != nil || request.item.isChannel
            guard live else { return }
            cancelZapWork()
            pendingZapItem = nil
            pendingZapRequest = nil
            finding = nil
            dismissZapBanner(animated: false)
            // Libère le créneau même si le modèle n’a jamais démarré (échec engine).
            finish()
        }
        .onDisappear {
            cancelZapWork()
            subtitleTask?.cancel()
            subtitleTask = nil
            if let model, model.request.item.isChannel {
                model.stop()
            } else if request.item.isChannel || zapAnchorId != nil {
                // makePlayRequest a pris le créneau avant start() ; sans modèle, stop() ne court pas.
                IPTVStore.shared.endPlayback()
            }
        }
    }
}
