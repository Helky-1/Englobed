import SwiftUI

struct MediaCard: View {
    enum Shape: Equatable {
        case video169
        case poster23
        case square11
        case artistCircle

        var defaultWidth: CGFloat {
            switch self {
            case .video169: return EnglobedTheme.Design.gridWidth4
            case .poster23, .square11, .artistCircle: return EnglobedTheme.Design.gridWidth6
            }
        }

        func height(for width: CGFloat) -> CGFloat {
            switch self {
            case .video169: return width * 9 / 16
            case .poster23: return width * 3 / 2
            case .square11, .artistCircle: return width
            }
        }
    }

    let title: String
    let subtitle: String
    let systemImage: String
    let artworkURL: URL?
    let shape: Shape
    let width: CGFloat?
    let progress: Double?
    let progressColor: Color
    let progressAccessibilityLabel: String?
    let badgeText: String?
    let isLive: Bool
    let isSelected: Bool
    let isEnabled: Bool
    let action: () -> Void

    init(
        title: String,
        subtitle: String,
        systemImage: String = "play.rectangle",
        artworkURL: URL? = nil,
        shape: Shape = .video169,
        width: CGFloat? = nil,
        progress: Double? = nil,
        progressColor: Color = .white,
        progressAccessibilityLabel: String? = nil,
        badgeText: String? = nil,
        isLive: Bool = false,
        isSelected: Bool = false,
        isEnabled: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.artworkURL = artworkURL
        self.shape = shape
        self.width = width
        self.progress = progress
        self.progressColor = progressColor
        self.progressAccessibilityLabel = progressAccessibilityLabel
        self.badgeText = badgeText
        self.isLive = isLive
        self.isSelected = isSelected
        self.isEnabled = isEnabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 22) {
                clippedArtwork
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                    Text(title)
                        .font(EnglobedTheme.Design.font(.body, .semibold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitle)
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(width: resolvedWidth, alignment: .leading)
        }
        .buttonStyle(
            RefonteCommandButtonStyle(
                shape: shape == .artistCircle
                    ? .circle
                    : .rounded(EnglobedTheme.Design.thumbnailRadius),
                appearance: .card,
                showsBorder: false
            )
        )
        .disabled(!isEnabled)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityValue(progressAccessibilityLabel ?? badgeText ?? "")
    }

    private var resolvedWidth: CGFloat {
        width ?? shape.defaultWidth
    }

    private var resolvedHeight: CGFloat {
        shape.height(for: resolvedWidth)
    }

    private var artwork: some View {
        ZStack(alignment: .bottom) {
            RefonteArtworkView(
                url: artworkURL,
                systemImage: systemImage,
                targetSize: CGSize(width: resolvedWidth, height: resolvedHeight)
            )

            if let progress {
                RefonteProgressBar(progress: progress, fillColor: progressColor)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, EnglobedTheme.Design.space16)
                    .padding(.bottom, 10)
            }

            if let badgeText {
                HStack(spacing: EnglobedTheme.Design.space8) {
                    if isLive {
                        Circle()
                            .fill(EnglobedTheme.Design.primaryText)
                            .frame(width: 8, height: 8)
                    }
                    Text(badgeText)
                        .font(EnglobedTheme.Design.font(.caption2, .semibold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    isLive ? EnglobedTheme.Design.live.opacity(0.9) : Color.black.opacity(0.75),
                    in: .rect(cornerRadius: EnglobedTheme.Design.badgeRadius)
                )
                .padding(.trailing, 12)
                .padding(.bottom, 22)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }

            if isSelected {
                ZStack {
                    Circle()
                        .fill(EnglobedTheme.Design.accent)
                    Image(systemName: "checkmark")
                        .font(EnglobedTheme.Design.icon(30, .bold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                }
                .frame(width: 40, height: 40)
                .padding(EnglobedTheme.Design.space16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
        .frame(width: resolvedWidth, height: resolvedHeight)
    }

    @ViewBuilder
    private var clippedArtwork: some View {
        if shape == .artistCircle {
            artwork.clipShape(Circle())
        } else {
            artwork.clipShape(RoundedRectangle(cornerRadius: EnglobedTheme.Design.thumbnailRadius, style: .continuous))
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

#Preview("16:9") { refontePreviewCard(.video169).padding().background(EnglobedTheme.Design.background) }
#Preview("2:3") { refontePreviewCard(.poster23).padding().background(EnglobedTheme.Design.background) }
#Preview("1:1") { refontePreviewCard(.square11).padding().background(EnglobedTheme.Design.background) }
#Preview("Artiste") { refontePreviewCard(.artistCircle).padding().background(EnglobedTheme.Design.background) }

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
    .background(EnglobedTheme.Design.background)
}

#Preview("Sélection") {
    MediaCard(title: RefonteDemoData.sampleTitle, subtitle: RefonteDemoData.sampleSubtitle, isSelected: true, action: {})
        .padding()
        .background(EnglobedTheme.Design.background)
}

#Preview("Texte long") {
    MediaCard(title: RefonteDemoData.longTitle, subtitle: RefonteDemoData.sampleSummary, action: {})
        .padding()
        .background(EnglobedTheme.Design.background)
}

#Preview("Indisponible") {
    MediaCard(title: RefonteDemoData.sampleTitle, subtitle: RefonteDemoData.sampleSubtitle, isEnabled: false, action: {})
        .padding()
        .background(EnglobedTheme.Design.background)
}
#endif
