import SwiftUI

struct PlayerAnimeControl: View {
    @Bindable var model: PlayerModel
    var focus: FocusState<PlayerFocus?>.Binding
    let openPanel: () -> Void

    var body: some View {
        let detected = model.isAnimeDetected
        let requested = model.animeUpscalingRequested
        let suggested = detected && !requested && model.animeUpscalingOverride == nil

        Button(action: openPanel) {
            Image(systemName: "sparkles")
                .foregroundStyle(requested ? Theme.brand500 : (detected ? .white : Theme.gray400))
        }
        .buttonStyle(ControlIconStyle(caption: L("Anime4K")))
        .focused(focus, equals: .anime)
        .overlay(alignment: .topTrailing) {
            if suggested {
                Circle()
                    .fill(Theme.brand500)
                    .frame(width: Theme.px(10), height: Theme.px(10))
                    .offset(x: Theme.px(4), y: Theme.px(-4))
                    .accessibilityHidden(true)
            }
        }
        .accessibilityLabel(Text(L("Anime upscaling")))
        .accessibilityValue(Text(animeAccessibilityValue(detected: detected, requested: requested)))
    }

    private func animeAccessibilityValue(detected: Bool, requested: Bool) -> String {
        let detectedStatus = detected ? L("On") : L("Off")
        let requestedStatus = requested ? L("On") : L("Off")
        return L("Anime %@, Anime4K %@", detectedStatus, requestedStatus)
    }
}
