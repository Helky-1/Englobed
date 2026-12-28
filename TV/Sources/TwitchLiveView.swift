import SwiftUI
import TwitchKit

/// Page Twitch du menu : Following · Recommended · Trending · Categories.
struct TwitchLiveView: View {
    @Environment(\.playItem) private var playItem
    @Bindable private var reachability = NetworkReachability.shared
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// Soft refresh au retour rail / foreground — évite un Helix à chaque aller-retour.
    private static let staleInterval: TimeInterval = 60

    @State private var following: [Item] = []
    @State private var recommended: [Item] = []
    @State private var trending: [Item] = []
    @State private var categories: [Item] = []
    @State private var categoryStreams: [Item] = []
    @State private var selectedCategory: Item?
    @State private var loading = false
    @State private var error: String?
    @State private var needsReauth = false
    @State private var showLink = false
    @State private var reloadToken = 0
    @State private var linked = false
    @State private var lastLoadedAt: Date?

    private var hasCachedContent: Bool {
        !following.isEmpty || !recommended.isEmpty || !trending.isEmpty
            || !categories.isEmpty || !categoryStreams.isEmpty
    }

    private var linkScrim: Color {
        reduceTransparency ? EnglobedTheme.Design.background : Color.black.opacity(0.7)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RefontePageTitle(text: L("Twitch"))
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.top, EnglobedTheme.Design.pageVerticalMargin)
        .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)
        .padding(.bottom, EnglobedTheme.Design.pageVerticalMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(EnglobedTheme.Design.background)
        .edgeToEdge()
        .task(id: "bootstrap") { await TwitchService.shared.bootstrap() }
        .task(id: reloadToken) { await reload() }
        .onReceive(NotificationCenter.default.publisher(for: .twitchNeedsReauthentication)) { _ in
            needsReauth = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .twitchAccessTokenDidRefresh)) { _ in
            needsReauth = false
            linked = true
            reloadToken &+= 1
        }
        .onReceive(NotificationCenter.default.publisher(for: .twitchBrowseBecameVisible)) { _ in
            refreshIfStale()
        }
        .fullScreenCover(isPresented: $showLink) {
            ZStack {
                linkScrim.ignoresSafeArea()
                TwitchLinkView(
                    onLinked: {
                        showLink = false
                        linked = true
                        needsReauth = false
                        reloadToken &+= 1
                    },
                    onCancel: { showLink = false }
                )
                .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)
                .padding(.vertical, EnglobedTheme.Design.pageVerticalMargin)
            }
            .presentationBackground(.clear)
        }
    }

    /// Soft reload si le browse a déjà chargé une fois et que le TTL est dépassé.
    private func refreshIfStale() {
        guard lastLoadedAt != nil else { return }
        guard !loading else { return }
        guard linked, !needsReauth else { return }
        if let lastLoadedAt, Date().timeIntervalSince(lastLoadedAt) < Self.staleInterval { return }
        reloadToken &+= 1
    }

    @ViewBuilder
    private var content: some View {
        if !TwitchConfig.resolved().isConfigured {
            messageState(
                kind: .empty,
                title: L("Twitch Client ID missing"),
                message: L("Add TwitchClientID to the app configuration to enable Twitch."),
                actionTitle: nil
            )
        } else if !linked {
            messageState(
                kind: .empty,
                title: L("Link Twitch"),
                message: L("Connect Twitch to browse Following, Trending, and Categories."),
                actionTitle: L("Connect Twitch")
            ) { showLink = true }
        } else if needsReauth {
            messageState(
                kind: .empty,
                title: L("Reconnect Twitch"),
                message: L("Your Twitch session expired. Reconnect to keep browsing and watching live."),
                actionTitle: L("Reconnect Twitch")
            ) { showLink = true }
        } else if loading && following.isEmpty && trending.isEmpty && categories.isEmpty {
            TwitchLoadingView()
        } else if let error, following.isEmpty && trending.isEmpty {
            messageState(
                kind: .error,
                title: L("Couldn't load Twitch"),
                message: error,
                actionTitle: L("Try again")
            ) { reloadToken &+= 1 }
        } else if !reachability.isOnline && !hasCachedContent {
            messageState(
                kind: .offline,
                title: nil,
                message: L("You're offline. Check the network and try again."),
                actionTitle: L("Try again")
            ) { reloadToken &+= 1 }
        } else {
            browseContent
        }
    }

    private func messageState(
        kind: EnglobedMessageStateView.Kind,
        title: String?,
        message: String,
        actionTitle: String?,
        action: (() -> Void)? = nil
    ) -> some View {
        EnglobedMessageStateView(
            kind: kind,
            message: message,
            actionTitle: actionTitle,
            onAction: action,
            title: title
        )
    }

    private var browseContent: some View {
        VStack(spacing: 0) {
            if !reachability.isOnline {
                EnglobedOfflineBanner(
                    message: L("You're offline. Check the network and try again."),
                    actionTitle: L("Try again"),
                    onAction: { reloadToken &+= 1 }
                )
                .padding(.bottom, EnglobedTheme.Design.space24)
            }
            browseScroll
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var browseScroll: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: EnglobedTheme.Design.space40) {
                liveRail(title: L("Following"), items: following, empty: L("No followed channels are live right now."))
                if !recommended.isEmpty {
                    liveRail(
                        title: L("Live channels we think you'll like"),
                        items: recommended,
                        empty: L("No recommendations right now.")
                    )
                }
                liveRail(title: L("Trending"), items: trending, empty: L("No trending streams yet."))
                categoryRail
                if let selectedCategory {
                    liveRail(
                        title: L("Live in %@", selectedCategory.name ?? ""),
                        items: categoryStreams,
                        empty: L("No live streams in this category.")
                    )
                }
            }
            .padding(.bottom, EnglobedTheme.Design.space40)
        }
        .scrollClipDisabled()
        .focusSection()
    }

    @ViewBuilder
    private func liveRail(title: String, items: [Item], empty: String) -> some View {
        if items.isEmpty {
            emptyRail(title: title, message: empty)
        } else {
            Shelf(title: title, emptyMessage: empty) {
                ForEach(items) { item in
                    TwitchCard(item: item) {
                        if item.isTwitchStream {
                            playItem(item, .straight)
                        }
                    }
                }
            }
            .focusSection()
        }
    }

    @ViewBuilder
    private var categoryRail: some View {
        if categories.isEmpty {
            emptyRail(title: L("Categories"), message: L("No categories available."))
        } else {
            Shelf(title: L("Categories"), emptyMessage: L("No categories available.")) {
                ForEach(categories) { game in
                    TwitchCard(item: game) {
                        Task { await openCategory(game) }
                    }
                }
            }
            .focusSection()
        }
    }

    private func emptyRail(title: String, message: String) -> some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            Text(title)
                .font(EnglobedTheme.Design.font(.headline, .bold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Text(message)
                .font(EnglobedTheme.Design.font(.body))
                .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @MainActor
    private func reload() async {
        linked = await TwitchService.shared.isLinked
        needsReauth = await TwitchService.shared.needsReauthentication
        guard linked, !needsReauth else { return }
        loading = true
        error = nil
        defer {
            loading = false
            lastLoadedAt = Date()
        }
        do {
            async let followingLive = TwitchService.shared.followingLive(limit: 100)
            async let trendingLive = TwitchService.shared.trending(limit: 40)
            async let games = TwitchService.shared.categories(limit: 40)
            let (f, t, g) = try await (followingLive, trendingLive, games)
            following = f.map(TwitchItemBridge.streamItem)
            trending = t.map(TwitchItemBridge.streamItem)
            categories = g.map(TwitchItemBridge.gameItem)
            recommended = ((try? await TwitchService.shared.recommendedLive(limit: 24)) ?? [])
                .map(TwitchItemBridge.streamItem)
            if let selectedCategory {
                await openCategory(selectedCategory)
            }
        } catch TwitchError.unauthorized {
            needsReauth = true
        } catch {
            self.error = error.localizedDescription
        }
    }

    @MainActor
    private func openCategory(_ game: Item) async {
        selectedCategory = game
        categoryStreams = []
        guard let gameID = TwitchItemID.gameID(from: game.id) else { return }
        do {
            let streams = try await TwitchService.shared.streams(inGame: gameID, limit: 40)
            categoryStreams = streams.map(TwitchItemBridge.streamItem)
        } catch {
            categoryStreams = []
        }
    }
}
