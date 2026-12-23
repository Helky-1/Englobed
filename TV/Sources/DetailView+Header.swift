import EnglobeDCore
import SwiftUI

extension DetailView {
    // MARK: Header

    var header: some View {
        HStack(alignment: .bottom, spacing: Theme.px(32)) {
            RemoteImage(url: ArtURL.poster(shown, height: 672))
                .frame(width: Theme.px(224), height: Theme.px(336))
                .clipShape(.rect(cornerRadius: Theme.px(12)))
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.px(12))
                        .stroke(.white.opacity(0.1), lineWidth: Theme.px(1))
                }
                .shadow(color: .black.opacity(0.6), radius: Theme.px(24), y: Theme.px(12))
                .heroReveal(delay: 0)
            VStack(alignment: .leading, spacing: Theme.px(shown.isSeries ? 12 : 16)) {
                TitleLogo(
                    item: shown,
                    maxHeight: Theme.px(shown.isSeries ? 96 : 128),
                    maxWidth: Theme.px(416),
                    titleSize: shown.isSeries ? 36 : 48
                )
                if let tagline = shown.taglines?.first, !tagline.isEmpty {
                    Text(tagline)
                        .font(Theme.font(shown.isSeries ? Theme.sm : Theme.base))
                        .italic()
                        .foregroundStyle(Theme.gray300)
                }
                facts
                if let genres = shown.genres, !genres.isEmpty {
                    HStack(spacing: Theme.px(6)) {
                        ForEach(genres.prefix(6), id: \.self) { genre in
                            Text(DisplayGenre.label(genre))
                                .font(Theme.font(Theme.xs, .semibold))
                                .padding(.horizontal, Theme.px(10))
                                .padding(.vertical, Theme.px(3))
                                .background(.white.opacity(0.1), in: Capsule())
                                .overlay { Capsule().stroke(.white.opacity(0.15), lineWidth: Theme.px(1)) }
                        }
                    }
                }
                if let overview = shown.overview, !overview.isEmpty {
                    Text(overview)
                        .font(Theme.font(shown.isSeries ? Theme.sm : Theme.base))
                        .lineSpacing(Theme.px(shown.isSeries ? 3 : 5))
                        .foregroundStyle(Theme.gray300)
                        .lineLimit(4)
                } else if full == nil {
                    VStack(alignment: .leading, spacing: Theme.px(8)) {
                        RoundedRectangle(cornerRadius: Theme.px(4), style: .continuous)
                            .fill(Color.white.opacity(0.1))
                            .frame(height: Theme.px(14))
                        RoundedRectangle(cornerRadius: Theme.px(4), style: .continuous)
                            .fill(Color.white.opacity(0.08))
                            .frame(width: Theme.px(420), height: Theme.px(14))
                        RoundedRectangle(cornerRadius: Theme.px(4), style: .continuous)
                            .fill(Color.white.opacity(0.06))
                            .frame(width: Theme.px(320), height: Theme.px(14))
                    }
                    .accessibilityHidden(true)
                }
                actions
            }
            .frame(maxWidth: Theme.px(768), alignment: .leading)
            .heroReveal(delay: reduceMotion ? 0 : 0.05)
        }
        .pagePadding()
    }

    /// `2024 • PG-13 • 2h 47m • ★ 8.4`, the rating boxed.
    var facts: some View {
        var chips: [MetaChip] = []
        if let year = shown.productionYear { chips.append(.text(String(year))) }
        if let rating = shown.officialRating, !rating.isEmpty {
            chips.append(.ratingBadge(rating))
        }
        if !shown.isSeries, let runtime = shown.runtimeText { chips.append(.text(runtime)) }
        if shown.isSeries, let status = shown.status, status == "Continuing" || status == "Ended" {
            chips.append(.text(status == "Ended" ? L("Ended") : L("Continuing")))
        }
        if let score = shown.communityRating, score > 0 {
            chips.append(.star(score))
        }
        return MetaLine(chips: chips)
            .font(Theme.font(shown.isSeries ? Theme.xs : Theme.sm))
            .foregroundStyle(Theme.gray200)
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

    var actions: some View {
        let info = playInfo
        let primary = playPrimaryLabel(info)
        let secondary = playSecondaryLabel(info)
        return HStack(alignment: .top, spacing: Theme.px(8)) {
            VStack(alignment: .leading, spacing: Theme.px(6)) {
                HStack(spacing: Theme.px(8)) {
                    if full == nil {
                        Capsule()
                            .fill(Color.white.opacity(0.18))
                            .frame(width: Theme.px(168), height: Theme.px(48))
                            .accessibilityHidden(true)
                    } else if info.showsPlayButton, let target {
                        Button {
                            let now = Date().timeIntervalSince1970
                            let gate = InteractionGate.accepting(lastAcceptedAt: lastPlayAt, now: now)
                            guard gate.accepted else { return }
                            lastPlayAt = gate.nextStamp
                            let start: Double? = info.kind == .rewatch ? 0 : target.resumeMs
                            choice = VersionChoice(item: target, startMs: start)
                        } label: {
                            Label(primary, systemImage: "play.fill")
                        }
                        .buttonStyle(PrimaryPillStyle())
                        .focused($playFocused)
                        .prefersDefaultFocus(true, in: detailScope)
                        .accessibilityLabel(
                            [primary, secondary].compactMap { $0 }.joined(separator: ", ")
                        )
                        .accessibilityValue(
                            info.progress.map { Text("\(Int(($0 * 100).rounded())) %") } ?? Text("")
                        )
                        if target.resumeMs != nil, info.kind == .resume {
                            Button {
                                choice = VersionChoice(item: target, startMs: 0)
                            } label: {
                                Image(systemName: "arrow.counterclockwise")
                            }
                            .buttonStyle(CircleIconStyle(caption: L("Restart")))
                            .accessibilityLabel(L("Restart"))
                        }
                    }
                }

                // Hauteur réservée : évite le saut de focus quand secondary / barre apparaissent.
                VStack(alignment: .leading, spacing: Theme.px(4)) {
                    if let secondary {
                        Text(secondary)
                            .font(Theme.font(Theme.sm))
                            .foregroundStyle(Theme.gray300)
                            .lineLimit(1)
                    }
                    if let progress = info.progress {
                        PlaybackProgressBar(progress: progress * 100)
                    }
                }
                .frame(width: Theme.px(200), height: Theme.px(36), alignment: .topLeading)
                .opacity(secondary != nil || info.progress != nil ? 1 : 0)
                .accessibilityHidden(secondary == nil && info.progress == nil)
                .animation(Motion.placeCrossfade(reduceMotion: reduceMotion), value: secondary)
                .animation(Motion.placeCrossfade(reduceMotion: reduceMotion), value: info.progress)
            }

            if shown.remoteTrailers?.contains(where: { $0.url != nil }) == true {
                Button {
                    trailerTask = Task { await playTrailer() }
                } label: {
                    if findingTrailer { ProgressView() } else { Image(systemName: "film") }
                }
                .buttonStyle(CircleIconStyle(caption: L("Trailer")))
                .accessibilityLabel(L("Trailer"))
                .disabled(findingTrailer)
            }
            Button {
                Task { await setPlayed(!(shown.userData?.played ?? false)) }
            } label: {
                Image(systemName: "checkmark")
            }
            .buttonStyle(CircleIconStyle(
                active: shown.userData?.played == true,
                caption: L("Watched")
            ))
            .accessibilityLabel(L("Watched"))
            .iconBounce(trigger: shown.userData?.played == true)
            Button {
                Task { await setFavourite(!(shown.userData?.isFavorite ?? false)) }
            } label: {
                Image(systemName: shown.userData?.isFavorite == true ? "heart.fill" : "heart")
            }
            .buttonStyle(CircleIconStyle(
                active: shown.userData?.isFavorite == true,
                caption: L("Favorite")
            ))
            .accessibilityLabel(L("Favorite"))
            .iconBounce(trigger: shown.userData?.isFavorite == true)
        }
        .focusSection()
    }
}
