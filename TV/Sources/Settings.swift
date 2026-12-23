import IPTVKit
import SwiftUI
import TwitchKit

struct SettingsView: View {
    @Environment(Session.self) var session
    @Environment(StremioServicesHost.self) var services
    @Environment(Preferences.self) var prefs
    @Environment(HomeStore.self) var home
    // Non-`private` : lus/écrits depuis `SettingsView+*.swift` (autre fichier → `private` impossible).
    @State var chooser: Chooser?
    /// A newer release than this copy, which a sideloaded copy doesn't update to by itself.
    @State var newer: String?
    @State var pairingTMDB = false
    @State var tmdbConfigured = TMDBAuth.isConfigured
    @State var pairingIPTV = false
    @State var editingIPTVProviderId: String? = nil
    @State var pairingTwitch = false
    @State var iptvProviders: [IPTVProvider] = IPTVProviderStore.providers
    @State var twitchLinked = TwitchTokenManager.shared.isLinked
    @State var twitchName = TwitchTokenManager.shared.load()?.displayName
        ?? TwitchTokenManager.shared.load()?.login
    @State var confirmLibraryReset = false
    @State var libraryReimportBusy = false
    @State var libraryReimportStatus = ""
    @State var clearCachesStatus = ""
    @State var clearCachesBusy = false
    @State var showLibraryLogs = false
    @State var librarySessionLogs: [String] = []
    @State var showHomeRowsReport = false
    @State var showIPTVJournal = false
    @State var showYouTubeDiagnostic = false
    @State var youtubeRecentsCount = 0
    @State var helpModel = SettingsHelpModel()

    @State private var page: SettingsPage
    @FocusState private var tab: SettingsPage?

    /// You in the navigation opens Account; Settings opens Playback.
    init(start: SettingsPage = .playback) {
        _page = State(initialValue: start)
    }
    @Namespace private var settingsScope

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.px(24)) {
            PageTitle(text: L("Settings"))
            HStack(alignment: .top, spacing: Theme.px(32)) {
                tabs
                    .frame(width: Theme.px(260))
                // The page chosen at the side: its heading, then its cards, as the web app's settings.
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.px(28)) {
                        header(page)
                        pageContent(page)
                    }
                    .padding(.trailing, page.showsHelp ? Theme.px(16) : pageMargin)
                    .padding(.bottom, Theme.px(64))
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentMargins(.top, Theme.px(8), for: .scrollContent)
                .id(page)
                .focusSection()
                if page.showsHelp {
                    SettingsHelpPanel(entry: helpModel.current)
                        .frame(width: 520)
                        .padding(.trailing, pageMargin)
                        .transition(.opacity)
                }
            }
            .padding(.leading, pageInset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusScope(settingsScope)
        .ignoresSafeArea()
        .onAppear {
            tab = page
            tmdbConfigured = TMDBAuth.isConfigured
        }
        .onChange(of: page) { _, _ in helpModel.clear() }
        .task {
            await YouTubeLocalDataCenter.shared.load()
            newer = await UpdateCheck.newer()
        }
        .fullScreenCover(isPresented: $pairingTMDB) {
            ZStack {
                Color.black.opacity(0.7).ignoresSafeArea()
                TMDBPairingPanel {
                    services.tmdb.clearCache()
                    tmdbConfigured = true
                    pairingTMDB = false
                }
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous)
                        .fill(Color(white: 17 / 255))
                )
            }
            .onExitCommand { pairingTMDB = false }
            .presentationBackground(.clear)
        }
        .fullScreenCover(isPresented: $pairingIPTV) {
            ZStack {
                Color.black.opacity(0.7).ignoresSafeArea()
                IPTVPairingPanel(editingProviderId: editingIPTVProviderId) {
                    iptvProviders = IPTVProviderStore.providers
                    IPTVStore.shared.providersChanged()
                    editingIPTVProviderId = nil
                    pairingIPTV = false
                }
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous)
                        .fill(Color(white: 17 / 255))
                )
            }
            .onExitCommand {
                editingIPTVProviderId = nil
                pairingIPTV = false
            }
            .presentationBackground(.clear)
        }
        .fullScreenCover(isPresented: $pairingTwitch) {
            ZStack {
                Color.black.opacity(0.7).ignoresSafeArea()
                TwitchLinkView(
                    onLinked: {
                        twitchLinked = true
                        twitchName = TwitchTokenManager.shared.load()?.displayName
                            ?? TwitchTokenManager.shared.load()?.login
                        pairingTwitch = false
                    },
                    onCancel: { pairingTwitch = false }
                )
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous)
                        .fill(Color(white: 17 / 255))
                )
            }
            .onExitCommand { pairingTwitch = false }
            .presentationBackground(.clear)
        }
        .fullScreenCover(item: $chooser) { chooser in
            ChooserPanel(chooser: chooser) { self.chooser = nil }
                .presentationBackground(.clear)
        }
        .fullScreenCover(isPresented: $showLibraryLogs) {
            LibraryReimportLogPanel(text: libraryLogText) { showLibraryLogs = false }
                .presentationBackground(.clear)
        }
        .fullScreenCover(isPresented: $showHomeRowsReport) {
            HomeRowsReportPanel(text: home.catalogRowsReportText) { showHomeRowsReport = false }
                .presentationBackground(.clear)
        }
        .fullScreenCover(isPresented: $showIPTVJournal) {
            IPTVJournalPanel { showIPTVJournal = false }
                .presentationBackground(.clear)
        }
        .fullScreenCover(isPresented: $showYouTubeDiagnostic) {
            YouTubeDiagnosticPanel { showYouTubeDiagnostic = false }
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

    private var libraryLogText: String {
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

    // MARK: Tabs and cards, as the web app's settings (app/settings)

    /// The pages down the side, in the web app's two cards, Watching and App. Moving onto one opens it.
    private var tabs: some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            tabGroup(L("Watching"), SettingsPage.allCases.filter(\.watching))
            tabGroup(L("App"), SettingsPage.allCases.filter { !$0.watching })
        }
        .focusSection()
        .onChange(of: tab) { _, focused in if let focused { page = focused } }
    }

    private func tabGroup(_ title: String, _ pages: [SettingsPage]) -> some View {
        VStack(alignment: .leading, spacing: Theme.px(2)) {
            Text(title.uppercased(with: AppLanguage.locale))
                .font(Theme.font(Theme.xs, .semibold))
                .tracking(Theme.px(1))
                .foregroundStyle(Theme.gray400)
                .padding(.horizontal, Theme.px(12))
                .padding(.vertical, Theme.px(4))
            ForEach(pages) { item in
                Button { page = item } label: {
                    HStack(spacing: Theme.px(12)) {
                        Image(systemName: item.icon)
                            .font(Theme.symbol(18))
                            .frame(width: Theme.px(24))
                            .accessibilityHidden(true)
                        Text(item.name).font(Theme.font(Theme.base, .medium)).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, Theme.px(12))
                    .frame(height: Theme.px(48))
                }
                .buttonStyle(SettingsTabStyle(selected: item == page))
                .focused($tab, equals: item)
                .prefersDefaultFocus(item == page, in: settingsScope)
                .accessibilityLabel(Text(item.name))
            }
        }
        .padding(Theme.px(8))
        .background(SettingsCardShape())
    }

    /// The page's icon, name and what it holds, above its cards.
    private func header(_ page: SettingsPage) -> some View {
        HStack(spacing: Theme.px(12)) {
            Image(systemName: page.icon)
                .font(Theme.symbol(24))
                .foregroundStyle(Theme.ring)
                .frame(width: Theme.px(28), height: Theme.px(28))
                .padding(Theme.px(10))
                .background {
                    RoundedRectangle(cornerRadius: Theme.px(10))
                        .fill(LinearGradient(colors: [Theme.brand500.opacity(0.1), Color.purple.opacity(0.1)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay {
                            RoundedRectangle(cornerRadius: Theme.px(10))
                                .stroke(Theme.brand500.opacity(0.15), lineWidth: Theme.px(1))
                        }
                }
            VStack(alignment: .leading, spacing: Theme.px(2)) {
                Text(page.name).font(Theme.font(Theme.xl, .semibold))
                Text(page.detail).font(Theme.font(Theme.base)).foregroundStyle(Theme.gray400)
            }
        }
    }

    /// A card: its title and note above, its rows inside with a line between each, a note kept
    /// with the row before it.
    func section<Content: View>(_ title: String?, note: String?, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Theme.px(12)) {
            if title != nil || note != nil {
                VStack(alignment: .leading, spacing: Theme.px(2)) {
                    if let title { Text(title).font(Theme.font(Theme.base, .semibold)) }
                    if let note { Text(note).font(Theme.font(Theme.sm)).foregroundStyle(Theme.gray400) }
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                Group(subviews: content()) { subviews in
                    // Index hors `enumerated()` — id = identité Subview.
                    ForEach(Array(subviews.indices), id: \.self) { index in
                        let subview = subviews[index]
                        SettingsSectionRow(
                            showSeparator: index > 0 && !subview.containerValues.settingsNote,
                            subview: subview
                        )
                    }
                }
            }
            .padding(Theme.px(4))
            .background(SettingsCardShape())
        }
        .focusSection()
    }

    func row(_ title: String, value: String, help: LocalizedHelp? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Theme.px(16)) {
                Text(title).font(Theme.font(Theme.base, .medium))
                Spacer(minLength: Theme.px(16))
                Text(value).font(Theme.font(Theme.base)).foregroundStyle(Theme.gray400)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Image(systemName: "chevron.right")
                    .font(Theme.symbol(12, weight: .semibold))
                    .foregroundStyle(Theme.gray400)
            }
            .padding(.horizontal, Theme.px(12))
            .frame(minHeight: Theme.px(52))
        }
        .buttonStyle(RowStyle(radius: Theme.px(10), onFocus: help.map { item in
            { focused in
                helpModel.report(focused: focused, help: item, value: value)
            }
        }))
    }

    func fact(_ label: String, _ value: String) -> some View {
        HStack(spacing: Theme.px(16)) {
            Text(label).font(Theme.font(Theme.base, .semibold))
            Spacer(minLength: Theme.px(16))
            Text(value).font(Theme.font(Theme.base)).foregroundStyle(Theme.gray300).lineLimit(1)
        }
        .padding(.horizontal, Theme.px(12))
        .frame(minHeight: Theme.px(52))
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

    /// Help under the row before it, in the same card, with no line between.
    func note(_ text: String) -> some View {
        Text(text)
            .font(Theme.font(Theme.sm))
            .foregroundStyle(Theme.gray400)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.px(12))
            .padding(.bottom, Theme.px(12))
            .containerValue(\.settingsNote, true)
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

/// Une rangée Settings : séparateur optionnel + subview — racine unique pour le `ForEach` (unary).
private struct SettingsSectionRow: View {
    let showSeparator: Bool
    let subview: Subview

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showSeparator {
                Rectangle()
                    .fill(Color(white: 55 / 255).opacity(0.4))
                    .frame(height: Theme.px(2))
            }
            subview
        }
    }
}

