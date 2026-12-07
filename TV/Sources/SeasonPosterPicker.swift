import EnglobeDCore
import SwiftUI

/// Picker saison : frontière d’invalidation (sélection / poster) hors du body `DetailView`.
struct SeasonPosterPicker: View {
    let candidate: Item
    let selected: Bool
    let size: CGSize
    var progress: SeasonProgress?
    var onMarkSeason: ((Bool) -> Void)?
    let onSelect: () -> Void

    private var showPartialBar: Bool {
        guard let progress else { return false }
        return progress.fraction > 0 && progress.fraction < 1
    }

    private var accessibilitySummary: String {
        let seasonLabel = candidate.name ?? L("Season")
        guard let progress, progress.total > 0, progress.watched > 0 else {
            return seasonLabel
        }
        return L(
            "Season %ld, %ld episodes watched of %ld",
            candidate.indexNumber ?? 0,
            progress.watched,
            progress.total
        )
    }

    var body: some View {
        let url = ArtURL.poster(candidate, height: Int(size.height * 2))
        VStack(spacing: Theme.px(10)) {
            Button(action: onSelect) {
                RemoteImage(url: url, targetSize: size)
                    // Force reload when URL passe de nil → poster (CachedImage.task(id:) suit aussi).
                    .id(url?.absoluteString ?? "season-poster-empty")
                    .overlay(alignment: .bottomLeading) {
                        WatchedBadge()
                            .padding(Theme.px(8))
                            .opacity(candidate.userData?.played == true ? 1 : 0)
                    }
                    .overlay(alignment: .bottom) {
                        if showPartialBar, let progress {
                            PlaybackProgressBar(progress: progress.fraction * 100, height: Theme.px(4))
                                .accessibilityHidden(true)
                        }
                    }
                    .clipShape(.rect(cornerRadius: Theme.px(10)))
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.px(10))
                            .stroke(
                                selected ? Color.white.opacity(0.85) : Color.white.opacity(0.12),
                                lineWidth: Theme.px(selected ? 2 : 1)
                            )
                    }
                    .opacity(selected ? 1 : 0.72)
                    .animation(Motion.ease(Motion.fast), value: selected)
            }
            .buttonStyle(CardStyle(radius: Theme.px(10)))
            .accessibilityLabel(accessibilitySummary)
            .contextMenu {
                if let progress, !progress.isComplete {
                    Button {
                        onMarkSeason?(true)
                    } label: {
                        Label(L("Mark season watched"), systemImage: "checkmark")
                    }
                }
                if let progress, progress.watched > 0 {
                    Button {
                        onMarkSeason?(false)
                    } label: {
                        Label(L("Mark season unwatched"), systemImage: "eye.slash")
                    }
                }
            }
            .accessibilityAction(named: Text(L("Mark season watched"))) {
                guard progress?.isComplete != true else { return }
                onMarkSeason?(true)
            }
            .accessibilityAction(named: Text(L("Mark season unwatched"))) {
                guard (progress?.watched ?? 0) > 0 else { return }
                onMarkSeason?(false)
            }

            VStack(spacing: Theme.px(2)) {
                Text(candidate.name ?? L("Season"))
                    .font(Theme.font(Theme.sm, selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Color.white : Theme.gray200)
                    .lineLimit(1)
                if let progress, progress.watched > 0 {
                    Text(L("%@/%@ watched", "\(progress.watched)", "\(progress.total)"))
                        .font(Theme.font(Theme.sm))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(1)
                }
            }
            .frame(width: size.width)
            .animation(Motion.ease(Motion.fast), value: selected)
        }
    }
}
