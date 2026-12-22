import SwiftUI

struct PlayerAnimeControl: View {
    @Bindable var model: PlayerModel
    var focus: FocusState<PlayerFocus?>.Binding
    let action: () -> Void

    var body: some View {
        let detected = model.isAnimeDetected
        let requested = model.animeUpscalingRequested
        let detectedStatus = detected ? L("On") : L("Off")
        let requestedStatus = requested ? L("On") : L("Off")

        Button(action: action) {
            HStack(spacing: Theme.px(6)) {
                Image(systemName: detected ? "checkmark.circle.fill" : "circle")
                Text(verbatim: "Anime")
                Text(detectedStatus)
                Text(verbatim: "·")
                Text(verbatim: "Anime4K")
                Text(requestedStatus)
            }
            .lineLimit(1)
            .accessibilityHidden(true)
        }
        .buttonStyle(SoftPillStyle(selected: requested))
        .focused(focus, equals: .anime)
        .accessibilityLabel(Text(L("Anime upscaling")))
        .accessibilityValue(Text(verbatim: "Anime \(detectedStatus), Anime4K \(requestedStatus)"))
    }
}
