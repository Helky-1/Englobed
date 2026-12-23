public struct YouTubeInnerTubeLocale: Equatable, Sendable {
    public let hl: String
    public let gl: String

    public init(hl: String, gl: String) {
        self.hl = hl
        self.gl = gl
    }

    public static let localFallback = YouTubeInnerTubeLocale(hl: "en", gl: "US")
}

public typealias YouTubeInnerTubeLocaleProvider = @Sendable () -> YouTubeInnerTubeLocale
