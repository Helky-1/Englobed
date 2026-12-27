import AetherEngineFeatures
import CoreGraphics
import Foundation
import Observation
import SwiftUI

/// One engine for the app's life, as AetherEngine is built to be reused across titles.
@MainActor
enum SharedEngine {
    private static var cached: AetherEngine?
    private static var cachedError: Error?

    /// Crée ou renvoie le moteur partagé. Échec → erreur (pas de crash).
    static func resolve() throws -> AetherEngine {
        if let cached { return cached }
        if let cachedError { throw cachedError }
        do {
            let engine = try AetherEngine()
            // Nothing else here plays sound, so the session is released when playback ends.
            engine.deactivatesAudioSessionOnStop = true
            cached = engine
            return engine
        } catch {
            cachedError = error
            throw error
        }
    }
}

/// Horloge lecture isolée — seule la barre / labels s’abonnent (pas toute la chrome à ~4 Hz).
@Observable
@MainActor
final class PlayerClock {
    var position: Double = 0
    var duration: Double = 0
    var buffered: Double = 0

    func setPosition(_ time: Double, force: Bool = false, minDelta: Double = 0.2) {
        if force || abs(position - time) >= minDelta {
            position = time
        }
    }

    func setDuration(_ value: Double) {
        if duration != value { duration = value }
    }

    func setBuffered(_ value: Double, minDelta: Double = 0.5) {
        if abs(buffered - value) >= minDelta { buffered = value }
    }
}

/// Scrub / preview isolés — ticks 200 ms et `CGImage` hors de l'Observation de `PlayerModel`.
@Observable
@MainActor
final class PlayerScrubState {
    var target: Double?
    var preview: CGImage?
    var speed = 0

    func setTarget(_ value: Double?) {
        if target != value { target = value }
    }

    func setPreview(_ image: CGImage?) {
        preview = image
    }

    func setSpeed(_ value: Int) {
        if speed != value { speed = value }
    }

    func clear() {
        target = nil
        preview = nil
        speed = 0
    }
}
