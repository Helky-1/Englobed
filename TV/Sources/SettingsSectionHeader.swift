import SwiftUI

struct SettingsSectionHeader: View {
    let title: String?
    let note: String?

    @ViewBuilder
    var body: some View {
        if title != nil || note != nil {
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                if let title {
                    Text(title)
                        .font(EnglobedTheme.Design.font(.headline, .bold))
                        .foregroundStyle(EnglobedTheme.Design.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let note {
                    Text(note)
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, EnglobedTheme.Design.space24)
            .padding(.vertical, EnglobedTheme.Design.space16)
            .accessibilityElement(children: .combine)
        } else {
            EmptyView()
        }
    }
}
