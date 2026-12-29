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
                HStack(spacing: EnglobedTheme.Design.space16) {
                    if let leadingText {
                        Text(leadingText)
                            .font(EnglobedTheme.Design.mono(.caption1, .medium))
                            .foregroundStyle(focused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.tertiaryText)
                            .frame(minWidth: 36, alignment: .trailing)
                            .accessibilityHidden(true)
                    }
                    leadingContent
                    VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                        if let eyebrow, !eyebrow.isEmpty {
                            Text(eyebrow)
                                .font(EnglobedTheme.Design.font(.caption2, .semibold))
                                .foregroundStyle(focused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.tertiaryText)
                                .lineLimit(1)
                        }
                        Text(title)
                            .font(EnglobedTheme.Design.font(.body, .semibold))
                            .lineLimit(titleLineLimit)
                            .truncationMode(.tail)
                            .fixedSize(horizontal: false, vertical: true)
                        if let subtitleContent {
                            subtitleContent
                        } else if let subtitle {
                            Text(subtitle)
                                .font(EnglobedTheme.Design.font(.caption1))
                                .foregroundStyle(focused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.secondaryText)
                                .lineLimit(subtitleLineLimit)
                                .truncationMode(.tail)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if let progress {
                            RefonteProgressBar(
                                progress: progress,
                                trackColor: focused
                                    ? EnglobedTheme.Design.ink.opacity(0.25)
                                    : (reduceTransparency
                                        ? EnglobedTheme.Design.opaqueSurface
                                        : EnglobedTheme.Design.progressTrack),
                                fillColor: focused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.accent
                            )
                            .frame(maxWidth: 480)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let metadata {
                        Text(metadata)
                            .font(EnglobedTheme.Design.font(.caption1))
                            .foregroundStyle(focused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.tertiaryText)
                            .monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(EnglobedTheme.Design.icon(32, .bold))
                    }
                    if showsChevron {
                        Image(systemName: "chevron.right")
                            .font(EnglobedTheme.Design.icon(30, .semibold))
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, EnglobedTheme.Design.space24)
                .padding(.vertical, EnglobedTheme.Design.space16)
                .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            }, onFocusChange: onFocusChange)
        }
        .buttonStyle(
            RefonteCommandButtonStyle(
                shape: .rounded(EnglobedTheme.Design.thumbnailRadius),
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
                    cornerRadius: EnglobedTheme.Design.thumbnailRadius,
                    style: .continuous
                )
            )
        } else if isLoading {
            ProgressView()
                .frame(width: 32, height: 32)
        } else if let systemImage {
            Image(systemName: systemImage)
                .font(EnglobedTheme.Design.icon(32, .regular))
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
        .background(EnglobedTheme.Design.background)
}

#Preview("Sélection") {
    ListRow(title: RefonteDemoData.sampleTitle, subtitle: RefonteDemoData.sampleSubtitle, isSelected: true, action: {})
        .padding()
        .background(EnglobedTheme.Design.background)
}

#Preview("Texte long") {
    ListRow(title: RefonteDemoData.longTitle, subtitle: RefonteDemoData.sampleSummary, metadata: RefonteDemoData.duration, action: {})
        .padding()
        .background(EnglobedTheme.Design.background)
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
    .background(EnglobedTheme.Design.background)
}

#Preview("Indisponible") {
    ListRow(title: RefonteDemoData.sampleTitle, isEnabled: false, action: {})
        .padding()
        .background(EnglobedTheme.Design.background)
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
    .background(EnglobedTheme.Design.background)
}
#endif
