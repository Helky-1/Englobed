import SwiftUI

extension SettingsView {
    @ViewBuilder var youtubeMusicSettings: some View {
        section(L("Lecture"), note: L("Kept on this Apple TV.")) {
            row(L("Lecture auto de la file"), value: prefs.youtubeMusicAutoplayNext ? L("On") : L("Off")) {
                prefs.youtubeMusicAutoplayNext.toggle()
            }
            note(L("Enchaîne automatiquement sur le titre suivant de la file d'attente en fin de morceau."))
            row(L("Audio en arrière-plan"), value: prefs.youtubeMusicBackgroundAudio ? L("On") : L("Off")) {
                prefs.youtubeMusicBackgroundAudio.toggle()
            }
            note(L("Continue la lecture audio quand l'app passe en arrière-plan ou que l'écran s'éteint."))
        }
        section(L("Paroles"), note: nil) {
            row(L("Paroles synchronisées"), value: prefs.youtubeMusicLyrics ? L("On") : L("Off")) {
                prefs.youtubeMusicLyrics.toggle()
            }
            note(L("Affiche les paroles LrcLib dans un panneau latéral du player avec surlignage de la ligne courante."))
        }
        section(L("Historique"), note: L("Données stockées localement sur cette Apple TV.")) {
            row(L("Taille de l'historique"), value: L("%ld titres", prefs.youtubeMusicMaxHistory)) {
                chooser = Chooser(
                    title: L("Historique max"),
                    options: [25, 50, 75, 100].map { (L("%ld titres", $0), String($0)) },
                    current: String(prefs.youtubeMusicMaxHistory)
                ) { prefs.youtubeMusicMaxHistory = Int($0) ?? 50 }
            }
            note(L("Nombre maximum de titres conservés dans l'historique de la file de lecture."))
            row(L("Effacer les favoris"), value: "") {
                MusicFavoritesStore.shared.removeAll()
            }
            note(L("Supprime tous les titres ajoutés aux favoris YouTube Music."))
        }
    }
}
