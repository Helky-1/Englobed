import SwiftUI
import YouTubeKit
import YouTubeMusicKit

extension FocusedValues {
    @Entry var musicSong: MusicSong?
}

extension EnvironmentValues {
    @Entry var musicSongMenuPresented = false
    @Entry var musicSongMenuController: MusicSongMenuController?
}

struct MusicSongMenuModifier: ViewModifier {
    let store: MusicStore

    @FocusedValue(\.musicSong) private var focusedSong
    @Environment(\.playMusicQueue) private var playMusicQueue
    @Environment(\.openRoute) private var openRoute
    @Environment(MusicPlaybackSession.self) private var playback
    @Environment(Preferences.self) private var prefs
    @Environment(\.isShellPlaceActive) private var isActive
    @State private var controller = MusicSongMenuController()

    func body(content: Content) -> some View {
        content
            .environment(\.musicSongMenuPresented, controller.menuSong != nil)
            .environment(\.musicSongMenuController, controller)
            .overlay {
                PressHold(
                    presses: [.select],
                    begin: { _ in
                        guard controller.menuSong == nil, let focusedSong else { return false }
                        controller.open(focusedSong)
                        return true
                    },
                    end: {}
                )
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
            }
            .fullScreenCover(item: $controller.menuSong) { occurrence in
                let song = occurrence.song
                MusicSongMenu(
                    song: song,
                    lyricsEnabled: prefs.youtubeMusicLyrics,
                    onPlayNext: { controller.enqueue(song, insertion: .playNext) },
                    onAddToQueue: { controller.enqueue(song, insertion: .append) },
                    onRadio: { startRadio(for: song) },
                    onLyrics: {
                        controller.menuSong = nil
                        showLyrics(for: song)
                    },
                    onAlbum: { browseID in
                        controller.menuSong = nil
                        openRoute(.musicCollection(MusicCollectionRef(
                            browseID: browseID,
                            title: song.album ?? song.title,
                            params: nil,
                            kind: .album
                        )))
                    },
                    onArtist: { browseID, name in
                        controller.menuSong = nil
                        openRoute(.musicCollection(MusicCollectionRef(
                            browseID: browseID,
                            title: name,
                            kind: .artist
                        )))
                    }
                )
            }
            .fullScreenCover(isPresented: $controller.showingLyrics) {
                MusicLyricsView(store: store)
            }
            .overlay(alignment: .bottom) {
                if controller.radioSong != nil || controller.lyricsSong != nil {
                    MusicLoadingNotice(
                        title: controller.radioSong != nil ? L("Loading radio…") : L("Loading lyrics…")
                    )
                    .padding(.bottom, 60)
                } else if let notice = controller.notice {
                    MusicLoadingNotice(title: notice, showsProgress: false)
                        .padding(.bottom, 60)
                        .transition(.opacity)
                        .task(id: notice) {
                            try? await Task.sleep(for: .seconds(4))
                            guard !Task.isCancelled else { return }
                            controller.notice = nil
                        }
                }
            }
            .task(id: "\(controller.radioSong?.id ?? "")|\(isActive)") {
                guard isActive, !store.isPreview, let occurrence = controller.radioSong else { return }
                let song = occurrence.song
                let page = await store.radioPage(for: song)
                guard !Task.isCancelled, isActive else { return }
                controller.radioSong = nil
                guard let page, let first = page.songs.first else {
                    controller.notice = L("This radio didn't start.")
                    return
                }
                let radio = YouTubeMusicRadioState(seedVideoID: song.videoID, page: page)
                playMusicQueue(MusicQueuePlayback(
                    current: MusicItemBridge.item(for: first),
                    upNext: MusicItemBridge.items(for: Array(page.songs.dropFirst())),
                    history: [],
                    radio: radio
                ))
            }
            .task(id: controller.queueRequest?.id) {
                guard !store.isPreview, let request = controller.queueRequest else { return }
                let insertion: YouTubeQueueInsertion
                switch request.insertion {
                case .playNext: insertion = .playNext
                case .append: insertion = .append
                }
                let succeeded = await playback.enqueue(
                    request.occurrence.song,
                    insertion: insertion
                )
                controller.queueRequest = nil
                if succeeded {
                    switch request.insertion {
                    case .playNext: controller.notice = L("Will play next")
                    case .append: controller.notice = L("Added to queue")
                    }
                } else {
                    controller.notice = L("Couldn't update the queue. Try again.")
                }
            }
            .task(id: "\(controller.lyricsSong?.id ?? "")|\(isActive)") {
                guard isActive, !store.isPreview, let occurrence = controller.lyricsSong else { return }
                let song = occurrence.song
                await store.loadLyrics(for: song, isEnabled: prefs.youtubeMusicLyrics)
                guard !Task.isCancelled, isActive else { return }
                controller.lyricsSong = nil
                controller.showingLyrics = true
            }
            .onChange(of: isActive) { _, active in
                guard !active else { return }
                controller.reset()
            }
    }

    private func showLyrics(for song: MusicSong) {
        controller.lyricsSong = MusicSongOccurrence(song: song)
    }

    private func startRadio(for song: MusicSong) {
        controller.menuSong = nil
        controller.radioSong = MusicSongOccurrence(song: song)
    }
}

extension View {
    func musicSongMenu(store: MusicStore) -> some View {
        modifier(MusicSongMenuModifier(store: store))
    }
}
