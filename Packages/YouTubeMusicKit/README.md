# YouTubeMusicKit

Navigateur **YouTube Music en mode invité** pour EnglobeD : accueil, explorer,
recherche filtrée, pages de collection (album / playlist / artiste) et file
d'attente « radio ».

- Client InnerTube `WEB_REMIX` contre `https://music.youtube.com/youtubei/v1`
  (endpoints `browse`, `search`, `next`) — **sans compte Google, sans OAuth**.
- La version client est relue sur la coquille HTML du site
  (`fetchLiveClientVersion`) avec repli sur une version connue.
- Le visitor data délivré par `responseContext` est memorisé et renvoyé en
  en-tête `X-Goog-Visitor-Id`, comme `YouTubeResolver`.
- **Paroles** via [LrcLib](https://lrclib.net) (`LrcLibClient`) : LRC synchronisé
  ou texte simple ; 404 → `nil`.
- **Lecture** : un `MusicSong` porte un video ID YouTube ; la résolution du flux
  réutilise `YouTubeResolver` (YouTubeKit) côté app. Ce package ne fait ni player
  ni SwiftUI.
- HTTP injectable (`YouTubeHTTPPerforming`) ; tests hermétiques sans réseau.

Référence architecturale : le module Music de NuvioPlusIPTV (BitChord / Nuvio One,
GPL-3.0) — **aucun code importé**, implémentation Swiftclean-room comme YouTubeKit
l'a fait pour SmartTube. API InnerTube non officielle : les réponses peuvent
changer sans préavis ; le parseur est défensif (renderers inconnus ignorés).

## API

| Méthode | Endpoint | Retour |
| --- | --- | --- |
| `home()` | `browse FEmusic_home` | `[MusicShelf]` |
| `explore()` | `browse FEmusic_explore` | `[MusicShelf]` |
| `moodsAndGenres()` | `browse FEmusic_moods_and_genres` | `[MusicMoodGenre]` |
| `newReleases()` | `browse FEmusic_new_releases` | `[MusicShelf]` |
| `charts()` | `browse FEmusic_charts` | `[MusicShelf]` |
| `search(_:filter:)` | `search` (+ params de filtre) | `MusicSearchPage` |
| `watchQueue(videoID:)` | `next` (`RDAMVM<id>`, audio only) | `[MusicSong]` |
| `watchQueue(playlistID:params:)` | `next` (playlist / mix) | `[MusicSong]` |
| `collection(browseID:params:)` | `browse VL…` / `MPREb…`, continuations du rayon de titres | `MusicCollectionPage` |
| `collection(_:)` | `browse` pour une collection, `next` pour un mix / une radio | `MusicCollectionPage` |
| `LrcLibClient.lyrics(track:artist:album:durationSeconds:)` | `GET lrclib.net/api/get` | `MusicLyrics?` |

Les pages `twoColumnBrowseResultsRenderer` lisent les titres dans `secondaryContents`,
y compris `musicPlaylistShelfRenderer`. Les pages de continuation fusionnent dans le
rayon de lecture principal ; les continuations de rayons associés ne sont pas suivies.

## Données locales

Le package contient aussi les politiques pures du snapshot schéma 3 (abonnements, historique unifié, « À regarder plus tard », recherches et préférences de lecture YouTube), le repository acteur versionné et les transitions d'une file restaurée. Le schéma 3 ajoute la vitesse, les pistes stables et le DVR optionnel, avec les valeurs par défaut du comportement précédent. Le stockage fichier et la lecture des clés legacy sont injectés depuis `TV/Sources` ; ce package ne fait ni UI, ni player, ni export/import. Voir [`docs/youtube-local-data.md`](../../docs/youtube-local-data.md) pour les migrations v1/v2 → v3, l’atomicité et le report de l’import téléphone/QR. Les tests ajoutés n’ont pas été exécutés dans l’environnement Linux du lot 6 (`swift` absent).

## Tests

```bash
swift test --package-path Packages/YouTubeMusicKit
```

Les fixtures de `Tests/YouTubeMusicKitTests/Fixtures` sont des extraits assainis de
réponses publiques réelles : playlist, album, mix et playlist de 171 titres sur deux pages.
Leur provenance et les données retirées sont documentées dans le dossier.
