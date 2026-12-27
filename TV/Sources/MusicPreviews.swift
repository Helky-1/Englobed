#if DEBUG
import Foundation
import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct MusicPreviewHTTP: YouTubeHTTPPerforming {
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        throw URLError(.notConnectedToInternet)
    }
}

enum MusicPreviewData {
    static let song = MusicSong(
        videoID: YouTubeVideoID("dQw4w9WgXcQ")!,
        title: "Preview song",
        artists: ["Preview artist"],
        album: "Preview album",
        durationSeconds: 225,
        queueEntryID: "preview-song"
    )

    static let collection = MusicCollection(
        browseID: "VLpreview",
        title: "Preview playlist",
        subtitle: "Preview subtitle",
        kind: .playlist
    )

    static let shelf = MusicShelf(
        title: "Preview shelf",
        items: [.song(song), .collection(collection)]
    )

    static let collectionPage = MusicCollectionPage(
        title: "Preview playlist",
        subtitle: "Preview subtitle",
        author: "Preview artist",
        detailsText: "1 title • 3:45",
        shelves: [MusicShelf(title: "Preview tracks", items: [.song(song)])]
    )

    static let emptyCollectionPage = MusicCollectionPage(
        title: "Empty playlist",
        shelves: []
    )

    static let ref = MusicCollectionRef(
        browseID: "VLpreview",
        title: "Preview playlist",
        kind: .playlist
    )
}

#Preview("Music — Loading") {
    MusicView(store: MusicStore(previewState: .loading))
        .environment(Preferences())
        .environment(MusicPlaybackSession())
}

#Preview("Music — Content") {
    MusicView(store: MusicStore(previewState: .content))
        .environment(Preferences())
        .environment(MusicPlaybackSession())
}

#Preview("Music — Empty") {
    MusicView(store: MusicStore(previewState: .empty))
        .environment(Preferences())
        .environment(MusicPlaybackSession())
}

#Preview("Music — Error") {
    MusicView(store: MusicStore(previewState: .error))
        .environment(Preferences())
        .environment(MusicPlaybackSession())
}

#Preview("Collection — Loading") {
    MusicCollectionView(
        ref: MusicPreviewData.ref,
        store: MusicStore(previewState: .loading)
    )
    .environment(Preferences())
    .environment(MusicPlaybackSession())
}

#Preview("Collection — Content") {
    MusicCollectionView(
        ref: MusicPreviewData.ref,
        store: MusicStore(previewState: .content)
    )
    .environment(Preferences())
    .environment(MusicPlaybackSession())
}

#Preview("Collection — Empty") {
    MusicCollectionView(
        ref: MusicPreviewData.ref,
        store: MusicStore(previewState: .empty)
    )
    .environment(Preferences())
    .environment(MusicPlaybackSession())
}

#Preview("Collection — Error") {
    MusicCollectionView(
        ref: MusicPreviewData.ref,
        store: MusicStore(previewState: .error)
    )
    .environment(Preferences())
    .environment(MusicPlaybackSession())
}
#endif
