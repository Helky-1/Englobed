import Foundation

public struct YouTubeLegacyLocalData: Sendable {
    public var recentVideoIDs: [String]?
    public var progressJSON: Data?
    public var favoritesJSON: Data?
    public var settings: YouTubeLocalSettings

    public init(
        recentVideoIDs: [String]? = nil,
        progressJSON: Data? = nil,
        favoritesJSON: Data? = nil,
        settings: YouTubeLocalSettings = YouTubeLocalSettings()
    ) {
        self.recentVideoIDs = recentVideoIDs
        self.progressJSON = progressJSON
        self.favoritesJSON = favoritesJSON
        self.settings = settings
    }
}
