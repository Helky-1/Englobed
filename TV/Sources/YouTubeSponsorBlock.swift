import EnglobeDCore
import Foundation
import SwiftUI
import YouTubeKit

func youTubeSponsorBlockCategoryLabel(_ category: SponsorBlockCategory) -> String {
    switch category {
    case .sponsor: return L("Sponsor")
    case .intro: return L("Intro")
    case .outro: return L("Outro")
    case .interaction: return L("Interaction reminder")
    case .highlight: return L("Highlight")
    case .preview: return L("Preview / recap")
    case .musicOffTopic: return L("Music off-topic")
    case .other: return L("Other")
    }
}

func youTubeSponsorBlockModeLabel(_ mode: SponsorBlockMode) -> String {
    switch mode {
    case .off: return L("Off")
    case .manual: return L("Manual")
    case .automatic: return L("Automatic")
    }
}

func youTubeSponsorBlockSkipLabel(_ category: SponsorBlockCategory) -> String {
    L("Skip %@", youTubeSponsorBlockCategoryLabel(category))
}

func youTubeSponsorBlockSkippedLabel(_ category: SponsorBlockCategory) -> String {
    L("Skipped %@", youTubeSponsorBlockCategoryLabel(category))
}

extension Preferences {
    var youtubeSponsorBlockModes: SponsorBlockSettings {
        get {
            guard let stored = custom["youtubeSponsorBlockModes"],
                  let data = stored.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode(SponsorBlockSettings.self, from: data) else {
                return SponsorBlockSettings(legacySponsorBlockEnabled: flag("youtubeSponsorBlock", false))
            }
            return decoded
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue),
                  let stored = String(data: data, encoding: .utf8) else { return }
            set("youtubeSponsorBlockModes", stored, fallback: "")
            set(
                "youtubeSponsorBlock",
                newValue.mode(for: .sponsor) == .automatic ? "1" : nil,
                fallback: "0"
            )
        }
    }
}

struct SponsorBlockOfferLifetime: View {
    @Bindable var model: PlayerModel
    @Binding var fresh: Bool
    let allowed: Bool

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: model.sponsorBlockOffer) {
                guard let segment = model.sponsorBlockOffer, allowed else {
                    fresh = false
                    return
                }
                fresh = true
                try? await Task.sleep(for: .seconds(IntroDBSkipLogic.offerTimeoutSeconds))
                guard !Task.isCancelled else { return }
                fresh = false
                model.dismissSponsorBlockOffer(segment)
            }
    }
}

extension PlayerChrome {
    @ViewBuilder var sponsorBlockSkipButton: some View {
        if let offer = model.sponsorBlockOffer {
            Button { skipSponsorBlock(offer) } label: {
                Label(youTubeSponsorBlockSkipLabel(offer.category), systemImage: "forward.end.fill")
            }
            .buttonStyle(SkipStyle())
            .focused($focus, equals: .sponsorBlockSkip)
            .accessibilityLabel(Text(youTubeSponsorBlockSkipLabel(offer.category)))
            .transition(.asymmetric(
                insertion: .opacity.combined(with: .scale(scale: 0.95)),
                removal: .opacity
            ))
        }
    }
}
