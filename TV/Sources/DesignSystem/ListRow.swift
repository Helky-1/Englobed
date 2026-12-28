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
    let action: () -> Void

    @Environment(\.isFocused) private var focused

    var body: some View {
        Button(action: action) {
            HStack(spacing: EnglobedTheme.Design.space16) {
                if isLoading {
                    ProgressView()
                        .frame(width: 32, height: 32)
                } else if let systemImage {
                    Image(systemName: systemImage)
                        .font(EnglobedTheme.Design.icon(32, .regular))
                        .frame(width: 32)
                }
                VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                    Text(title)
                        .font(EnglobedTheme.Design.font(.body, .semibold))
                        .lineLimit(titleLineLimit)
                        .fixedSize(horizontal: false, vertical: true)
                    if let subtitle {
                        Text(subtitle)
                            .font(EnglobedTheme.Design.font(.caption1))
                            .foregroundStyle(focused ? EnglobedTheme.Design.ink : EnglobedTheme.Design.secondaryText)
                            .lineLimit(subtitleLineLimit)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: EnglobedTheme.Design.space16)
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
            }
            .padding(.horizontal, EnglobedTheme.Design.space24)
            .padding(.vertical, EnglobedTheme.Design.space16)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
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
        .accessibilityValue(progressAccessibilityLabel ?? "")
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
#endif
