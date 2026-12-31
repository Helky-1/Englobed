import Foundation

/// Libellés / progression du bouton Lecture (fiche détail), sans modèle UI.
public struct PlayButtonInfo: Equatable, Sendable {
    public enum Kind: String, Equatable, Sendable {
        case play
        case resume
        case rewatch
        case upcoming
    }

    public enum Primary: Equatable, Sendable {
        case play
        case playEpisode(code: String)
        case resumeFrom(clock: String)
        case resumeEpisode(code: String)
        case rewatch
        case rewatchFrom(code: String)
    }

    public enum Secondary: Equatable, Sendable {
        case runtime(minutes: Int)
        case timeLeft(minutes: Int)
        case watched
        case titleAndRuntime(title: String?, minutes: Int?)
        case titleAndTimeLeft(title: String?, minutes: Int)
        case upcoming(code: String, airDate: Date)
    }

    public var kind: Kind
    public var primary: Primary
    public var secondary: Secondary?
    /// Progression 0…1, ou `nil` si pas de barre.
    public var progress: Double?
    /// `false` pour `upcoming` (ligne d’info seule).
    public var showsPlayButton: Bool

    public init(
        kind: Kind,
        primary: Primary,
        secondary: Secondary? = nil,
        progress: Double? = nil,
        showsPlayButton: Bool
    ) {
        self.kind = kind
        self.primary = primary
        self.secondary = secondary
        self.progress = progress
        self.showsPlayButton = showsPlayButton
    }
}

/// Construction pure — seuil aligné sur `LibraryState.watchedThreshold` (0.90).
public enum PlayButtonInfoBuilder: Sendable {
    /// Fractions ≥ ce seuil (ou `isFullyWatched`) → terminé / revoir.
    public static let watchedThreshold: Double = 0.90

    public static func make(
        isSeries: Bool,
        episodeCode: String?,
        episodeTitle _: String?,
        resumeMs: Double?,
        runtimeMs: Double?,
        playedPercentage: Double?,
        isFullyWatched: Bool,
        isReleased: Bool,
        upcomingCode: String?,
        upcomingAirDate: Date?,
        firstRegularEpisodeCode: String?
    ) -> PlayButtonInfo {
        let fraction = progressFraction(
            resumeMs: resumeMs,
            runtimeMs: runtimeMs,
            playedPercentage: playedPercentage
        )
        let finished = isFullyWatched
            || (fraction.map { $0 >= watchedThreshold } ?? false)

        if isSeries {
            // Titre d’épisode non affiché sous le bouton : seulement `SxxExx` en primaire.
            return seriesInfo(
                episodeCode: episodeCode,
                resumeMs: resumeMs,
                runtimeMs: runtimeMs,
                fraction: fraction,
                finished: finished,
                isReleased: isReleased,
                upcomingCode: upcomingCode,
                upcomingAirDate: upcomingAirDate,
                firstRegularEpisodeCode: firstRegularEpisodeCode
            )
        }
        return movieInfo(
            resumeMs: resumeMs,
            runtimeMs: runtimeMs,
            fraction: fraction,
            finished: finished
        )
    }

    /// 0…1 depuis pourcentage (0…100) ou resume/runtime.
    public static func progressFraction(
        resumeMs: Double?,
        runtimeMs: Double?,
        playedPercentage: Double?
    ) -> Double? {
        if let pct = playedPercentage, pct > 0 {
            return min(max(pct / 100, 0), 1)
        }
        guard let resume = positive(resumeMs), let total = positive(runtimeMs), total > 0 else {
            return nil
        }
        return min(max(resume / total, 0), 1)
    }

    public static func accessibilityLabel(base: String, remainingTime: String?) -> String {
        guard let remainingTime, !remainingTime.isEmpty, !base.contains(remainingTime) else {
            return base
        }
        return "\(base), \(remainingTime)"
    }

    public static func accessibilityPercentText(_ fraction: Double?) -> String? {
        guard let fraction, fraction.isFinite else { return nil }
        let clamped = min(1, max(0, fraction))
        return "\(Int((clamped * 100).rounded())) %"
    }

    public static func clock(_ ms: Double) -> String {
        let seconds = Int(ms / 1000)
        return seconds >= 3600
            ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    public static func runtimeMinutes(_ runtimeMs: Double?) -> Int? {
        guard let ms = positive(runtimeMs) else { return nil }
        let minutes = Int(ms / 60_000)
        return minutes > 0 ? minutes : nil
    }

    public static func timeLeftMinutes(resumeMs: Double, runtimeMs: Double?) -> Int? {
        guard let total = positive(runtimeMs), total > resumeMs else { return nil }
        let minutes = Int((total - resumeMs) / 60_000)
        return minutes > 0 ? minutes : nil
    }

    // MARK: - Private

    private static func movieInfo(
        resumeMs: Double?,
        runtimeMs: Double?,
        fraction: Double?,
        finished: Bool
    ) -> PlayButtonInfo {
        if finished {
            return PlayButtonInfo(
                kind: .rewatch,
                primary: .rewatch,
                secondary: .watched,
                progress: nil,
                showsPlayButton: true
            )
        }
        if let resume = positive(resumeMs) {
            return PlayButtonInfo(
                kind: .resume,
                primary: .resumeFrom(clock: clock(resume)),
                secondary: timeLeftSecondary(resumeMs: resume, runtimeMs: runtimeMs),
                progress: barProgress(fraction),
                showsPlayButton: true
            )
        }
        return PlayButtonInfo(
            kind: .play,
            primary: .play,
            secondary: runtimeSecondary(runtimeMs),
            progress: nil,
            showsPlayButton: true
        )
    }

    private static func seriesInfo(
        episodeCode: String?,
        resumeMs: Double?,
        runtimeMs: Double?,
        fraction: Double?,
        finished: Bool,
        isReleased: Bool,
        upcomingCode: String?,
        upcomingAirDate: Date?,
        firstRegularEpisodeCode: String?
    ) -> PlayButtonInfo {
        if finished {
            let primary: PlayButtonInfo.Primary
            if let code = nonempty(firstRegularEpisodeCode) {
                primary = .rewatchFrom(code: code)
            } else {
                primary = .rewatch
            }
            return PlayButtonInfo(
                kind: .rewatch,
                primary: primary,
                secondary: .watched,
                progress: nil,
                showsPlayButton: true
            )
        }

        let code = nonempty(episodeCode)
        // Pas de next jouable : éventuelle ligne « prochain épisode » non diffusé.
        if code == nil || !isReleased {
            if let upcoming = nonempty(upcomingCode) ?? code,
               let air = upcomingAirDate {
                return PlayButtonInfo(
                    kind: .upcoming,
                    primary: .play,
                    secondary: .upcoming(code: upcoming, airDate: air),
                    progress: nil,
                    showsPlayButton: false
                )
            }
            if code == nil {
                return PlayButtonInfo(
                    kind: .play,
                    primary: .play,
                    secondary: nil,
                    progress: nil,
                    showsPlayButton: false
                )
            }
        }

        // Fiche série : le primaire porte déjà `SxxExx` — pas de titre / numéro d’épisode en secondaire.
        if let resume = positive(resumeMs) {
            let primary: PlayButtonInfo.Primary = code.map { .resumeEpisode(code: $0) }
                ?? .resumeFrom(clock: clock(resume))
            return PlayButtonInfo(
                kind: .resume,
                primary: primary,
                secondary: timeLeftSecondary(resumeMs: resume, runtimeMs: runtimeMs)
                    ?? runtimeSecondary(runtimeMs),
                progress: barProgress(fraction),
                showsPlayButton: true
            )
        }

        let primary: PlayButtonInfo.Primary = code.map { .playEpisode(code: $0) } ?? .play
        return PlayButtonInfo(
            kind: .play,
            primary: primary,
            secondary: runtimeSecondary(runtimeMs),
            progress: nil,
            showsPlayButton: true
        )
    }

    private static func runtimeSecondary(_ runtimeMs: Double?) -> PlayButtonInfo.Secondary? {
        guard let minutes = runtimeMinutes(runtimeMs) else { return nil }
        return .runtime(minutes: minutes)
    }

    private static func timeLeftSecondary(resumeMs: Double, runtimeMs: Double?) -> PlayButtonInfo.Secondary? {
        guard let minutes = timeLeftMinutes(resumeMs: resumeMs, runtimeMs: runtimeMs) else { return nil }
        return .timeLeft(minutes: minutes)
    }

    private static func barProgress(_ fraction: Double?) -> Double? {
        guard let fraction, fraction > 0, fraction < watchedThreshold else { return nil }
        return fraction
    }

    private static func positive(_ value: Double?) -> Double? {
        guard let value, value > 0 else { return nil }
        return value
    }

    private static func nonempty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
