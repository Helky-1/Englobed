import SwiftUI

/// A friendly empty state with icon, title, and optional message.
struct YouTubeEmptyState: View {
    let systemImage: String
    let title: String
    var message: String? = nil

    var body: some View {
        MediaEmptyStateView(systemImage: systemImage, title: title, message: message)
    }
}
