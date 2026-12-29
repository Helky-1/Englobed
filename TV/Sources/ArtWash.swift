import Observation
import SwiftUI

// Background from artwork, after the web app's (components/shell/art-wash.tsx): with it on, the whole
// app's background is the art of the title you're on, blurred and darkened, fading from one title to
// the next. The hero's title sets it on Home, a title's page on its page, and the version list.

/// Réglages carte / poster — valeurs Equatable injectées, pas tout `Preferences`.
struct CardChromeSettings: Equatable {
    var posterSize: String
    var posterLines: Set<String>
    var cardPreviews: Bool
    var cardTrailers: Bool
    var trailerSound: Bool
    var blurSpoilers: Bool
    var lightMode: Bool

    static let defaults = CardChromeSettings(
        posterSize: "small",
        posterLines: ["title", "year"],
        cardPreviews: true,
        cardTrailers: true,
        trailerSound: true,
        blurSpoilers: false,
        lightMode: false
    )

    init(
        posterSize: String,
        posterLines: Set<String>,
        cardPreviews: Bool,
        cardTrailers: Bool,
        trailerSound: Bool,
        blurSpoilers: Bool,
        lightMode: Bool
    ) {
        self.posterSize = posterSize
        self.posterLines = posterLines
        self.cardPreviews = cardPreviews
        self.cardTrailers = cardTrailers
        self.trailerSound = trailerSound
        self.blurSpoilers = blurSpoilers
        self.lightMode = lightMode
    }

    @MainActor
    init(prefs: Preferences) {
        posterSize = prefs.posterSize
        posterLines = prefs.posterLines
        cardPreviews = prefs.cardPreviews
        cardTrailers = prefs.cardTrailers
        trailerSound = prefs.trailerSound
        blurSpoilers = prefs.blurSpoilers
        lightMode = prefs.flag("interface.lightMode", false)
    }
}

/// Focus carte → ArtWash sans closure dans l’environnement (évite invalidation large).
struct CardFocusedAction: Equatable {
    static let noop = CardFocusedAction()

    private weak var wash: ArtWash?

    init(wash: ArtWash? = nil) {
        self.wash = wash
    }

    @MainActor
    func callAsFunction(_ item: Item) {
        wash?.show(item)
    }

    static func == (lhs: CardFocusedAction, rhs: CardFocusedAction) -> Bool {
        lhs.wash === rhs.wash
    }
}

extension EnvironmentValues {
    @Entry var cardChrome: CardChromeSettings = .defaults
    @Entry var cardFocusedAction: CardFocusedAction = .noop
    /// Onglet shell visible — les pages montées mais cachées gèlent leurs tâches lourdes.
    @Entry var isShellPlaceActive: Bool = true
}

/// Pousse `cardChrome` + `cardFocusedAction` depuis les stores racine (une seule fois par changement utile).
private struct CardChromeInjector: ViewModifier {
    @Environment(Preferences.self) private var prefs
    @Environment(ArtWash.self) private var wash

    func body(content: Content) -> some View {
        content
            .environment(\.cardChrome, CardChromeSettings(prefs: prefs))
            .environment(\.cardFocusedAction, CardFocusedAction(wash: wash))
    }
}

extension View {
    func cardChromeEnvironment() -> some View {
        modifier(CardChromeInjector())
    }
}

@Observable
@MainActor
final class ArtWash {
    /// The title whose art the background is, the last one set.
    private(set) var item: Item?
    /// Suspend crossfades (app background / player plein écran).
    var animationsEnabled = true

    @ObservationIgnored private var debounceTask: Task<Void, Never>?

    func show(_ next: Item) {
        guard next.id != item?.id else { return }
        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(Motion.heroDebounceMs))
            guard !Task.isCancelled, let self else { return }
            self.item = next
        }
    }

    /// Applique immédiatement (fiche détail) — le debounce reste pour le survol de cartes.
    func showImmediate(_ next: Item) {
        debounceTask?.cancel()
        guard next.id != item?.id else { return }
        item = next
    }
}

/// The background behind every page: the wash where it's on and set, else the page colour.
struct WashBackground: View {
    @Environment(Preferences.self) private var prefs
    @Environment(ArtWash.self) private var wash
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.performanceProfile) private var performance
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let animate = wash.animationsEnabled && scenePhase == .active
        ZStack {
            EnglobedDesign.background
            if prefs.flag("artBackground", false), let item = wash.item {
                if reduceTransparency {
                    // Fonds opaques à la place du flou (reduce transparency).
                    Theme.gray900
                        .overlay { Color.black.opacity(0.55) }
                        .id(item.id)
                        .transition(.opacity)
                } else {
                    let art = RemoteImage(
                        url: ArtURL.backdrop(item, height: 360)
                            ?? ArtURL.still(item, height: 360),
                        targetSize: CGSize(width: Theme.px(640), height: Theme.px(360))
                    )
                    if performance.washBlur {
                        art
                            // Flou statique (pas animé) — perf Apple TV / projecteur.
                            .blur(radius: Theme.px(40), opaque: true)
                            .overlay { Color.black.opacity(0.4) }
                            // Un calque GPU : évite de re-rasterizer le blur à chaque frame focus.
                            .drawingGroup(opaque: true)
                            .id(item.id)
                            .transition(.opacity)
                    } else {
                        art
                            .overlay { Color.black.opacity(0.4) }
                            .id(item.id)
                            .transition(.opacity)
                    }
                }
            }
        }
        .animation(
            animate ? Motion.heroCrossfade(reduceMotion: reduceMotion) : nil,
            value: wash.item?.id
        )
        .ignoresSafeArea()
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                wash.animationsEnabled = false
            } else {
                wash.animationsEnabled = true
            }
        }
    }
}

extension View {
    /// Makes `item` the background from artwork while this view shows.
    func washed(by item: Item) -> some View {
        modifier(Washed(item: item))
    }
}

private struct Washed: ViewModifier {
    @Environment(ArtWash.self) private var wash
    let item: Item

    func body(content: Content) -> some View {
        content
            .onAppear { wash.showImmediate(item) }
            .onChange(of: item.id) { _, _ in wash.showImmediate(item) }
    }
}
