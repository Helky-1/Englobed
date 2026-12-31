import AetherEngineFeatures
import EnglobeDCore
import IPTVKit
import StremioKit
import SwiftUI
import TwitchKit

extension PlayerChrome {
    var topBar: some View {
        HStack(spacing: EnglobedDesign.space24) {
            Spacer()
            if !model.isLive {
                PlayerEndsAtLabel(clock: model.clock, formatTime: prefs.time)
            }
            if prefs.showClock {
                TimelineView(.everyMinute) { context in
                    Text(prefs.time(context.date))
                        .font(EnglobedDesign.mono(.caption1, .medium))
                        .monospacedDigit()
                        .foregroundStyle(EnglobedDesign.secondaryText)
                }
            }
        }
        .padding(.horizontal, EnglobedDesign.pageHorizontalMargin)
        .padding(.top, EnglobedDesign.pageVerticalMargin)
        .padding(.bottom, EnglobedDesign.space24)
        .background(
            LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom)
        )
    }

    func flashChannelHUD() {
        channelHUDTask?.cancel()
        channelHUDTask = nil
        guard let activation = chromeActivation else {
            channelHUD = false
            channelHUDDeadline = nil
            return
        }
        let channelID = model.request.item.id
        let deadline = Date().addingTimeInterval(3.5)
        channelHUD = true
        channelHUDDeadline = deadline
        channelHUDTask = Task {
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled, activation == chromeActivation, channelHUDDeadline == deadline,
                  model.request.item.id == channelID else { return }
            channelHUD = false
            channelHUDDeadline = nil
            channelHUDTask = nil
        }
    }

    var iptvLiveChrome: Bool {
        model.isLive && model.request.item.isChannel && !model.request.item.isTwitchStream
    }

    var previousChannelID: String? {
        guard iptvLiveChrome else { return nil }
        guard let id = ZapHistory.previousId(excluding: model.request.item.id) else { return nil }
        return IPTVStore.shared.channel(id: id) == nil ? nil : id
    }

    var bottomBar: some View {
        VStack(spacing: EnglobedDesign.space24) {
            titleBlock
            progressBlock
            if !model.isLive {
                PlaybackTimeLabel(
                    clock: model.clock,
                    scrub: model.scrubState,
                    showTimeLeft: prefs.showTimeLeft
                )
            } else if model.hasYouTubeDVRLiveRange {
                YouTubeDVRTimeLabel(state: model.liveState)
            }
            transportBlock
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.frame(in: .global).minY
        } action: { top in
            guard chromeActivation != nil else { return }
            controlsTop = top
            if shown { model.liftSubtitles(liftShare) }
        }
        .padding(.horizontal, EnglobedDesign.pageHorizontalMargin)
        .padding(.bottom, EnglobedDesign.pageVerticalMargin)
        .padding(.top, EnglobedDesign.space24)
        .background(alignment: .bottom) {
            LinearGradient(
                colors: [.clear, .black.opacity(0.82)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 520)
        }
    }

    private var twitchSubtitle: String {
        let item = model.request.item
        return [item.seriesName, item.overview]
            .compactMap { $0 }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private var titleBlock: some View {
        HStack(alignment: .bottom, spacing: EnglobedDesign.space40) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: EnglobedDesign.space16) {
                    Image(systemName: "arrow.left")
                        .font(EnglobedDesign.icon(32, .medium))
                        .accessibilityHidden(true)
                    youtubeChannelButton
                }
                if isTwitchPlayback {
                    Text(model.request.item.name ?? "")
                        .font(EnglobedDesign.font(.headline, .bold))
                        .foregroundStyle(EnglobedDesign.primaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !twitchSubtitle.isEmpty {
                        Text(twitchSubtitle)
                            .font(EnglobedDesign.font(.caption1))
                            .foregroundStyle(EnglobedDesign.secondaryText)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else if model.request.item.isChannel {
                    Text(model.request.item.name ?? "")
                        .font(EnglobedDesign.font(.headline, .bold))
                        .foregroundStyle(EnglobedDesign.primaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let program = model.request.item.currentProgram?.name, !program.isEmpty {
                        Text(program)
                            .font(EnglobedDesign.font(.body))
                            .foregroundStyle(EnglobedDesign.secondaryText)
                            .lineLimit(1)
                    }
                } else {
                    Text(model.request.item.isEpisode ? (model.request.item.seriesName ?? "") : (model.request.item.name ?? ""))
                        .font(EnglobedDesign.font(.headline, .bold))
                        .foregroundStyle(EnglobedDesign.primaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if model.request.item.isEpisode {
                        Text(model.request.item.displayTitle)
                            .font(EnglobedDesign.font(.body))
                            .foregroundStyle(EnglobedDesign.secondaryText)
                            .lineLimit(1)
                    }
                    if model.paused && !model.isLive && !isTwitchPlayback, let overview = model.overview, !overview.isEmpty {
                        Text(overview)
                            .font(EnglobedDesign.font(.body))
                            .foregroundStyle(EnglobedDesign.secondaryText)
                            .lineLimit(3)
                            .frame(maxWidth: 800, alignment: .leading)
                            .transition(.opacity)
                    }
                }
            }
            .frame(maxWidth: 1000, alignment: .leading)
            Spacer(minLength: EnglobedDesign.space40)
            HStack(spacing: 20) {
                playerCircleControl(
                    label: L("Subtitles"),
                    image: "captions.bubble",
                    focusValue: .tracks,
                    action: { open(.tracks) }
                )
                youtubeQualityButton
                youtubePlaybackRateButton
            }
        }
    }

    @ViewBuilder
    private var progressBlock: some View {
        if iptvLiveChrome {
            LivePlaybackBar(
                channelId: model.request.item.id,
                itemChannelNumber: model.request.item.channelNumber
            )
        } else if model.hasYouTubeDVRLiveRange {
            YouTubeDVRTrack(
                state: model.liveState,
                focused: focus == .bar,
                skip: model.skipYouTubeDVR,
                step: step
            )
            .focusable(shown && panel == nil)
            .focused($focus, equals: .bar)
            .onMoveCommand { direction in
                input()
                switch direction {
                case .left: model.skipYouTubeDVR(-step)
                case .right: model.skipYouTubeDVR(step)
                case .down: focus = .play
                default: break
                }
                wake()
            }
        } else if model.isLive {
            Capsule()
                .fill(EnglobedDesign.live.opacity(0.85))
                .frame(height: 12)
        } else {
            ProgressTrack(
                clock: model.clock,
                scrub: model.scrubState,
                chapters: model.chapters,
                focused: focus == .bar
            )
            .focusable(shown && panel == nil)
            .focused($focus, equals: .bar)
            .onMoveCommand { direction in
                input()
                switch direction {
                case .left: if !moved(-1) { performSkip(-step) }
                case .right: if !moved(1) { performSkip(step) }
                case .down: if !swiping { focus = .play }
                default: break
                }
                wake()
            }
            .onTapGesture { model.togglePause(); wake() }
            .overlay(alignment: .bottomLeading) {
                ScrubPreviewOverlay(clock: model.clock, scrub: model.scrubState, chapters: model.chapters)
            }
        }
    }

    private var transportBlock: some View {
        GlassEffectContainer(spacing: 20) {
            transportControls
        }
        .focusSection()
    }

    private var transportControls: some View {
        HStack(spacing: 20) {
            playerCircleControl(
                label: model.paused ? L("Lecture") : L("Pause"),
                image: model.paused ? "play.fill" : "pause.fill",
                focusValue: .play,
                prominent: true,
                action: { model.togglePause() }
            )
            .prefersDefaultFocus(shown && panel == nil && !channelBrowserOpen, in: playerScope)
            if previousChannelID != nil {
                playerCircleControl(
                    label: L("Chaîne précédente"),
                    image: "arrow.uturn.backward",
                    focusValue: .previous,
                    action: previousChannel
                )
            }
            if model.isLive, !iptvLiveChrome {
                liveBadge
                YouTubeReturnToLiveButton(
                    state: model.liveState,
                    isEnabled: model.isYouTubeDVRPlayback,
                    focus: $focus,
                    action: model.returnToYouTubeLive
                )
                if isTwitchPlayback {
                    if model.twitchQualities.count > 1 {
                        PlayerCircleTextButton(
                            text: model.twitchQualityShortLabel,
                            label: L("Quality"),
                            focus: $focus,
                            focusValue: .quality,
                            action: { open(.quality) }
                        )
                    }
                    playerCircleControl(
                        label: L("Chat"),
                        image: showTwitchChat ? "bubble.left.and.bubble.right.fill" : "bubble.left.and.bubble.right",
                        focusValue: .chat,
                        action: toggleTwitchChat
                    )
                }
            } else if !model.isLive {
                playerCircleControl(
                    label: L("Back"),
                    image: "gobackward.\(prefs.seekStep)",
                    focusValue: .back,
                    action: { performSkip(-step) }
                )
                playerCircleControl(
                    label: L("Forward"),
                    image: "goforward.\(prefs.seekStep)",
                    focusValue: .forward,
                    action: { performSkip(step) }
                )
            }
            Spacer(minLength: EnglobedDesign.space24)
            if model.canConfigureAnimeUpscaling {
                PlayerAnimeControl(model: model, focus: $focus, openPanel: { open(.anime) })
            }
            panelPills
            playerCircleControl(
                label: L("Stats"),
                image: stats ? "chart.bar.fill" : "chart.bar",
                focusValue: .stats,
                action: { stats.toggle() }
            )
        }
    }

    private var panelPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                if !model.isYouTubeAdvancedPlayback || model.canSelectYouTubeAudioTracks {
                    playerPanelPill(L("Audio"), panel: .audio, focusValue: .audio)
                }
                if model.request.item.isEpisode {
                    playerPanelPill(L("Episodes"), panel: .episodes, focusValue: .episodes)
                }
                if !model.chapters.isEmpty {
                    playerPanelPill(L("Chapters"), panel: .chapters, focusValue: .chapters)
                }
                if !model.isLive {
                    playerPanelPill(L("Sync"), panel: .sync, focusValue: .sync)
                }
                if !model.lyrics.isEmpty {
                    playerPanelPill(L("Lyrics"), panel: .lyrics, focusValue: .lyrics)
                }
                if model.request.isYouTubePlayback, !model.request.isMusicPlayback {
                    playerPanelPill(L("View information"), panel: .youTubeInfo, focusValue: .youTubeInfo)
                }
            }
            .padding(.horizontal, EnglobedDesign.space16)
            .padding(.vertical, EnglobedDesign.space8)
        }
        .scrollClipDisabled()
        .frame(maxWidth: 1040)
    }

    private var liveBadge: some View {
        Text(L("LIVE"))
            .font(EnglobedDesign.font(.caption1, .bold))
            .foregroundStyle(EnglobedDesign.primaryText)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, EnglobedDesign.space16)
            .padding(.vertical, EnglobedDesign.space8)
            .background(EnglobedDesign.liveFill, in: Capsule())
            .accessibilityLabel(Text(L("EN DIRECT")))
    }

    func playerCircleControl(
        label: String,
        image: String,
        focusValue: PlayerFocus,
        prominent: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        CircleGlassButton(
            label: label,
            systemImage: image,
            appearance: prominent ? .prominent : .glass,
            size: 80,
            glassTransition: .materialize,
            action: action
        )
        .focused($focus, equals: focusValue)
    }

    func playerPill(
        _ label: String,
        focusValue: PlayerFocus,
        action: @escaping () -> Void
    ) -> some View {
        PlayerCapsuleButton(label: label, glassTransition: .materialize, action: action)
            .focused($focus, equals: focusValue)
    }

    func playerPanelPill(_ label: String, panel: PlayerPanel, focusValue: PlayerFocus) -> some View {
        playerPill(label, focusValue: focusValue) { open(panel) }
    }

    private func toggleTwitchChat() {
        showTwitchChat.toggle()
        prefs.set("twitchChat", showTwitchChat ? "1" : "0", fallback: "0")
        if showTwitchChat, let login = model.request.item.twitchLogin {
            twitchChat.connect(channel: login)
        } else {
            twitchChat.disconnect()
        }
    }

    func failureCard(_ failure: String) -> some View {
        let isChannel = model.request.item.isChannel
        let title = isChannel ? L("This channel didn't play") : L("This version didn't play")
        let parts = IPTVPlayFailureDisplay.split(failure)
        let detail = parts.detail
        let code = parts.code
        let showDetail = Self.shouldShowFailureDetail(detail, title: title)
        return PlayerFailureCard(
            title: title,
            detail: detail,
            code: code,
            showsDetail: showDetail,
            footer: isChannel ? L("Press Back to leave. You can also change channel with Up or Down.") : nil,
            retry: {
                if isChannel {
                    model.retryLiveLoad()
                } else {
                    Task { await model.retryPlayback() }
                }
                wake()
            },
            back: { close() }
        )
        .onMoveCommand { direction in
            guard isChannel else { return }
            switch direction {
            case .up: changeChannel(-1)
            case .down: changeChannel(1)
            default: break
            }
        }
    }

    static func shouldShowFailureDetail(_ detail: String, title: String) -> Bool {
        guard !detail.isEmpty else { return false }
        let trim: (String) -> String = {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        }
        return trim(detail).caseInsensitiveCompare(trim(title)) != .orderedSame
    }

    var step: Double { Double(prefs.seekStep) }
}
