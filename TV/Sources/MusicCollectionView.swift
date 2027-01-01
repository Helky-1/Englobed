import SwiftUI
import YouTubeMusicKit

struct MusicCollectionView: View {
    let ref: MusicCollectionRef

    @State private var store: MusicStore
    @Environment(\.playMusic) private var playMusic
    @Environment(\.playMusicQueue) private var playMusicQueue
    @Environment(\.openRoute) private var openRoute
    @Environment(\.isShellPlaceActive) private var isActive

    @Namespace private var collectionScope

    @MainActor init(ref: MusicCollectionRef, store: MusicStore? = nil) {
        self.ref = ref
        let resolved: MusicStore
        if let store { resolved = store } else { resolved = MusicStore() }
        _store = State(initialValue: resolved)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: EnglobedDesign.rowSpacing) {
                HStack(alignment: .top, spacing: EnglobedDesign.space40) {
                    MusicCollectionHeaderView(
                        ref: ref,
                        page: store.collectionPage,
                        isPreview: store.isPreview,
                        focusNamespace: collectionScope,
                        onPlayAll: playAll,
                        onShuffle: shuffle
                    )
                    VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
                        switch store.collectionPhase {
                        case .idle, .loading:
                            EnglobedSkeletonView(style: .row)
                        case .failed:
                            MusicErrorRow(message: L("Unable to load this collection.")) {
                                Task { await store.openCollection(ref) }
                            }
                        case .loaded:
                            if let page = store.collectionPage {
                                if shouldShowEmptyState(page) {
                                    EnglobedMessageStateView(kind: .empty, message: L("No tracks to show."))
                                }
                                trackList(page: page)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if case .loaded = store.collectionPhase, let page = store.collectionPage {
                    relatedShelves(page: page)
                }
            }
            .padding(.bottom, EnglobedDesign.space64)
        }
        .mediaEdgeToEdge()
        .background(EnglobedDesign.background)
        .focusScope(collectionScope)
        .musicSongMenu(store: store)
        .navigationTitle(ref.title.isEmpty ? L("YouTube Music") : ref.title)
        .task(id: "\(ref.kind.rawValue):\(ref.browseID)|\(isActive)") {
            guard isActive, !store.isPreview else { return }
            await YouTubeLocalDataCenter.shared.load()
            guard !Task.isCancelled, isActive else { return }
            await store.openCollection(ref)
        }
    }

    private func playAll() {
        guard let tracks = store.collectionPage?.playbackTracks, !tracks.isEmpty else { return }
        playMusic(
            MusicItemBridge.item(for: tracks[0]),
            MusicItemBridge.items(for: Array(tracks.dropFirst()))
        )
    }

    private func shuffle() {
        guard let tracks = store.collectionPage?.playbackTracks, !tracks.isEmpty else { return }
        let shuffled = tracks.shuffled()
        // LOT 4.7-1 : le mélange est ponctuel et l'ordre original réel est transmis
        // à la session, qui ne ré-applique donc pas le shuffle persistant.
        playMusicQueue(MusicQueuePlayback(
            current: MusicItemBridge.item(for: shuffled[0]),
            upNext: MusicItemBridge.items(for: Array(shuffled.dropFirst())),
            history: [],
            originalQueueIDs: tracks.map(\.queueEntryID)
        ))
    }

    @ViewBuilder
    private func trackList(page: MusicCollectionPage) -> some View {
        let songs = page.playbackTracks
        if !songs.isEmpty {
            LazyVStack(spacing: EnglobedDesign.space16) {
                ForEach(Array(songs.enumerated()), id: \.element.queueEntryID) { index, song in
                    MusicSongRow(
                        song: song,
                        trackNumber: index + 1,
                        onPlay: {
                            playMusic(
                                MusicItemBridge.item(for: song),
                                MusicItemBridge.items(for: Array(songs.dropFirst(index + 1)))
                            )
                        }
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func relatedShelves(page: MusicCollectionPage) -> some View {
        let playbackShelfID = page.playbackShelf?.id
        let related = page.shelves.filter { $0.id != playbackShelfID }
        ForEach(related) { shelf in
            MusicShelfRow(
                shelf: shelf,
                onPlaySong: { song, queue in
                    playMusic(MusicItemBridge.item(for: song), MusicItemBridge.items(for: queue))
                },
                onOpenCollection: { openRoute(.musicCollection(MusicCollectionRef(from: $0))) }
            )
        }
    }

    private func shouldShowEmptyState(_ page: MusicCollectionPage) -> Bool {
        guard page.songs.isEmpty else { return false }
        if page.shelves.isEmpty { return true }
        return ref.kind == .playlist || ref.kind == .album || ref.kind == .station
    }
}
