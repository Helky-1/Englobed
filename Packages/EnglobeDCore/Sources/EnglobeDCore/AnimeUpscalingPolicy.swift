public enum AnimeUpscalingPolicy {
    public static func isEnabled(
        globalSetting: Bool,
        manualOverride: Bool?,
        classification: AnimeClassification,
        eligible: Bool
    ) -> Bool {
        eligible && (manualOverride ?? globalSetting) && classification.isAnime
    }
}
