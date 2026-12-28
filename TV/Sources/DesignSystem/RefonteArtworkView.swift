import SwiftUI

struct RefonteArtworkView: View {
    let url: URL?
    let systemImage: String
    let targetSize: CGSize?

    var body: some View {
        ZStack {
            EnglobedTheme.Design.opaqueSurface
            if let url {
                AsyncImage(url: url, transaction: Transaction(animation: nil)) { phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: targetSize?.width, height: targetSize?.height)
        .clipped()
        .accessibilityHidden(true)
    }

    private var placeholder: some View {
        Image(systemName: systemImage)
            .font(EnglobedTheme.Design.icon(32, .regular))
            .foregroundStyle(EnglobedTheme.Design.tertiaryText)
    }
}

#if DEBUG
#Preview("Repli local") {
    RefonteArtworkView(
        url: nil,
        systemImage: "photo",
        targetSize: CGSize(width: 410, height: 231)
    )
    .clipShape(RoundedRectangle(cornerRadius: EnglobedTheme.Design.thumbnailRadius, style: .continuous))
    .padding()
    .background(EnglobedTheme.Design.background)
}
#endif
