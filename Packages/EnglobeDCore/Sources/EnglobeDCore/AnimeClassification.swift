public enum AnimeClassification: Sendable, Equatable {
    case anime
    case notAnime
    case unknown

    public var isAnime: Bool { self == .anime }
}
