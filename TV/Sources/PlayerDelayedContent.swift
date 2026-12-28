import SwiftUI

struct PlayerDelayedContent<Content: View>: View {
    let isLoading: Bool
    @ViewBuilder let content: () -> Content

    init(isLoading: Bool, @ViewBuilder content: @escaping () -> Content) {
        self.isLoading = isLoading
        self.content = content
    }

    @State private var showsContent = false

    var body: some View {
        Group {
            if isLoading && showsContent {
                content()
            } else {
                EmptyView()
            }
        }
        .task(id: isLoading) {
            showsContent = false
            guard isLoading else { return }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, isLoading else { return }
            showsContent = true
        }
    }
}
