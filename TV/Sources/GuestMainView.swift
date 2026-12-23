import EnglobeDCore
import SwiftUI
import YouTubeKit

/// Stremio-free entry shell. Only the YouTube link player and the route back
/// to Stremio sign-in are exposed; Stremio pages are never mounted in this mode.
struct GuestMainView: View {
    @Environment(Session.self) private var session
    @State private var choice: VersionChoice?
    @State private var notice: String?
    @State private var lastPlayOpenAt: TimeInterval?

    var body: some View {
        ZStack {
            WelcomeBackground()
            VStack(spacing: 0) {
                HStack(spacing: Theme.px(16)) {
                    BrandLogo(height: Theme.px(32))
                    Spacer()
                    Button(L("Connect Stremio")) {
                        session.leaveGuestMode()
                    }
                    .buttonStyle(SoftPillStyle())
                }
                .padding(.horizontal, Theme.px(40))
                .padding(.top, Theme.px(24))

                YouTubeLinkView(onOpen: open)
            }
        }
        .playFlow($choice)
        .task { followLink() }
        .onReceive(NotificationCenter.default.publisher(for: DeepLink.opened)) { _ in
            followLink()
        }
        .overlay {
            if let notice {
                VStack(spacing: Theme.px(16)) {
                    Text(notice)
                        .font(Theme.font(Theme.base))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: Theme.px(480))
                    Button(L("OK")) { self.notice = nil }
                        .buttonStyle(SoftPillStyle())
                }
                .padding(Theme.px(32))
                .background(Color(white: 17 / 255).opacity(0.96), in: .rect(cornerRadius: Theme.px(16)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(0.55).ignoresSafeArea())
                .onExitCommand { self.notice = nil }
            }
        }
    }

    private func open(_ id: YouTubeVideoID, metadata: YouTubeOEmbedMetadata? = nil) {
        let now = Date().timeIntervalSince1970
        let gate = InteractionGate.accepting(lastAcceptedAt: lastPlayOpenAt, now: now)
        guard gate.accepted else { return }
        lastPlayOpenAt = gate.nextStamp
        var version = VersionChoice(
            item: YouTubeItemBridge.item(
                for: id,
                name: metadata?.title,
                overview: metadata?.authorName,
                thumbnailURL: metadata?.thumbnailURL
            ),
            startMs: nil,
            mode: .straight
        )
        version.rememberYouTubeRecent = true
        version.recordYouTubeHistory = true
        choice = version
    }

    private func followLink() {
        guard let pending = DeepLink.takePending() else { return }
        switch DeepLinkParse.parse(pending) {
        case .invalid:
            notice = L("This link isn't valid.")
        case .missingContent:
            notice = L("This YouTube link doesn't contain a video ID.")
        case .ok(.youtube(let value)):
            guard let id = YouTubeURLParser.videoID(from: value) else {
                notice = L("This link isn't a valid YouTube video link.")
                return
            }
            open(id)
        case .ok:
            notice = L("Connect Stremio to open this link.")
        }
    }
}
