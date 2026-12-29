import SwiftUI

struct MediaCard: View {
    enum Shape: Equatable {
        case video169
        case poster23
        case square11
        case artistCircle

        var defaultWidth: CGFloat {
            switch self {
            case .video169: return EnglobedDesign.gridWidth4
            case .poster23, .square11, .artistCircle: return EnglobedDesign.gridWidth6
            }
        }

        var aspectRatio: CGFloat {
            switch self {
            case .video169: return 16 / 9
            case .poster23: return 2 / 3
            case .square11, .artistCircle: return 1
            }
        }
    }

    let title: String
    let subtitle: String
    let footnote: String?
    let systemImage: String
    let artworkURL: URL?
    let shape: Shape
    let width: CGFloat?
    let progress: Double?
    let progressColor: Color
    let progressAccessibilityLabel: String?
    let badgeText: String?
    let topLeadingBadgeText: String?
    let topTrailingBadgeText: String?
    let cornerSystemImage: String?
    let showsWatchedBadge: Bool
    let isLive: Bool
    let isSelected: Bool
    let isEnabled: Bool
    let showsTitle: Bool
    let showsSubtitle: Bool
    let titleLineLimit: Int
    let subtitleLineLimit: Int
    let textOpacity: Double
    let textOnFocusOnly: Bool
    let footnoteOnFocusOnly: Bool
    let artworkContentMode: ContentMode
    let artworkPlaceholderColor: Color
    let artworkPlaceholderText: String?
    let artworkImagePadding: CGFloat
    let artworkOverlay: AnyView?
    let accessibilityLabelText: String?
    let onFocusChange: ((Bool) -> Void)?
    let action: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(
        title: String,
        subtitle: String,
        footnote: String? = nil,
        systemImage: String = "play.rectangle",
        artworkURL: URL? = nil,
        shape: Shape = .video169,
        width: CGFloat? = nil,
        progress: Double? = nil,
        progressColor: Color = EnglobedDesign.accent,
        progressAccessibilityLabel: String? = nil,
        badgeText: String? = nil,
        topLeadingBadgeText: String? = nil,
        topTrailingBadgeText: String? = nil,
        cornerSystemImage: String? = nil,
        showsWatchedBadge: Bool = false,
        isLive: Bool = false,
        isSelected: Bool = false,
        isEnabled: Bool = true,
        showsTitle: Bool = true,
        showsSubtitle: Bool = true,
        titleLineLimit: Int = 2,
        subtitleLineLimit: Int = 2,
        textOpacity: Double = 1,
        textOnFocusOnly: Bool = false,
        footnoteOnFocusOnly: Bool = false,
        artworkContentMode: ContentMode = .fill,
        artworkPlaceholderColor: Color = EnglobedDesign.opaqueSurface,
        artworkPlaceholderText: String? = nil,
        artworkImagePadding: CGFloat = 0,
        artworkOverlay: AnyView? = nil,
        accessibilityLabelText: String? = nil,
        onFocusChange: ((Bool) -> Void)? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.footnote = footnote
        self.systemImage = systemImage
        self.artworkURL = artworkURL
        self.shape = shape
        self.width = width
        self.progress = progress
        self.progressColor = progressColor
        self.progressAccessibilityLabel = progressAccessibilityLabel
        self.badgeText = badgeText
        self.topLeadingBadgeText = topLeadingBadgeText
        self.topTrailingBadgeText = topTrailingBadgeText
        self.cornerSystemImage = cornerSystemImage
        self.showsWatchedBadge = showsWatchedBadge
        self.isLive = isLive
        self.isSelected = isSelected
        self.isEnabled = isEnabled
        self.showsTitle = showsTitle
        self.showsSubtitle = showsSubtitle
        self.titleLineLimit = titleLineLimit
        self.subtitleLineLimit = subtitleLineLimit
        self.textOpacity = textOpacity
        self.textOnFocusOnly = textOnFocusOnly
        self.footnoteOnFocusOnly = footnoteOnFocusOnly
        self.artworkContentMode = artworkContentMode
        self.artworkPlaceholderColor = artworkPlaceholderColor
        self.artworkPlaceholderText = artworkPlaceholderText
        self.artworkImagePadding = artworkImagePadding
        self.artworkOverlay = artworkOverlay
        self.accessibilityLabelText = accessibilityLabelText
        self.onFocusChange = onFocusChange
        self.action = action
    }

    @ViewBuilder
    var body: some View {
        if let accessibilityLabelText {
            card
                .accessibilityLabel(Text(accessibilityLabelText))
        } else {
            card
        }
    }

    private var card: some View {
        let button = Button(action: action) {
            Focused(content: { focused in
                VStack(alignment: .leading, spacing: EnglobedDesign.space24) {
                    clippedArtwork
                        .hoverEffect(.highlight)
                    textContent(focused: focused)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }, onFocusChange: onFocusChange)
        }
        .buttonStyle(.borderless)
        .disabled(!isEnabled)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityValue(progressAccessibilityLabel ?? badgeText ?? "")

        return button.frame(width: resolvedWidth, alignment: .leading)
    }

    private var resolvedWidth: CGFloat {
        width ?? shape.defaultWidth
    }

    private var artworkSize: CGSize {
        let width = resolvedWidth
        return CGSize(width: width, height: (width / shape.aspectRatio).rounded())
    }

    @ViewBuilder
    private func textContent(focused: Bool) -> some View {
        if showsTitle || (showsSubtitle && !subtitle.isEmpty) || !(footnote?.isEmpty ?? true) {
            VStack(alignment: .leading, spacing: EnglobedDesign.space8) {
                if showsTitle {
                    Text(title)
                        .font(EnglobedDesign.font(.body, .semibold))
                        .foregroundStyle(EnglobedDesign.primaryText)
                        .lineLimit(titleLineLimit)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if showsSubtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(EnglobedDesign.font(.caption1))
                        .foregroundStyle(EnglobedDesign.tertiaryText)
                        .lineLimit(subtitleLineLimit)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let footnote, !footnote.isEmpty {
                    Text(footnote)
                        .font(EnglobedDesign.font(.caption2))
                        .foregroundStyle(EnglobedDesign.tertiaryText)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(footnoteOnFocusOnly && !focused ? 0 : 1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(textOpacity * (textOnFocusOnly && !focused ? 0 : 1))
        }
    }

    private var artwork: some View {
        ZStack(alignment: .bottom) {
            RefonteArtworkView(
                url: artworkURL,
                systemImage: systemImage,
                targetSize: artworkSize,
                contentMode: artworkContentMode,
                placeholderColor: artworkPlaceholderColor,
                placeholderText: artworkPlaceholderText,
                imagePadding: artworkImagePadding
            )

            if let progress {
                RefonteProgressBar(
                    progress: progress,
                    trackColor: reduceTransparency
                        ? EnglobedDesign.opaqueSurface
                        : EnglobedDesign.progressTrack,
                    fillColor: progressColor
                )
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, EnglobedDesign.space16)
                    .padding(.bottom, EnglobedDesign.cardProgressBottomPadding)
            }

            if let badgeText {
                SourceBadge(text: badgeText, kind: isLive ? .live : .neutral)
                    .padding(.trailing, EnglobedDesign.cardBadgeTrailingPadding)
                    .padding(.bottom, EnglobedDesign.cardBadgeBottomPadding)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }

            if let topLeadingBadgeText {
                SourceBadge(text: topLeadingBadgeText)
                    .padding(EnglobedDesign.space16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }

            if topTrailingBadgeText != nil || cornerSystemImage != nil {
                SourceBadge(text: topTrailingBadgeText, systemImage: cornerSystemImage)
                    .padding(EnglobedDesign.space16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }

            if showsWatchedBadge {
                Image(systemName: "checkmark.circle.fill")
                    .font(EnglobedDesign.icon(32, .semibold))
                    .foregroundStyle(EnglobedDesign.accent)
                    .padding(EnglobedDesign.space16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }

            if let artworkOverlay {
                artworkOverlay
                    .allowsHitTesting(false)
            }

            if isSelected {
                ZStack {
                    Circle()
                        .fill(EnglobedDesign.accent)
                    Image(systemName: "checkmark")
                        .font(EnglobedDesign.icon(EnglobedDesign.selectionIconSize, .bold))
                        .foregroundStyle(EnglobedDesign.onAccent)
                }
                .frame(width: EnglobedDesign.selectionBadgeSize, height: EnglobedDesign.selectionBadgeSize)
                .padding(EnglobedDesign.space16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
        .frame(width: artworkSize.width, height: artworkSize.height)
    }

    @ViewBuilder
    private var clippedArtwork: some View {
        if shape == .artistCircle {
            artwork.clipShape(Circle())
        } else {
            artwork.clipShape(RoundedRectangle(cornerRadius: EnglobedDesign.thumbnailRadius, style: .continuous))
        }
    }
}

#if DEBUG
private func refontePreviewCard(_ shape: MediaCard.Shape) -> MediaCard {
    MediaCard(
        title: RefonteDemoData.sampleTitle,
        subtitle: RefonteDemoData.sampleSubtitle,
        systemImage: shape == .artistCircle ? "person.crop.circle" : "play.rectangle",
        shape: shape,
        action: {}
    )
}

#Preview("16:9") { refontePreviewCard(.video169).padding().background(EnglobedDesign.background) }
#Preview("2:3") { refontePreviewCard(.poster23).padding().background(EnglobedDesign.background) }
#Preview("1:1") { refontePreviewCard(.square11).padding().background(EnglobedDesign.background) }
#Preview("Artiste") { refontePreviewCard(.artistCircle).padding().background(EnglobedDesign.background) }

#Preview("Progression et direct") {
    MediaCard(
        title: RefonteDemoData.sampleTitle,
        subtitle: RefonteDemoData.sampleSubtitle,
        progress: 0.35,
        progressAccessibilityLabel: RefonteDemoData.progress,
        badgeText: RefonteDemoData.live,
        isLive: true,
        action: {}
    )
    .padding()
    .background(EnglobedDesign.background)
}

#Preview("Sélection") {
    MediaCard(title: RefonteDemoData.sampleTitle, subtitle: RefonteDemoData.sampleSubtitle, isSelected: true, action: {})
        .padding()
        .background(EnglobedDesign.background)
}

#Preview("Texte long et image absente") {
    MediaCard(
        title: RefonteDemoData.longTitle,
        subtitle: RefonteDemoData.sampleSummary,
        footnote: RefonteDemoData.sampleSummary,
        action: {}
    )
    .padding()
    .background(EnglobedDesign.background)
}

#Preview("Indisponible") {
    MediaCard(title: RefonteDemoData.sampleTitle, subtitle: RefonteDemoData.sampleSubtitle, isEnabled: false, action: {})
        .padding()
        .background(EnglobedDesign.background)
}
#endif
