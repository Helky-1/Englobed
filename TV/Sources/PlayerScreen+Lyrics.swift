import SwiftUI
import YouTubeMusicKit

struct LyricsPanelView: View {
    @Bindable var model: PlayerModel
    let focus: FocusState<String?>.Binding
    var verticalPadding: CGFloat = EnglobedTheme.Design.space64
    var isScrollEnabled = true
    var externalScroll: ((String) -> Void)? = nil
    var usesMediaStyle = false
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

    var body: some View {
        ScrollViewReader { proxy in
            Group {
                if isScrollEnabled {
                    ScrollView {
                        lines
                    }
                } else {
                    lines
                }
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
        LazyVStack(
            alignment: .leading,
            spacing: usesMediaStyle ? EnglobedTheme.Design.space16 : EnglobedTheme.Design.space40
        ) {
            ForEach(model.lyrics) { line in
                Group {
                    if usesMediaStyle {
                        Text(line.text)
                            .font(EnglobedTheme.Design.font(
                                .body,
                                line.id == currentLineID ? .semibold : .regular
                            ))
                            .foregroundStyle(
                                line.id == currentLineID ? EnglobedTheme.Design.primaryText : EnglobedTheme.Design.secondaryText
                            )
                    } else {
                        let isActive = line.id == currentLineID
                        Text(line.text)
                            .font(EnglobedTheme.Design.font(isActive ? .title2 : .title3, .bold))
                            .foregroundStyle(
                                isActive
                                    ? EnglobedTheme.Design.primaryText
                                    : EnglobedTheme.Design.secondaryText
                            )
                            .opacity(isActive || contrast == .increased ? 1 : 0.65)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .focusable()
                .focused(focus, equals: line.id)
                .animation(reduceMotion ? nil : Motion.ease(Motion.base), value: line.id == currentLineID)
                .id(line.id)
            }
        }
        .padding(usesMediaStyle ? EnglobedTheme.Design.space16 : EnglobedTheme.Design.space24)
        .padding(.vertical, verticalPadding)
    }

    private func scroll(to id: String, proxy: ScrollViewProxy) {
        if let externalScroll {
            externalScroll(id)
            return
        }
        guard isScrollEnabled else { return }
        if reduceMotion {
            proxy.scrollTo(id, anchor: .center)
        } else {
            withAnimation(Motion.ease(Motion.base)) {
                proxy.scrollTo(id, anchor: .center)
            }
        }
    }
}
