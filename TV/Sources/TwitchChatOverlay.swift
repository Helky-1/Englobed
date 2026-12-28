import SwiftUI
import TwitchKit
import UIKit

/// Panneau chat Twitch (IRC) pendant la lecture live.
struct TwitchChatOverlay: View {
    @ObservedObject var client: TwitchChatClient
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("Chat"))
                .font(EnglobedTheme.Design.font(.headline, .semibold))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, EnglobedTheme.Design.space24)
                .padding(.vertical, EnglobedTheme.Design.space16)

            Rectangle()
                .fill(EnglobedTheme.Design.border)
                .frame(height: 1)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
                        ForEach(client.messages) { message in
                            TwitchChatLineView(message: message)
                                .id(message.id)
                        }
                    }
                    .padding(.horizontal, EnglobedTheme.Design.space24)
                    .padding(.bottom, EnglobedTheme.Design.space24)
                }
                .onChange(of: client.messages.count) { _, _ in
                    if let last = client.messages.last?.id {
                        withAnimation(EnglobedTheme.Design.animation(reduceMotion: reduceMotion)) {
                            proxy.scrollTo(last, anchor: .bottom)
                        }
                    }
                }
            }
        }
        .frame(width: 540)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(EnglobedTheme.Design.opaqueSurface)
        .clipShape(RoundedRectangle(cornerRadius: EnglobedTheme.Design.panelRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: EnglobedTheme.Design.panelRadius)
                .stroke(EnglobedTheme.Design.border, lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(L("Twitch chat")))
    }
}

private struct TwitchChatLineView: View {
    let message: TwitchChatMessage
    @Environment(\.colorSchemeContrast) private var contrast

    private var usernameColor: Color {
        if contrast == .increased { return EnglobedTheme.Design.primaryText }
        return color(for: message.colorHex) ?? EnglobedTheme.Design.accent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
            Text(message.username)
                .font(EnglobedTheme.Design.font(.caption1, .semibold))
                .foregroundStyle(usernameColor)
                .fixedSize(horizontal: false, vertical: true)
            TwitchChatFlow(segments: message.segments)
        }
        .accessibilityElement(children: .combine)
    }

    private func color(for hex: String?) -> Color? {
        guard let hex, hex.hasPrefix("#"), hex.count == 7 else { return nil }
        let r = Int(hex.dropFirst().prefix(2), radix: 16)
        let g = Int(hex.dropFirst(3).prefix(2), radix: 16)
        let b = Int(hex.dropFirst(5).prefix(2), radix: 16)
        guard let r, let g, let b else { return nil }
        let red = Double(r) / 255
        let green = Double(g) / 255
        let blue = Double(b) / 255
        let luminance = 0.2126 * red + 0.7152 * green + 0.0722 * blue
        guard luminance < 0.55 else {
            return Color(red: red, green: green, blue: blue)
        }
        let mix = 0.55
        return Color(
            red: red + (1 - red) * mix,
            green: green + (1 - green) * mix,
            blue: blue + (1 - blue) * mix
        )
    }
}

private struct TwitchChatFlow: View {
    let segments: [TwitchChatSegment]

    var body: some View {
        Text(attributed)
            .font(EnglobedTheme.Design.font(.body))
            .foregroundStyle(EnglobedTheme.Design.primaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var attributed: AttributedString {
        var result = AttributedString()
        for segment in segments {
            switch segment {
            case .text(let text):
                result.append(AttributedString(text))
            case .emote(let name, _):
                // Emote images are not inline in AttributedString on tvOS easily;
                // fall back to emote name so the line stays readable.
                var token = AttributedString(name)
                token.foregroundColor = UIColor(EnglobedTheme.Design.tertiaryText)
                result.append(token)
            }
        }
        return result
    }
}
