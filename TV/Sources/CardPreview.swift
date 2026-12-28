import AVFoundation
import SwiftUI
import YouTubeKit

// Card previews, after the web app's (components/media/card-preview.tsx): focus resting on a poster
// in a row opens it out into a wide card with the title's artwork and details, and a moment later its
// trailer plays in it. Upstream's TV timings: 1.2 s of rest to open, 1.5 s more before the trailer.

enum CardPreviewTiming {
    static let rest: Duration = .milliseconds(1200)
    static let trailer: Duration = .milliseconds(1500)
}

/// Un seul resolve YouTube / AVPlayer actif à la fois — annule le précédent au blur / autre focus.
/// Exception volontaire : cette preview inline garde AVPlayer ; le plein écran passe par AetherEngine.
@MainActor
enum CardPreviewTrailerGate {
    private static var generation: UInt64 = 0

    static func begin() -> UInt64 {
        generation &+= 1
        return generation
    }

    static func isCurrent(_ token: UInt64) -> Bool {
        token == generation
    }

    static func cancel() {
        generation &+= 1
    }
}

/// The opened card: the backdrop with the logo or title and the year, rating and genres over it,
/// then the trailer over all of it once it plays.
struct CardPreview: View {
    @Environment(\.cardChrome) private var chrome
    @Environment(MusicPlaybackSession.self) private var musicPlayback
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let item: Item

    @State private var player: AVPlayer?
    @State private var playing = false
    @State private var trailerToken: UInt64 = 0
    /// Logo / méta : léger fade-in après l’ouverture (désactivé si reduce motion).
    @State private var metaShown = false

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .bottomLeading) {
                // Backdrop à hauteur réelle (pas 2×) — moins de decode / mémoire au focus.
                RemoteImage(
                    url: ArtURL.backdrop(item, height: Int(size.height))
                        ?? ArtURL.still(item, height: Int(size.height)),
                    targetSize: size
                )
                .frame(width: size.width, height: size.height)
                LinearGradient(colors: [.black.opacity(0.85), .clear], startPoint: .bottom, endPoint: .center)
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                    titleContent(size: size)
                    Text(metadata)
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.secondaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(EnglobedTheme.Design.space16)
                .opacity(metaShown ? 1 : 0)
                .offset(y: metaShown || reduceMotion ? 0 : EnglobedTheme.Design.space8)
                if let player {
                    TrailerLayer(player: player)
                        .frame(width: size.width, height: size.height)
                        .opacity(playing ? 1 : 0)
                        .animation(Motion.ease(reduceMotion ? Motion.fast : Motion.slow), value: playing)
                }
            }
            .frame(width: size.width, height: size.height)
            .onAppear {
                guard !reduceMotion else {
                    metaShown = true
                    return
                }
                withAnimation(Motion.content(reduceMotion: false).delay(0.05)) {
                    metaShown = true
                }
            }
            .task(id: item.id) { await startTrailer() }
            .onChange(of: musicPlayback.model?.request.id) { _, requestID in
                if requestID != nil {
                    stopTrailer()
                }
            }
            .onDisappear {
                stopTrailer()
                metaShown = false
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func titleContent(size: CGSize) -> some View {
        Group {
            if let logo = ArtURL.logo(item, width: Int(size.width * 1.2)) {
                CachedImage(url: logo, targetSize: size) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxWidth: size.width * 0.6, maxHeight: 66, alignment: .leading)
                            .accessibilityLabel(Text(item.name ?? item.displayTitle))
                    case .empty, .failure:
                        titleText(size: size)
                    }
                }
            } else {
                titleText(size: size)
            }
        }
    }

    private func titleText(size: CGSize) -> some View {
        Text(item.isEpisode ? (item.seriesName ?? item.displayTitle) : (item.name ?? ""))
            .font(EnglobedTheme.Design.font(.title3, .bold))
            .foregroundStyle(EnglobedTheme.Design.primaryText)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: size.width * 0.75, alignment: .leading)
    }

    private var metadata: String {
        var parts: [String] = []
        if item.isEpisode {
            parts.append(item.displayTitle)
        } else if let year = item.productionYear {
            parts.append(String(year))
        }
        if let score = item.communityRating, score > 0 {
            parts.append(String(format: "★ %.1f", score))
        }
        if let genres = item.genres, !genres.isEmpty {
            parts.append(genres.prefix(3).joined(separator: ", "))
        }
        return parts.joined(separator: " · ")
    }

    /// The title's first trailer, after a moment, muted unless Trailer sound is on.
    private func startTrailer() async {
        guard musicPlayback.model == nil, chrome.cardTrailers, PerformanceRuntime.profile.cardTrailers else { return }
        let token = CardPreviewTrailerGate.begin()
        trailerToken = token
        try? await Task.sleep(for: CardPreviewTiming.trailer)
        guard !Task.isCancelled, CardPreviewTrailerGate.isCurrent(token),
              musicPlayback.model == nil, PerformanceRuntime.profile.cardTrailers else { return }
        guard let asset = await trailerAsset(item.remoteTrailers ?? []) else { return }
        guard CardPreviewTrailerGate.isCurrent(token), musicPlayback.model == nil else { return }
        let next = AVPlayer(playerItem: AVPlayerItem(asset: asset))
        next.isMuted = !chrome.trailerSound
        next.play()
        player = next
        // Shown once frames are coming, so the artwork doesn't blink to black first.
        while !Task.isCancelled, CardPreviewTrailerGate.isCurrent(token), next.timeControlStatus != .playing {
            if next.currentItem?.status == .failed { break }
            try? await Task.sleep(for: .milliseconds(150))
        }
        guard !Task.isCancelled, CardPreviewTrailerGate.isCurrent(token) else { return }
        guard next.currentItem?.status != .failed else {
            next.pause()
            player = nil
            playing = false
            return
        }
        playing = true
    }

    private func stopTrailer() {
        CardPreviewTrailerGate.cancel()
        player?.pause()
        player = nil
        playing = false
    }

    private func trailerAsset(_ trailers: [RemoteTrailer]) async -> AVURLAsset? {
        for trailer in trailers {
            if let id = trailer.youTubeId {
                // A failed YouTube resolve must try the next trailer, never fall back
                // to the watch-page HTML URL carried by this same candidate.
                guard let stream = await YouTube.resolve(id), let url = URL(string: stream.url) else {
                    continue
                }
                var options: [String: Any] = [:]
                if !stream.httpHeaders.isEmpty {
                    // AVURLAssetHTTPHeaderFieldsKey is unavailable on tvOS; use its raw string value.
                    options["AVURLAssetHTTPHeaderFields"] = stream.httpHeaders
                }
                return AVURLAsset(url: url, options: options)
            } else if let text = trailer.url, YouTubeURLParser.isYouTubeURL(text) {
                // A malformed YouTube reference is not a direct HTTP trailer.
                continue
            } else if let text = trailer.url, text.lowercased().hasPrefix("http"), let url = URL(string: text) {
                return AVURLAsset(url: url)
            }
        }
        return nil
    }
}

/// An AVPlayer's picture, filling its frame.
private struct TrailerLayer: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> LayerView {
        let view = LayerView()
        view.playerLayer.videoGravity = .resizeAspectFill
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ view: LayerView, context: Context) {
        view.playerLayer.player = player
    }

    final class LayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
