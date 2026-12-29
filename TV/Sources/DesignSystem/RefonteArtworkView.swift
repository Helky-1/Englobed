import SwiftUI

struct RefonteArtworkView: View {
    let url: URL?
    let systemImage: String
    let targetSize: CGSize?
    var contentMode: ContentMode = .fill
    var placeholderColor: Color = EnglobedDesign.opaqueSurface
    var placeholderText: String?
    var imagePadding: CGFloat = 0
    var isAccessibilityHidden = true

    var body: some View {
        ZStack {
            placeholderColor
            artwork
        }
        .frame(width: targetSize?.width, height: targetSize?.height)
        .clipped()
        .accessibilityHidden(isAccessibilityHidden)
    }

    @ViewBuilder
    private var artwork: some View {
        if let targetSize {
            image(size: targetSize)
        } else {
            Color.clear
                .overlay {
                    GeometryReader { geometry in
                        image(size: geometry.size)
                    }
                }
        }
    }

    @ViewBuilder
    private func image(size: CGSize) -> some View {
        if size.width > 0, size.height > 0 {
            CachedImage(url: url, targetSize: size) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                        .padding(imagePadding)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .empty, .failure:
                    placeholder
                }
            }
        } else {
            placeholder
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        if let placeholderText, !placeholderText.isEmpty {
            Text(placeholderText)
                .font(EnglobedDesign.font(.title3, .semibold))
                .foregroundStyle(EnglobedDesign.tertiaryText)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .padding(EnglobedDesign.space16)
        } else {
            Image(systemName: systemImage)
                .font(EnglobedDesign.icon(32, .regular))
                .foregroundStyle(EnglobedDesign.tertiaryText)
        }
    }
}

#if DEBUG
#Preview("Repli local") {
    RefonteArtworkView(
        url: nil,
        systemImage: "photo",
        targetSize: CGSize(width: 410, height: 231)
    )
    .clipShape(RoundedRectangle(cornerRadius: EnglobedDesign.thumbnailRadius, style: .continuous))
    .padding()
    .background(EnglobedDesign.background)
}

#Preview("Initiales") {
    RefonteArtworkView(
        url: nil,
        systemImage: "person.crop.circle",
        targetSize: CGSize(width: 260, height: 260),
        placeholderText: "AB"
    )
    .clipShape(Circle())
    .padding()
    .background(EnglobedDesign.background)
}
#endif
