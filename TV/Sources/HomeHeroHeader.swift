import SwiftUI

struct HomeHeroHeader: View {
    let item: Item?
    @Environment(Preferences.self) private var prefs
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.performanceProfile) private var performance

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if prefs.flag("artBackground", false), !reduceTransparency {
                LinearGradient(
                    stops: [
                        .init(color: EnglobedDesign.background.opacity(0.94), location: 0),
                        .init(color: EnglobedDesign.background.opacity(0.72), location: 0.42),
                        .init(color: .clear, location: 0.78),
                    ],
                    startPoint: .start,
                    endPoint: .end
                )
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: EnglobedDesign.background, location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            textContent
        }
        .frame(maxWidth: .infinity)
        .frame(height: 400, alignment: .bottomLeading)
        .animation(
            disablesHeroAnimation ? nil : .easeOut(duration: performance.crossfadeSeconds),
            value: item?.id
        )
        .accessibilityElement(children: .combine)
    }

    private var disablesHeroAnimation: Bool {
        reduceMotion || prefs.flag("interface.lightMode", false)
    }

    private var textContent: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space16) {
            Text(heroTitle)
                .font(EnglobedDesign.font(.title2, .bold))
                .foregroundStyle(EnglobedDesign.primaryText)
                .lineLimit(2)
                .frame(maxWidth: 820, alignment: .bottomLeading)
                .frame(height: 96, alignment: .bottomLeading)
            Text(metadata)
                .font(EnglobedDesign.font(.body))
                .foregroundStyle(EnglobedDesign.secondaryText)
                .lineLimit(1)
                .frame(maxWidth: 820, alignment: .leading)
                .frame(height: 32, alignment: .leading)
            Text(item?.overview ?? "")
                .font(EnglobedDesign.font(.body))
                .foregroundStyle(EnglobedDesign.primaryText)
                .lineLimit(3)
                .frame(maxWidth: 820, alignment: .topLeading)
                .frame(height: 96, alignment: .topLeading)
        }
        .padding(.bottom, EnglobedDesign.space24)
        .id(item?.id ?? "home.empty")
        .transition(.opacity)
    }

    private var heroTitle: String {
        guard let item else { return "" }
        return item.isEpisode ? (item.seriesName ?? item.displayTitle) : (item.name ?? "")
    }

    private var metadata: String {
        guard let item else { return "" }
        var parts: [String] = []
        if let year = item.productionYear { parts.append(String(year)) }
        if item.isEpisode {
            parts.append(item.displayTitle)
        } else if let runtime = item.runtimeText {
            parts.append(runtime)
        }
        if let rating = item.officialRating, !rating.isEmpty { parts.append(rating) }
        if item.isSeries, let status = item.status, status == "Continuing" || status == "Ended" {
            parts.append(status == "Ended" ? L("Ended") : L("Continuing"))
        }
        if let score = item.communityRating, score > 0 {
            parts.append(String(format: "★ %.1f", score))
        }
        if let genres = item.genres, !genres.isEmpty {
            parts.append(genres.prefix(3).map(DisplayGenre.label).joined(separator: ", "))
        }
        return parts.joined(separator: " · ")
    }
}
