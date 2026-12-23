import SwiftUI
import YouTubeKit

struct YouTubeLinkInputView: View {
    let onOpen: (YouTubeVideoID, Bool) -> Void

    @State private var input = ""
    @State private var errorMessage: String?
    @FocusState private var inputFocused: Bool
    @Namespace private var scope

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(16)) {
            Text(L("Open a YouTube link"))
                .font(Theme.font(Theme.xl, .semibold))
            Text(L("Paste a YouTube URL or enter an 11-character video ID."))
                .font(Theme.font(Theme.base))
                .foregroundStyle(Theme.gray400)
                .frame(maxWidth: Theme.px(640), alignment: .leading)
            TextField(L("YouTube URL or video ID"), text: $input)
                .focused($inputFocused)
                .padding(.horizontal, Theme.px(16))
                .frame(height: Theme.px(52))
                .background(Theme.gray800, in: .rect(cornerRadius: Theme.px(10)))
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.px(10))
                        .stroke(inputFocused ? Theme.ring : Theme.gray700, lineWidth: Theme.px(1))
                }
                .accessibilityLabel(L("YouTube URL or video ID"))
            HStack(spacing: Theme.px(12)) {
                Button(L("Play")) { openInput(fromStart: false) }
                    .buttonStyle(PrimaryPillStyle())
                    .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button(L("From the start")) { openInput(fromStart: true) }
                    .buttonStyle(SoftPillStyle())
                    .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if errorMessage != nil {
                    Button(L("Clear"), action: clear)
                        .buttonStyle(SoftPillStyle())
                }
            }
            .focusSection()
            if let errorMessage {
                Text(errorMessage)
                    .font(Theme.font(Theme.sm))
                    .foregroundStyle(Color(red: 1, green: 0.45, blue: 0.45))
            }
        }
        .focusScope(scope)
    }

    private func openInput(fromStart: Bool) {
        guard let id = YouTubeURLParser.videoID(from: input) else {
            errorMessage = L("Enter a valid YouTube URL or video ID.")
            inputFocused = true
            return
        }
        errorMessage = nil
        inputFocused = false
        onOpen(id, fromStart)
    }

    private func clear() {
        input = ""
        errorMessage = nil
        inputFocused = true
    }
}
