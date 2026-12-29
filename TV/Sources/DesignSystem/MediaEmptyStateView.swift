import SwiftUI

struct MediaEmptyStateView: View {
    let systemImage: String
    let title: String
    var message: String? = nil

    var body: some View {
        VStack(spacing: EnglobedDesign.space24) {
            Image(systemName: systemImage)
                .font(EnglobedDesign.icon(48))
                .foregroundStyle(EnglobedDesign.tertiaryText)
                .accessibilityHidden(true)
            Text(title)
                .font(EnglobedDesign.font(.title3, .bold))
                .foregroundStyle(EnglobedDesign.primaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let message, !message.isEmpty {
                Text(message)
                    .font(EnglobedDesign.font(.body))
                    .foregroundStyle(EnglobedDesign.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 720)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, EnglobedDesign.space64)
        .padding(.horizontal, EnglobedDesign.railSpacing)
    }
}

#if DEBUG
#Preview("Vide") {
    MediaEmptyStateView(
        systemImage: "tray",
        title: RefonteDemoData.empty,
        message: RefonteDemoData.sampleSubtitle
    )
    .background(EnglobedDesign.background)
}
#endif
