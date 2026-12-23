import Foundation
import EnglobeDCore
import SwiftUI
import YouTubeKit

struct YouTubeLinkView: View {
    let onOpen: (YouTubeVideoID, YouTubeOEmbedMetadata?) -> Void

    @State private var showLinkInput = false
    @Namespace private var scope

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.px(24)) {
                PageTitle(text: L("YouTube"))
                YouTubeBrowserView()
                VStack(alignment: .leading, spacing: Theme.px(16)) {
                    Button(showLinkInput ? L("Hide link input") : L("Open a YouTube link")) {
                        showLinkInput.toggle()
                    }
                    .buttonStyle(SoftPillStyle())
                    if showLinkInput {
                        YouTubeLinkInputView(onOpen: open)
                    }
                }
                .pagePadding()
                .padding(.bottom, Theme.px(40))
            }
        }
        .edgeToEdge()
        .focusScope(scope)
    }

    private func open(_ id: YouTubeVideoID, fromStart: Bool) {
        if fromStart {
            YouTubeProgressStore.clear(id)
        }
        onOpen(id, nil)
    }
}
