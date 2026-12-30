import EnglobeDCore
import IPTVKit
import SwiftUI
import UIKit

// MARK: - Logo de la rangée guide (extension de GuideUIKitRowCell)

extension GuideUIKitRowCell {
    // MARK: - Logo

    func applyLogoFallback(name: String) {
        logoContainer.backgroundColor = UIColor(ChannelArtwork.placeholderColor(for: name))
        logoFallback.text = nil
        logoFallback.isHidden = true
        logoView.isHidden = true
        logoView.image = nil
    }

    func loadLogo(url: URL?) {
        cancelLogoLoad()
        logoURL = url
        guard let url else { return }

        let pixels = ImageMemoryCache.maxPixelSize(
            for: Self.logoSize,
            scale: traitCollection.displayScale
        )
        if let cached = ImageMemoryCache.image(for: url, maxPixelSize: pixels) {
            applyLogoImage(cached, for: url)
            return
        }

        let expected = url
        logoTask = Task { [weak self] in
            let image = await ImageMemoryCache.load(url, maxPixelSize: pixels)
            guard let self, !Task.isCancelled, self.logoURL == expected else { return }
            if let image {
                self.applyLogoImage(image, for: expected)
            }
        }
    }

    func applyLogoImage(_ image: UIImage, for url: URL) {
        guard logoURL == url else { return }
        logoView.image = image
        logoView.isHidden = false
        logoFallback.isHidden = true
    }

    func cancelLogoLoad() {
        logoTask?.cancel()
        logoTask = nil
    }
}
