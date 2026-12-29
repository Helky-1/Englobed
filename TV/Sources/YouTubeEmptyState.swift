import SwiftUI

struct YouTubeEmptyState: View {
    let systemImage: String
    let title: String
    var message: String? = nil
    var presentation: YouTubePresentationMode = .legacy

    var body: some View {
        if presentation == .roadmap {
            EnglobedMessageStateView(
                kind: .empty,
                message: message ?? "",
                title: title,
                systemImage: systemImage
            )
        } else {
            MediaEmptyStateView(systemImage: systemImage, title: title, message: message)
        }
    }
}
