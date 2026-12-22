import SwiftUI
import YouTubeKit

/// Lightweight YouTube entry point shared by the signed-in shell and guest mode.
/// Playback is owned by the parent so there is only one PlayFlow/player presenter.
struct YouTubeLinkView: View {
    let onOpen: (YouTubeVideoID) -> Void

    @State private var input = ""
    @State private var errorMessage: String?
    @State private var recentIDs: [YouTubeVideoID] = []
    @State private var metadataByID: [String: YouTubeOEmbedMetadata] = [:]
    @FocusState private var inputFocused: Bool
    @Namespace private var scope

    private static let recentsKey = "youtube.recentVideoIDs"
    private static let recentsLimit = 8
    private static let metadataClient = YouTubeOEmbedClient()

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
                    }
                }
                .pagePadding()
                .focusScope(scope)

                if !recentIDs.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.px(8)) {
                        Text(L("Recent"))
                            .font(Theme.font(Theme.xl, .semibold))
                        ForEach(recentIDs, id: \.rawValue) { id in
                            YouTubeRecentRow(
                                videoID: id,
                                metadata: metadataByID[id.rawValue],
                                onOpen: open
                            )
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
        .task(id: recentIDs) {
            await loadMetadata()
        }
    }

    private static func validatedRecents(_ rawIDs: [String]) -> [YouTubeVideoID] {
        var seen = Set<String>()
        let ids = rawIDs.compactMap { YouTubeVideoID($0) }.filter { id in
            seen.insert(id.rawValue).inserted
        }
        return Array(ids.prefix(Self.recentsLimit))
    }

    private func loadMetadata() async {
        let ids = recentIDs.filter { metadataByID[$0.rawValue] == nil }
        guard !ids.isEmpty else { return }
        let client = Self.metadataClient
        let loaded = await withTaskGroup(of: YouTubeOEmbedMetadata?.self) { group -> [YouTubeOEmbedMetadata] in
            for id in ids {
                group.addTask {
                    try? await client.metadata(for: id)
                }
            }
            var items: [YouTubeOEmbedMetadata] = []
            for await item in group {
                if let item { items.append(item) }
            }
            return items
        }
        guard !Task.isCancelled else { return }
        for item in loaded {
            metadataByID[item.videoID.rawValue] = item
        }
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
        let retainedIDs = Set(ids.map(\.rawValue))
        metadataByID = metadataByID.filter { retainedIDs.contains($0.key) }
        UserDefaults.standard.set(ids.map(\.rawValue), forKey: Self.recentsKey)
    }
}

private struct YouTubeRecentRow: View {
    let videoID: YouTubeVideoID
    let metadata: YouTubeOEmbedMetadata?
    let onOpen: (YouTubeVideoID) -> Void

    private static let thumbnailSize = CGSize(width: Theme.px(96), height: Theme.px(54))

    var body: some View {
        Button { onOpen(videoID) } label: {
            HStack(spacing: Theme.px(12)) {
                if let thumbnailURL {
                    RemoteImage(url: thumbnailURL, targetSize: Self.thumbnailSize)
                        .clipShape(.rect(cornerRadius: Theme.px(6)))
                } else {
                    Image(systemName: "play.rectangle")
                        .font(Theme.symbol(20))
                        .frame(width: Self.thumbnailSize.width, height: Self.thumbnailSize.height)
                        .background(Theme.gray800)
                        .clipShape(.rect(cornerRadius: Theme.px(6)))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: Theme.px(4)) {
                    Text(metadata?.title ?? "youtu.be/\(videoID.rawValue)")
                        .font(Theme.font(Theme.base, .medium))
                        .lineLimit(2)
                    if let authorName = metadata?.authorName, !authorName.isEmpty {
                        Text(authorName)
                            .font(Theme.font(Theme.sm))
                            .foregroundStyle(Theme.gray400)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: Theme.px(8))
                Image(systemName: "arrow.right")
                    .font(Theme.symbol(14))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Theme.px(16))
            .frame(height: Theme.px(72))
        }
        .buttonStyle(RowStyle())
        .accessibilityLabel(Text(L("Open YouTube video %@", metadata?.title ?? videoID.rawValue)))
    }

    private var thumbnailURL: URL? {
        guard let value = metadata?.thumbnailURL else { return nil }
        return URL(string: value)
    }
}
