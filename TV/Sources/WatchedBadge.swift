import SwiftUI

/// Badge « Vu » sur still d’épisode / affiche de saison entièrement vue.
struct WatchedBadge: View {
    var body: some View {
        HStack(spacing: Theme.px(6)) {
            Image(systemName: "checkmark")
                .font(Theme.symbol(11, weight: .bold))
            Text(L("Watched"))
                .font(Theme.font(Theme.xs, .semibold))
                .lineLimit(1)
                .fixedSize()
        }
        .foregroundStyle(EnglobedDesign.onAccent)
        .padding(.horizontal, Theme.px(10))
        .padding(.vertical, Theme.px(6))
        .background(EnglobedDesign.accent.opacity(0.92), in: Capsule())
    }
}
