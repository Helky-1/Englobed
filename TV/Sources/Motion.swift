import EnglobeDCore
import SwiftUI

// MARK: - Motion (vidéoprojecteur : pas de boucle, pas de parallaxe, pas de particules)

/// Constantes d’animation centralisées. Toute animation UI passe par ici.
enum Motion {
    static let fast: TimeInterval = 0.15
    static let base: TimeInterval = 0.25
    static let slow: TimeInterval = 0.4

    /// Focus cartes / boutons.
    static let focusResponse: Double = 0.3
    static let focusDamping: Double = 0.8
    /// Apparition de contenu / rails.
    static let contentResponse: Double = 0.35
    static let contentDamping: Double = 0.9

    static let cardFocusScale: CGFloat = 1.06
    static let buttonFocusScale: CGFloat = 1.05

    static let staggerStep: TimeInterval = 0.035
    /// 8 par défaut ; 0 en mode Allégé ou Reduce Motion (profil calculé dans Preferences).
    static var staggerMax: Int { PerformanceRuntime.profile.staggerMax }

    /// Fondu croisé hero / wash (200–300 ms).
    static let hero: TimeInterval = 0.25
    /// Changement d’onglet / phase contenu (fondu, pas de slide).
    static let place: TimeInterval = 0.2
    /// Debounce focus → wash — assez long pour ne pas blur à chaque tick focus TV.
    static let heroDebounceMs: UInt64 = 350
    /// Délai min. avant squelette — évite un flash sur cache chaud.
    static let skeletonDelayMs: UInt64 = 180

    /// Délai stagger pour l’index visible (0…staggerMax-1) ; au-delà = immédiat.
    static func staggerDelay(for index: Int) -> TimeInterval {
        guard index >= 0, index < staggerMax else { return 0 }
        return TimeInterval(index) * staggerStep
    }

    /// `true` si le thermal state interdit les previews vidéo automatiques.
    static var thermalRestricted: Bool {
        switch ProcessInfo.processInfo.thermalState {
        case .serious, .critical: return true
        default: return false
        }
    }

    // MARK: Animations (sans accessibilité — préférer les helpers View)

    static var focusSpring: Animation {
        .spring(response: focusResponse, dampingFraction: focusDamping)
    }

    static var contentSpring: Animation {
        .spring(response: contentResponse, dampingFraction: contentDamping)
    }

    static func ease(_ duration: TimeInterval) -> Animation {
        .easeOut(duration: duration)
    }

    static func linear(_ duration: TimeInterval) -> Animation {
        .linear(duration: duration)
    }

    /// Focus : ressort, ou fondu court si reduce motion.
    static func focus(reduceMotion: Bool) -> Animation {
        reduceMotion ? ease(fast) : focusSpring
    }

    /// Contenu / rails : ressort, ou fondu si reduce motion.
    static func content(reduceMotion: Bool) -> Animation {
        reduceMotion ? ease(base) : contentSpring
    }

    /// Hero / wash crossfade. Durée lue sur le profil (≤ `fast` si allégé ou Reduce Motion).
    static func heroCrossfade(reduceMotion: Bool) -> Animation? {
        let seconds = PerformanceRuntime.profile.crossfadeSeconds
        return ease(reduceMotion ? min(seconds, fast) : seconds)
    }

    /// Onglet shell / phase ContentState — fondu court (encore plus court si reduce motion).
    static func placeCrossfade(reduceMotion: Bool) -> Animation {
        ease(reduceMotion ? fast : place)
    }

    /// Ouverture / fermeture card preview (élargissement 16:9) — ressort, ou fondu court.
    static func cardPreview(reduceMotion: Bool) -> Animation {
        reduceMotion ? ease(fast) : contentSpring
    }

    /// Sélection SoftPill / segments / onglets settings — snappy, pas de bounce.
    static func selection(reduceMotion: Bool) -> Animation {
        ease(reduceMotion ? fast : place)
    }
}

enum FocusLiftKind {
    case card
    case button
    case row

    var scale: CGFloat {
        switch self {
        case .card: return Motion.cardFocusScale
        case .button, .row: return Motion.buttonFocusScale
        }
    }

    var cornerRadius: CGFloat? {
        switch self {
        case .card: return Theme.px(8)
        case .row: return Theme.px(8)
        case .button: return nil
        }
    }
}

/// Zoom léger + ombre + liseré focus — unifié pour cartes, boutons, réglages, grilles.
struct FocusLiftModifier: ViewModifier {
    @Environment(\.isFocused) private var focused
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var kind: FocusLiftKind
    var radius: CGFloat? = nil
    /// `false` si le liseré est déjà dessiné ailleurs (rail / top tab).
    var showsRing = true

    func body(content: Content) -> some View {
        let scale = reduceMotion ? 1 : (focused ? kind.scale : 1)
        let shadowOpacity = focused && !reduceMotion ? 0.32 : 0.0
        content
            .scaleEffect(scale)
            .shadow(
                color: .black.opacity(shadowOpacity),
                radius: focused && !reduceMotion ? Theme.px(14) : 0,
                y: focused && !reduceMotion ? Theme.px(8) : 0
            )
            .modifier(OptionalFocusRing(enabled: showsRing, focused: focused, radius: radius ?? kind.cornerRadius))
            .animation(Motion.focus(reduceMotion: reduceMotion), value: focused)
    }
}

private struct OptionalFocusRing: ViewModifier {
    let enabled: Bool
    let focused: Bool
    let radius: CGFloat?

    func body(content: Content) -> some View {
        if enabled {
            content.focusRing(focused, radius: radius)
        } else {
            content
        }
    }
}

/// Apparition d’un élément de rail (fondu + léger décalage) — stagger borné aux 8 premiers.
struct RailAppearModifier: ViewModifier {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var appeared = false

    func body(content: Content) -> some View {
        let instant = reduceMotion || scenePhase != .active || Motion.staggerMax == 0
        let delay = instant ? 0 : Motion.staggerDelay(for: index)
        content
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || instant ? 0 : Theme.px(10))
            .onAppear {
                guard scenePhase == .active else {
                    appeared = true
                    return
                }
                if delay <= 0 || instant {
                    appeared = true
                    return
                }
                withAnimation(Motion.content(reduceMotion: false).delay(delay)) {
                    appeared = true
                }
            }
    }
}

/// Reveal hero fiche détail (fondu + léger lift) — pas de matchedGeometry (NavigationStack / TV).
struct HeroRevealModifier: ViewModifier {
    var delay: TimeInterval = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var appeared = false

    func body(content: Content) -> some View {
        content
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || reduceMotion ? 0 : Theme.px(14))
            .onAppear {
                guard scenePhase == .active else {
                    appeared = true
                    return
                }
                if reduceMotion {
                    appeared = true
                    return
                }
                withAnimation(Motion.content(reduceMotion: false).delay(delay)) {
                    appeared = true
                }
            }
    }
}

/// Rebond ponctuel d’icône (favori / vu) — une fois, pas de pulsation.
struct IconBounceModifier: ViewModifier {
    let trigger: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scale: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .onChange(of: trigger) { _, _ in
                guard !reduceMotion else { return }
                scale = 1.14
                withAnimation(Motion.contentSpring) { scale = 1 }
            }
    }
}

extension View {
    func focusLift(_ kind: FocusLiftKind = .card, radius: CGFloat? = nil, showsRing: Bool = true) -> some View {
        modifier(FocusLiftModifier(kind: kind, radius: radius, showsRing: showsRing))
    }

    func railAppear(index: Int) -> some View {
        modifier(RailAppearModifier(index: index))
    }

    /// Apparition hero (poster / méta / sections) sur la fiche titre.
    func heroReveal(delay: TimeInterval = 0) -> some View {
        modifier(HeroRevealModifier(delay: delay))
    }

    func iconBounce(trigger: Bool) -> some View {
        modifier(IconBounceModifier(trigger: trigger))
    }
}

/// Reads focus inside a button style, where only a view can.
struct Focused<Content: View>: View {
    @Environment(\.isFocused) private var focused
    let content: (Bool) -> Content
    var body: some View { content(focused) }
}

/// The web app's ring, round a capsule or any rounded shape, just outside it.
struct FocusRing: ViewModifier {
    let focused: Bool
    var radius: CGFloat? = nil

    func body(content: Content) -> some View {
        content.overlay {
            if focused {
                Group {
                    if let radius {
                        RoundedRectangle(cornerRadius: radius + Theme.ringOffset, style: .continuous)
                            .stroke(Theme.ring, lineWidth: Theme.ringWidth)
                    } else {
                        Capsule().stroke(Theme.ring, lineWidth: Theme.ringWidth)
                    }
                }
                .padding(-(Theme.ringOffset + Theme.ringWidth / 2))
            }
        }
    }
}

extension View {
    func focusRing(_ focused: Bool, radius: CGFloat? = nil) -> some View {
        modifier(FocusRing(focused: focused, radius: radius))
    }
}
