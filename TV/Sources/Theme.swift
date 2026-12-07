import EnglobeDCore
import SwiftUI
import UIKit

/// The web app's look (packages/ui/theme.css, packages/web/src/styles.css), at a TV's scale:
/// the web app lays a TV out at 1280 × 720, and tvOS lays out at 1920 × 1080 points,
/// so every size here is the web app's CSS pixels × 1.5.
enum Theme {
    static let scale: CGFloat = 1.5

    /// CSS pixels to points.
    static func px(_ value: CGFloat) -> CGFloat { value * scale }

    /// The docked rail's width, which pages start beside and the hero's art runs under; nothing
    /// with the tabs across the top (Navigation: Top bar).
    /// With the top bar, a margin, so pages line up with its logo rather than meeting the screen's edge.
    /// Mis en cache — pas de `UserDefaults` dans le `body` ; invalider via `refreshNavigationInsets()`.
    static var railInset: CGFloat { navigationIsTop ? px(32) : px(80) }
    /// The tabs' height across the top, which pages start below.
    static var topBarInset: CGFloat { navigationIsTop ? px(64) : 0 }

    private static var navigationIsTop: Bool = Preferences.string(.tvNavigation) == "top"

    /// Appeler quand `interface.tvNavigation` change (Preferences).
    static func refreshNavigationInsets() {
        navigationIsTop = Preferences.string(.tvNavigation) == "top"
    }

    /// The page's colour; the theme's background where the web app's theme set one.
    static var background: Color { custom.background ?? Color(red: 7 / 255, green: 7 / 255, blue: 7 / 255) }
    /// `--ring`, brand-400: the one focus mark everywhere, a step lighter than the accent.
    static var ring: Color { custom.ring ?? Color(red: 159 / 255, green: 146 / 255, blue: 255 / 255) }
    static var brand500: Color { custom.accent ?? Color(red: 97 / 255, green: 82 / 255, blue: 223 / 255) }

    /// The web app's theme colours (Settings > Theme), applied as the app starts and when they change.
    struct Custom: Equatable {
        var accent: Color?
        var ring: Color?
        var background: Color?
    }

    private(set) static var custom = Custom()

    /// Sets the theme from the synced `#rrggbb` colours; nil keeps the default.
    static func apply(accent: String?, background: String?) {
        // The web app takes a colour typed without its #.
        let hex = { (text: String) in JSON.color(text.hasPrefix("#") ? text : "#" + text) }
        let accentColor = accent.flatMap(hex)
        custom = Custom(
            accent: accentColor.map(Color.init),
            // brand-400 to the accent's 500: a third of the way to white.
            ring: accentColor.map { Color($0.mixed(with: .white, by: 0.35)) },
            background: background.flatMap(hex).map(Color.init)
        )
    }
    // Contraste WCAG (voir `ContrastRatioTests`) : corps ≥ 4,5:1 ; éléments ≥ 3:1
    // sur `#070707`, `gray800`, `gray900`.
    static let gray200 = Color(white: 209 / 255) // corps / labels
    static let gray300 = Color(white: 202 / 255) // corps secondaire
    static let gray400 = Color(white: 143 / 255) // méta / libellés (≥ 4,5:1)
    /// Séparateurs / puces uniquement — pas de texte (seuil large 3:1, pas AA corps).
    static let gray500 = Color(white: 110 / 255)
    static let gray700 = Color(white: 54 / 255)
    static let gray800 = Color(white: 28 / 255) // surface carte
    static let gray900 = Color(white: 16 / 255) // surface enfoncée
    static let star = Color(red: 250 / 255, green: 204 / 255, blue: 21 / 255)

    /// Focus rings are 3 px on a TV, outside what they ring, 2 px off it.
    static let ringWidth = px(3)
    static let ringOffset = px(2)

    enum Weight { case regular, medium, semibold, bold, extrabold }

    /// Inter, bundled, by PostScript name so each weight resolves exactly; sizes in CSS pixels.
    static func font(_ size: CGFloat, _ weight: Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .regular: name = "Inter-Regular"
        case .medium: name = "Inter-Medium"
        case .semibold: name = "Inter-SemiBold"
        case .bold: name = "Inter-Bold"
        case .extrabold: name = "Inter-ExtraBold"
        }
        return .custom(name, fixedSize: px(size))
    }

    /// SF Symbol — Inter ne porte pas les glyphes ; taille en CSS px comme `font`.
    static func symbol(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: px(size), weight: weight)
    }

    /// Chiffres / codes (pairing, diagnostics) — monospaced système, taille CSS px.
    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: px(size), weight: weight, design: .monospaced)
    }

    // Tailwind → points après `font` (`px` × 1,5). HIG tvOS : corps ~29 pt, légendes ≥ 23 pt.
    // xs = 22 pt (tertiaire seul) ; sm/base = 28,5 pt (texte utile) ; lg+ au-dessus du corps.
    static let xs: CGFloat = 14.7
    static let sm: CGFloat = 19
    static let base: CGFloat = 19
    static let lg: CGFloat = 21
    static let xl: CGFloat = 22
    static let xl2: CGFloat = 24
    static let xl3: CGFloat = 30
}

// MARK: - Profil de coût (miroir du calcul unique dans Preferences)

/// Lu par le cache d’images, le prefetch EPG et `Motion`, qui n’ont pas l’environnement SwiftUI.
enum PerformanceRuntime {
    static var profile = PerformanceProfile.make(light: false, thermalSerious: false, reduceMotion: false)
}

private struct PerformanceProfileKey: EnvironmentKey {
    static let defaultValue = PerformanceProfile.make(light: false, thermalSerious: false, reduceMotion: false)
}

extension EnvironmentValues {
    var performanceProfile: PerformanceProfile {
        get { self[PerformanceProfileKey.self] }
        set { self[PerformanceProfileKey.self] = newValue }
    }
}

/// Pousse le profil calculé par Preferences. Ne vide aucun cache et ne relance aucun réseau.
struct PerformanceProfileBinder: ViewModifier {
    @Environment(Preferences.self) private var prefs
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var thermalTick = 0

    func body(content: Content) -> some View {
        let profile = prefs.performanceProfile(reduceMotion: reduceMotion)
        let _ = thermalTick
        content
            .environment(\.performanceProfile, profile)
            .onAppear { PerformanceRuntime.profile = profile }
            .onChange(of: profile) { _, next in
                PerformanceRuntime.profile = next
            }
            .onReceive(NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)) { _ in
                thermalTick &+= 1
                PerformanceRuntime.profile = prefs.performanceProfile(reduceMotion: reduceMotion)
            }
    }
}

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

/// The white pill a hero's or title's main action is: `Play`, `Resume from …`.
struct PrimaryPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Focused { _ in
            configuration.label
                .font(Theme.font(Theme.sm, .medium))
                .foregroundStyle(.black)
                .padding(.horizontal, Theme.px(20))
                .frame(height: Theme.px(48))
                .background(.white, in: Capsule())
                .focusLift(.button)
                .opacity(configuration.isPressed ? 0.8 : 1)
        }
    }
}

/// An outlined pill beside the main one: `More info`, `Trailer`.
struct SecondaryPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .font(Theme.font(Theme.sm, .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, Theme.px(18))
                .frame(height: Theme.px(48))
                .background(focused ? Color.white.opacity(0.12) : Color.black.opacity(0.25), in: Capsule())
                .overlay { Capsule().stroke(Theme.gray700, lineWidth: Theme.px(1)) }
                .focusLift(.button)
                .opacity(configuration.isPressed ? 0.8 : 1)
        }
    }
}

/// A gray pill for secondary actions (disconnect, clear, cancel) — et filtres sélectionnables.
struct SoftPillStyle: ButtonStyle {
    var selected = false

    func makeBody(configuration: Configuration) -> some View {
        SoftPillLabel(
            label: configuration.label,
            isPressed: configuration.isPressed,
            selected: selected
        )
    }
}

private struct SoftPillLabel: View {
    let label: ButtonStyleConfiguration.Label
    let isPressed: Bool
    let selected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isFocused) private var focused

    var body: some View {
        label
            .font(Theme.font(Theme.sm, .medium))
            .foregroundStyle(selected || focused ? Color.white : Theme.gray200)
            .padding(.horizontal, Theme.px(13))
            // Corps 28,5 pt : hauteur CSS 40 pour éviter la coupe verticale.
            .frame(height: Theme.px(40))
            .background(selected ? Color.white.opacity(0.18) : Theme.gray800, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(Color.white.opacity(selected ? 0.28 : 0), lineWidth: Theme.px(1))
            }
            .focusLift(.button)
            .opacity(isPressed ? 0.8 : 1)
            .animation(Motion.selection(reduceMotion: reduceMotion), value: selected)
    }
}

/// A round outlined icon button, as a title's actions are.
struct CircleIconStyle: ButtonStyle {
    var active = false
    /// Libellé 24 pt sous l’icône au focus (accessibilité TV).
    var caption: String? = nil

    func makeBody(configuration: Configuration) -> some View {
        CircleIconLabel(
            label: configuration.label,
            isPressed: configuration.isPressed,
            active: active,
            caption: caption
        )
    }
}

private struct CircleIconLabel: View {
    let label: ButtonStyleConfiguration.Label
    let isPressed: Bool
    let active: Bool
    let caption: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isFocused) private var focused

    var body: some View {
        VStack(spacing: Theme.px(6)) {
            label
                .font(Theme.symbol(18, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: Theme.px(40), height: Theme.px(40))
                .background {
                    Circle().fill(
                        active
                            ? Color.white.opacity(0.18)
                            : (focused ? Color.white.opacity(0.12) : Color.white.opacity(0.06))
                    )
                }
                .overlay {
                    Circle().stroke(Theme.gray700, lineWidth: Theme.px(1))
                }
                .focusLift(.button)
            if let caption {
                Text(caption)
                    .font(Theme.font(Theme.sm, .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .opacity(focused ? 1 : 0)
                    .accessibilityHidden(true)
            }
        }
        .opacity(isPressed ? 0.8 : 1)
        .animation(Motion.selection(reduceMotion: reduceMotion), value: active)
        .animation(Motion.focus(reduceMotion: reduceMotion), value: focused)
        .modifier(OptionalAccessibilityLabel(caption))
    }
}

private struct OptionalAccessibilityLabel: ViewModifier {
    let caption: String?
    init(_ caption: String?) { self.caption = caption }

    func body(content: Content) -> some View {
        if let caption {
            content.accessibilityLabel(Text(caption))
        } else {
            content
        }
    }
}

/// A picture that takes focus: the ring goes round it, outside, so none of it is hidden.
struct CardStyle: ButtonStyle {
    var radius: CGFloat = Theme.px(8)

    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .focusLift(.card, radius: radius)
                .opacity(configuration.isPressed ? 0.85 : 1)
                // Au-dessus des voisines pendant le focusLift (grilles LazyVGrid serrées).
                .zIndex(focused ? 1 : 0)
        }
    }
}

/// A row in a list or sheet: a soft fill when focused, ringed.
struct RowStyle: ButtonStyle {
    var radius: CGFloat = Theme.px(12)
    /// Focus de la rangée (aide réglages). `nil` = comportement inchangé.
    var onFocus: ((Bool) -> Void)? = nil

    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .background(
                    focused ? Color.white.opacity(0.08) : Color.white.opacity(0.03),
                    in: .rect(cornerRadius: radius)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: radius)
                        .stroke(Color.white.opacity(0.08), lineWidth: Theme.px(1))
                }
                .focusLift(.row, radius: radius)
                .opacity(configuration.isPressed ? 0.85 : 1)
                .onAppear { if focused { onFocus?(true) } }
                .onChange(of: focused) { _, on in onFocus?(on) }
        }
    }
}

/// Puce méta typée — évite `AnyView` (diff SwiftUI opaque).
enum MetaChip: Hashable, Identifiable {
    case text(String)
    case ratingBadge(String)
    case star(Double)

    var id: String {
        switch self {
        case .text(let value): return "t:\(value)"
        case .ratingBadge(let value): return "r:\(value)"
        case .star(let value): return "s:\(value)"
        }
    }
}

/// Dots between a title's facts: `2025 • ★ 8.3 • Drama, Crime`.
struct MetaLine: View {
    let chips: [MetaChip]

    var body: some View {
        HStack(spacing: Theme.px(10)) {
            // Une racine par chip (dot + label) — évite un nombre variable de vues dans le ForEach.
            ForEach(Array(chips.indices), id: \.self) { index in
                let chip = chips[index]
                HStack(spacing: Theme.px(10)) {
                    if index > 0 {
                        Circle().fill(Theme.gray500).frame(width: Theme.px(4), height: Theme.px(4))
                    }
                    chipView(chip)
                }
            }
        }
    }

    @ViewBuilder
    private func chipView(_ chip: MetaChip) -> some View {
        switch chip {
        case .text(let value):
            Text(value)
        case .ratingBadge(let value):
            Text(value)
                .font(Theme.font(Theme.xs))
                .padding(.horizontal, Theme.px(6))
                .padding(.vertical, Theme.px(1))
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.px(4))
                        .stroke(.white.opacity(0.3), lineWidth: Theme.px(1))
                }
        case .star(let score):
            HStack(spacing: Theme.px(4)) {
                Image(systemName: "star.fill").foregroundStyle(Theme.star).font(Theme.symbol(12))
                Text(score, format: .number.precision(.fractionLength(1)))
            }
        }
    }
}

/// Barre de progression 0…100 — `scaleEffect` (pas de `GeometryReader` par cellule).
struct PlaybackProgressBar: View {
    /// Pourcentage 0…100.
    var progress: Double
    var height: CGFloat = Theme.px(4)
    var capsule = false

    private var fraction: CGFloat {
        CGFloat(min(max(progress / 100, 0), 1))
    }

    var body: some View {
        Group {
            if capsule {
                Capsule().fill(.white.opacity(0.15))
                    .overlay(alignment: .leading) {
                        Capsule().fill(Theme.brand500)
                            .scaleEffect(x: fraction, y: 1, anchor: .leading)
                    }
                    .clipShape(Capsule())
            } else {
                Rectangle().fill(.white.opacity(0.25))
                    .overlay(alignment: .leading) {
                        Rectangle().fill(Theme.brand500)
                            .scaleEffect(x: fraction, y: 1, anchor: .leading)
                    }
                    .clipped()
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue(Text("\(Int((fraction * 100).rounded())) %"))
    }
}

/// The EnglobeD mark, white.
struct BrandLogo: View {
    var height: CGFloat = Theme.px(32)

    var body: some View {
        Image("Logo")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(height: height)
    }
}

private extension UIColor {
    func mixed(with other: UIColor, by share: CGFloat) -> UIColor {
        var (r1, g1, b1, a1): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        var (r2, g2, b2, a2): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * share, green: g1 + (g2 - g1) * share,
                       blue: b1 + (b2 - b1) * share, alpha: a1 + (a2 - a1) * share)
    }
}
