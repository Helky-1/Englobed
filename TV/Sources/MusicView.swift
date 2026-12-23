import SwiftUI
import YouTubeKit
import YouTubeMusicKit

/// Page « Music » : navigateur YouTube Music en mode invité (accueil, explorer,
/// recherche). La lecture passe par l'environnement `playMusic` (PlayFlow existant) ;
/// les collections s'ouvrent par `openRoute(.musicCollection)`.
struct MusicView: View {
    @State private var store = MusicStore()
    @State private var favoritesStore = MusicFavoritesStore.shared
    /// Texte du champ de recherche — possédé par la vue (binding direct),
    /// propagé au store par `onChange` (pas de binding par closure).
    @State private var searchText = ""
    @Environment(\.playMusic) private var playMusic
    @Environment(Preferences.self) private var prefs
    @Environment(\.openRoute) private var openRoute
    @Environment(\.isShellPlaceActive) private var isActive

    /// Menu d'action d'un titre (radio, paroles, album).
    @State private var menuSong: MusicSong?
    /// Paroles affichées dans une feuille.
    @State private var showingLyrics = false
    @State private var notice: String?
    @FocusState private var searchFocused: Bool
    @FocusState private var queueButtonFocused: Bool

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.px(24)) {
                PageTitle(text: L("Music"))

                sectionPicker
                    .pagePadding()

                HStack {
                    Spacer()
                    Button(L("Queue"), systemImage: "list.bullets", action: openQueue)
                        .buttonStyle(SoftPillStyle())
                        .focused($queueButtonFocused)
                }
                .pagePadding()
                .focusSection()

                switch store.section {
                case .home: homeContent
                case .explore: exploreContent
                case .search: searchContent
                case .favorites: favoritesContent
                }
            }
            .padding(.bottom, Theme.px(40))
        }
        .edgeToEdge()
        .onReceive(NotificationCenter.default.publisher(for: MusicQueueNavigation.didClose)) { _ in
            queueButtonFocused = true
        }
        .task(id: "\(store.section.rawValue)|\(isActive)") {
            guard isActive else { return }
            await YouTubeLocalDataCenter.shared.load()
            switch store.section {
            case .home: await store.loadHome()
            case .explore: await store.loadExplore()
            case .search, .favorites: break
            }
        }
        .sheet(item: $menuSong) { song in
            MusicSongMenu(
                song: song,
                lyricsEnabled: prefs.youtubeMusicLyrics,
                onRadio: { startRadio(for: song) },
                onLyrics: {
                    menuSong = nil
                    Task { await store.loadLyrics(for: song, isEnabled: prefs.youtubeMusicLyrics); showingLyrics = true }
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
        .overlay(alignment: .bottom) {
            if let notice {
                Text(notice)
                    .font(Theme.font(Theme.base, .medium))
                    .padding(.horizontal, Theme.px(20))
                    .padding(.vertical, Theme.px(12))
                    .background(Color(white: 17 / 255).opacity(0.95), in: Capsule())
                    .padding(.bottom, Theme.px(40))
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
        HStack(spacing: Theme.px(8)) {
            ForEach(MusicStore.Section.allCases, id: \.rawValue) { section in
                Button {
                    store.select(section)
                } label: {
                    Text(sectionTitle(section))
                        .font(Theme.font(Theme.base, .medium))
                        .padding(.horizontal, Theme.px(20))
                        .frame(height: Theme.px(44))
                }
                .buttonStyle(SectionPillStyle(current: store.section == section))
            }
        }
        .focusSection()
    }

    private func sectionTitle(_ section: MusicStore.Section) -> String {
        switch section {
        case .home: return L("Home")
        case .explore: return L("Explore")
        case .search: return L("Search")
        case .favorites: return L("Favourites")
        }
    }

    // MARK: - Accueil

    @ViewBuilder
    private var homeContent: some View {
        switch store.homePhase {
        case .idle, .loading:
            ProgressView().pagePadding().padding(.top, Theme.px(40))
        case .failed(let message):
            MusicErrorRow(message: message) { Task { await store.loadHome() } }
        case .loaded:
            if store.homeShelves.isEmpty {
                Text(L("Nothing to show yet."))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
                    .pagePadding()
            }
            ForEach(store.homeShelves) { shelf in
                MusicShelfRow(
                    shelf: shelf,
                    onPlaySong: { song, queue in playMusic(MusicItemBridge.item(for: song), MusicItemBridge.items(for: queue)) },
                    onOpenCollection: { openRoute(.musicCollection(MusicCollectionRef(from: $0))) },
                    onSongMenu: { menuSong = $0 }
                )
            }
        }
    }

    @ViewBuilder
    private var favoritesContent: some View {
        let songs = favoritesStore.songs
        if songs.isEmpty {
            Text(L("Nothing to show yet."))
                .font(Theme.font(Theme.base))
                .foregroundStyle(Theme.gray400)
                .pagePadding()
        } else {
            ForEach(songs.enumerated(), id: \.element.id) { index, song in
                MusicSongRow(
                    song: song,
                    onPlay: {
                        playMusic(
                            MusicItemBridge.item(for: song),
                            MusicItemBridge.items(for: Array(songs.dropFirst(index + 1)))
                        )
                    },
                    onMenu: { menuSong = song }
                )
                .pagePadding()
            }
        }
    }

    // MARK: - Explorer

    @ViewBuilder
    private var exploreContent: some View {
        switch store.explorePhase {
        case .idle, .loading:
            ProgressView().pagePadding().padding(.top, Theme.px(40))
        case .failed(let message):
            MusicErrorRow(message: message) { Task { await store.retryExplore() } }
        case .loaded:
            if let error = store.exploreErrors.first {
                MusicErrorRow(message: MusicErrorMessage.text(for: error)) { Task { await store.retryExplore() } }
            }
            if store.exploreIsEmpty, store.exploreErrors.isEmpty {
                Text(L("Nothing to show yet."))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
                    .pagePadding()
            }
            if !store.moods.isEmpty {
                Text(L("Moods & genres"))
                    .font(Theme.font(Theme.xl, .semibold))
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
                    onSongMenu: { menuSong = $0 }
                )
            }
            ForEach(store.chartShelves) { shelf in
                MusicShelfRow(
                    shelf: shelf,
                    onPlaySong: { song, queue in playMusic(MusicItemBridge.item(for: song), MusicItemBridge.items(for: queue)) },
                    onOpenCollection: { openRoute(.musicCollection(MusicCollectionRef(from: $0))) },
                    onSongMenu: { menuSong = $0 }
                )
            }
            ForEach(store.exploreShelves) { shelf in
                MusicShelfRow(
                    shelf: shelf,
                    onPlaySong: { song, queue in playMusic(MusicItemBridge.item(for: song), MusicItemBridge.items(for: queue)) },
                    onOpenCollection: { openRoute(.musicCollection(MusicCollectionRef(from: $0))) },
                    onSongMenu: { menuSong = $0 }
                )
            }
        }
    }

    // MARK: - Recherche

    @ViewBuilder
    private var searchContent: some View {
        VStack(alignment: .leading, spacing: Theme.px(16)) {
            TextField(L("Search YouTube Music"), text: $searchText)
                .onChange(of: searchText) { _, new in store.search(new) }
            .focused($searchFocused)
            .padding(.horizontal, Theme.px(16))
            .frame(height: Theme.px(52))
            .background(Theme.gray800, in: .rect(cornerRadius: Theme.px(10)))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.px(10))
                    .stroke(searchFocused ? Theme.ring : Theme.gray700, lineWidth: Theme.px(1))
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.px(8)) {
                    ForEach(MusicSearchFilter.allCases, id: \.rawValue) { filter in
                        Button {
                            store.setFilter(filter)
                        } label: {
                            Text(filterTitle(filter))
                                .font(Theme.font(Theme.sm, .medium))
                                .padding(.horizontal, Theme.px(16))
                                .frame(height: Theme.px(36))
                        }
                        .buttonStyle(SectionPillStyle(current: store.searchFilter == filter))
                    }
                }
            }
        }
        .pagePadding()
        .focusSection()

        switch store.searchPhase {
        case .idle:
            EmptyView()
        case .loading:
            ProgressView().pagePadding()
        case .failed(let message):
            MusicErrorRow(message: message) {
                store.search(store.searchQuery)
            }
        case .loaded:
            if let page = store.searchPage, page.isEmpty {
                Text(L("No result for this search."))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
                    .pagePadding()
            }
            if let page = store.searchPage {
                ForEach(page.shelves) { shelf in
                    MusicShelfRow(
                        shelf: shelf,
                        onPlaySong: { song, queue in playMusic(MusicItemBridge.item(for: song), MusicItemBridge.items(for: queue)) },
                        onOpenCollection: { openRoute(.musicCollection(MusicCollectionRef(from: $0))) },
                        onSongMenu: { menuSong = $0 }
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

    /// Radio d'un titre : la file RDAMVM, lue depuis le premier titre.
    private func startRadio(for song: MusicSong) {
        menuSong = nil
        Task {
            let songs = await store.radio(for: song)
            guard let first = songs.first else {
                notice = L("This radio didn't start.")
                return
            }
            playMusic(
                MusicItemBridge.item(for: first),
                MusicItemBridge.items(for: Array(songs.dropFirst()))
            )
        }
    }
}

// MARK: - Styles partagés

/// Pilule de section / filtre : remplie quand elle est courante, anneau au focus.
struct SectionPillStyle: ButtonStyle {
    let current: Bool

    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .foregroundStyle(current || focused ? Color.white : Theme.gray400)
                .background(
                    Color.white.opacity(current ? 0.14 : (focused ? 0.08 : 0.04)),
                    in: Capsule()
                )
                .overlay {
                    if focused {
                        Capsule()
                            .strokeBorder(Theme.ring, lineWidth: Theme.ringWidth)
                            .padding(-(Theme.ringWidth + Theme.ringOffset))
                    }
                }
                .opacity(configuration.isPressed ? 0.8 : 1)
        }
    }
}

struct MusicErrorRow: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        HStack(spacing: Theme.px(16)) {
            Text(message)
                .font(Theme.font(Theme.base))
                .foregroundStyle(Theme.gray400)
                .lineLimit(2)
            Button(L("Retry"), action: retry)
                .buttonStyle(SoftPillStyle())
        }
        .pagePadding()
    }
}
