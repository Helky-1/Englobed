import SwiftUI

struct HeroHeader<Actions: View>: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let eyebrow: String?
    let title: String
    let metadata: String
    let summary: String
    let artworkURL: URL?
    let placeholderSystemImage: String
    let logoSystemImage: String?
    let logoURL: URL?
    let summaryLineLimit: Int
    let summaryIsLoading: Bool
    let metrics: HeroHeaderMetrics
    @ViewBuilder let actions: () -> Actions

    init(
        eyebrow: String? = nil,
        title: String,
        metadata: String,
        summary: String,
        artworkURL: URL? = nil,
        placeholderSystemImage: String = "play.rectangle",
        logoSystemImage: String? = nil,
        logoURL: URL? = nil,
        summaryLineLimit: Int = 2,
        summaryIsLoading: Bool = false,
        metrics: HeroHeaderMetrics = .standard,
        @ViewBuilder actions: @escaping () -> Actions
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.metadata = metadata
        self.summary = summary
        self.artworkURL = artworkURL
        self.placeholderSystemImage = placeholderSystemImage
        self.logoSystemImage = logoSystemImage
        self.logoURL = logoURL
        self.summaryLineLimit = summaryLineLimit
        self.summaryIsLoading = summaryIsLoading
        self.metrics = metrics
        self.actions = actions
    }

    var body: some View {
        VStack(alignment: .leading, spacing: metrics.contentSpacing) {
            eyebrowContent
            titleContent
            metadataContent
            summaryContent
            actionsContent
        }
        .frame(maxWidth: metrics.textWidth, alignment: .leading)
        .frame(
            maxWidth: .infinity,
            minHeight: metrics.contentHeight ?? 0,
            alignment: Alignment(
                horizontal: .leading,
                vertical: metrics.alignsContentToBottom ? .bottom : .top
            )
        )
        .background(alignment: .top) {
            artworkBackground
        }
    }

    @ViewBuilder
    private var artworkBackground: some View {
        if reduceTransparency {
            EnglobedDesign.opaqueSurface
                .frame(maxWidth: .infinity)
                .frame(height: metrics.artworkHeight)
                .ignoresSafeArea()
        } else {
            ZStack(alignment: .leading) {
                RefonteArtworkView(
                    url: artworkURL,
                    systemImage: placeholderSystemImage,
                    targetSize: nil
                )
                .frame(maxWidth: .infinity)
                .frame(height: metrics.artworkHeight)

                if metrics.usesLongGradient {
                    longGradient
                } else {
                    standardGradient
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: metrics.artworkHeight)
            .ignoresSafeArea()
        }
    }

    private var longGradient: some View {
        ZStack(alignment: .leading) {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: EnglobedDesign.background.opacity(0.08), location: 0.28),
                    .init(color: EnglobedDesign.background.opacity(0.7), location: 0.7),
                    .init(color: EnglobedDesign.background, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            LinearGradient(
                stops: [
                    .init(color: EnglobedDesign.background.opacity(0.88), location: 0),
                    .init(color: EnglobedDesign.background.opacity(0.46), location: 0.42),
                    .init(color: .clear, location: 0.8),
                ],
                startPoint: .start,
                endPoint: .end
            )
        }
    }

    private var standardGradient: some View {
        ZStack(alignment: .leading) {
            LinearGradient(
                stops: [
                    .init(color: Color.black.opacity(0.88), location: 0),
                    .init(color: Color.black.opacity(0.45), location: 0.38),
                    .init(color: .clear, location: 0.62),
                ],
                startPoint: .start,
                endPoint: .end
            )
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: EnglobedDesign.background, location: 0.76),
                    .init(color: EnglobedDesign.background, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    @ViewBuilder
    private var eyebrowContent: some View {
        if let eyebrow, !eyebrow.isEmpty {
            Text(eyebrow)
                .font(EnglobedDesign.font(.caption1, .semibold))
                .foregroundStyle(EnglobedDesign.overlaySecondaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: metrics.textWidth, alignment: .leading)
        }
    }

    @ViewBuilder
    private var titleContent: some View {
        if let logoURL {
            CachedImage(url: logoURL, targetSize: metrics.logoSize) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(
                            maxWidth: metrics.logoSize.width,
                            maxHeight: metrics.logoSize.height,
                            alignment: .leading
                        )
                        .accessibilityLabel(Text(title))
                case .empty, .failure:
                    titleText
                }
            }
        } else if let logoSystemImage {
            Image(systemName: logoSystemImage)
                .font(EnglobedDesign.font(.title1, .bold))
                .foregroundStyle(EnglobedDesign.primaryText)
                .frame(maxWidth: metrics.textWidth, alignment: .leading)
                .accessibilityLabel(Text(title))
        } else {
            titleText
        }
    }

    private var titleText: some View {
        Text(title)
            .font(EnglobedDesign.font(.title1, .bold))
            .foregroundStyle(EnglobedDesign.primaryText)
            .lineLimit(2)
            .lineSpacing(6)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: metrics.textWidth, alignment: .leading)
    }

    @ViewBuilder
    private var metadataContent: some View {
        if !metadata.isEmpty {
            let text = Text(metadata)
                .font(EnglobedDesign.font(.body))
                .foregroundStyle(EnglobedDesign.secondaryText)
                .frame(maxWidth: metrics.textWidth, alignment: .leading)
            if let limit = metrics.metadataLineLimit {
                text
                    .lineLimit(limit)
                    .truncationMode(.tail)
                    .padding(.top, metrics.metadataAdditionalTopSpacing)
            } else {
                text
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, metrics.metadataAdditionalTopSpacing)
            }
        }
    }

    @ViewBuilder
    private var summaryContent: some View {
        if summaryIsLoading {
            VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
                skeletonLine(width: 800)
                skeletonLine(width: 650)
                skeletonLine(width: 500)
            }
            .accessibilityHidden(true)
        } else if !summary.isEmpty {
            Text(summary)
                .font(EnglobedDesign.font(.body))
                .foregroundStyle(EnglobedDesign.primaryText)
                .lineLimit(summaryLineLimit)
                .lineSpacing(metrics.summaryLineSpacing)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: metrics.textWidth, alignment: .leading)
        }
    }

    private var actionsContent: some View {
        HStack(spacing: metrics.actionSpacing) {
            actions()
        }
        .padding(.top, metrics.actionsAdditionalTopSpacing)
        .frame(maxWidth: metrics.textWidth, alignment: .leading)
    }

    private func skeletonLine(width: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(EnglobedDesign.skeletonSurface)
            .frame(width: width, height: 25)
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
            label: RefonteDemoData.resume,
            accessibilityLabel: RefonteDemoData.play,
            progress: 0.35,
            remainingTime: RefonteDemoData.remaining,
            action: {}
        )
        CircleGlassButton(label: RefonteDemoData.watchLater, systemImage: "bookmark", action: {})
        CircleGlassButton(label: RefonteDemoData.information, systemImage: "info.circle", action: {})
    }
    .background(EnglobedDesign.background)
}

#Preview("Titre long") {
    HeroHeader(
        title: RefonteDemoData.longTitle,
        metadata: RefonteDemoData.sampleMetadata,
        summary: RefonteDemoData.sampleSummary,
        summaryLineLimit: 3
    ) {
        PrimaryPlayButton(label: RefonteDemoData.play, accessibilityLabel: RefonteDemoData.play, action: {})
    }
    .background(EnglobedDesign.background)
}

#Preview("Logo") {
    HeroHeader(
        title: RefonteDemoData.sampleTitle,
        metadata: RefonteDemoData.sampleMetadata,
        summary: RefonteDemoData.sampleSummary,
        logoSystemImage: "play.rectangle.fill"
    ) {
        PrimaryPlayButton(label: RefonteDemoData.play, accessibilityLabel: RefonteDemoData.play, action: {})
    }
    .background(EnglobedDesign.background)
}

#Preview("Résumé en chargement") {
    HeroHeader(
        title: RefonteDemoData.sampleTitle,
        metadata: RefonteDemoData.sampleMetadata,
        summary: "",
        summaryIsLoading: true
    ) {
        PrimaryPlayButton(label: RefonteDemoData.play, accessibilityLabel: RefonteDemoData.play, action: {})
    }
    .background(EnglobedDesign.background)
}

#Preview("Sans actions") {
    HeroHeader(
        title: RefonteDemoData.sampleTitle,
        metadata: RefonteDemoData.sampleMetadata,
        summary: RefonteDemoData.sampleSummary
    ) {
        EmptyView()
    }
    .background(EnglobedDesign.background)
}
#endif
