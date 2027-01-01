import SwiftUI
import YouTubeKit
import YouTubeMusicKit

struct MusicSearchView: View {
    @State private var store: MusicStore
    @State private var searchText = ""
    @FocusState private var searchFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.playMusic) private var playMusic
    @Environment(\.openRoute) private var openRoute
    @Environment(\.isShellPlaceActive) private var isActive
    @Namespace private var scope

    @MainActor init(store: MusicStore? = nil) {
        let resolved = store ?? MusicStore()
        resolved.select(.search)
        _store = State(initialValue: resolved)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: EnglobedDesign.rowSpacing) {
                searchContent
            }
            .padding(.bottom, EnglobedDesign.space64)
            .focusSection()
        }
        .mediaEdgeToEdge()
        .background(EnglobedDesign.background)
        .focusScope(scope)
        .navigationTitle(L("Search YouTube Music"))
        .searchable(text: $searchText, placement: .automatic, prompt: L("Search YouTube Music"))
        .searchFocused($searchFocused)
        .defaultFocus($searchFocused, true)
        .onExitCommand { dismiss() }
        .musicSongMenu(store: store)
        .task(id: isActive) {
            guard isActive, !store.isPreview else { return }
            await YouTubeLocalDataCenter.shared.load()
        }
        .task(id: "\(searchText)|\(isActive)") {
            if isActive {
                store.search(searchText)
            } else {
                store.cancelSearch()
            }
        }
        .onDisappear { store.cancelSearch() }
    }

    @ViewBuilder
    private var searchContent: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
            SectionPills(
                items: MusicSearchFilter.allCases.map {
                    SectionPills.Item(id: $0.rawValue, title: filterTitle($0))
                },
                selectedID: store.searchFilter.rawValue,
                prefersSelectedFocus: true,
                onSelect: { id in
                    guard let filter = MusicSearchFilter(rawValue: id) else { return }
                    store.setFilter(filter)
                }
            )
            .padding(.vertical, EnglobedDesign.space8)
        }
        .pagePadding()
        .focusSection()

        switch store.searchPhase {
        case .idle:
            EnglobedMessageStateView(
                kind: .empty,
                message: store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? L("Start typing to search YouTube Music.")
                    : L("The YouTube Music request was cancelled.")
            )
            .pagePadding()
        case .loading:
            EnglobedSkeletonView(style: .row)
                .pagePadding()
        case .failed(let message):
            EnglobedMessageStateView(
                kind: .error,
                message: message,
                actionTitle: L("Try again"),
                onAction: { store.search(store.searchQuery) }
            )
            .pagePadding()
        case .loaded:
            if let page = store.searchPage, page.isEmpty {
                EnglobedMessageStateView(kind: .empty, message: L("No result for this search."))
                    .pagePadding()
            }
            if let page = store.searchPage {
                ForEach(page.shelves) { shelf in
                    MusicShelfRow(
                        shelf: shelf,
                        onPlaySong: { song, queue in playMusic(MusicItemBridge.item(for: song), MusicItemBridge.items(for: queue)) },
                        onOpenCollection: { openRoute(.musicCollection(MusicCollectionRef(from: $0))) }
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
}
