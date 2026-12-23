public struct AnimeMetadata: Sendable, Equatable {
    public var ids: [String]
    public var providerIDs: [String: String]
    public var genres: [String]
    public var tags: [String]
    public var mediaType: String?
    public var originCountry: String?
    public var originalLanguage: String?
    public var manualOverride: Bool?
    public var name: String?
    public var studios: [String]

    public init(
        ids: [String] = [],
        providerIDs: [String: String] = [:],
        genres: [String] = [],
        tags: [String] = [],
        mediaType: String? = nil,
        originCountry: String? = nil,
        originalLanguage: String? = nil,
        manualOverride: Bool? = nil,
        name: String? = nil,
        studios: [String] = []
    ) {
        self.ids = ids
        self.providerIDs = providerIDs
        self.genres = genres
        self.tags = tags
        self.mediaType = mediaType
        self.originCountry = originCountry
        self.originalLanguage = originalLanguage
        self.manualOverride = manualOverride
        self.name = name
        self.studios = studios
    }
}
