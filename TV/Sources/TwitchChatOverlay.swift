import SwiftUI
import TwitchKit

/// Panneau chat Twitch (IRC) pendant la lecture live.
struct TwitchChatOverlay: View {
    @ObservedObject var client: TwitchChatClient

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("Chat"))
                .font(Theme.font(Theme.sm, .semibold))
                .foregroundStyle(Theme.gray300)
                .padding(.horizontal, Theme.px(14))
                .padding(.vertical, Theme.px(10))

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Theme.px(8)) {
                        ForEach(client.messages) { message in
                            TwitchChatLineView(message: message)
                                .id(message.id)
                        }
                    }
                    .padding(.horizontal, Theme.px(14))
                    .padding(.bottom, Theme.px(16))
                }
                .onChange(of: client.messages.count) { _, _ in
                    if let last = client.messages.last?.id {
                        withAnimation(.easeOut(duration: 0.15)) {
                            proxy.scrollTo(last, anchor: .bottom)
                        }
                    }
                }
            }
        }
        .frame(width: Theme.px(360))
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.black.opacity(0.55))
        .accessibilityLabel(Text(L("Twitch chat")))
    }
}

private struct TwitchChatLineView: View {
    let message: TwitchChatMessage

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(2)) {
            Text(message.username)
                .font(Theme.font(13, .semibold))
                .foregroundStyle(color(for: message.colorHex) ?? Theme.brand500)
            TwitchChatFlow(segments: message.segments)
        }
    }

    private func color(for hex: String?) -> Color? {
        guard let hex, hex.hasPrefix("#"), hex.count == 7 else { return nil }
        let r = Int(hex.dropFirst().prefix(2), radix: 16)
        let g = Int(hex.dropFirst(3).prefix(2), radix: 16)
        let b = Int(hex.dropFirst(5).prefix(2), radix: 16)
        guard let r, let g, let b else { return nil }
        return Color(
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255
        )
    }
}

private struct TwitchChatFlow: View {
    let segments: [TwitchChatSegment]

    var body: some View {
        Text(attributed)
            .font(Theme.font(14))
            .foregroundStyle(.white)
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
                token.foregroundColor = Theme.gray300
                result.append(token)
            }
        }
        return result
    }
}
