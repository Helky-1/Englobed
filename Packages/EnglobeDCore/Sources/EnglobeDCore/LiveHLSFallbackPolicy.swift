public enum LiveHLSFallbackPolicy {
    public static func shouldUseNativeRemoteHLS(
        isLive: Bool,
        fallbackAlreadyActive: Bool,
        ingestOptIn: Bool
    ) -> Bool {
        !isLive || fallbackAlreadyActive || !ingestOptIn
    }

    public static func shouldFallback(
        isLive: Bool,
        ingestOptIn: Bool,
        fallbackAlreadyActive: Bool,
        nativeRemoteHLS: Bool,
        compatibilityFailure: Bool
    ) -> Bool {
        isLive && ingestOptIn && !fallbackAlreadyActive && !nativeRemoteHLS && compatibilityFailure
    }
}
