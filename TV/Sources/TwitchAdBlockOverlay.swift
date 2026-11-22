import SwiftUI
import TwitchKit

/// État anti-pub Twitch isolé — l’UI n’observe que ça, pas tout le `PlayerModel`.
@MainActor
final class TwitchAdBlockState: ObservableObject {
    @Published private(set) var isBlocking = false
    @Published private(set) var rollType: String?
    /// Mode VOD-delay actif (badge latence, pas d’écran noir).
    @Published private(set) var isDelayMode = false
    @Published private(set) var delaySeconds: Int = 32

    func apply(_ result: TwitchAdProbeResult) {
        let blocking = result.isPlayingAd
        if isBlocking != blocking {
            isBlocking = blocking
        }
        if rollType != result.rollType {
            rollType = result.rollType
        }
    }

    func setDelayMode(enabled: Bool, seconds: Int = 32) {
        if isDelayMode != enabled { isDelayMode = enabled }
        if delaySeconds != seconds { delaySeconds = seconds }
        if enabled {
            // Pas d’overlay pub plein écran en mode delay.
            if isBlocking { isBlocking = false }
            if rollType != nil { rollType = nil }
        }
    }

    func clear() {
        if isBlocking { isBlocking = false }
        if rollType != nil { rollType = nil }
        if isDelayMode { isDelayMode = false }
    }
}

/// Couverture plein écran pendant une pub stitchée (mute géré par le player).
struct TwitchAdBlockOverlay: View {
    @ObservedObject var state: TwitchAdBlockState

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if state.isBlocking {
                    ZStack {
                        Color.black
                        VStack(spacing: Theme.px(12)) {
                            Text(adTitle)
                                .font(Theme.font(Theme.lg, .semibold))
                                .foregroundStyle(.white)
                            Text(L("Le live reprend automatiquement."))
                                .font(Theme.font(Theme.base, .medium))
                                .foregroundStyle(.white.opacity(0.72))
                        }
                        .padding(Theme.px(32))
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(adTitle)
                    }
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .allowsHitTesting(false)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: state.isBlocking)

            if state.isDelayMode, !state.isBlocking {
                TwitchVodDelayBadge(seconds: state.delaySeconds)
                    .padding(.top, Theme.px(48))
                    .padding(.trailing, Theme.px(48))
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: state.isDelayMode)
    }

    private var adTitle: String {
        switch state.rollType {
        case "preroll":
            return L("Publicité Twitch (début)…")
        case "midroll":
            return L("Publicité Twitch…")
        default:
            return L("Publicité Twitch…")
        }
    }
}

/// Pastille discrète : lecture ~N s derrière le live (anti-pub VOD-delay).
private struct TwitchVodDelayBadge: View {
    let seconds: Int

    var body: some View {
        Text(L("Live −%d s", seconds))
            .font(Theme.font(Theme.sm, .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, Theme.px(14))
            .padding(.vertical, Theme.px(8))
            .background(Capsule().fill(Color.black.opacity(0.72)))
            .accessibilityLabel(L("Lecture retardée de %d secondes pour éviter les publicités", seconds))
    }
}
