import Foundation
import YouTubeMusicKit

func musicPlaybackRateLabel(_ rate: Double) -> String {
    let formatted = rate.formatted(.number.precision(.fractionLength(0...2)).locale(AppLanguage.locale))
    return L("%@×", formatted)
}

func musicRepeatModeLabel(_ mode: YouTubeMusicRepeatMode) -> String {
    switch mode {
    case .off: return L("Off")
    case .all: return L("All")
    case .one: return L("One")
    }
}

func musicQualityLabel(_ itag: Int?) -> String {
    switch itag {
    case 137: return L("1080p")
    case 136: return L("720p")
    case 135: return L("480p")
    case 134: return L("360p")
    case 133: return L("240p")
    case 160: return L("144p")
    default: return L("Auto")
    }
}

func musicCollectionDurationLabel(_ seconds: Int) -> String {
    let hours = seconds / 3_600
    let minutes = (seconds % 3_600) / 60
    let remainingSeconds = seconds % 60
    if hours > 0 {
        return String(format: "%d:%02d:%02d", hours, minutes, remainingSeconds)
    }
    return String(format: "%d:%02d", minutes, remainingSeconds)
}

func musicSleepMinutesLabel(_ minutes: Int) -> String {
    switch minutes {
    case 15: return L("15 min")
    case 30: return L("30 min")
    case 45: return L("45 min")
    case 60: return L("60 min")
    case 90: return L("90 min")
    default: return L("Off")
    }
}

func musicSleepTimerValue(minutes: Int?, remainingSeconds: TimeInterval) -> String? {
    guard minutes != nil else { return nil }
    let totalSeconds = Int(ceil(max(0, remainingSeconds)))
    return String(format: "%d:%02d", totalSeconds / 60, totalSeconds % 60)
}
