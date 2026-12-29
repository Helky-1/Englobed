import SwiftUI

struct YouTubeEmptyState: View {
    let systemImage: String
    let title: String
    var message: String? = nil

    var body: some View {
        EnglobedMessageStateView(
            kind: .empty,
            message: message ?? "",
            title: title,
            systemImage: systemImage
        )
    }
}
