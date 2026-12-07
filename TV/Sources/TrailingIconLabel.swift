import SwiftUI

struct TrailingIconLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Theme.px(6)) {
            configuration.title
            configuration.icon.font(Theme.symbol(12, weight: .semibold))
        }
    }
}
