import SwiftUI
import YouTubeMusicKit

/// Page d'une collection YouTube Music (album, playlist, artiste, mix) :
/// en-tête, lecture totale / aléatoire, liste des titres et rayons associés.
struct MusicCollectionView: View {
    let ref: MusicCollectionRef

    @State private var store: MusicStore
    @Environment(\.playMusic) private var playMusic
    @Environment(\.openRoute) private var openRoute
    @Environment(\.isShellPlaceActive) private var isActive

    @Namespace private var collectionScope

    init(ref: MusicCollectionRef, store: MusicStore = MusicStore()) {
        self.ref = ref
        _store = State(initialValue: store)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: MediaTheme.sectionSpacing) {
                header

                switch store.collectionPhase {
                case .idle, .loading:
                    MediaLoadingView(kind: .songRow)
                        .pagePadding()
                case .failed:
                    MusicErrorRow(message: L("Unable to load this collection.")) {
                        Task { await store.openCollection(ref) }
                    }
                case .loaded:
                    if let page = store.collectionPage {
                        if shouldShowEmptyState(page) {
                            MediaEmptyStateView(
                                systemImage: "music.note",
                                title: L("No tracks to show.")
                            )
                            .pagePadding()
                        }
                        actionButtons(page: page)
                        trackList(page: page)
                        relatedShelves(page: page)
                    }
                }
            }
            .padding(.bottom, 60)
        }
        .mediaEdgeToEdge()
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

    // MARK: - En-tête

    @ViewBuilder
    private var header: some View {
        let page = store.collectionPage
        HStack(alignment: .bottom, spacing: MediaTheme.railSpacing) {
            if let thumbnail = (page?.thumbnailURL ?? ref.thumbnailURL).flatMap(URL.init(string:)) {
                RemoteImage(url: thumbnail, targetSize: CGSize(width: 300, height: 300))
                    .frame(width: 300, height: 300)
                    .clipShape(.rect(cornerRadius: MediaTheme.cardCornerRadius))
            }
            VStack(alignment: .leading, spacing: MediaTheme.compactSpacing) {
                Text(page.flatMap { $0.title.isEmpty ? nil : $0.title } ?? ref.title)
                    .font(MediaTheme.font(.pageTitle, .semibold))
                    .foregroundStyle(MediaTheme.textPrimary)
                    .lineLimit(2)
                if let subtitle = page?.subtitle ?? ref.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(MediaTheme.font(.body))
                        .foregroundStyle(MediaTheme.textTertiary)
                        .lineLimit(2)
                }
            }
        }
        .pagePadding()
        .padding(.top, 60)
    }

    // MARK: - Lecture

    @ViewBuilder
    private func actionButtons(page: MusicCollectionPage) -> some View {
        let tracks = page.playbackTracks
        if !tracks.isEmpty {
            HStack(spacing: MediaTheme.contentSpacing) {
                Button {
                    playMusic(
                        MusicItemBridge.item(for: tracks[0]),
                        MusicItemBridge.items(for: Array(tracks.dropFirst()))
                    )
                } label: {
                    Label(L("Play all"), systemImage: "play.fill")
                }
                .buttonStyle(MediaButtonStyle(kind: .primary))
                .prefersDefaultFocus(true, in: collectionScope)

                Button {
                    let shuffled = tracks.shuffled()
                    playMusic(
                        MusicItemBridge.item(for: shuffled[0]),
                        MusicItemBridge.items(for: Array(shuffled.dropFirst()))
                    )
                } label: {
                    Label(L("Shuffle"), systemImage: "shuffle")
                }
                .buttonStyle(MediaButtonStyle(kind: .secondary))
            }
            .pagePadding()
            .focusSection()
        }
    }

    @ViewBuilder
    private func trackList(page: MusicCollectionPage) -> some View {
        let songs = page.playbackTracks
        if !songs.isEmpty {
            LazyVStack(spacing: MediaTheme.contentSpacing) {
                ForEach(songs, id: \.queueEntryID) { song in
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
                        }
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
