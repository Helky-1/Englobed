import SwiftUI
import YouTubeMusicKit

/// Panneau « Paroles » du player : les lignes LrcLib du titre musical, avec la
/// ligne courante surlignée et un défilement automatique qui suit la position.
///
/// La position est lue sur `PlayerClock` (observable, ~4 Hz) — seule cette vue
/// se redessine à chaque tick, pas toute la chrome. Les paroles non synchronisées
/// (texte simple) s'affichent sans surlignage.
struct LyricsPanelView: View {
    @Bindable var model: PlayerModel
    var verticalPadding: CGFloat = Theme.px(120)
    var isScrollEnabled = true
    var externalScroll: ((String) -> Void)? = nil
    var usesMediaStyle = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// ID de la ligne courante : la dernière dont le timestamp est dépassé.
    /// `nil` avant la première ligne synchronisée ou si les paroles ne le sont pas.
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
            .task {
                // Position initiale : centrer la ligne courante à l'ouverture.
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled, let id = currentLineID else { return }
                scroll(to: id, proxy: proxy)
            }
        }
    }

    private var lines: some View {
        LazyVStack(alignment: .leading, spacing: usesMediaStyle ? MediaTheme.contentSpacing : Theme.px(18)) {
            ForEach(model.lyrics) { line in
                Group {
                    if usesMediaStyle {
                        Text(line.text)
                            .font(MediaTheme.font(
                                .body,
                                line.id == currentLineID ? .semibold : .regular
                            ))
                            .foregroundStyle(
                                line.id == currentLineID ? MediaTheme.textPrimary : MediaTheme.textSecondary
                            )
                    } else {
                        Text(line.text)
                            .font(Theme.font(Theme.xl, line.id == currentLineID ? .semibold : .regular))
                            .foregroundStyle(line.id == currentLineID ? Color.white : Theme.gray400)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(reduceMotion ? nil : Motion.ease(Motion.base), value: line.id == currentLineID)
                .id(line.id)
            }
        }
        .padding(usesMediaStyle ? MediaTheme.contentSpacing : Theme.px(28))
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
