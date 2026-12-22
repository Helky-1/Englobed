import SwiftUI
import YouTubeKit

struct YouTubeDetailView: View {
    let item: Item

    @Environment(\.dismiss) private var dismiss
    @State private var choice: VersionChoice?
    @State private var resumeMs: Double?
    @State private var lastPlayAt: TimeInterval?
    @FocusState private var playFocused: Bool
    @Namespace private var detailScope

    private static let thumbnailSize = CGSize(width: Theme.px(480), height: Theme.px(270))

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
                            actions
                        }
                        .frame(maxWidth: Theme.px(640), alignment: .leading)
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

    private func open(startMs: Double?) {
        guard videoID != nil else { return }
        let now = Date().timeIntervalSince1970
        let gate = InteractionGate.accepting(lastAcceptedAt: lastPlayAt, now: now)
        guard gate.accepted else { return }
        lastPlayAt = gate.nextStamp
        var version = VersionChoice(item: item, startMs: startMs, mode: .straight)
        version.rememberYouTubeRecent = true
        choice = version
    }
}
