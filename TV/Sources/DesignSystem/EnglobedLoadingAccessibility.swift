import SwiftUI

extension View {
    func englobedLoadingAccessibility(_ label: Text) -> some View {
        Group {
            self.accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}
