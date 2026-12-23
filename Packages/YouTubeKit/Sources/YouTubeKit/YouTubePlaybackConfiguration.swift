import Foundation

public struct YouTubePlaybackConfiguration: Codable, Equatable, Sendable {
    public let version: Int
    public let clients: [YouTubeClientProfile]

    public init(version: Int, clients: [YouTubeClientProfile]) {
        self.version = version
        self.clients = clients
    }

    public static let bundled = YouTubePlaybackConfiguration(
        version: 1,
        clients: YouTubeClientProfile.defaultClients
    )

    public var isValid: Bool {
        guard version > 0, (1...8).contains(clients.count) else { return false }
        let names = clients.map(\.name)
        guard Set(names).count == names.count else { return false }
        return clients.allSatisfy { client in
            guard !client.name.isEmpty, client.name.count <= 32,
                  client.name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }),
                  !client.id.isEmpty, client.id.count <= 8, client.id.allSatisfy(\.isNumber),
                  !client.version.isEmpty, client.version.count <= 64,
                  !client.userAgent.isEmpty, client.userAgent.count <= 512,
                  client.context.count <= 32 else { return false }
            let values = [client.version, client.userAgent] + Array(client.context.keys) + Array(client.context.values)
            return values.allSatisfy { value in
                !value.isEmpty && value.count <= 512
                    && value.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) }
            }
        }
    }
}
