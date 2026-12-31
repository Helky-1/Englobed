import EnglobeDCore
import SwiftUI

extension DetailView {
    var header: some View {
        HeroHeader(
            eyebrow: shown.taglines?.first,
            title: shown.isEpisode ? (shown.seriesName ?? shown.displayTitle) : (shown.name ?? ""),
            metadata: metadata,
            summary: shown.overview ?? "",
            artworkURL: ArtURL.backdrop(shown, height: 1080) ?? ArtURL.poster(shown, height: 672),
            placeholderSystemImage: "photo",
            logoURL: ArtURL.logo(shown, width: 700),
            summaryLineLimit: shown.isMovie ? 3 : 2,
            summaryIsLoading: full == nil && (shown.overview?.isEmpty ?? true),
            metrics: shown.isMovie ? .film : (shown.isSeries ? .series : .standard),
            actions: { actions }
        )
    }

    private var metadata: String {
        var parts: [String] = []
        if let year = shown.productionYear { parts.append(String(year)) }
        if !shown.isSeries, let runtime = shown.runtimeText { parts.append(runtime) }
        if let rating = shown.officialRating, !rating.isEmpty { parts.append(rating) }
        if shown.isSeries, let status = shown.status, status == "Continuing" || status == "Ended" {
            parts.append(status == "Ended" ? L("Ended") : L("Continuing"))
        }
        if let score = shown.communityRating, score > 0 {
            parts.append(String(format: "★ %.1f", score))
        }
        if let genres = shown.genres, !genres.isEmpty {
            parts.append(genres.prefix(2).joined(separator: ", "))
        }
        return parts.joined(separator: " · ")
    }

    func playPrimaryLabel(_ info: PlayButtonInfo) -> String {
        switch info.primary {
        case .play: return L("Play")
        case .playEpisode(let code): return L("Play %@", code)
        case .resumeFrom(let clock): return L("Resume from %@", clock)
        case .resumeEpisode(let code): return L("Resume %@", code)
        case .rewatch: return L("Rewatch")
        case .rewatchFrom(let code): return L("Rewatch from %@", code)
        }
    }

    func playSecondaryLabel(_ info: PlayButtonInfo) -> String? {
        guard let secondary = info.secondary else { return nil }
        switch secondary {
        case .runtime(let minutes):
            return formatRuntimeMinutes(minutes)
        case .timeLeft(let minutes):
            return L("%@ left", formatRuntimeMinutes(minutes))
        case .watched:
            return L("Watched")
        case .titleAndRuntime(let title, let minutes):
            let parts = [title, minutes.flatMap(formatRuntimeMinutes)].compactMap { $0 }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        case .titleAndTimeLeft(let title, let minutes):
            let left = L("%@ left", formatRuntimeMinutes(minutes))
            if let title, !title.isEmpty { return "\(title) · \(left)" }
            return left
        case .upcoming(let code, let airDate):
            return L("Next episode: %@ · %@", code, formatAirDate(airDate))
        }
    }

    func formatRuntimeMinutes(_ minutes: Int) -> String {
        minutes >= 60
            ? L("%@h %@m", "\(minutes / 60)", "\(minutes % 60)")
            : L("%@m", "\(minutes)")
    }

    func formatAirDate(_ date: Date) -> String {
        date.formatted(
            .dateTime.weekday(.abbreviated).day().month(.abbreviated)
                .locale(AppLanguage.locale)
        )
    }

    var playButtonLabel: String {
        switch playInfo.primary {
        case .play: return L("Play")
        case .playEpisode(let code): return L("Play %@", code)
        case .resumeFrom:
            if !shown.isSeries, case let .timeLeft(minutes)? = playInfo.secondary {
                return "\(L("Resume")) · \(formatRuntimeMinutes(minutes))"
            }
            return L("Resume")
        case .resumeEpisode(let code): return L("Resume %@", code)
        case .rewatch: return L("Rewatch")
        case .rewatchFrom(let code): return L("Rewatch from %@", code)
        }
    }

    private var primaryRemainingTime: String? {
        guard let secondary = playInfo.secondary else { return nil }
        switch secondary {
        case .timeLeft(let minutes):
            return L("%@ left", formatRuntimeMinutes(minutes))
        default:
            return nil
        }
    }

    private var buttonRemainingTime: String? {
        guard shown.isSeries || playInfo.kind != .resume else { return nil }
        return primaryRemainingTime
    }

    var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: EnglobedDesign.space24) {
                primaryAction
                restartAction
                secondaryActions
            }
            .focusSection()

            VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
                HStack(alignment: .center, spacing: EnglobedDesign.space24) {
                    primaryAction
                    restartAction
                }
                secondaryActions
            }
            .focusSection()
        }
    }

    @ViewBuilder
    private var primaryAction: some View {
        let info = playInfo
        if full == nil {
            Capsule()
                .fill(EnglobedDesign.skeletonSurface)
                .frame(width: 280, height: 84)
                .accessibilityHidden(true)
        } else if info.showsPlayButton, let target {
            PrimaryPlayButton(
                label: playButtonLabel,
                accessibilityLabel: [playPrimaryLabel(info), playSecondaryLabel(info)]
                    .compactMap { $0 }
                    .joined(separator: ", "),
                progress: info.progress,
                remainingTime: buttonRemainingTime,
                action: {
                    let start: Double? = info.kind == .rewatch ? 0 : target.resumeMs
                    openPlayback(target, startMs: start)
                }
            )
            .prefersDefaultFocus(
                pendingEpisodeFocus == nil && !DetailArrival.focusNextEpisode,
                in: detailScope
            )
            .accessibilityValue(
                Text(PlayButtonInfoBuilder.accessibilityPercentText(info.progress) ?? "")
            )
        }
    }

    @ViewBuilder
    private var restartAction: some View {
        let info = playInfo
        if info.showsPlayButton, let target, target.resumeMs != nil, info.kind == .resume {
            if shown.isMovie {
                Button { openPlayback(target, startMs: 0) } label: {
                    HStack(spacing: EnglobedDesign.space8) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(EnglobedDesign.icon(24, .semibold))
                        Text(L("From the start"))
                            .font(EnglobedDesign.font(.body, .bold))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, EnglobedDesign.space40)
                    .frame(minHeight: 84)
                }
                .buttonStyle(
                    RefonteCommandButtonStyle(
                        shape: .capsule,
                        appearance: .glass,
                        showsBorder: false
                    )
                )
                .accessibilityLabel(L("From the start"))
            } else {
                CircleGlassButton(label: L("Restart"), systemImage: "arrow.counterclockwise", size: 72) {
                    openPlayback(target, startMs: 0)
                }
            }
        }
    }

    private var secondaryActions: some View {
        HStack(alignment: .center, spacing: EnglobedDesign.space24) {
            if shown.remoteTrailers?.contains(where: { $0.url != nil }) == true {
                CircleGlassButton(
                    label: L("Trailer"),
                    systemImage: "film",
                    size: 72,
                    isEnabled: !findingTrailer,
                    isLoading: findingTrailer,
                    action: { trailerTask = Task { await playTrailer() } }
                )
            }
            CircleGlassButton(
                label: L("Watched"),
                systemImage: shown.userData?.played == true ? "checkmark.circle.fill" : "checkmark.circle",
                size: 72,
                isSelected: shown.userData?.played == true,
                action: { Task { await setPlayed(!(shown.userData?.played ?? false)) } }
            )
            CircleGlassButton(
                label: L("Favorite"),
                systemImage: shown.userData?.isFavorite == true ? "heart.fill" : "heart",
                size: 72,
                isSelected: shown.userData?.isFavorite == true,
                action: { Task { await setFavourite(!(shown.userData?.isFavorite ?? false)) } }
            )
        }
    }
}
