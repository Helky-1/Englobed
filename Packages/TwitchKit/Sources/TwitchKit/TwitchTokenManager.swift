import Foundation

/// Propriétaire unique load / save / refresh OAuth Twitch.
public final class TwitchTokenManager: @unchecked Sendable {
    public static let shared: TwitchTokenManager = {
        #if canImport(Security)
        TwitchTokenManager(store: KeychainTwitchTokenStore())
        #else
        TwitchTokenManager(store: UserDefaultsTwitchTokenStore())
        #endif
    }()

    public static let accessTokenUserInfoKey = "accessToken"
    public static let proactiveLead: TimeInterval = 600

    private let store: any TwitchTokenStoring
    private let auth: TwitchAuthService
    private let lock = NSLock()
    private var refreshTask: Task<TwitchTokens, Error>?
    private var proactiveTask: Task<Void, Never>?
    private var _needsReauthentication = false

    public init(
        store: any TwitchTokenStoring,
        auth: TwitchAuthService = TwitchAuthService(config: .resolved())
    ) {
        self.store = store
        self.auth = auth
    }

    public var isLinked: Bool { store.load() != nil }

    public var needsReauthentication: Bool {
        lock.withLock { _needsReauthentication }
    }

    public func load() -> TwitchTokens? { store.load() }

    public func save(_ tokens: TwitchTokens) throws {
        try store.save(tokens)
        clearNeedsReauthentication()
        NotificationCenter.default.post(
            name: .twitchAccessTokenDidRefresh,
            object: nil,
            userInfo: [Self.accessTokenUserInfoKey: tokens.accessToken]
        )
        scheduleProactiveRefresh(for: tokens)
    }

    public func clear() throws {
        try store.clear()
        cancelProactiveRefresh()
    }

    public func bootstrap() async {
        _ = try? await accessToken(forceRefresh: false)
        if let tokens = store.load() {
            scheduleProactiveRefresh(for: tokens)
        }
    }

    public func accessToken(forceRefresh: Bool = false) async throws -> String {
        if !forceRefresh, let cached = store.load(), !cached.isExpired {
            return cached.accessToken
        }
        let tokens = try await refresh(force: forceRefresh)
        return tokens.accessToken
    }

    public func clearNeedsReauthentication() {
        lock.withLock { _needsReauthentication = false }
    }

    private func refresh(force: Bool) async throws -> TwitchTokens {
        let existing = beginOrJoinRefresh(force: force)
        return try await existing.value
    }

    /// Keeps `NSLock` usage in a synchronous context (required on Xcode 27+).
    private func beginOrJoinRefresh(force: Bool) -> Task<TwitchTokens, Error> {
        lock.withLock {
            if let refreshTask { return refreshTask }
            let task = Task<TwitchTokens, Error> {
                defer { self.endRefresh() }
                return try await self.performRefresh(force: force)
            }
            refreshTask = task
            return task
        }
    }

    private func endRefresh() {
        lock.withLock { refreshTask = nil }
    }

    private func performRefresh(force: Bool) async throws -> TwitchTokens {
        guard let tokens = store.load() else {
            markNeedsReauthentication()
            throw TwitchError.unauthorized
        }
        if !force, !tokens.isExpired { return tokens }
        let refresh = tokens.refreshToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !refresh.isEmpty else {
            markNeedsReauthentication()
            throw TwitchError.unauthorized
        }
        do {
            var refreshed = try await auth.refresh(refresh)
            refreshed.userID = tokens.userID
            refreshed.login = tokens.login
            refreshed.displayName = tokens.displayName
            try store.save(refreshed)
            clearNeedsReauthentication()
            NotificationCenter.default.post(
                name: .twitchAccessTokenDidRefresh,
                object: nil,
                userInfo: [Self.accessTokenUserInfoKey: refreshed.accessToken]
            )
            scheduleProactiveRefresh(for: refreshed)
            return refreshed
        } catch {
            try? store.clear()
            markNeedsReauthentication()
            throw TwitchError.unauthorized
        }
    }

    private func markNeedsReauthentication() {
        lock.withLock { _needsReauthentication = true }
        NotificationCenter.default.post(name: .twitchNeedsReauthentication, object: nil)
    }

    private func scheduleProactiveRefresh(for tokens: TwitchTokens) {
        let fireAt = tokens.expiresAt.addingTimeInterval(-Self.proactiveLead)
        let delay = max(fireAt.timeIntervalSinceNow, 2)
        let task = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            _ = try? await self?.refresh(force: true)
        }
        lock.withLock {
            proactiveTask?.cancel()
            proactiveTask = task
        }
    }

    private func cancelProactiveRefresh() {
        lock.withLock {
            proactiveTask?.cancel()
            proactiveTask = nil
        }
    }
}
