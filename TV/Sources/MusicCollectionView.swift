import SwiftUI
import YouTubeMusicKit

/// Page d'une collection YouTube Music (album, playlist, artiste, mix) :
/// en-tête, lecture totale / aléatoire, liste des titres et rayons associés.
struct MusicCollectionView: View {
    let ref: MusicCollectionRef

    @State private var store = MusicStore()
    @Environment(\.playMusic) private var playMusic
    @Environment(\.openRoute) private var openRoute
    @Environment(\.isShellPlaceActive) private var isActive

    @State private var menuSong: MusicSong?
    @State private var showingLyrics = false
    @State private var notice: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.px(24)) {
                header

                switch store.collectionPhase {
                case .idle, .loading:
                    ProgressView().pagePadding()
                case .failed(let message):
                    MusicErrorRow(message: message) {
                        Task { await store.openCollection(browseID: ref.browseID, params: ref.params) }
                    }
                case .loaded:
                    if let page = store.collectionPage {
                        actionButtons(page: page)
                        trackList(page: page)
                        relatedShelves(page: page)
                    }
                }
            }
            .padding(.bottom, Theme.px(40))
        }
        .edgeToEdge()
        .task(id: "\(ref.browseID)|\(isActive)") {
            guard isActive else { return }
            await store.openCollection(browseID: ref.browseID, params: ref.params)
        }
        .sheet(item: $menuSong) { song in
            MusicSongMenu(
                song: song,
                onRadio: { startRadio(for: song) },
                onLyrics: {
                    menuSong = nil
                    Task { await store.loadLyrics(for: song); showingLyrics = true }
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

    // MARK: - En-tête

    @ViewBuilder
    private var header: some View {
        let page = store.collectionPage
        HStack(alignment: .bottom, spacing: Theme.px(24)) {
            if let thumbnail = (page?.thumbnailURL).flatMap(URL.init(string:)) {
                RemoteImage(url: thumbnail, targetSize: CGSize(width: Theme.px(200), height: Theme.px(200)))
                    .frame(width: Theme.px(200), height: Theme.px(200))
                    .clipShape(.rect(cornerRadius: Theme.px(12)))
            }
            VStack(alignment: .leading, spacing: Theme.px(8)) {
                Text(page?.title.isEmpty == false ? page!.title : ref.title)
                    .font(Theme.font(Theme.xl3, .bold))
                    .lineLimit(2)
                if let subtitle = page?.subtitle, !subtitle.isEmpty {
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
        let tracks = trackShelf(page)?.songs ?? []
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
        if let shelf = trackShelf(page), !shelf.songs.isEmpty {
            let songs = shelf.songs
            VStack(spacing: Theme.px(4)) {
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
    }

    @ViewBuilder
    private func relatedShelves(page: MusicCollectionPage) -> some View {
        // Préfiltré hors du ForEach : lignes unaires et identité stable.
        let trackShelfID = trackShelf(page)?.title
        let related = page.shelves.filter { $0.title != trackShelfID || $0.songs.isEmpty }
        ForEach(related) { shelf in
            MusicShelfRow(
                shelf: shelf,
                onPlaySong: { song, queue in
                    playMusic(MusicItemBridge.item(for: song), MusicItemBridge.items(for: queue))
                },
                onOpenCollection: { openRoute(.musicCollection(MusicCollectionRef(from: $0))) },
                onSongMenu: { menuSong = $0 }
            )
        }
    }

    /// Le premier rayon contenant des titres = la liste de piste de la collection.
    private func trackShelf(_ page: MusicCollectionPage) -> MusicShelf? {
        page.shelves.first { !$0.songs.isEmpty }
    }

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
