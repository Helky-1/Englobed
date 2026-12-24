import SwiftUI
import YouTubeMusicKit

/// Page d'une collection YouTube Music (album, playlist, artiste, mix) :
/// en-tête, lecture totale / aléatoire, liste des titres et rayons associés.
struct MusicCollectionView: View {
    let ref: MusicCollectionRef

    @State private var store = MusicStore()
    @Environment(\.playMusic) private var playMusic
    @Environment(Preferences.self) private var prefs
    @Environment(\.openRoute) private var openRoute
    @Environment(\.isShellPlaceActive) private var isActive

    @State private var menuSong: MusicSongOccurrence?
    @State private var showingLyrics = false
    @State private var notice: String?
    @State private var radioSong: MusicSongOccurrence?
    @State private var lyricsSong: MusicSongOccurrence?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.px(24)) {
                header

                switch store.collectionPhase {
                case .idle, .loading:
                    ProgressView().pagePadding()
                case .failed:
                    MusicErrorRow(message: L("Unable to load this collection.")) {
                        Task { await store.openCollection(ref) }
                    }
                case .loaded:
                    if let page = store.collectionPage {
                        if shouldShowEmptyState(page) {
                            MusicErrorRow(message: L("No tracks to show.")) {
                                Task { await store.openCollection(ref) }
                            }
                        }
                        actionButtons(page: page)
                        trackList(page: page)
                        relatedShelves(page: page)
                    }
                }
            }
            .padding(.bottom, Theme.px(40))
        }
        .mediaEdgeToEdge()
        .musicSongMenu(presented: menuSong != nil) { menuSong = MusicSongOccurrence(song: $0) }
        .navigationTitle(ref.title.isEmpty ? L("YouTube Music") : ref.title)
        .task(id: "\(ref.kind.rawValue):\(ref.browseID)|\(isActive)") {
            guard isActive else { return }
            await YouTubeLocalDataCenter.shared.load()
            guard !Task.isCancelled, isActive else { return }
            await store.openCollection(ref)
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
        .overlay(alignment: .bottom) {
            if radioSong != nil || lyricsSong != nil {
                MusicLoadingNotice(
                    title: radioSong != nil ? L("Loading radio…") : L("Loading lyrics…")
                )
                .padding(.bottom, Theme.px(40))
            } else if let notice {
                Text(notice)
                    .font(Theme.font(Theme.base, .medium))
                    .padding(.horizontal, Theme.px(20))
                    .padding(.vertical, Theme.px(12))
                    .englobedGlassSurface(cornerRadius: Theme.px(24), elevated: true)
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

    // MARK: - En-tête

    @ViewBuilder
    private var header: some View {
        let page = store.collectionPage
        HStack(alignment: .bottom, spacing: Theme.px(24)) {
            if let thumbnail = (page?.thumbnailURL ?? ref.thumbnailURL).flatMap(URL.init(string:)) {
                RemoteImage(url: thumbnail, targetSize: CGSize(width: Theme.px(200), height: Theme.px(200)))
                    .frame(width: Theme.px(200), height: Theme.px(200))
                    .clipShape(.rect(cornerRadius: Theme.px(12)))
            }
            VStack(alignment: .leading, spacing: Theme.px(8)) {
                Text(page.flatMap { $0.title.isEmpty ? nil : $0.title } ?? ref.title)
                    .font(Theme.font(Theme.xl3, .bold))
                    .lineLimit(2)
                if let subtitle = page?.subtitle ?? ref.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(Theme.font(Theme.base))
                        .foregroundStyle(Theme.gray400)
                        .lineLimit(2)
                }
            }
        }
        .pagePadding()
        .padding(.top, Theme.px(40))
    }

    // MARK: - Lecture

    @ViewBuilder
    private func actionButtons(page: MusicCollectionPage) -> some View {
        let tracks = page.playbackTracks
        if !tracks.isEmpty {
            HStack(spacing: Theme.px(12)) {
                Button {
                    playMusic(
                        MusicItemBridge.item(for: tracks[0]),
                        MusicItemBridge.items(for: Array(tracks.dropFirst()))
                    )
                } label: {
                    Label(L("Play all"), systemImage: "play.fill")
                        .font(Theme.font(Theme.base, .medium))
                        .padding(.horizontal, Theme.px(20))
                        .frame(height: Theme.px(48))
                }
                .buttonStyle(PrimaryPillStyle())

                Button {
                    let shuffled = tracks.shuffled()
                    playMusic(
                        MusicItemBridge.item(for: shuffled[0]),
                        MusicItemBridge.items(for: Array(shuffled.dropFirst()))
                    )
                } label: {
                    Label(L("Shuffle"), systemImage: "shuffle")
                        .font(Theme.font(Theme.base, .medium))
                        .padding(.horizontal, Theme.px(20))
                        .frame(height: Theme.px(48))
                }
                .buttonStyle(SoftPillStyle())
            }
            .pagePadding()
            .focusSection()
        }
    }

    @ViewBuilder
    private func trackList(page: MusicCollectionPage) -> some View {
        let songs = page.playbackTracks
        if !songs.isEmpty {
            LazyVStack(spacing: Theme.px(4)) {
                ForEach(Array(songs.enumerated()), id: \.element.queueEntryID) { _, song in
                    MusicSongRow(
                        song: song,
                        onPlay: {
                            guard let index = songs.firstIndex(where: {
                                $0.queueEntryID == song.queueEntryID
                            }) else { return }
                            playMusic(
                                MusicItemBridge.item(for: song),
                                MusicItemBridge.items(for: Array(songs.dropFirst(index + 1)))
                            )
                        },
                        onMenu: { menuSong = MusicSongOccurrence(song: song) }
                    )
                    .pagePadding()
                }
            }
        }
    }

    @ViewBuilder
    private func relatedShelves(page: MusicCollectionPage) -> some View {
        // Préfiltré hors du ForEach : lignes unaires et identité stable.
        let playbackShelfID = page.playbackShelf?.id
        let related = page.shelves.filter { $0.id != playbackShelfID }
        ForEach(related) { shelf in
            MusicShelfRow(
                shelf: shelf,
                onPlaySong: { song, queue in
                    playMusic(MusicItemBridge.item(for: song), MusicItemBridge.items(for: queue))
                },
                onOpenCollection: { openRoute(.musicCollection(MusicCollectionRef(from: $0))) },
                onSongMenu: { menuSong = MusicSongOccurrence(song: $0) }
            )
        }
    }

    private func shouldShowEmptyState(_ page: MusicCollectionPage) -> Bool {
        guard page.songs.isEmpty else { return false }
        if page.shelves.isEmpty { return true }
        return ref.kind == .playlist || ref.kind == .album || ref.kind == .station
    }

    private func showLyrics(for song: MusicSong) {
        lyricsSong = MusicSongOccurrence(song: song)
    }

    private func startRadio(for song: MusicSong) {
        menuSong = nil
        radioSong = MusicSongOccurrence(song: song)
    }
}
