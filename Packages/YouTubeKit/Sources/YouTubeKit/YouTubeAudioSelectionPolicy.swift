public enum YouTubeAudioSelectionPolicy: Sendable {
    public static func isAvailable(
        isAdvancedPlayback: Bool,
        isLive: Bool,
        isCommitted: Bool,
        isRemoteBypass: Bool,
        canSeek: Bool
    ) -> Bool {
        isAdvancedPlayback
            && isCommitted
            && !isRemoteBypass
            && (isLive || canSeek)
    }
}
