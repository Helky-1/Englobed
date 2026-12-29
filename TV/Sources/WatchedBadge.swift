import SwiftUI

/// Badge « Vu » sur still d’épisode / affiche de saison entièrement vue.
struct WatchedBadge: View {
    var body: some View {
        SourceBadge(
            text: L("Watched"),
            systemImage: "checkmark",
            kind: .accent,
            capsule: true
        )
    }
}
