import EnglobeDCore
import Observation
import SwiftUI

/// A setting's choices, shown in a panel over the page.
struct Chooser: Identifiable {
    let id = UUID()
    let title: String
    let options: [(label: String, value: String)]
    let current: String
    let choose: (String) -> Void
}

/// Three-letter language codes used by the language settings, with each language's English
/// name and its two-letter code, for its name in the app's language.
let languageOptions: [(String, String, String)] = [
    ("eng", "English", "en"), ("spa", "Spanish", "es"), ("fre", "French", "fr"), ("ger", "German", "de"),
    ("ita", "Italian", "it"), ("por", "Portuguese", "pt"), ("dut", "Dutch", "nl"), ("swe", "Swedish", "sv"),
    ("nor", "Norwegian", "no"), ("dan", "Danish", "da"), ("fin", "Finnish", "fi"), ("pol", "Polish", "pl"),
    ("cze", "Czech", "cs"), ("hun", "Hungarian", "hu"), ("rum", "Romanian", "ro"), ("gre", "Greek", "el"),
    ("tur", "Turkish", "tr"), ("rus", "Russian", "ru"), ("ukr", "Ukrainian", "uk"), ("ara", "Arabic", "ar"),
    ("heb", "Hebrew", "he"), ("hin", "Hindi", "hi"), ("tam", "Tamil", "ta"), ("tel", "Telugu", "te"),
    ("tha", "Thai", "th"), ("vie", "Vietnamese", "vi"), ("ind", "Indonesian", "id"), ("may", "Malay", "ms"),
    ("fil", "Filipino", "fil"), ("jpn", "Japanese", "ja"), ("kor", "Korean", "ko"), ("chi", "Chinese", "zh"),
]

/// A language's name: the list's English one in English, else the system's name for it in the
/// app's language, as the web app names them (languageName in lib/languages.ts).
func languageName(_ code: String) -> String {
    if code == "OriginalLanguage" { return L("Original language") }
    let english = languageOptions.first { $0.0 == code }
    if AppLanguage.current.hasPrefix("en"), let english { return english.1 }
    return AppLanguage.locale.localizedString(forLanguageCode: english?.2 ?? code)
        .map { $0.prefix(1).uppercased(with: AppLanguage.locale) + $0.dropFirst() }
        ?? english?.1 ?? code
}

extension ContainerValues {
    /// A card's help line, which keeps to the row before it without a line between.
    @Entry var settingsNote: Bool = false
}

/// The web app's settings card: nearly black, with a faint edge.
struct SettingsCardShape: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        RoundedRectangle(cornerRadius: Theme.px(14), style: .continuous)
            .fill(
                Color(red: 3 / 255, green: 7 / 255, blue: 18 / 255)
                    .opacity(reduceTransparency ? 1 : 0.7)
            )
            .overlay {
                RoundedRectangle(cornerRadius: Theme.px(14))
                    .stroke(Color.white.opacity(0.1), lineWidth: Theme.px(1))
            }
    }
}

/// A tab down the side: the open one filled, the focused one lighter, as the web app's on a TV.
struct SettingsTabStyle: ButtonStyle {
    let selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        SettingsTabLabel(
            label: configuration.label,
            isPressed: configuration.isPressed,
            selected: selected
        )
    }
}

private struct SettingsTabLabel: View {
    let label: ButtonStyleConfiguration.Label
    let isPressed: Bool
    let selected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isFocused) private var focused

    var body: some View {
        label
            .foregroundStyle(selected || focused ? Color.white : Theme.gray300)
            .background(
                Color.white.opacity(focused ? 0.2 : selected ? 0.1 : 0),
                in: .rect(cornerRadius: Theme.px(8))
            )
            .focusLift(.row, radius: Theme.px(8))
            .opacity(isPressed ? 0.8 : 1)
            .animation(Motion.selection(reduceMotion: reduceMotion), value: selected)
    }
}

/// A list of choices over the dimmed page.
struct ChooserPanel: View {
    let chooser: Chooser
    let done: () -> Void
    @FocusState private var focused: String?

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(alignment: .leading, spacing: Theme.px(12)) {
                Text(chooser.title).font(Theme.font(Theme.xl, .semibold)).padding(.horizontal, Theme.px(8))
                ScrollView {
                    VStack(spacing: Theme.px(4)) {
                        ForEach(chooser.options, id: \.value) { option in
                            Button {
                                chooser.choose(option.value)
                                done()
                            } label: {
                                HStack(spacing: Theme.px(10)) {
                                    Image(systemName: "checkmark")
                                        .font(Theme.symbol(13, weight: .semibold))
                                        .opacity(option.value == chooser.current ? 1 : 0)
                                    Text(option.label).font(Theme.font(Theme.base))
                                    Spacer()
                                }
                                .padding(.horizontal, Theme.px(14))
                                .frame(height: Theme.px(44))
                            }
                            .buttonStyle(RowStyle(radius: Theme.px(8)))
                            .focused($focused, equals: option.value)
                        }
                    }
                    .padding(Theme.px(8))
                }
                .scrollClipDisabled()
            }
            .padding(Theme.px(20))
            .frame(width: Theme.px(480))
            .frame(maxHeight: Theme.px(600))
            .background(Color(white: 17 / 255), in: .rect(cornerRadius: Theme.px(16)))
            .overlay { RoundedRectangle(cornerRadius: Theme.px(16)).stroke(.white.opacity(0.1), lineWidth: Theme.px(1)) }
        }
        .foregroundStyle(.white)
        .onAppear { focused = chooser.current }
        .onExitCommand(perform: done)
    }
}

/// Aide déjà passée par `L()` (clé = texte français).
struct LocalizedHelp: Equatable {
    var key: String
    var title: String
    var explanation: String
    var example: String?
}

struct HelpEntry: Equatable {
    var key: String
    var title: String
    var value: String
    var explanation: String
    var example: String?
}

@Observable
@MainActor
final class SettingsHelpModel {
    private(set) var current: HelpEntry?
    @ObservationIgnored private var task: Task<Void, Never>?

    func report(focused: Bool, help: LocalizedHelp, value: String) {
        let entry = HelpEntry(
            key: help.key,
            title: help.title,
            value: value,
            explanation: help.explanation,
            example: help.example
        )
        task?.cancel()
        task = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled, let self else { return }
            if focused {
                self.current = entry
            } else if self.current?.key == entry.key {
                self.current = nil
            }
        }
    }

    func clear() {
        task?.cancel()
        task = nil
        current = nil
    }

    static func copy(_ key: String) -> LocalizedHelp? {
        guard let entry = SettingsHelpCatalog.entry(for: key) else { return nil }
        return LocalizedHelp(
            key: entry.key,
            title: L(entry.title),
            explanation: L(entry.explanation),
            example: entry.example.map { L($0) }
        )
    }
}

/// Panneau fixe à droite. Fondu court, pas de glissement. Ne défile pas.
struct SettingsHelpPanel: View {
    let entry: HelpEntry?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space16) {
            if let entry {
                Text(entry.title)
                    .font(EnglobedTheme.Design.font(.headline, .bold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if !entry.value.isEmpty {
                    Text(entry.value)
                        .font(EnglobedTheme.Design.font(.body, .medium))
                        .foregroundStyle(EnglobedTheme.Design.secondaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(entry.explanation)
                    .font(EnglobedTheme.Design.font(.caption1))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if let example = entry.example, !example.isEmpty {
                    Text(example)
                        .font(EnglobedTheme.Design.font(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(L("Sélectionnez un réglage pour lire l’aide."))
                    .font(EnglobedTheme.Design.font(.caption1))
                    .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(EnglobedTheme.Design.space24)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            EnglobedTheme.Design.opaqueSurface,
            in: .rect(cornerRadius: EnglobedTheme.Design.panelRadius)
        )
        .overlay {
            RoundedRectangle(cornerRadius: EnglobedTheme.Design.panelRadius)
                .stroke(EnglobedTheme.Design.border, lineWidth: 1)
        }
        .animation(
            EnglobedTheme.Design.animation(reduceMotion: reduceMotion),
            value: entry?.key
        )
        .accessibilityElement(children: .combine)
    }
}

/// Journal long scrollable à la télécommande.
/// Sur tvOS, un seul `Text` dans un `ScrollView` n’est pas focusable → seules les premières lignes visibles.
struct DiagnosticLogScroll: View {
    let text: String
    private let chunkSize = 12
    @FocusState private var focusedChunk: Int?

    private var chunks: [String] {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard !lines.isEmpty else { return [""] }
        var result: [String] = []
        result.reserveCapacity((lines.count + chunkSize - 1) / chunkSize)
        var index = 0
        while index < lines.count {
            let end = min(index + chunkSize, lines.count)
            result.append(lines[index..<end].joined(separator: "\n"))
            index = end
        }
        return result
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                ForEach(Array(chunks.enumerated()), id: \.offset) { index, chunk in
                    Text(chunk)
                        .font(EnglobedTheme.Design.mono(.caption1))
                        .foregroundStyle(EnglobedTheme.Design.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, EnglobedTheme.Design.space24)
                        .padding(.vertical, EnglobedTheme.Design.space8)
                        .focusable()
                        .focused($focusedChunk, equals: index)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scrollClipDisabled()
        .focusSection()
        .task(id: "diagnostic-log") { focusedChunk = 0 }
    }
}

#if DEBUG
#Preview("Panneau d’aide") {
    SettingsHelpPanel(entry: HelpEntry(
        key: "iptv.liveStability",
        title: "Stabilité du direct",
        value: "Stable",
        explanation: "Stable laisse plus de marge de lecture : moins de coupures, mais le direct arrive un peu plus tard. Équilibré garde les valeurs du lecteur.",
        example: "Exemple : Stable si une chaîne coupe souvent."
    ))
    .frame(width: 520, height: 420)
    .padding()
    .background(EnglobedTheme.Design.background)
}
#endif
