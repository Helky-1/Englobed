import SwiftUI
import TwitchKit

/// Page Twitch du menu : Following · Recommended · Trending · Categories.
struct TwitchLiveView: View {
    @Environment(\.playItem) private var playItem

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

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(16)) {
            PageTitle(text: L("Twitch"))
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .edgeToEdge()
        .task { await TwitchService.shared.bootstrap() }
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
                Color.black.opacity(0.7).ignoresSafeArea()
                TwitchLinkView(
                    onLinked: {
                        showLink = false
                        linked = true
                        needsReauth = false
                        reloadToken &+= 1
                    },
                    onCancel: { showLink = false }
                )
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous)
                        .fill(Color(white: 17 / 255))
                )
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
            emptyState(
                title: L("Twitch Client ID missing"),
                message: L("Add TwitchClientID to the app configuration to enable Twitch."),
                actionTitle: nil
            )
        } else if !linked {
            emptyState(
                title: L("Link Twitch"),
                message: L("Connect Twitch to browse Following, Trending, and Categories."),
                actionTitle: L("Connect Twitch")
            ) { showLink = true }
        } else if needsReauth {
            emptyState(
                title: L("Reconnect Twitch"),
                message: L("Your Twitch session expired. Reconnect to keep browsing and watching live."),
                actionTitle: L("Reconnect Twitch")
            ) { showLink = true }
        } else if loading && following.isEmpty && trending.isEmpty && categories.isEmpty {
            ProgressView(L("Loading Twitch…"))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error, following.isEmpty && trending.isEmpty {
            emptyState(
                title: L("Couldn't load Twitch"),
                message: error,
                actionTitle: L("Try again")
            ) { reloadToken &+= 1 }
        } else {
            browseScroll
        }
    }

    private var browseScroll: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.px(40)) {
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
            .padding(.bottom, Theme.px(40))
        }
    }

    private func liveRail(title: String, items: [Item], empty: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            Text(title)
                .font(Theme.font(Theme.xl, .semibold))
                .pagePadding()
            if items.isEmpty {
                Text(empty)
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
                    .pagePadding()
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: Theme.px(16)) {
                        ForEach(items) { item in
                            TwitchCard(item: item) {
                                if item.isTwitchStream {
                                    playItem(item, .straight)
                                }
                            }
                        }
                    }
                    .pagePadding()
                    .padding(.vertical, Theme.px(8))
                }
                .edgeToEdge()
            }
        }
        .focusSection()
    }

    private var categoryRail: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            Text(L("Categories"))
                .font(Theme.font(Theme.xl, .semibold))
                .pagePadding()
            if categories.isEmpty {
                Text(L("No categories available."))
                    .font(Theme.font(Theme.base))
                    .foregroundStyle(Theme.gray400)
                    .pagePadding()
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: Theme.px(16)) {
                        ForEach(categories) { game in
                            TwitchCard(item: game, portrait: true) {
                                Task { await openCategory(game) }
                            }
                        }
                    }
                    .pagePadding()
                    .padding(.vertical, Theme.px(8))
                }
                .edgeToEdge()
            }
        }
        .focusSection()
    }

    private func emptyState(
        title: String,
        message: String,
        actionTitle: String?,
        action: (() -> Void)? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: Theme.px(16)) {
            Text(title)
                .font(Theme.font(Theme.xl, .semibold))
            Text(message)
                .font(Theme.font(Theme.base))
                .foregroundStyle(Theme.gray400)
                .frame(maxWidth: Theme.px(560), alignment: .leading)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(SoftPillStyle())
            }
        }
        .pagePadding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusable()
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

private struct TwitchCard: View {
    @FocusState private var focused: Bool
    let item: Item
    var portrait = false
    let action: () -> Void

    private var size: CGSize {
        portrait
            ? CGSize(width: Theme.px(160), height: Theme.px(214))
            : CGSize(width: Theme.px(304), height: Theme.px(171))
    }

    private var viewersLabel: String? {
        guard !item.isTwitchGame, let raw = item.channelNumber, let count = Int(raw) else { return nil }
        return TwitchItemBridge.compactViewersLabel(count)
    }

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                RemoteImage(url: ArtURL.still(item, height: Int(size.height * 2)))
                    .frame(width: size.width, height: size.height)
                LinearGradient(
                    colors: [.clear, .black.opacity(0.75)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                VStack(alignment: .leading, spacing: Theme.px(2)) {
                    Text(item.isTwitchGame ? (item.name ?? "") : (item.seriesName ?? item.name ?? ""))
                        .font(Theme.font(15, .semibold))
                        .lineLimit(1)
                    if !item.isTwitchGame {
                        Text(item.name ?? "")
                            .font(Theme.font(13))
                            .foregroundStyle(Theme.gray300)
                            .lineLimit(1)
                    }
                }
                .padding(Theme.px(10))
            }
            .overlay(alignment: .topTrailing) {
                if let viewersLabel {
                    HStack(spacing: Theme.px(4)) {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text(viewersLabel)
                            .font(Theme.font(12, .semibold))
                            .monospacedDigit()
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, Theme.px(8))
                    .padding(.vertical, Theme.px(4))
                    .background(Capsule().fill(.black.opacity(0.65)))
                    .padding(Theme.px(8))
                }
            }
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: Theme.px(8), style: .continuous))
        }
        .buttonStyle(CardStyle())
        .focused($focused)
    }
}
