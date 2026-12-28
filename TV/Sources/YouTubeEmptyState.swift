import SwiftUI

struct YouTubeEmptyState: View {
    let systemImage: String
    let title: String
    var message: String? = nil
    var presentation: YouTubePresentationMode = .legacy

    var body: some View {
        if presentation == .roadmap {
            EnglobedMessageStateView(kind: .empty, message: combinedMessage)
        } else {
            MediaEmptyStateView(systemImage: systemImage, title: title, message: message)
        }
    }

    private var combinedMessage: String {
        [title, message].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
    }
}
