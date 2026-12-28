import SwiftUI
import YouTubeMusicKit

struct MusicRoadmapLyricsPanelView: View {
    @Bindable var model: PlayerModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    private var currentLineID: String? {
        let position = model.clock.position
        var current: String?
        for line in model.lyrics {
            guard let start = line.startSeconds else { continue }
            if start <= position {
                current = line.id
            } else {
                break
            }
        }
        return current
    }

    private var currentIndex: Int? {
        guard let currentLineID else { return nil }
        return model.lyrics.firstIndex { $0.id == currentLineID }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                lines
            }
            .onChange(of: currentLineID) { _, id in
                guard let id else { return }
                scroll(to: id, proxy: proxy)
            }
            .task(id: model.request.id) {
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled, let id = currentLineID else { return }
                scroll(to: id, proxy: proxy)
            }
        }
    }

    private var lines: some View {
        LazyVStack(alignment: .leading, spacing: EnglobedTheme.Design.space40) {
            ForEach(model.lyrics) { line in
                let isActive = line.id == currentLineID
                Text(line.text)
                    .font(EnglobedTheme.Design.font(isActive ? .title2 : .title3, .bold))
                    .foregroundStyle(
                        isActive
                            ? EnglobedTheme.Design.primaryText
                            : EnglobedTheme.Design.secondaryText
                    )
                    .opacity(opacity(for: line, isActive: isActive))
                    .frame(maxWidth: 960, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .animation(
                        EnglobedTheme.Design.animation(
                            reduceMotion: reduceMotion,
                            duration: EnglobedTheme.Design.fadeBase
                        ),
                        value: isActive
                    )
                    .accessibilityLabel(Text(line.text))
                    .id(line.id)
            }
        }
        .padding(.vertical, EnglobedTheme.Design.space64)
    }

    private func opacity(for line: LyricLine, isActive: Bool) -> Double {
        guard !isActive, let currentIndex,
              let index = model.lyrics.firstIndex(where: { $0.id == line.id }) else { return 1 }
        if contrast == .increased { return 0.9 }
        let distance = abs(index - currentIndex)
        return max(0.55, 1 - Double(distance) * 0.12)
    }

    private func scroll(to id: String, proxy: ScrollViewProxy) {
        if reduceMotion {
            proxy.scrollTo(id, anchor: .center)
        } else {
            withAnimation(.easeOut(duration: EnglobedTheme.Design.fadeBase)) {
                proxy.scrollTo(id, anchor: .center)
            }
        }
    }
}
