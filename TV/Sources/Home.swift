import EnglobeDCore
import StremioKit
import SwiftUI
import TVServices
import YouTubeMusicKit

// The web app's home as a TV shows it: Continue watching, Next up and each catalog.

/// What's partway through, then the next episodes, one card a show, most recently watched or aired first,
/// as Continue watching and Next up are merged for the home row. `youTube` ajoute les vidéos
/// YouTube reprenables (historique local) à la même rangée, triée par date.
func mergeRows(_ resume: [Item], _ nextUp: [Item], _ youTube: [Item] = []) -> [Item] {
    // The later of when it was last watched and, for a next episode, when it aired (not still to come),
    // as the web app sorts it since Android v0.15.0; a next episode with no watch time stays last.
    let watched = { (item: Item) -> Date? in
        guard let last = parseDate(item.aiostreams?.showWatchedAt ?? item.userData?.lastPlayedDate) else { return nil }
        let aired = min(parseDate(item.premiereDate) ?? .distantPast, Date())
        return max(last, aired)
    }
    // Stable, so next episodes without a time stay after what's partway through.
    return ContinueWatchingMerge.merged(
        [resume, nextUp, youTube],
        keys: { item in [item.id, item.seriesId].compactMap { $0 } },
        date: watched
    )
}

/// Full catalog pull vs library-only (Continue / Next up / badges) after a return or watch.
enum HomeLoadMode {
    case full
    case libraryOnly
}

/// Debounce écritures `railFocus` — un focus carte ne frappe plus UserDefaults à chaque tick.
@MainActor
enum RailFocusMemory {
    private static var pending: [String: String] = [:]
    private static var flushTask: Task<Void, Never>?

    static func note(rowId: String, itemId: String) {
        pending[rowId] = itemId
        flushTask?.cancel()
        flushTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            flush()
        }
    }

    static func flush() {
        guard !pending.isEmpty else { return }
        var map = Preferences.stringDictionary(.shellRailFocus)
        for (rowId, itemId) in pending {
            map = ShellStateRestore.notingRailFocus(map, rowId: rowId, itemId: itemId)
        }
        pending.removeAll()
        Preferences.set(map, for: .shellRailFocus)
    }
}

struct HomeView: View {
    @Environment(Session.self) var session
    @Environment(Preferences.self) var prefs
    @Environment(HomeStore.self) var home
    @Environment(\.openRoute) var openRoute
    @Environment(\.isShellPlaceActive) var isActive
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.cardChrome) private var chrome
    @Bindable var reachability = NetworkReachability.shared
    @State var choice: VersionChoice?
    @State private var localData = YouTubeLocalDataCenter.shared
    /// Cache des vidéos YouTube reprenables : recalculé par `.task(id:)` sur la
    /// révision des données locales, pas à chaque rendu.
    @State private var youTubeResume: [Item]
    @State private var playGeneration: UInt64 = 0
    @State private var playTask: Task<Void, Never>?
    @State private var playItemID: String?
    @Namespace private var homeScope

    init() {
        // Valeur initiale synchrone : pas d'état « vide » qui clignote quand
        // seul YouTube a du contenu.
        _youTubeResume = State(initialValue: YouTubeResumeItems.items(
            from: YouTubeLocalDataCenter.shared.history,
            filters: YouTubeLocalDataCenter.shared.contentFilters
        ))
    }

    private var phase: ContentPhase {
        ScreenContentState.phase(
            isOffline: !reachability.isOnline,
            hasContent: home.hasContent || !youTubeResume.isEmpty,
            isLoading: home.loading,
            error: home.error
        )
    }

    private var presentationPhase: ContentPhase {
        ContentPresentationResolver.resolve(
            basePhase: phase,
            isOffline: !reachability.isOnline,
            hasContentForOfflinePresentation: home.hasContent || !youTubeResume.isEmpty
        )
    }

    func play(_ item: Item) {
        if item.isYouTubeVideo {
            // Lecteur direct à la position de reprise, sans fiche ni choix de version.
            choice = YouTubePlayChoice.make(for: item, startMs: item.resumeMs)
            return
        }
        if playTask != nil, playItemID == item.id { return }
        playGeneration &+= 1
        let generation = playGeneration
        playTask?.cancel()
        playItemID = item.id
        playTask = Task { @MainActor in
            defer {
                if playGeneration == generation {
                    playTask = nil
                    playItemID = nil
                }
            }
            let next = await playChoice(
                for: item,
                session: session,
                requireReleased: prefs.markUnaired
            )
            guard !Task.isCancelled, playGeneration == generation else { return }
            if let next {
                choice = next
            } else if item.isSeries {
                openRoute(.item(item))
            }
        }
    }

    private func cancelPlay() {
        playGeneration &+= 1
        playTask?.cancel()
        playTask = nil
        playItemID = nil
    }

    var body: some View {
        EnglobedContentStateView(
            phase: presentationPhase,
            hasCachedContent: home.hasContent || !youTubeResume.isEmpty,
            emptyMessage: L("Nothing here yet. Add catalogs to your configuration."),
            emptyActionTitle: L("Try again"),
            emptyAction: { Task { await load(.full) } },
            errorMessage: home.error ?? L("Something went wrong."),
            offlineMessage: L("You're offline. Check the network and try again."),
            retryTitle: L("Try again"),
            onRetry: { Task { await load(.full) } },
            skeleton: {
                HomeCatalogSkeletonList(
                    placeholders: home.catalogPlaceholders,
                    wideCardWidth: HomeCompactLayout.wideCardWidth,
                    posterWidth: HomeCompactLayout.posterWidth(for: chrome.posterSize),
                    rowSpacing: HomeCompactLayout.rowSpacing,
                    titleSpacing: HomeCompactLayout.titleSpacing,
                    verticalPadding: HomeCompactLayout.verticalPadding,
                    usesShelfPadding: true
                )
            },
            content: {
                ScrollView {
                    HomeRowsStack(
                        merging: prefs.flag("mergeNextUp", true),
                        resume: home.resume,
                        nextUp: home.nextUp,
                        youTubeResume: youTubeResume,
                        upcoming: home.upcoming,
                        libraries: home.libraries,
                        placeholders: home.catalogPlaceholders,
                        play: play,
                        openShow: openShow
                    )
                }
                .edgeToEdge()
                .focusScope(homeScope)
                .prefersDefaultFocus(true, in: homeScope)
            }
        )
        .task(id: isActive) {
            guard isActive else {
                cancelPlay()
                return
            }
            await refreshVisibleHome()
        }
        .task(id: localData.resumeRevision) {
            youTubeResume = YouTubeResumeItems.items(
                from: localData.history,
                filters: localData.contentFilters
            )
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { cancelPlay() }
            guard phase == .active, isActive else { return }
            home.foregroundRefreshTask?.cancel()
            home.foregroundRefreshTask = Task { await refreshVisibleHome() }
        }
        // Pop from detail / player: refresh watch rows only — catalogs stay until TTL.
        .refreshOnReturn {
            guard isActive else { return }
            await load(catalogsNeedRefresh ? .full : .libraryOnly)
        }
        .reloadOnWatchChange {
            guard isActive else { return }
            await load(.libraryOnly)
        }
        .onDisappear {
            cancelPlay()
        }
        .playFlow($choice) {
            NotificationCenter.default.post(name: .watchStateChanged, object: nil)
        }
    }
}
