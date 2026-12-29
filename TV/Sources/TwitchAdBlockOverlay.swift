import SwiftUI
import TwitchKit

/// État anti-pub Twitch isolé — l’UI n’observe que ça, pas tout le `PlayerModel`.
@MainActor
final class TwitchAdBlockState: ObservableObject {
    @Published private(set) var isBlocking = false
    @Published private(set) var rollType: String?
    /// Mode VOD-delay actif (pas d’écran noir pub ; badge latence masqué en UI).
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if state.isBlocking {
                ZStack {
                    Color.black
                    VStack(spacing: EnglobedDesign.space16) {
                        Text(adTitle)
                            .font(EnglobedDesign.font(.title3, .semibold))
                            .foregroundStyle(EnglobedDesign.primaryText)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(L("Le live reprend automatiquement."))
                            .font(EnglobedDesign.font(.body, .medium))
                            .foregroundStyle(EnglobedDesign.secondaryText)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(EnglobedDesign.space40)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(adTitle)
                }
                .ignoresSafeArea()
                .transition(.opacity)
                .allowsHitTesting(false)
            }
        }
        .animation(
            EnglobedDesign.animation(reduceMotion: reduceMotion, duration: EnglobedDesign.fadeFast),
            value: state.isBlocking
        )
        // Badge « Live −N s » volontairement masqué : le mode delay reste actif via `isDelayMode`.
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
