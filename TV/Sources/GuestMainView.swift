import EnglobeDCore
import SwiftUI
import YouTubeKit

/// Stremio-free entry shell. Only the YouTube link player and the route back
/// to Stremio sign-in are exposed; Stremio pages are never mounted in this mode.
struct GuestMainView: View {
    @Environment(Session.self) private var session
    @State private var choice: VersionChoice?
    @State private var path = NavigationPath()
    @State private var notice: GuestNotice?
    @State private var lastPlayOpenAt: TimeInterval?
    @Namespace private var noticeScope

    var body: some View {
        ZStack {
            WelcomeBackground()
            VStack(spacing: 0) {
                HStack(spacing: EnglobedDesign.space16) {
                    BrandLogo(height: 48)
                    Spacer()
                    Button(L("Connect Stremio")) {
                        session.leaveGuestMode()
                    }
                    .font(EnglobedDesign.font(.body, .semibold))
                    .padding(.horizontal, EnglobedDesign.space24)
                    .padding(.vertical, EnglobedDesign.space8)
                    .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .glass))
                }
                .padding(.bottom, EnglobedDesign.space24)

                NavigationStack(path: $path) {
                    YouTubeLinkView()
                        .routes()
                        .toolbar(.hidden, for: .navigationBar)
                }
                .environment(\.openRoute, { route in path.append(route) })
            }
        }
        .playFlow($choice)
        .task(id: "deep-link-bootstrap") { followLink() }
        .onReceive(NotificationCenter.default.publisher(for: DeepLink.opened)) { _ in
            followLink()
        }
        .fullScreenCover(item: $notice) { notice in
            SettingsPanel(done: { self.notice = nil }, usesGlass: false, maxWidth: 800) {
                VStack(spacing: EnglobedDesign.space24) {
                    Text(notice.message)
                        .font(EnglobedDesign.font(.body))
                        .foregroundStyle(EnglobedDesign.primaryText)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 640)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(L("OK")) { self.notice = nil }
                        .font(EnglobedDesign.font(.body, .semibold))
                        .padding(.horizontal, EnglobedDesign.space24)
                        .padding(.vertical, EnglobedDesign.space8)
                        .buttonStyle(RefonteCommandButtonStyle(shape: .capsule, appearance: .prominent))
                        .prefersDefaultFocus(true, in: noticeScope)
                }
            }
            .focusScope(noticeScope)
            .presentationBackground(.clear)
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
            notice = GuestNotice(message: L("This link isn't valid."))
        case .missingContent:
            notice = GuestNotice(message: L("This YouTube link doesn't contain a video ID."))
        case .ok(.youtube(let value)):
            guard let id = YouTubeURLParser.videoID(from: value) else {
                notice = GuestNotice(message: L("This link isn't a valid YouTube video link."))
                return
            }
            open(id)
        case .ok:
            notice = GuestNotice(message: L("Connect Stremio to open this link."))
        }
    }
}
