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

@MainActor
final class SponsorBlockOfferLifecycle {
    var deadline: Date?
    var identity: String?

    static func identity(for segment: SponsorBlockSegment, requestID: UUID) -> String {
        "\(requestID):\(SponsorBlockSkipPolicy.identifier(for: segment))"
    }

    func update(offer: SponsorBlockSegment?, requestID: UUID, now: Date = Date()) {
        guard let offer else {
            reset()
            return
        }
        let nextIdentity = Self.identity(for: offer, requestID: requestID)
        if identity == nextIdentity, deadline != nil { return }
        identity = nextIdentity
        deadline = now.addingTimeInterval(IntroDBSkipLogic.offerTimeoutSeconds)
    }

    func reset() {
        deadline = nil
        identity = nil
    }
}

struct SponsorBlockOfferLifetime: View {
    @Bindable var model: PlayerModel
    @Binding var fresh: Bool
    let allowed: Bool
    let activation: UInt64?

    init(model: PlayerModel, fresh: Binding<Bool>, allowed: Bool, activation: UInt64?) {
        _model = Bindable(wrappedValue: model)
        _fresh = fresh
        self.allowed = allowed
        self.activation = activation
    }

    private var lifecycle: SponsorBlockOfferLifecycle { model.sponsorBlockOfferLifecycle }

    private var currentOfferIdentity: String? {
        guard let segment = model.sponsorBlockOffer else { return nil }
        return SponsorBlockOfferLifecycle.identity(for: segment, requestID: model.request.id)
    }

    private var taskID: String? {
        guard let identity = currentOfferIdentity, lifecycle.identity == identity,
              let deadline = lifecycle.deadline, let activation else { return nil }
        return "\(activation):\(allowed):\(identity):\(deadline.timeIntervalSince1970)"
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: taskID) {
                guard let segment = model.sponsorBlockOffer, let identity = currentOfferIdentity,
                      lifecycle.identity == identity, let currentDeadline = lifecycle.deadline else {
                    fresh = false
                    return
                }
                guard allowed, let currentActivation = activation else {
                    fresh = false
                    return
                }
                let requestID = model.request.id
                let remaining = currentDeadline.timeIntervalSinceNow
                guard remaining > 0 else {
                    fresh = false
                    guard currentActivation == activation, lifecycle.identity == identity,
                          lifecycle.deadline == currentDeadline, model.request.id == requestID,
                          model.sponsorBlockOffer == segment else { return }
                    model.dismissSponsorBlockOffer(segment)
                    return
                }
                fresh = true
                try? await Task.sleep(for: .seconds(remaining))
                guard !Task.isCancelled, currentActivation == activation, lifecycle.identity == identity,
                      lifecycle.deadline == currentDeadline, model.request.id == requestID,
                      model.sponsorBlockOffer == segment else { return }
                fresh = false
                model.dismissSponsorBlockOffer(segment)
            }
            .onDisappear {
                fresh = false
            }
    }
}

extension PlayerChrome {
    @ViewBuilder var sponsorBlockSkipButton: some View {
        if let offer = model.sponsorBlockOffer {
            CircleGlassButton(
                label: youTubeSponsorBlockSkipLabel(offer.category),
                systemImage: "forward.end.fill",
                size: 80,
                action: { skipSponsorBlock(offer) }
            )
            .focused($focus, equals: .sponsorBlockSkip)
            .transition(.asymmetric(
                insertion: .opacity.combined(with: .scale(scale: 0.95)),
                removal: .opacity
            ))
        }
    }
}
