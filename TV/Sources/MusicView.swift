import SwiftUI
import YouTubeKit
import YouTubeMusicKit

/// Page « Music » : navigateur YouTube Music en mode invité (accueil, explorer,
/// recherche). La lecture passe par l'environnement `playMusic` (PlayFlow existant) ;
/// les collections s'ouvrent par `openRoute(.musicCollection)`.
struct MusicView: View {
    @State private var store = MusicStore()
    @State private var localData = YouTubeLocalDataCenter.shared
    /// Texte du champ de recherche — possédé par la vue (binding direct),
    /// propagé au store par `onChange` (pas de binding par closure).
    @State private var searchText = ""
    @Environment(\.playMusic) private var playMusic
    @Environment(Preferences.self) private var prefs
    @Environment(\.openRoute) private var openRoute
    @Environment(\.isShellPlaceActive) private var isActive
    @Environment(\.displayScale) private var displayScale

    /// Menu d'action d'un titre (radio, paroles, album).
    @State private var menuSong: MusicSongOccurrence?
    /// Paroles affichées dans une feuille.
    @State private var showingLyrics = false
    @State private var notice: String?
    @State private var radioSong: MusicSongOccurrence?
    @State private var lyricsSong: MusicSongOccurrence?
    @State private var showingPlaylistPicker = false
    @FocusState private var searchFocused: Bool
    @FocusState private var queueButtonFocused: Bool
    @Namespace private var scope

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: MediaTheme.sectionSpacing) {
                Text(L("YouTube Music"))
                    .font(MediaTheme.font(.pageTitle, .semibold))
                    .foregroundStyle(MediaTheme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .pagePadding()
                    .padding(.top, 60)

                sectionPicker
                    .pagePadding()

                HStack {
                    Spacer()
                    Button(L("Refresh"), systemImage: "arrow.clockwise") {
                        Task { await store.refresh() }
                    }
                    .buttonStyle(MediaButtonStyle(kind: .secondary))
                    Button(L("Queue"), systemImage: "list.bullets", action: openQueue)
                        .buttonStyle(MediaButtonStyle(kind: .secondary))
                        .focused($queueButtonFocused)
                }
                .pagePadding()
                .focusSection()

                switch store.section {
                case .home:
                    homeContent
                        .prefersDefaultFocus(true, in: scope)
                case .explore:
                    exploreContent
                        .prefersDefaultFocus(true, in: scope)
                case .search:
                    searchContent
                case .favorites:
                    MusicLibraryView(
                        onPlaySong: { song, queue in
                            playMusic(MusicItemBridge.item(for: song), MusicItemBridge.items(for: queue))
                        },
                        onSongMenu: { menuSong = MusicSongOccurrence(song: $0) },
                        onCreatePlaylist: { showingPlaylistPicker = true }
                    )
                    .prefersDefaultFocus(true, in: scope)
                }
            }
            .padding(.bottom, 60)
            .focusSection()
        }
        .mediaEdgeToEdge()
        .focusScope(scope)
        .musicSongMenu(presented: menuSong != nil) { menuSong = MusicSongOccurrence(song: $0) }
        .onReceive(NotificationCenter.default.publisher(for: MusicQueueNavigation.didClose)) { _ in
            guard isActive else { return }
            queueButtonFocused = true
        }
        .task(id: "\(store.section.rawValue)|\(isActive)") {
            guard isActive else { return }
            await YouTubeLocalDataCenter.shared.load()
            guard !Task.isCancelled, isActive else { return }
            switch store.section {
            case .home: await store.loadHome()
            case .explore: await store.loadExplore()
            case .search, .favorites: break
            }
        }
        .task(id: "\(store.section.rawValue)|\(store.homeShelves.map(\.id))|\(isActive)") {
            guard isActive, store.section == .home else { return }
            guard case .loaded = store.homePhase else { return }
            await prefetchHomeImages()
        }
        .task(id: "\(radioSong?.id ?? "")|\(isActive)") {
            guard isActive, let occurrence = radioSong else { return }
            let song = occurrence.song
            let songs = await store.radio(for: song)
            guard !Task.isCancelled, isActive else { return }
            radioSong = nil
            guard let first = songs.first else {
                notice = L("This radio didn't start.")
                return
            }
            playMusic(
                MusicItemBridge.item(for: first),
                MusicItemBridge.items(for: Array(songs.dropFirst()))
            )
        }
        .task(id: "\(lyricsSong?.id ?? "")|\(isActive)") {
            guard isActive, let occurrence = lyricsSong else { return }
            let song = occurrence.song
            await store.loadLyrics(for: song, isEnabled: prefs.youtubeMusicLyrics)
            guard !Task.isCancelled, isActive else { return }
            lyricsSong = nil
            showingLyrics = true
        }
        .onChange(of: isActive) { _, active in
            guard !active else { return }
            menuSong = nil
            showingLyrics = false
            showingPlaylistPicker = false
            notice = nil
            radioSong = nil
            lyricsSong = nil
        }
        .sheet(item: $menuSong) { occurrence in
            let song = occurrence.song
            MusicSongMenu(
                song: song,
                lyricsEnabled: prefs.youtubeMusicLyrics,
                onRadio: { startRadio(for: song) },
                onLyrics: {
                    menuSong = nil
                    showLyrics(for: song)
                },
                onAlbum: { browseID in
                    menuSong = nil
                    openRoute(.musicCollection(MusicCollectionRef(browseID: browseID, title: song.album ?? song.title, params: nil)))
                }
            )
        }
        .sheet(isPresented: $showingLyrics) {
            MusicLyricsView(store: store)
        }
        .sheet(isPresented: $showingPlaylistPicker) {
            MusicPlaylistPickerView(song: nil)
        }
        .overlay(alignment: .bottom) {
            if radioSong != nil || lyricsSong != nil {
                MusicLoadingNotice(
                    title: radioSong != nil ? L("Loading radio…") : L("Loading lyrics…")
                )
                .padding(.bottom, 60)
            } else if let notice {
                MediaNoticeView(title: notice)
                    .padding(.bottom, 60)
                    .transition(.opacity)
                    .task(id: notice) {
                        try? await Task.sleep(for: .seconds(4))
                        guard !Task.isCancelled else { return }
                        self.notice = nil
                    }
            }
        }
    }

    // MARK: - Sélecteur de section

    private var sectionPicker: some View {
        HStack(spacing: MediaTheme.contentSpacing) {
            ForEach(MusicStore.Section.allCases, id: \.rawValue) { section in
                Button {
                    store.select(section)
                } label: {
                    Text(sectionTitle(section))
                }
                .buttonStyle(MediaButtonStyle(kind: .selection(isCurrent: store.section == section)))
            }
        }
        .padding(.vertical, MediaTheme.focusReserve)
        .focusSection()
    }

    private func sectionTitle(_ section: MusicStore.Section) -> String {
        switch section {
        case .home: return L("Home")
        case .explore: return L("Explore")
        case .search: return L("Search")
        case .favorites: return L("Library")
        }
    }

    // MARK: - Accueil

    @ViewBuilder
    private var homeContent: some View {
        VStack(alignment: .leading, spacing: MediaTheme.sectionSpacing) {
            if !resumeSongs.isEmpty {
                MusicShelfRow(
                    shelf: MusicShelf(
                        title: L("Resume listening"),
                        items: resumeSongs.map { MusicShelfItem.song($0) }
                    ),
                    onPlaySong: playHomeSong,
                    onOpenCollection: openHomeCollection,
                    onSongMenu: { menuSong = MusicSongOccurrence(song: $0) },
                    songLayout: .horizontalGrid
                )
            }
            switch store.homePhase {
            case .idle, .loading:
                MediaLoadingView(kind: .collectionCard)
                    .pagePadding()
                    .padding(.top, 60)
            case .failed(let message):
                MusicErrorRow(message: message) { Task { await store.loadHome() } }
            case .loaded:
                if resumeSongs.isEmpty, quickPickSongs.isEmpty, homeCollectionShelves.isEmpty {
                    MediaEmptyStateView(
                        systemImage: "music.note",
                        title: L("Nothing to show yet.")
                    )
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
                        onSongMenu: { menuSong = MusicSongOccurrence(song: $0) },
                        songLayout: .horizontalGrid
                    )
                }
                ForEach(homeCollectionShelves) { shelf in
                    MusicShelfRow(
                        shelf: shelf,
                        onPlaySong: playHomeSong,
                        onOpenCollection: openHomeCollection,
                        onSongMenu: { menuSong = MusicSongOccurrence(song: $0) }
                    )
                }
            }
        }
    }

    private var resumeSongs: [MusicSong] {
        YouTubeMusicHomePolicy.resumableHistory(localData.history).compactMap { entry in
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
        let songSize = CGSize(
            width: MediaTheme.songArtworkSize,
            height: MediaTheme.songArtworkSize
        )
        let songPixels = ImageMemoryCache.maxPixelSize(for: songSize, scale: displayScale)
        let songURLs = quickPickSongs.prefix(8).compactMap {
            $0.thumbnailURL.flatMap(URL.init(string:))
        }
        await ImageMemoryCache.prefetch(songURLs, maxConcurrent: 4, maxPixelSize: songPixels)
        guard !Task.isCancelled else { return }

        let collectionSize = CGSize(
            width: MediaTheme.collectionArtworkSize,
            height: MediaTheme.collectionArtworkSize
        )
        let collectionPixels = ImageMemoryCache.maxPixelSize(for: collectionSize, scale: displayScale)
        let collectionURLs = homeCollectionShelves.flatMap(\.collections).prefix(8).compactMap {
            $0.thumbnailURL.flatMap(URL.init(string:))
        }
        await ImageMemoryCache.prefetch(collectionURLs, maxConcurrent: 4, maxPixelSize: collectionPixels)
    }

    // MARK: - Explorer

    @ViewBuilder
    private var exploreContent: some View {
        switch store.explorePhase {
        case .idle, .loading:
            MediaLoadingView(kind: .collectionCard)
                .pagePadding()
                .padding(.top, 60)
        case .failed(let message):
            MusicErrorRow(message: message) { Task { await store.retryExplore() } }
        case .loaded:
            if let error = store.exploreErrors.first {
                MusicErrorRow(message: MusicErrorMessage.text(for: error)) { Task { await store.retryExplore() } }
            }
            if store.exploreIsEmpty, store.exploreErrors.isEmpty {
                MediaEmptyStateView(
                    systemImage: "music.note",
                    title: L("Nothing to show yet.")
                )
                .pagePadding()
            }
            if !store.moods.isEmpty {
                Text(L("Moods & genres"))
                    .font(MediaTheme.font(.sectionTitle, .semibold))
                    .foregroundStyle(MediaTheme.textPrimary)
                    .pagePadding()
                MoodGrid(moods: store.moods) { mood in
                    openRoute(.musicCollection(MusicCollectionRef(browseID: mood.browseID, title: mood.title, params: mood.params)))
                }
            }
            ForEach(store.newReleaseShelves) { shelf in
                MusicShelfRow(
                    shelf: shelf,
                    onPlaySong: { song, queue in playMusic(MusicItemBridge.item(for: song), MusicItemBridge.items(for: queue)) },
                    onOpenCollection: { openRoute(.musicCollection(MusicCollectionRef(from: $0))) },
                    onSongMenu: { menuSong = MusicSongOccurrence(song: $0) }
                )
            }
            ForEach(store.chartShelves) { shelf in
                MusicShelfRow(
                    shelf: shelf,
                    onPlaySong: { song, queue in playMusic(MusicItemBridge.item(for: song), MusicItemBridge.items(for: queue)) },
                    onOpenCollection: { openRoute(.musicCollection(MusicCollectionRef(from: $0))) },
                    onSongMenu: { menuSong = MusicSongOccurrence(song: $0) }
                )
            }
            ForEach(store.exploreShelves) { shelf in
                MusicShelfRow(
                    shelf: shelf,
                    onPlaySong: { song, queue in playMusic(MusicItemBridge.item(for: song), MusicItemBridge.items(for: queue)) },
                    onOpenCollection: { openRoute(.musicCollection(MusicCollectionRef(from: $0))) },
                    onSongMenu: { menuSong = MusicSongOccurrence(song: $0) }
                )
            }
        }
    }

    // MARK: - Recherche

    @ViewBuilder
    private var searchContent: some View {
        VStack(alignment: .leading, spacing: MediaTheme.contentSpacing) {
            TextField(L("Search YouTube Music"), text: $searchText)
                .onChange(of: searchText) { _, new in store.search(new) }
                .focused($searchFocused)
                .mediaTextField(isFocused: searchFocused)
                .prefersDefaultFocus(true, in: scope)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: MediaTheme.contentSpacing) {
                    ForEach(MusicSearchFilter.allCases, id: \.rawValue) { filter in
                        Button {
                            store.setFilter(filter)
                        } label: {
                            Text(filterTitle(filter))
                        }
                        .buttonStyle(MediaButtonStyle(kind: .selection(isCurrent: store.searchFilter == filter)))
                    }
                }
                .padding(.vertical, MediaTheme.focusReserve)
            }
            .scrollClipDisabled()
        }
        .pagePadding()
        .focusSection()

        switch store.searchPhase {
        case .idle:
            EmptyView()
        case .loading:
            MediaLoadingView(kind: .songRow)
                .pagePadding()
        case .failed(let message):
            MusicErrorRow(message: message) {
                store.search(store.searchQuery)
            }
        case .loaded:
            if let page = store.searchPage, page.isEmpty {
                MediaEmptyStateView(
                    systemImage: "magnifyingglass",
                    title: L("No result for this search.")
                )
                .pagePadding()
            }
            if let page = store.searchPage {
                ForEach(page.shelves) { shelf in
                    MusicShelfRow(
                        shelf: shelf,
                        onPlaySong: { song, queue in playMusic(MusicItemBridge.item(for: song), MusicItemBridge.items(for: queue)) },
                        onOpenCollection: { openRoute(.musicCollection(MusicCollectionRef(from: $0))) },
                        onSongMenu: { menuSong = MusicSongOccurrence(song: $0) }
                    )
                }
            }
        }
    }

    private func filterTitle(_ filter: MusicSearchFilter) -> String {
        switch filter {
        case .all: return L("All")
        case .songs: return L("Songs")
        case .videos: return L("Videos")
        case .albums: return L("Albums")
        case .artists: return L("Artists")
        case .playlists: return L("Playlists")
        }
    }

    // MARK: - Actions

    private func openQueue() {
        openRoute(.musicQueue)
    }

    private func showLyrics(for song: MusicSong) {
        lyricsSong = MusicSongOccurrence(song: song)
    }

    /// Radio d'un titre : la file RDAMVM, lue depuis le premier titre.
    private func startRadio(for song: MusicSong) {
        menuSong = nil
        radioSong = MusicSongOccurrence(song: song)
    }
}

// MARK: - Styles partagés

struct MusicErrorRow: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        MediaErrorView(message: message, retryTitle: L("Retry"), onRetry: retry)
            .pagePadding()
    }
}
