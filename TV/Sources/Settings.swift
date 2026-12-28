import IPTVKit
import SwiftUI
import TwitchKit

struct SettingsView: View {
    @Environment(Session.self) var session
    @Environment(StremioServicesHost.self) var services
    @Environment(Preferences.self) var prefs
    @Environment(HomeStore.self) var home
    // Non-`private` : lus/écrits depuis `SettingsView+*.swift` (autre fichier → `private` impossible).
    @State var presentation: SettingsPresentation?
    /// A newer release than this copy, which a sideloaded copy doesn't update to by itself.
    @State var newer: String?
    @State var tmdbConfigured = TMDBAuth.isConfigured
    @State var editingIPTVProviderId: String? = nil
    @State var iptvProviders: [IPTVProvider] = IPTVProviderStore.providers
    @State var twitchLinked = TwitchTokenManager.shared.isLinked
    @State var twitchName = TwitchTokenManager.shared.load()?.displayName
        ?? TwitchTokenManager.shared.load()?.login
    @State var confirmLibraryReset = false
    @State var libraryReimportBusy = false
    @State var libraryReimportStatus = ""
    @State var clearCachesStatus = ""
    @State var clearCachesBusy = false
    @State var librarySessionLogs: [String] = []
    @State var youtubeRecentsCount = 0
    @State var youtubeLocalData = YouTubeLocalDataCenter.shared
    @State var helpModel = SettingsHelpModel()

    @State private var page: SettingsPage
    @FocusState private var tab: SettingsPage?

    /// You in the navigation opens Account; Settings opens Playback.
    init(start: SettingsPage = .playback) {
        _page = State(initialValue: start)
    }
    @Namespace private var settingsScope

    var body: some View {
        VStack(alignment: .leading, spacing: EnglobedTheme.Design.space24) {
            RefontePageTitle(text: L("Settings"))
            HStack(alignment: .top, spacing: EnglobedTheme.Design.columnSpacing) {
                tabs
                    .frame(width: 400)
                List {
                    header(page)
                    pageContent(page)
                    if page.showsHelp {
                        SettingsHelpPanel(entry: helpModel.current)
                            .frame(minHeight: 240)
                    }
                }
                .listStyle(.grouped)
                .scrollContentBackground(.hidden)
                .scrollClipDisabled()
                .background(EnglobedTheme.Design.background)
                .contentMargins(.top, EnglobedTheme.Design.space8, for: .scrollContent)
                .id(page)
                .focusSection()
                .task(id: "\(page.rawValue)-\(prefs.youtubeMaxRecents)") {
                    guard page == .youtube else { return }
                    await youtubeLocalData.load()
                    refreshYouTubeRecentsCount()
                }
                .onReceive(NotificationCenter.default.publisher(for: YouTubeRecentsStore.didChange)) { _ in
                    guard page == .youtube else { return }
                    refreshYouTubeRecentsCount()
                }
            }
        }
        .padding(.top, EnglobedTheme.Design.pageVerticalMargin)
        .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)
        .padding(.bottom, EnglobedTheme.Design.pageVerticalMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(EnglobedTheme.Design.background)
        .focusScope(settingsScope)
        .onAppear {
            tab = page
            tmdbConfigured = TMDBAuth.isConfigured
        }
        .onChange(of: page) { _, _ in helpModel.clear() }
        .task(id: "bootstrap") {
            await youtubeLocalData.load()
            newer = await UpdateCheck.newer()
        }
        .fullScreenCover(item: $presentation) { presentation in
            presentationContent(for: presentation)
                .presentationBackground(.clear)
        }
        // Un seul `.alert` : un second sur la même vue est souvent ignoré sur tvOS
        // (le bouton « Vider le cache » ne montrait alors aucune confirmation).
        .alert(L("Effacer et réimporter ?"), isPresented: $confirmLibraryReset) {
            Button(L("Annuler"), role: .cancel) {}
            Button(L("Effacer et réimporter"), role: .destructive) {
                Task { await reimportStremioLibrary() }
            }
        } message: {
            Text(L("Vide la progression locale sur cette Apple TV, puis recharge la bibliothèque depuis votre compte Stremio."))
        }
    }

    var libraryLogText: String {
        if !librarySessionLogs.isEmpty {
            return librarySessionLogs.joined(separator: "\n")
        }
        return AppLog.recent
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { $0.contains(" Library:") }
            .joined(separator: "\n")
    }

    @ViewBuilder private func pageContent(_ page: SettingsPage) -> some View {
        switch page {
        case .playback: playbackSettings
        case .audio: audioSettings
        case .subtitles: subtitlesSettings
        case .interface: interfaceSettings
        case .theme: themeSettings
        case .account: accountSettings
        case .iptv: iptvSettings
        case .youtube: youtubeSettings
        case .youtubeMusic: youtubeMusicSettings
        case .data: dataSettings
        case .about: aboutSettings
        }
    }

    private var tabs: some View {
        List {
            tabGroup(L("Watching"), SettingsPage.allCases.filter(\.watching))
            tabGroup(L("App"), SettingsPage.allCases.filter { !$0.watching })
        }
        .listStyle(.grouped)
        .scrollContentBackground(.hidden)
        .scrollClipDisabled()
        .background(EnglobedTheme.Design.background)
        .focusSection()
    }

    private func tabGroup(_ title: String, _ pages: [SettingsPage]) -> some View {
        Section {
            ForEach(pages) { item in
                ListRow(
                    title: item.name,
                    systemImage: item.icon,
                    isSelected: item == page,
                    action: { page = item }
                )
                .focused($tab, equals: item)
                .prefersDefaultFocus(item == page, in: settingsScope)
                .accessibilityLabel(Text(item.name))
            }
        } header: {
            Text(title.uppercased(with: AppLanguage.locale))
                .font(EnglobedTheme.Design.font(.caption1, .semibold))
                .foregroundStyle(EnglobedTheme.Design.tertiaryText)
                .padding(.horizontal, EnglobedTheme.Design.space24)
                .padding(.vertical, EnglobedTheme.Design.space8)
        }
    }

    /// The page's icon, name and what it holds, above its cards.
    private func header(_ page: SettingsPage) -> some View {
        HStack(spacing: EnglobedTheme.Design.space16) {
            Image(systemName: page.icon)
                .font(EnglobedTheme.Design.icon(32, .regular))
                .foregroundStyle(EnglobedTheme.Design.primaryText)
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: EnglobedTheme.Design.space8) {
                Text(page.name)
                    .font(EnglobedTheme.Design.font(.title3, .bold))
                    .foregroundStyle(EnglobedTheme.Design.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Text(page.detail)
                    .font(EnglobedTheme.Design.font(.body))
                    .foregroundStyle(EnglobedTheme.Design.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, EnglobedTheme.Design.space24)
        .padding(.vertical, EnglobedTheme.Design.space24)
        .accessibilityElement(children: .combine)
    }

    func synced(_ title: String, key: String, fallback: String, options: [(String, String)]) -> some View {
        let current = prefs.text(key, fallback)
        return row(title, value: options.first { $0.1 == current }?.0 ?? current) {
            chooser = Chooser(title: title, options: options.map { ($0.0, $0.1) }, current: current) {
                prefs.set(key, $0, fallback: fallback)
            }
        }
    }

    func toggle(_ title: String, key: String, fallback: Bool, help: LocalizedHelp? = nil) -> some View {
        let on = prefs.flag(key, fallback)
        return row(title, value: on ? L("On") : L("Off"), help: help) {
            prefs.set(key, on ? "0" : "1", fallback: fallback ? "1" : "0")
        }
    }

    func listLabel(_ codes: [String], none: String) -> String {
        codes.isEmpty ? none : codes.map(languageName).joined(separator: ", ")
    }

    /// Puts the chosen language first, keeping the others the web app may have listed after it.
    func chooseLanguage(_ title: String, list: String, one: String, original: Bool) {
        let current = prefs.languages(list: list, one: one)
        var options: [(label: String, value: String)] = [(original ? L("The file's default") : L("Any"), "")]
        if original { options.append((L("Original language"), "OriginalLanguage")) }
        options += languageOptions.map { (languageName($0.0), $0.0) }
        chooser = Chooser(title: title, options: options, current: current.first ?? "") { code in
            if code.isEmpty {
                prefs.configure([list: [String](), one: NSNull()])
            } else {
                let next = [code] + current.filter { $0 != code }
                prefs.configure([list: next, one: code])
            }
        }
    }

    /// A boolean switch in the local configuration.
    func configToggle(_ title: String, key: String, on: Bool) -> some View {
        row(title, value: on ? L("On") : L("Off")) { prefs.configure([key: !on]) }
    }

    /// An order to pick from: the one chosen goes first, the rest keep theirs.
    func rank(_ title: String, _ items: [(label: String, value: String)], save: @escaping ([String]) -> Void) {
        chooser = Chooser(
            title: title,
            options: items.enumerated().map { ("\($0.offset + 1). \($0.element.label)", $0.element.value) },
            current: items.first?.value ?? ""
        ) { first in save([first] + items.map(\.value).filter { $0 != first }) }
    }
}
