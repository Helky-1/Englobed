import SwiftUI
import YouTubeKit

/// Lightweight YouTube entry point shared by the signed-in shell and guest mode.
/// Playback is owned by the parent so there is only one PlayFlow/player presenter.
struct YouTubeLinkView: View {
    let onOpen: (YouTubeVideoID) -> Void

    @State private var input = ""
    @State private var errorMessage: String?
    @State private var recentIDs: [YouTubeVideoID] = []
    @FocusState private var inputFocused: Bool
    @Namespace private var scope

    private static let recentsKey = "youtube.recentVideoIDs"
    private static let recentsLimit = 8

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.px(24)) {
                PageTitle(text: L("YouTube"))

                VStack(alignment: .leading, spacing: Theme.px(16)) {
                    Text(L("Open a YouTube link"))
                        .font(Theme.font(Theme.xl, .semibold))
                    Text(L("Paste a YouTube URL or enter an 11-character video ID."))
                        .font(Theme.font(Theme.base))
                        .foregroundStyle(Theme.gray400)
                        .frame(maxWidth: Theme.px(640), alignment: .leading)

                    TextField(L("YouTube URL or video ID"), text: $input)
                        .focused($inputFocused)
                        .prefersDefaultFocus(true, in: scope)
                        .padding(.horizontal, Theme.px(16))
                        .frame(height: Theme.px(52))
                        .background(Theme.gray800, in: .rect(cornerRadius: Theme.px(10)))
                        .overlay {
                            RoundedRectangle(cornerRadius: Theme.px(10))
                                .stroke(inputFocused ? Theme.ring : Theme.gray700, lineWidth: Theme.px(1))
                        }
                        .accessibilityLabel(L("YouTube URL or video ID"))

                    HStack(spacing: Theme.px(12)) {
                        Button(L("Play")) { openInput() }
                            .buttonStyle(PrimaryPillStyle())
                            .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        if errorMessage != nil {
                            Button(L("Clear")) {
                                input = ""
                                errorMessage = nil
                                inputFocused = true
                            }
                            .buttonStyle(SoftPillStyle())
                        }
                    }
                    .focusSection()

                    if let errorMessage {
                        Text(errorMessage)
                            .font(Theme.font(Theme.sm))
                            .foregroundStyle(Color(red: 1, green: 0.45, blue: 0.45))
                            .accessibilityLiveRegion(.assertive)
                    }
                }
                .pagePadding()
                .focusScope(scope)

                if !recentIDs.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.px(8)) {
                        Text(L("Recent"))
                            .font(Theme.font(Theme.xl, .semibold))
                        ForEach(recentIDs, id: \.rawValue) { id in
                            YouTubeRecentRow(videoID: id, onOpen: open)
                        }
                    }
                    .pagePadding()
                    .padding(.bottom, Theme.px(40))
                }
            }
        }
        .edgeToEdge()
        .task {
            recentIDs = Self.validatedRecents(
                UserDefaults.standard.stringArray(forKey: Self.recentsKey) ?? []
            )
        }
    }

    private static func validatedRecents(_ rawIDs: [String]) -> [YouTubeVideoID] {
        var seen = Set<String>()
        let ids = rawIDs.compactMap { YouTubeVideoID($0) }.filter { id in
            seen.insert(id.rawValue).inserted
        }
        return Array(ids.prefix(Self.recentsLimit))
    }

    private func openInput() {
        guard let id = YouTubeURLParser.videoID(from: input) else {
            errorMessage = L("Enter a valid YouTube URL or video ID.")
            inputFocused = true
            return
        }
        open(id)
    }

    private func open(_ id: YouTubeVideoID) {
        errorMessage = nil
        remember(id)
        inputFocused = false
        onOpen(id)
    }

    private func remember(_ id: YouTubeVideoID) {
        var ids = recentIDs.filter { $0.rawValue != id.rawValue }
        ids.insert(id, at: 0)
        ids = Array(ids.prefix(Self.recentsLimit))
        recentIDs = ids
        UserDefaults.standard.set(ids.map(\.rawValue), forKey: Self.recentsKey)
    }
}

private struct YouTubeRecentRow: View {
    let videoID: YouTubeVideoID
    let onOpen: (YouTubeVideoID) -> Void

    var body: some View {
        Button { onOpen(videoID) } label: {
            HStack(spacing: Theme.px(12)) {
                Image(systemName: "play.rectangle")
                    .font(Theme.symbol(20))
                    .accessibilityHidden(true)
                Text(verbatim: "youtu.be/\(videoID.rawValue)")
                    .font(Theme.font(Theme.base, .medium))
                    .lineLimit(1)
                Spacer()
                Image(systemName: "arrow.right")
                    .font(Theme.symbol(14))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Theme.px(16))
            .frame(height: Theme.px(52))
        }
        .buttonStyle(RowStyle())
        .accessibilityLabel(Text(L("Open YouTube video %@", videoID.rawValue)))
    }
}
