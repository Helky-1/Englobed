import SwiftUI

struct YouTubeSectionPicker: View {
    let selection: YouTubeBrowserSection
    let onSelect: (YouTubeBrowserSection) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.px(12)) {
                ForEach(YouTubeBrowserSection.allCases) { section in
                    Button(section.title) {
                        onSelect(section)
                    }
                    .buttonStyle(SoftPillStyle(selected: selection == section))
                    .accessibilityAddTraits(selection == section ? .isSelected : AccessibilityTraits())
                }
            }
            .padding(.vertical, Theme.px(4))
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .focusSection()
    }
}
