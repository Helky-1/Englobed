import Foundation
import Combine

/// IRC Twitch anonyme (`justinfan`) — emotes natives via tags IRC.
@MainActor
public final class TwitchChatClient: ObservableObject {
    public static let endpoint = URL(string: "wss://irc-ws.chat.twitch.tv:443")!

    @Published public private(set) var messages: [TwitchChatMessage] = []
    @Published public private(set) var isConnected = false
    @Published public private(set) var channel: String?

    private var task: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var catalog: [String: URL] = [:]
    private var hasCapAck = false
    private var hasSentJoin = false
    private var wantsConnection = false
    private var reconnectAttempt = 0
    private let maxMessages = 120
    private let maxReconnectDelay: TimeInterval = 30

    public init() {}

    public func connect(channel login: String) {
        let normalized = login.lowercased()
        wantsConnection = true
        if channel == normalized, task != nil, isConnected { return }
        openSocket(channel: normalized, clearMessages: channel != normalized)
    }

    public func disconnect() {
        wantsConnection = false
        reconnectTask?.cancel()
        reconnectTask = nil
        reconnectAttempt = 0
        tearDownSocket()
        channel = nil
        messages = []
    }

    private func openSocket(channel login: String, clearMessages: Bool) {
        tearDownSocket()
        channel = login
        hasCapAck = false
        hasSentJoin = false
        if clearMessages { messages = [] }

        let session = URLSession(configuration: .default)
        let socket = session.webSocketTask(with: Self.endpoint)
        task = socket
        socket.resume()
        sendHandshake()
        receiveTask = Task { [weak self] in
            await self?.receiveLoop()
        }
    }

    private func tearDownSocket() {
        receiveTask?.cancel()
        receiveTask = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        isConnected = false
        hasCapAck = false
        hasSentJoin = false
    }

    private func scheduleReconnect() {
        guard wantsConnection, let channel else { return }
        reconnectTask?.cancel()
        let attempt = reconnectAttempt
        reconnectAttempt = min(reconnectAttempt + 1, 8)
        let delay = min(maxReconnectDelay, pow(2.0, Double(attempt)))
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            guard let self, self.wantsConnection else { return }
            self.openSocket(channel: channel, clearMessages: false)
        }
    }

    private func sendHandshake() {
        send("PASS SCHMOOPIIE")
        send("NICK justinfan\(Int.random(in: 10_000..<99_999))")
        send("CAP REQ :twitch.tv/tags twitch.tv/commands")
    }

    private func sendJoinIfNeeded() {
        guard !hasSentJoin, let channel else { return }
        send("JOIN #\(channel)")
        hasSentJoin = true
    }

    private func send(_ command: String) {
        task?.send(.string(command + "\r\n")) { _ in }
    }

    private func receiveLoop() async {
        while !Task.isCancelled {
            guard let task else { break }
            do {
                let frame = try await task.receive()
                switch frame {
                case .string(let text):
                    await handle(text)
                case .data(let data):
                    await handle(String(decoding: data, as: UTF8.self))
                @unknown default:
                    break
                }
            } catch {
                isConnected = false
                if !Task.isCancelled, wantsConnection {
                    scheduleReconnect()
                }
                break
            }
        }
    }

    private func handle(_ raw: String) async {
        for piece in raw.components(separatedBy: "\r\n") where !piece.isEmpty {
            if piece.hasPrefix("PING") {
                send("PONG :tmi.twitch.tv")
                continue
            }
            if piece.contains(" CAP ") && piece.contains(" ACK ") {
                hasCapAck = true
                sendJoinIfNeeded()
                continue
            }
            if piece.contains(" 366 ") {
                isConnected = true
                reconnectAttempt = 0
                continue
            }
            if let message = parsePRIVMSG(piece) {
                append(message)
            }
        }
    }

    private func parsePRIVMSG(_ line: String) -> TwitchChatMessage? {
        var rest = Substring(line)
        var tags: [String: String] = [:]

        if rest.first == "@" {
            guard let spaceIdx = rest.firstIndex(of: " ") else { return nil }
            let tagString = rest[rest.index(after: rest.startIndex)..<spaceIdx]
            for pair in tagString.split(separator: ";") {
                let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                if kv.count == 2 { tags[String(kv[0])] = String(kv[1]) }
                else if kv.count == 1 { tags[String(kv[0])] = "" }
            }
            rest = rest[rest.index(after: spaceIdx)...]
        }

        guard let privIdx = rest.range(of: " PRIVMSG ") else { return nil }
        let afterPriv = rest[privIdx.upperBound...]
        guard let colonIdx = afterPriv.firstIndex(of: ":") else { return nil }
        let text = String(afterPriv[afterPriv.index(after: colonIdx)...])
        let username = tags["display-name"]
            ?? tags["login"]
            ?? String(rest.prefix(while: { $0 != "!" && $0 != " " }).drop(while: { $0 == ":" }))
        let messageEmotes = TwitchChatTokenizer.twitchEmoteURLs(from: tags, message: text)
        let segments = TwitchChatTokenizer.segments(
            text: text,
            messageEmoteURLs: messageEmotes,
            catalog: catalog
        )
        return TwitchChatMessage(
            username: username.isEmpty ? "anon" : username,
            colorHex: tags["color"].flatMap { $0.isEmpty ? nil : $0 },
            text: text,
            segments: segments
        )
    }

    private func append(_ message: TwitchChatMessage) {
        messages.append(message)
        if messages.count > maxMessages {
            messages.removeFirst(messages.count - maxMessages)
        }
    }
}
