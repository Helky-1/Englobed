import SwiftUI

struct ListRow: View {
    let title: String
    var subtitle: String? = nil
    var metadata: String? = nil
    var systemImage: String? = nil
    var isSelected = false
    var isEnabled = true
    var isLoading = false
    var progressAccessibilityLabel: String? = nil
    var titleLineLimit = 2
    var subtitleLineLimit = 3
    var artworkURL: URL? = nil
    var artworkSize: CGSize? = nil
    var artworkFallbackSystemImage = "play.rectangle"
    var artworkContentMode: ContentMode = .fill
    var artworkImagePadding: CGFloat = 0
    var eyebrow: String? = nil
    var progress: Double? = nil
    var showsChevron = false
    var leadingText: String? = nil
    var subtitleContent: AnyView? = nil
    var onFocusChange: ((Bool) -> Void)? = nil
    let action: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Button(action: action) {
            Focused(content: { focused in
                HStack(spacing: EnglobedDesign.space16) {
                    if let leadingText {
                        Text(leadingText)
                            .font(EnglobedDesign.mono(.caption1, .medium))
                            .foregroundStyle(focused ? EnglobedDesign.ink : EnglobedDesign.tertiaryText)
                            .frame(minWidth: 36, alignment: .trailing)
                            .accessibilityHidden(true)
                    }
                    leadingContent
                    VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
                        if let eyebrow, !eyebrow.isEmpty {
                            Text(eyebrow)
                                .font(EnglobedDesign.font(.caption2, .semibold))
                                .foregroundStyle(focused ? EnglobedDesign.ink : EnglobedDesign.tertiaryText)
                                .lineLimit(1)
                        }
                        Text(title)
                            .font(EnglobedDesign.font(.body, .semibold))
                            .lineLimit(titleLineLimit)
                            .truncationMode(.tail)
                            .fixedSize(horizontal: false, vertical: true)
                        if let subtitleContent {
                            subtitleContent
                        } else if let subtitle {
                            Text(subtitle)
                                .font(EnglobedDesign.font(.caption1))
                                .foregroundStyle(focused ? EnglobedDesign.ink : EnglobedDesign.secondaryText)
                                .lineLimit(subtitleLineLimit)
                                .truncationMode(.tail)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if let progress {
                            RefonteProgressBar(
                                progress: progress,
                                trackColor: focused
                                    ? EnglobedDesign.ink.opacity(0.25)
                                    : (reduceTransparency
                                        ? EnglobedDesign.opaqueSurface
                                        : EnglobedDesign.progressTrack),
                                fillColor: focused ? EnglobedDesign.ink : EnglobedDesign.accent
                            )
                            .frame(maxWidth: 480)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let metadata {
                        Text(metadata)
                            .font(EnglobedDesign.font(.caption1))
                            .foregroundStyle(focused ? EnglobedDesign.ink : EnglobedDesign.tertiaryText)
                            .monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(EnglobedDesign.icon(32, .bold))
                    }
                    if showsChevron {
                        Image(systemName: "chevron.right")
                            .font(EnglobedDesign.icon(30, .semibold))
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, EnglobedDesign.space24)
                .padding(.vertical, EnglobedDesign.space16)
                .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            }, onFocusChange: onFocusChange)
        }
        .buttonStyle(
            RefonteCommandButtonStyle(
                shape: .rounded(EnglobedDesign.thumbnailRadius),
                appearance: .plain,
                isSelected: isSelected
            )
        )
        .disabled(!isEnabled)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityValue(accessibilityProgressText)
    }

    @ViewBuilder
    private var leadingContent: some View {
        if let artworkSize {
            RefonteArtworkView(
                url: artworkURL,
                systemImage: artworkFallbackSystemImage,
                targetSize: artworkSize,
                contentMode: artworkContentMode,
                imagePadding: artworkImagePadding
            )
            .frame(width: artworkSize.width, height: artworkSize.height)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: EnglobedDesign.thumbnailRadius,
                    style: .continuous
                )
            )
        } else if isLoading {
            ProgressView()
                .frame(width: 32, height: 32)
        } else if let systemImage {
            Image(systemName: systemImage)
                .font(EnglobedDesign.icon(32, .regular))
                .frame(width: 32)
        }
    }

    private var accessibilityProgressText: String {
        if let progressAccessibilityLabel { return progressAccessibilityLabel }
        guard let progress else { return "" }
        return String(format: "%.0f %%", min(1, max(0, progress)) * 100)
    }
}

#if DEBUG
#Preview("Repos") {
    ListRow(title: RefonteDemoData.sampleTitle, subtitle: RefonteDemoData.sampleSubtitle, metadata: RefonteDemoData.duration, systemImage: "play.rectangle", action: {})
        .padding()
        .background(EnglobedDesign.background)
}

#Preview("Sélection") {
    ListRow(title: RefonteDemoData.sampleTitle, subtitle: RefonteDemoData.sampleSubtitle, isSelected: true, action: {})
        .padding()
        .background(EnglobedDesign.background)
}

#Preview("Texte long") {
    ListRow(title: RefonteDemoData.longTitle, subtitle: RefonteDemoData.sampleSummary, metadata: RefonteDemoData.duration, action: {})
        .padding()
        .background(EnglobedDesign.background)
}

#Preview("Chargement") {
    ListRow(
        title: RefonteDemoData.sampleTitle,
        subtitle: RefonteDemoData.sampleSubtitle,
        isLoading: true,
        progressAccessibilityLabel: L("Finding versions"),
        action: {}
    )
    .padding()
    .background(EnglobedDesign.background)
}

#Preview("Indisponible") {
    ListRow(title: RefonteDemoData.sampleTitle, isEnabled: false, action: {})
        .padding()
        .background(EnglobedDesign.background)
}

#Preview("Artwork et progression") {
    ListRow(
        title: RefonteDemoData.sampleTitle,
        subtitle: RefonteDemoData.sampleSubtitle,
        metadata: RefonteDemoData.duration,
        artworkSize: CGSize(width: 240, height: 135),
        eyebrow: L("Video"),
        progress: 0.35,
        showsChevron: true,
        leadingText: "3.",
        action: {}
    )
    .padding()
    .background(EnglobedDesign.background)
}
#endif
