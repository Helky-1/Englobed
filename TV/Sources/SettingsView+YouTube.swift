import SwiftUI
import YouTubeKit

extension SettingsView {
    @ViewBuilder var youtubeSettings: some View {
        section(L("Lecture"), note: L("Kept on this Apple TV.")) {
            row(L("Up next automatique"), value: prefs.autoplayYouTubeNext ? L("On") : L("Off")) {
                prefs.configure(["EnableYouTubeAutoPlay": !prefs.autoplayYouTubeNext])
            }
            note(L("Enchaîne automatiquement sur la première recommandation YouTube en fin de vidéo."))
            row(L("Qualité préférée"), value: youtubeQualityLabel) {
                chooser = Chooser(
                    title: L("Qualité préférée"),
                    options: [
                        (L("Auto"), "0"),
                        (L("1080p"), "137"),
                        (L("720p"), "136"),
                        (L("480p"), "135"),
                        (L("360p"), "134"),
                        (L("240p"), "133"),
                        (L("144p"), "160"),
                    ],
                    current: prefs.youtubePreferredQuality.map(String.init) ?? "0"
                ) { picked in
                    prefs.youtubePreferredQuality = Int(picked).flatMap { $0 > 0 ? $0 : nil }
                }
            }
            note(L("Qualité vidéo utilisée par défaut pour les lectures YouTube. Auto laisse le résolveur choisir."))
            row(L("Sous-titres live"), value: prefs.youtubeLiveCaptions ? L("On") : L("Off")) {
                prefs.youtubeLiveCaptions.toggle()
            }
            note(L("Active automatiquement les sous-titres sur les directs YouTube quand ils sont disponibles."))
        }
        section(L("Historique"), note: L("Données stockées localement sur cette Apple TV.")) {
            row(L("Vidéos récentes"), value: L("%ld / %ld", YouTubeRecentsStore.loadIDs().count, prefs.youtubeMaxRecents)) {
                chooser = Chooser(
                    title: L("Vidéos récentes max"),
                    options: [5, 8, 10, 15, 20].map { (L("%ld vidéos", $0), String($0)) },
                    current: String(prefs.youtubeMaxRecents)
                ) { prefs.youtubeMaxRecents = Int($0) ?? 8 }
            }
            note(L("Nombre maximum de vidéos conservées dans les récents YouTube."))
            row(L("Effacer les récents"), value: "") {
                YouTubeRecentsStore.clearAll()
            }
            row(L("Effacer la progression"), value: "") {
                YouTubeProgressStore.clearAll()
            }
            note(L("Supprime la position de reprise enregistrée pour chaque vidéo YouTube."))
        }
        section(L("Diagnostic"), note: L("Local diagnostic, without media URLs or credentials.")) {
            row(L("YouTube diagnostic"), value: "") {
                showYouTubeDiagnostic = true
            }
            note(L("Shows the configuration, client attempts, requested and selected qualities, and redacted errors."))
        }
    }

    private var youtubeQualityLabel: String {
        guard let itag = prefs.youtubePreferredQuality else { return L("Auto") }
        switch itag {
        case 137: return L("1080p")
        case 136: return L("720p")
        case 135: return L("480p")
        case 134: return L("360p")
        case 133: return L("240p")
        case 160: return L("144p")
        default: return L("Auto")
        }
    }
}
