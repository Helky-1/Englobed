import Foundation
import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct MusicView: View {
    @State private var store: MusicStore
    @State private var localData = YouTubeLocalDataCenter.shared
    @Environment(\.playMusic) private var playMusic
    @Environment(\.openRoute) private var openRoute
    @Environment(\.isShellPlaceActive) private var isActive
    @Environment(\.displayScale) private var displayScale

    @State private var showingPlaylistPicker = false
    @State private var refreshGeneration = 0
    @FocusState private var queueButtonFocused: Bool
    @Namespace private var scope

    @MainActor init(store: MusicStore? = nil) {
        let resolved: MusicStore
        if let store { resolved = store } else { resolved = MusicStore() }
        _store = State(initialValue: resolved)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: EnglobedDesign.rowSpacing) {
                MusicHomeHeaderView(
                    store: store,
                    queueFocus: $queueButtonFocused,
                    onRefresh: { refreshGeneration &+= 1 },
                    onOpenQueue: openQueue,
                    onOpenSearch: { openRoute(.musicSearch) }
                )

                switch store.section {
                case .home:
                    homeContent
                        .prefersDefaultFocus(true, in: scope)
                case .explore:
                    exploreContent
                        .prefersDefaultFocus(true, in: scope)
                case .search:
                    EmptyView()
                case .favorites:
                    MusicLibraryView(
                        onPlaySong: { song, queue in
                            playMusic(MusicItemBridge.item(for: song), MusicItemBridge.items(for: queue))
                        },
                        onCreatePlaylist: { showingPlaylistPicker = true }
                    )
                    .prefersDefaultFocus(true, in: scope)
                }
            }
            .padding(.bottom, EnglobedDesign.space64)
            .focusSection()
        }
        .mediaEdgeToEdge()
        .background(EnglobedDesign.background)
        .focusScope(scope)
        .musicSongMenu(store: store)
        .onReceive(NotificationCenter.default.publisher(for: MusicQueueNavigation.didClose)) { notification in
            guard isActive else { return }
            let origin = MusicQueueNavigation.origin(from: notification)
            guard origin == nil || origin == .header else { return }
            queueButtonFocused = true
        }
        .task(id: refreshGeneration) {
            guard refreshGeneration > 0, isActive, !store.isPreview else { return }
            await store.refresh()
        }
        .task(id: "\(store.section.rawValue)|\(isActive)") {
            guard isActive, !store.isPreview else { return }
            await YouTubeLocalDataCenter.shared.load()
            guard !Task.isCancelled, isActive else { return }
            switch store.section {
            case .home: await store.loadHome()
            case .explore: await store.loadExplore()
            case .search, .favorites: break
            }
        }
        .task(id: "\(store.section.rawValue)|\(store.homeShelves.map(\.id))|\(isActive)") {
            guard isActive, !store.isPreview, store.section == .home else { return }
            guard case .loaded = store.homePhase else { return }
            await prefetchHomeImages()
        }
        .onChange(of: isActive) { _, active in
            guard !active else { return }
            showingPlaylistPicker = false
        }
        .fullScreenCover(isPresented: $showingPlaylistPicker) {
            MusicPlaylistPickerView(song: nil)
        }
    }

    @ViewBuilder
    private var homeContent: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.rowSpacing) {
            if !resumeSongs.isEmpty {
                MusicShelfRow(
                    shelf: MusicShelf(
                        title: L("Resume listening"),
                        items: resumeSongs.map { MusicShelfItem.song($0) }
                    ),
                    onPlaySong: playHomeSong,
                    onOpenCollection: openHomeCollection,
                    songLayout: .horizontalGrid
                )
            }
            switch store.homePhase {
            case .idle, .loading:
                EnglobedSkeletonView(style: .square, width: EnglobedDesign.gridWidth6)
                    .pagePadding()
            case .failed(let message):
                MusicErrorRow(message: message) { Task { await store.loadHome() } }
            case .loaded:
                if resumeSongs.isEmpty, quickPickSongs.isEmpty, homeCollectionShelves.isEmpty {
                    EnglobedMessageStateView(kind: .empty, message: L("Nothing to show yet."))
                        .pagePadding()
                }
                if !quickPickSongs.isEmpty {
                    MusicShelfRow(
                        shelf: MusicShelf(
                            title: L("Quick picks"),
                            items: quickPickSongs.map { MusicShelfItem.song($0) }
                        ),
                        onPlaySong: playHomeSong,
                        onOpenCollection: openHomeCollection,
                        songLayout: .horizontalGrid
                    )
                }
                ForEach(homeCollectionShelves) { shelf in
                    MusicShelfRow(
                        shelf: shelf,
                        onPlaySong: playHomeSong,
                        onOpenCollection: openHomeCollection
                    )
                }
            }
        }
    }

    private var resumeSongs: [MusicSong] {
        guard !store.isPreview else { return [] }
        return YouTubeMusicHomePolicy.resumableHistory(localData.history).compactMap { entry in
            YouTubeLocalItemBridge.song(
                for: entry.metadata,
                queueEntryID: "resume-\(entry.id)"
            )
        }
    }

    private var quickPickSongs: [MusicSong] {
        YouTubeMusicHomePolicy.quickPicks(from: store.homeShelves)
    }

    private var homeCollectionShelves: [MusicShelf] {
        YouTubeMusicHomePolicy.collectionShelves(from: store.homeShelves)
    }

    private func playHomeSong(_ song: MusicSong, queue: [MusicSong]) {
        playMusic(MusicItemBridge.item(for: song), MusicItemBridge.items(for: queue))
    }

    private func openHomeCollection(_ collection: MusicCollection) {
        openRoute(.musicCollection(MusicCollectionRef(from: collection)))
    }

    private func prefetchHomeImages() async {
        let artworkSize = CGSize(
            width: EnglobedDesign.gridWidth6,
            height: EnglobedDesign.gridWidth6
        )
        let pixels = ImageMemoryCache.maxPixelSize(for: artworkSize, scale: displayScale)
        let songURLs = quickPickSongs.prefix(8).compactMap {
            $0.thumbnailURL.flatMap(URL.init(string:))
        }
        await ImageMemoryCache.prefetch(songURLs, maxConcurrent: 4, maxPixelSize: pixels)
        guard !Task.isCancelled else { return }

        let collectionURLs = homeCollectionShelves.flatMap(\.collections).prefix(8).compactMap {
            $0.thumbnailURL.flatMap(URL.init(string:))
        }
        await ImageMemoryCache.prefetch(collectionURLs, maxConcurrent: 4, maxPixelSize: pixels)
    }

    @ViewBuilder
    private var exploreContent: some View {
        switch store.explorePhase {
        case .idle, .loading:
            EnglobedSkeletonView(style: .square, width: EnglobedDesign.gridWidth6)
                .pagePadding()
        case .failed(let message):
            MusicErrorRow(message: message) { Task { await store.retryExplore() } }
        case .loaded:
            if let error = store.exploreErrors.first {
                MusicErrorRow(message: MusicErrorMessage.text(for: error)) { Task { await store.retryExplore() } }
            }
            if store.exploreIsEmpty, store.exploreErrors.isEmpty {
                EnglobedMessageStateView(kind: .empty, message: L("Nothing to show yet."))
                    .pagePadding()
            }
            if !store.moods.isEmpty {
                Text(L("Moods & genres"))
                    .font(EnglobedDesign.font(.headline, .bold))
                    .foregroundStyle(EnglobedDesign.primaryText)
                    .pagePadding()
                MoodGrid(moods: store.moods) { mood in
                    openRoute(.musicCollection(MusicCollectionRef(browseID: mood.browseID, title: mood.title, params: mood.params)))
                }
            }
            ForEach(store.newReleaseShelves) { shelf in
                MusicShelfRow(
                    shelf: shelf,
                    onPlaySong: { song, queue in playMusic(MusicItemBridge.item(for: song), MusicItemBridge.items(for: queue)) },
                    onOpenCollection: { openRoute(.musicCollection(MusicCollectionRef(from: $0))) }
                )
            }
            ForEach(store.chartShelves) { shelf in
                MusicShelfRow(
                    shelf: shelf,
                    onPlaySong: { song, queue in playMusic(MusicItemBridge.item(for: song), MusicItemBridge.items(for: queue)) },
                    onOpenCollection: { openRoute(.musicCollection(MusicCollectionRef(from: $0))) }
                )
            }
            ForEach(store.exploreShelves) { shelf in
                MusicShelfRow(
                    shelf: shelf,
                    onPlaySong: { song, queue in playMusic(MusicItemBridge.item(for: song), MusicItemBridge.items(for: queue)) },
                    onOpenCollection: { openRoute(.musicCollection(MusicCollectionRef(from: $0))) }
                )
            }
        }
    }

    private func openQueue() {
        MusicQueueNavigation.postDidOpen(from: .header)
        openRoute(.musicQueue)
    }
}

struct MusicErrorRow: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        ListRow(
            title: L("Retry"),
            subtitle: message,
            systemImage: "exclamationmark.triangle",
            action: retry
        )
        .pagePadding()
    }
}
