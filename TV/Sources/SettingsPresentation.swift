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
            ChooserPanel(chooser: chooser) { self.presentation = nil }
        case .pairingTMDB:
            ZStack {
                Color.black.opacity(0.7).ignoresSafeArea()
                TMDBPairingPanel {
                    services.tmdb.clearCache()
                    tmdbConfigured = true
                    self.presentation = nil
                }
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous)
                        .fill(Color(white: 17 / 255))
                )
            }
            .onExitCommand { self.presentation = nil }
        case .pairingIPTV:
            ZStack {
                Color.black.opacity(0.7).ignoresSafeArea()
                IPTVPairingPanel(editingProviderId: editingIPTVProviderId) {
                    iptvProviders = IPTVProviderStore.providers
                    IPTVStore.shared.providersChanged()
                    editingIPTVProviderId = nil
                    self.presentation = nil
                }
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous)
                        .fill(Color(white: 17 / 255))
                )
            }
            .onExitCommand {
                editingIPTVProviderId = nil
                self.presentation = nil
            }
        case .pairingTwitch:
            ZStack {
                Color.black.opacity(0.7).ignoresSafeArea()
                TwitchLinkView(
                    onLinked: {
                        twitchLinked = true
                        twitchName = TwitchTokenManager.shared.load()?.displayName
                            ?? TwitchTokenManager.shared.load()?.login
                        self.presentation = nil
                    },
                    onCancel: { self.presentation = nil }
                )
                .background(
                    RoundedRectangle(cornerRadius: Theme.px(16), style: .continuous)
                        .fill(Color(white: 17 / 255))
                )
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
