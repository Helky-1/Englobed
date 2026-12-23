import Foundation
import EnglobeDCore
import SwiftUI
import YouTubeKit

/// Lightweight YouTube entry point shared by the signed-in shell and guest mode.
/// Playback is owned by the parent so there is only one PlayFlow/player presenter.
struct YouTubeLinkView: View {
    let onOpen: (YouTubeVideoID, YouTubeOEmbedMetadata?) -> Void

    @State private var input = ""
    @State private var errorMessage: String?
    @State private var recentIDs: [YouTubeVideoID] = []
    @State private var metadataByID: [String: YouTubeOEmbedMetadata] = [:]
    @State private var detailItem: Item?
    @FocusState private var inputFocused: Bool
    @Namespace private var scope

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
                        Button(L("From the start")) { openInput(fromStart: true) }
                            .buttonStyle(SoftPillStyle())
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

                YouTubeBrowserView()

                if !recentIDs.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.px(8)) {
                        Text(L("Recent"))
                            .font(Theme.font(Theme.xl, .semibold))
                        ForEach(recentIDs, id: \.rawValue) { id in
                            YouTubeRecentRow(
                                videoID: id,
                                metadata: metadataByID[id.rawValue],
                                durationSeconds: nil,
                                onOpen: openDetail,
                                onRestart: restart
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
            await YouTubeLocalDataCenter.shared.load()
            reloadRecents()
        }
        .task(id: recentIDs) {
            await loadMetadata()
        }
        .onReceive(NotificationCenter.default.publisher(for: YouTubeRecentsStore.didChange)) { _ in
            reloadRecents()
        }
        .fullScreenCover(item: $detailItem) { item in
            YouTubeDetailView(item: item)
        }
    }

    private func reloadRecents() {
        recentIDs = YouTubeRecentsStore.loadIDs()
        let retainedIDs = Set(recentIDs.map(\.rawValue))
        metadataByID = metadataByID.filter { retainedIDs.contains($0.key) }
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

    private func openInput(fromStart: Bool = false) {
        guard let id = YouTubeURLParser.videoID(from: input) else {
            errorMessage = L("Enter a valid YouTube URL or video ID.")
            inputFocused = true
            return
        }
        if fromStart {
            restart(id)
        } else {
            open(id)
        }
    }

    private func openDetail(_ id: YouTubeVideoID, metadata: YouTubeOEmbedMetadata?) {
        errorMessage = nil
        inputFocused = false
        detailItem = YouTubeItemBridge.item(
            for: id,
            name: metadata?.title,
            overview: metadata?.authorName,
            thumbnailURL: metadata?.thumbnailURL,
            durationSeconds: metadata?.durationSeconds
        )
    }

    private func open(_ id: YouTubeVideoID, metadata: YouTubeOEmbedMetadata? = nil) {
        errorMessage = nil
        inputFocused = false
        onOpen(id, metadata)
    }

    private func restart(_ id: YouTubeVideoID, metadata: YouTubeOEmbedMetadata? = nil) {
        YouTubeProgressStore.clear(id)
        open(id, metadata: metadata)
    }
}

private struct YouTubeRecentRow: View {
    let videoID: YouTubeVideoID
    let metadata: YouTubeOEmbedMetadata?
    let durationSeconds: Int?
    let onOpen: (YouTubeVideoID, YouTubeOEmbedMetadata?) -> Void
    let onRestart: (YouTubeVideoID, YouTubeOEmbedMetadata?) -> Void

    private static let thumbnailSize = CGSize(width: Theme.px(96), height: Theme.px(54))

    var body: some View {
        HStack(spacing: Theme.px(8)) {
            Button { onOpen(videoID, metadata) } label: {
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
                    if let durationSeconds, durationSeconds > 0 {
                        Text(PlayButtonInfoBuilder.clock(Double(durationSeconds) * 1_000))
                            .font(Theme.font(Theme.sm, .medium))
                            .foregroundStyle(Theme.gray400)
                            .monospacedDigit()
                    }
                }
                .padding(.horizontal, Theme.px(16))
                .frame(height: Theme.px(72))
            }
            .buttonStyle(RowStyle())
            .frame(maxWidth: .infinity)
            .accessibilityLabel(Text(L("Open YouTube video %@", metadata?.title ?? videoID.rawValue)))

            Button { onRestart(videoID, metadata) } label: {
                Image(systemName: "arrow.counterclockwise")
                    .accessibilityHidden(true)
            }
            .buttonStyle(CircleIconStyle(caption: L("From the start")))
        }
    }

    private var thumbnailURL: URL? {
        guard let value = metadata?.thumbnailURL else { return nil }
        return URL(string: value)
    }
}
