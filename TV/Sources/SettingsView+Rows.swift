import SwiftUI

extension SettingsView {
    func section<Content: View>(
        _ title: String?,
        note: String?,
        @ViewBuilder content: () -> Content
    ) -> some View {
        Section {
            content()
        } header: {
            SettingsSectionHeader(title: title, note: note)
        }
    }

    func row(
        _ title: String,
        value: String,
        help: LocalizedHelp? = nil,
        action: @escaping () -> Void
    ) -> some View {
        ListRow(
            title: title,
            metadata: value,
            showsChevron: true,
            onFocusChange: help.map { item in
                { focused in
                    helpModel.report(focused: focused, help: item, value: value)
                }
            },
            action: action
        )
    }

    func fact(_ label: String, _ value: String) -> some View {
        HStack(spacing: EnglobedTheme.Design.space16) {
            Text(label)
                .font(EnglobedTheme.Design.font(.body, .semibold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
            Spacer(minLength: EnglobedTheme.Design.space16)
            Text(value)
                .font(EnglobedTheme.Design.font(.body))
                .foregroundStyle(EnglobedTheme.Design.secondaryText)
                .lineLimit(2)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, EnglobedTheme.Design.space24)
        .padding(.vertical, EnglobedTheme.Design.space16)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// Help under the row before it, in the same section.
    func note(_ text: String) -> some View {
        Text(text)
            .font(EnglobedTheme.Design.font(.caption1))
            .foregroundStyle(EnglobedTheme.Design.tertiaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, EnglobedTheme.Design.space24)
            .padding(.bottom, EnglobedTheme.Design.space16)
            .containerValue(\.settingsNote, true)
    }
}
