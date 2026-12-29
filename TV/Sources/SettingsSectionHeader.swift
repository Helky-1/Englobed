import SwiftUI

struct SettingsSectionHeader: View {
    let title: String?
    let note: String?

    var body: some View {
        SectionHeader(
            title: title,
            note: note,
            horizontalPadding: EnglobedDesign.space24,
            verticalPadding: EnglobedDesign.space16
        )
        .accessibilityElement(children: .combine)
    }
}
