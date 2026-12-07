import EnglobeDCore
import SwiftUI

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
