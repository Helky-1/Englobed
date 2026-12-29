import SwiftUI

struct PlayerAnimeControl: View {
    @Bindable var model: PlayerModel
    var focus: FocusState<PlayerFocus?>.Binding
    let openPanel: () -> Void

    var body: some View {
        let detected = model.isAnimeDetected
        let requested = model.animeUpscalingRequested
        let suggested = detected && !requested && model.animeUpscalingOverride == nil

        CircleGlassButton(
            label: L("Anime upscaling"),
            systemImage: "sparkles",
            size: 80,
            isSelected: requested,
            glassTransition: .materialize,
            action: openPanel
        )
        .focused(focus, equals: .anime)
        .overlay(alignment: .topTrailing) {
            if suggested {
                Circle()
                    .fill(EnglobedTheme.Design.accent)
                    .frame(width: 10, height: 10)
                    .offset(x: 4, y: -4)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityValue(Text(animeAccessibilityValue(detected: detected, requested: requested)))
    }

    private func animeAccessibilityValue(detected: Bool, requested: Bool) -> String {
        let detectedStatus = detected ? L("On") : L("Off")
        let requestedStatus = requested ? L("On") : L("Off")
        return L("Anime %@, Anime4K %@", detectedStatus, requestedStatus)
    }
}
