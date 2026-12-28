import SwiftUI

struct HeroHeader<Actions: View>: View {
    let eyebrow: String?
    let title: String
    let metadata: String
    let summary: String
    let artworkURL: URL?
    let placeholderSystemImage: String
    let logoSystemImage: String?
    @ViewBuilder let actions: () -> Actions

    init(
        eyebrow: String? = nil,
        title: String,
        metadata: String,
        summary: String,
        artworkURL: URL? = nil,
        placeholderSystemImage: String = "play.rectangle",
        logoSystemImage: String? = nil,
        @ViewBuilder actions: @escaping () -> Actions
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.metadata = metadata
        self.summary = summary
        self.artworkURL = artworkURL
        self.placeholderSystemImage = placeholderSystemImage
        self.logoSystemImage = logoSystemImage
        self.actions = actions
    }

    var body: some View {
        ZStack(alignment: .leading) {
            RefonteArtworkView(
                url: artworkURL,
                systemImage: placeholderSystemImage,
                targetSize: nil
            )
            .frame(maxWidth: .infinity, minHeight: 820)
            .ignoresSafeArea()

            LinearGradient(
                stops: [
                    .init(color: Color.black.opacity(0.88), location: 0),
                    .init(color: Color.black.opacity(0.45), location: 0.38),
                    .init(color: .clear, location: 0.62)
                ],
                startPoint: .start,
                endPoint: .end
            )
            .ignoresSafeArea()

            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: EnglobedTheme.Design.background, location: 0.58),
                    .init(color: EnglobedTheme.Design.background, location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(maxWidth: .infinity)
            .frame(height: 620)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 22) {
                if let eyebrow {
                    Text(eyebrow)
                        .font(EnglobedTheme.Design.font(.caption1, .semibold))
                        .foregroundStyle(EnglobedTheme.Design.overlaySecondaryText)
                }
                if let logoSystemImage {
                    Image(systemName: logoSystemImage)
                        .font(EnglobedTheme.Design.font(.title1, .bold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                        .frame(maxWidth: 800, alignment: .leading)
                        .accessibilityLabel(title)
                } else {
                    Text(title)
                        .font(EnglobedTheme.Design.font(.title1, .bold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                        .lineLimit(2)
                        .lineSpacing(6)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 800, alignment: .leading)
                }
                Text(metadata)
                    .font(EnglobedTheme.Design.font(.body))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Text(summary)
                    .font(EnglobedTheme.Design.font(.body))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 800, alignment: .leading)
                HStack(spacing: EnglobedTheme.Design.space24) {
                    actions()
                }
            }
            .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)
            .padding(.top, 180)
            .padding(.bottom, EnglobedTheme.Design.pageVerticalMargin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, minHeight: 820)
    }
}

#if DEBUG
#Preview("Actions") {
    HeroHeader(
        eyebrow: RefonteDemoData.resume,
        title: RefonteDemoData.sampleTitle,
        metadata: RefonteDemoData.sampleMetadata,
        summary: RefonteDemoData.sampleSummary
    ) {
        PrimaryPlayButton(
            accessibilityLabel: RefonteDemoData.play,
            progress: 0.35,
            remainingTime: RefonteDemoData.remaining,
            action: {}
        )
        CircleGlassButton(label: RefonteDemoData.watchLater, systemImage: "bookmark", action: {})
        CircleGlassButton(label: RefonteDemoData.information, systemImage: "info.circle", action: {})
    }
    .background(EnglobedTheme.Design.background)
}

#Preview("Titre long") {
    HeroHeader(
        title: RefonteDemoData.longTitle,
        metadata: RefonteDemoData.sampleMetadata,
        summary: RefonteDemoData.sampleSummary
    ) {
        PrimaryPlayButton(accessibilityLabel: RefonteDemoData.play, action: {})
    }
    .background(EnglobedTheme.Design.background)
}

#Preview("Logo") {
    HeroHeader(
        title: RefonteDemoData.sampleTitle,
        metadata: RefonteDemoData.sampleMetadata,
        summary: RefonteDemoData.sampleSummary,
        logoSystemImage: "play.rectangle.fill"
    ) {
        PrimaryPlayButton(accessibilityLabel: RefonteDemoData.play, action: {})
    }
    .background(EnglobedTheme.Design.background)
}

#Preview("Sans actions") {
    HeroHeader(
        title: RefonteDemoData.sampleTitle,
        metadata: RefonteDemoData.sampleMetadata,
        summary: RefonteDemoData.sampleSummary
    ) {
        EmptyView()
    }
    .background(EnglobedTheme.Design.background)
}
#endif
