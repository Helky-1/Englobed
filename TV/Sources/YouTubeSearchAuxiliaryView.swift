import SwiftUI

struct YouTubeSearchAuxiliaryView: View {
    let suggestions: [String]
    let history: [String]
    let suggestionsUnavailable: Bool
    let onSelect: (String) -> Void
    let onClearHistory: () -> Void
    var presentation: YouTubePresentationMode = .legacy

    var body: some View {
        if presentation == .roadmap {
            roadmapContent
        } else {
            legacyContent
        }
    }

    private var roadmapContent: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
            if !suggestions.isEmpty {
                sectionTitle(L("Suggestions"))
                ForEach(suggestions, id: \.self) { suggestion in
                    ListRow(
                        title: suggestion,
                        systemImage: "magnifyingglass",
                        showsChevron: true,
                        action: { onSelect(suggestion) }
                    )
                }
            }
            if suggestionsUnavailable {
                Text(L("Suggestions are unavailable. You can still submit your search."))
                    .font(EnglobedDesign.font(.caption1))
                    .foregroundStyle(EnglobedDesign.tertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !history.isEmpty {
                HStack(alignment: .center, spacing: EnglobedDesign.space24) {
                    sectionTitle(L("Recent searches"))
                    Spacer(minLength: EnglobedDesign.space24)
                    YouTubeRoadmapActionPill(
                        title: L("Clear history"),
                        id: "clear-search-history",
                        action: onClearHistory
                    )
                }
                ForEach(history, id: \.self) { query in
                    ListRow(
                        title: query,
                        systemImage: "clock",
                        showsChevron: true,
                        action: { onSelect(query) }
                    )
                }
            }
        }
        .focusSection()
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(EnglobedDesign.font(.headline, .bold))
            .foregroundStyle(EnglobedDesign.primaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var legacyContent: some View {
        VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
            if !suggestions.isEmpty {
                Text(L("Suggestions"))
                    .font(EnglobedDesign.font(.headline, .semibold))
                    .foregroundStyle(EnglobedDesign.primaryText)
                ForEach(suggestions, id: \.self) { suggestion in
                    Button(suggestion) {
                        onSelect(suggestion)
                    }
                    .frame(maxWidth: .infinity, minHeight: EnglobedDesign.controlHeight, alignment: .leading)
                    .padding(.horizontal, EnglobedDesign.space16)
                    .buttonStyle(MediaRowStyle())
                }
            }
            if suggestionsUnavailable {
                Text(L("Suggestions are unavailable. You can still submit your search."))
                    .font(EnglobedDesign.font(.caption1))
                    .foregroundStyle(EnglobedDesign.tertiaryText)
            }
            if !history.isEmpty {
                HStack {
                    Text(L("Recent searches"))
                        .font(EnglobedDesign.font(.headline, .semibold))
                        .foregroundStyle(EnglobedDesign.primaryText)
                    Spacer(minLength: EnglobedDesign.space16)
                    Button(L("Clear history"), action: onClearHistory)
                        .buttonStyle(MediaButtonStyle(kind: .secondary))
                }
                ForEach(history, id: \.self) { query in
                    Button(query) {
                        onSelect(query)
                    }
                    .frame(maxWidth: .infinity, minHeight: EnglobedDesign.controlHeight, alignment: .leading)
                    .padding(.horizontal, EnglobedDesign.space16)
                    .buttonStyle(MediaRowStyle())
                }
            }
        }
        .focusSection()
    }
}
