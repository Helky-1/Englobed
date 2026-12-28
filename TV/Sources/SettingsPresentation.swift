import SwiftUI
import TwitchKit

enum SettingsPresentation: Identifiable {
    case chooser(Chooser)
    case pairingTMDB
    case pairingIPTV
    case pairingTwitch
    case libraryLogs
    case homeRowsReport
    case iptvJournal
    case youtubeDiagnostic
    case youtubeDataExport
    case youtubeDataImport
    case musicStatisticsClear

    var id: String {
        switch self {
        case .chooser(let chooser):
            return "chooser-\(chooser.id.uuidString)"
        case .pairingTMDB:
            return "pairingTMDB"
        case .pairingIPTV:
            return "pairingIPTV"
        case .pairingTwitch:
            return "pairingTwitch"
        case .libraryLogs:
            return "libraryLogs"
        case .homeRowsReport:
            return "homeRowsReport"
        case .iptvJournal:
            return "iptvJournal"
        case .youtubeDiagnostic:
            return "youtubeDiagnostic"
        case .youtubeDataExport:
            return "youtubeDataExport"
        case .youtubeDataImport:
            return "youtubeDataImport"
        case .musicStatisticsClear:
            return "musicStatisticsClear"
        }
    }
}

extension SettingsView {
    var chooser: Chooser? {
        get {
            guard case let .chooser(chooser)? = presentation else { return nil }
            return chooser
        }
        nonmutating set {
            if let newValue {
                presentation = .chooser(newValue)
            } else if case .chooser? = presentation {
                presentation = nil
            }
        }
    }

    @ViewBuilder func presentationContent(for presentation: SettingsPresentation) -> some View {
        switch presentation {
        case .chooser(let chooser):
            SettingsChooserPanel(chooser: chooser) { self.presentation = nil }
        case .pairingTMDB:
            SettingsPanel(done: { self.presentation = nil }, showsClose: true) {
                TMDBPairingPanel {
                    services.tmdb.clearCache()
                    tmdbConfigured = true
                    self.presentation = nil
                }
            }
        case .pairingIPTV:
            SettingsPanel(done: {
                editingIPTVProviderId = nil
                self.presentation = nil
            }, showsClose: true) {
                IPTVPairingPanel(editingProviderId: editingIPTVProviderId) {
                    iptvProviders = IPTVProviderStore.providers
                    IPTVStore.shared.providersChanged()
                    editingIPTVProviderId = nil
                    self.presentation = nil
                }
            }
        case .pairingTwitch:
            ZStack {
                SettingsScrim()
                TwitchLinkView(
                    onLinked: {
                        twitchLinked = true
                        twitchName = TwitchTokenManager.shared.load()?.displayName
                            ?? TwitchTokenManager.shared.load()?.login
                        self.presentation = nil
                    },
                    onCancel: { self.presentation = nil }
                )
                .padding(.horizontal, EnglobedTheme.Design.pageHorizontalMargin)
                .padding(.vertical, EnglobedTheme.Design.pageVerticalMargin)
            }
            .onExitCommand { self.presentation = nil }
        case .libraryLogs:
            LibraryReimportLogPanel(text: libraryLogText) { self.presentation = nil }
        case .homeRowsReport:
            HomeRowsReportPanel(text: home.catalogRowsReportText) { self.presentation = nil }
        case .iptvJournal:
            IPTVJournalPanel { self.presentation = nil }
        case .youtubeDiagnostic:
            YouTubeDiagnosticPanel { self.presentation = nil }
        case .youtubeDataExport:
            YouTubeLocalDataTransferPanel(mode: .export) { self.presentation = nil }
        case .youtubeDataImport:
            YouTubeLocalDataTransferPanel(mode: .import) { self.presentation = nil }
        case .musicStatisticsClear:
            MusicStatisticsClearPanel { self.presentation = nil }
        }
    }
}
