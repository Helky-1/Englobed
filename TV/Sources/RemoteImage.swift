import EnglobeDCore
import StremioKit
import SwiftUI

/// An image that fills its frame, with a plain card while it loads or where there is none.
struct RemoteImage: View {
    let url: URL?
    /// Taille connue (posters / stills Home) — évite un `GeometryReader` par cellule.
    var targetSize: CGSize? = nil

    var body: some View {
        // Takes exactly the frame it's given and clips the picture to it; a filling image would
        // otherwise spill past its frame over whatever is around it.
        // Taille lue ici (pas d’écran global) → downsample ImageIO via `displayScale` dans CachedImage.
        // Un seul fondu : celui de CachedImage (pas d’animation URL / transition en double).
        if let targetSize, targetSize.width > 0, targetSize.height > 0 {
            imageContent(size: targetSize)
                .frame(width: targetSize.width, height: targetSize.height)
                .clipped()
        } else {
            Color.clear
                .overlay {
                    GeometryReader { geometry in
                        imageContent(size: geometry.size)
                            .frame(width: geometry.size.width, height: geometry.size.height)
                    }
                }
                .clipped()
        }
    }

    @ViewBuilder
    private func imageContent(size: CGSize) -> some View {
        CachedImage(url: url, targetSize: size) { phase in
            switch phase {
            case .success(let image):
                image.resizable().aspectRatio(contentMode: .fill)
            default:
                Rectangle().fill(Theme.gray900)
            }
        }
    }
}

extension View {
    /// Loads again when the screen comes back, as watch state may have moved.
    func refreshOnReturn(_ action: @escaping () async -> Void) -> some View {
        modifier(RefreshOnReturn(action: action))
    }
}

private struct RefreshOnReturn: ViewModifier {
    let action: () async -> Void
    @State private var appeared = false
    @State private var returnID = 0

    func body(content: Content) -> some View {
        content
            .onAppear {
                if appeared { returnID += 1 }
                appeared = true
            }
            .task(id: returnID) {
                guard returnID > 0 else { return }
                await action()
            }
    }
}
