import SwiftUI

struct MusicSongMenuRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Focused { focused in
            configuration.label
                .font(Theme.font(Theme.base, .medium))
                .padding(.horizontal, Theme.px(16))
                .frame(height: Theme.px(52))
                .background(
                    focused ? Color.white.opacity(0.08) : Color.white.opacity(0.03),
                    in: .rect(cornerRadius: Theme.px(10))
                )
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.px(10))
                        .stroke(focused ? Theme.ring : Theme.gray700, lineWidth: Theme.px(1))
                }
                .opacity(configuration.isPressed ? 0.8 : 1)
        }
    }
}
