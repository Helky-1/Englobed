public struct VODPlaybackPreferences: Sendable, Equatable {
    public var sharesSourceBytes: Bool
    public var sourceByteStoreMemoryBytes: Int?
    public var boundsResumedHeadFetch: Bool
    public var vodStartsPromptly: Bool
    public var sourceTailPrefetchBytes: Int?
    public var vodSegmentDuration: Double?

    public init(
        sharesSourceBytes: Bool = false,
        sourceByteStoreMemoryBytes: Int? = nil,
        boundsResumedHeadFetch: Bool = false,
        vodStartsPromptly: Bool = false,
        sourceTailPrefetchBytes: Int? = nil,
        vodSegmentDuration: Double? = nil
    ) {
        self.sharesSourceBytes = sharesSourceBytes
        self.sourceByteStoreMemoryBytes = sourceByteStoreMemoryBytes
        self.boundsResumedHeadFetch = boundsResumedHeadFetch
        self.vodStartsPromptly = vodStartsPromptly
        self.sourceTailPrefetchBytes = sourceTailPrefetchBytes
        self.vodSegmentDuration = vodSegmentDuration
    }
}
