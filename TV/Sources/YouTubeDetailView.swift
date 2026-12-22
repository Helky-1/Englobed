import EnglobeDCore
import SwiftUI
import YouTubeKit

struct YouTubeDetailView: View {
    let item: Item

    @Environment(\.dismiss) private var dismiss
    @State private var choice: VersionChoice?
    @State private var resumeMs: Double?
    @State private var upNext: [Item] = []
    @State private var lastPlayAt: TimeInterval?
    @FocusState private var playFocused: Bool
    @Namespace private var detailScope

    private static let thumbnailSize = CGSize(width: Theme.px(480), height: Theme.px(270))
    private static let recommendationThumbnailSize = CGSize(width: Theme.px(128), height: Theme.px(72))

    private var videoID: YouTubeVideoID? {
        item.youtubeVideoID
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ItemBackdrop(item: item)
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.px(32)) {
                    Button {
                        dismiss()
                    } label: {
                        Label(L("Back"), systemImage: "arrow.left")
                    }
                    .buttonStyle(SoftPillStyle())

                    HStack(alignment: .bottom, spacing: Theme.px(32)) {
                        RemoteImage(url: ArtURL.poster(item), targetSize: Self.thumbnailSize)
                            .frame(width: Self.thumbnailSize.width, height: Self.thumbnailSize.height)
                            .clipShape(.rect(cornerRadius: Theme.px(12)))
                            .overlay {
                                RoundedRectangle(cornerRadius: Theme.px(12))
                                    .stroke(.white.opacity(0.1), lineWidth: Theme.px(1))
                            }
                            .shadow(color: .black.opacity(0.6), radius: Theme.px(24), y: Theme.px(12))

                        VStack(alignment: .leading, spacing: Theme.px(16)) {
                            Text(L("YouTube"))
                                .font(Theme.font(Theme.sm, .semibold))
                                .foregroundStyle(Theme.gray400)
                            Text(item.name ?? videoID?.rawValue ?? "")
                                .font(Theme.font(Theme.xl3, .bold))
                                .lineLimit(3)
                            if let overview = item.overview, !overview.isEmpty {
                                Text(overview)
                                    .font(Theme.font(Theme.base))
                                    .foregroundStyle(Theme.gray300)
                                    .lineLimit(3)
                            }
                            if let duration = durationText(for: item) {
                                Text(duration)
                                    .font(Theme.font(Theme.sm, .medium))
                                    .foregroundStyle(Theme.gray400)
                                    .monospacedDigit()
                            }
                            actions
                        }
                        .frame(maxWidth: Theme.px(640), alignment: .leading)
                    }

                    if !upNext.isEmpty {
                        upNextSection
                    }
                }
                .pagePadding()
                .padding(.top, Theme.px(40))
                .padding(.bottom, Theme.px(64))
            }
            .edgeToEdge()
        }
        .focusScope(detailScope)
        .task(id: item.id) {
            reloadProgress()
            upNext = []
            guard let videoID else { return }
            let recommendations = await YouTubeUpNext.fetch(videoID: videoID)
            guard !Task.isCancelled else { return }
            upNext = recommendations
        }
        .playFlow($choice) {
            reloadProgress()
        }
        .onAppear {
            playFocused = true
        }
        .onExitCommand {
            dismiss()
        }
        .washed(by: item)
    }

    private var upNextSection: some View {
        VStack(alignment: .leading, spacing: Theme.px(8)) {
            Text(L("Up next"))
                .font(Theme.font(Theme.xl, .semibold))
            ForEach(upNext) { recommendation in
                Button {
                    open(recommendation, startMs: nil, rememberRecent: false)
                } label: {
                    HStack(spacing: Theme.px(12)) {
                        RemoteImage(
                            url: ArtURL.poster(recommendation),
                            targetSize: Self.recommendationThumbnailSize
                        )
                        .frame(
                            width: Self.recommendationThumbnailSize.width,
                            height: Self.recommendationThumbnailSize.height
                        )
                        .clipShape(.rect(cornerRadius: Theme.px(6)))
                        VStack(alignment: .leading, spacing: Theme.px(4)) {
                            Text(recommendation.displayTitle)
                                .font(Theme.font(Theme.base, .medium))
                                .lineLimit(2)
                            if let channel = recommendation.overview, !channel.isEmpty {
                                Text(channel)
                                    .font(Theme.font(Theme.sm))
                                    .foregroundStyle(Theme.gray400)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: Theme.px(8))
                        if let duration = durationText(for: recommendation) {
                            Text(duration)
                                .font(Theme.font(Theme.sm, .medium))
                                .foregroundStyle(Theme.gray400)
                                .monospacedDigit()
                        }
                        Image(systemName: "play.fill")
                            .font(Theme.symbol(16))
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, Theme.px(16))
                    .frame(height: Theme.px(88))
                }
                .buttonStyle(RowStyle())
                .frame(maxWidth: .infinity)
                .accessibilityLabel(Text(L("Open YouTube video %@", recommendation.displayTitle)))
            }
        }
        .frame(maxWidth: Theme.px(960), alignment: .leading)
        .focusSection()
    }

    private func durationText(for item: Item) -> String? {
        guard let ticks = item.runTimeTicks, ticks > 0 else { return nil }
        return PlayButtonInfoBuilder.clock(Double(ticks) / 10_000)
    }

    private var actions: some View {
        HStack(spacing: Theme.px(12)) {
            Button {
                open(startMs: resumeMs)
            } label: {
                Label(resumeMs == nil ? L("Play") : L("Resume"), systemImage: "play.fill")
            }
            .buttonStyle(PrimaryPillStyle())
            .disabled(videoID == nil)
            .focused($playFocused)
            .prefersDefaultFocus(true, in: detailScope)

            if resumeMs != nil {
                Button(L("From the start")) {
                    restart()
                }
                .buttonStyle(SoftPillStyle())
            }
        }
        .focusSection()
    }

    private func reloadProgress() {
        resumeMs = videoID.flatMap { YouTubeProgressStore.resumeMs(for: $0) }
    }

    private func restart() {
        guard let videoID else { return }
        YouTubeProgressStore.clear(videoID)
        resumeMs = nil
        open(startMs: 0)
    }

    private func open(
        _ selected: Item? = nil,
        startMs: Double?,
        rememberRecent: Bool = true
    ) {
        let selectedItem = selected ?? item
        guard selectedItem.youtubeVideoID != nil else { return }
        let now = Date().timeIntervalSince1970
        let gate = InteractionGate.accepting(lastAcceptedAt: lastPlayAt, now: now)
        guard gate.accepted else { return }
        lastPlayAt = gate.nextStamp
        var version = VersionChoice(item: selectedItem, startMs: startMs, mode: .straight)
        version.rememberYouTubeRecent = rememberRecent
        choice = version
    }
}
