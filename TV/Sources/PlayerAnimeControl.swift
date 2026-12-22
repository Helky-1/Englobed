import SwiftUI

struct PlayerAnimeControl: View {
    @Bindable var model: PlayerModel
    var focus: FocusState<PlayerFocus?>.Binding
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.px(6)) {
                Image(systemName: model.isAnimeDetected ? "checkmark.circle.fill" : "circle")
                Text(verbatim: "Anime")
                Text(model.isAnimeDetected ? L("On") : L("Off"))
                Text(verbatim: "·")
                Text(verbatim: "Anime4K")
                Text(model.animeUpscalingRequested ? L("On") : L("Off"))
            }
            .lineLimit(1)
            .accessibilityHidden(true)
        }
        .buttonStyle(SoftPillStyle(selected: model.animeUpscalingRequested))
        .focused(focus, equals: .anime)
        .accessibilityLabel(Text(L("Anime upscaling")))
        .accessibilityValue(
            Text(verbatim: "Anime ")
                + Text(model.isAnimeDetected ? L("On") : L("Off"))
                + Text(verbatim: ", Anime4K ")
                + Text(model.animeUpscalingRequested ? L("On") : L("Off"))
        )
    }
}
