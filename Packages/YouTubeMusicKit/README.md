# YouTubeMusicKit

Navigateur **YouTube Music en mode invité** pour EnglobeD : accueil, Explorer, recherche filtrée, collections (album / playlist / artiste / mix), favoris, playlists locales, statistiques et mixes dérivés, file d’attente, radio explicite rechargée et paroles LrcLib.

- Client InnerTube `WEB_REMIX` contre `https://music.youtube.com/youtubei/v1` (endpoints `browse`, `search`, `next`) — **sans compte Google, sans OAuth**.
- La version client est relue sur la coquille HTML du site (`fetchLiveClientVersion`) avec repli sur une version connue.
- Le `visitorData` délivré par `responseContext` est mémorisé et renvoyé dans l’en-tête `X-Goog-Visitor-Id`, comme `YouTubeResolver`.
- **Paroles** via [LrcLib](https://lrclib.net) : `/api/get` pour le LRC synchronisé ou le texte simple, `/api/search` pour la recherche manuelle bornée à 20 candidats ; 404 → `nil` sur `/get`.
- **Cache LrcLib** : acteur mémoire de 50 entrées, TTL 6 h par défaut et 24 h maximum, pour les recherches exactes `/get`. Offset de session borné à ±120 s via `MusicLyricsOffsetPolicy`.
- **Lecture** : un `MusicSong` porte un video ID YouTube ; la résolution du flux réutilise `YouTubeResolver` (YouTubeKit) côté app. Ce package ne fait ni player ni SwiftUI.
- `YouTubeMusicHomePolicy` compose la reprise locale, les titres rapides dédupliqués et les carrousels de collections, avec limites et rayons vides masqués.
- Sur la branche LOT 11, `YouTubeLocalStatisticsPolicy` calcule à la demande Top titles / Top artists et mixes History / Favorites / artiste depuis l’historique Music et les favoris. Le score est une hypothèse **récence + boost favoris**, sans play count persisté ; les résultats sont bornés et ne sont pas écrits dans le snapshot.
- HTTP injectable (`YouTubeHTTPPerforming`) ; tests hermétiques sans réseau.

Référence architecturale : le module Music de NuvioPlusIPTV (BitChord / Nuvio One, GPL-3.0) — **aucun code importé**, implémentation Swift clean-room. API InnerTube non officielle : les réponses peuvent changer sans préavis ; le parseur est défensif et ignore les renderers inconnus.

Guide fonctionnel : [docs/youtube-music.md](../../docs/youtube-music.md). État par capacité : [roadmap](../../docs/youtube-roadmap-status.md).

## API principale

| Méthode | Endpoint | Retour |
| --- | --- | --- |
| `home()` | `browse FEmusic_home` | `[MusicShelf]` |
| `explore()` | `browse FEmusic_explore` | `[MusicShelf]` |
| `moodsAndGenres()` | `browse FEmusic_moods_and_genres` | `[MusicMoodGenre]` |
| `newReleases()` | `browse FEmusic_new_releases` | `[MusicShelf]` |
| `charts()` | `browse FEmusic_charts` | `[MusicShelf]` |
| `search(_:filter:)` | `search` (+ params de filtre) | `MusicSearchPage` |
| `watchQueuePage(videoID:)` / `watchQueuePage(continuation:)` | `next` (`RDAMVM<id>` puis token, audio only) | page de `MusicSong`, continuation et tokens vus |
| `watchQueue(playlistID:params:)` | `next` (playlist / mix) | file / page de `MusicSong` |
| `collection(browseID:params:)` | `browse VL…` / `MPREb…`, continuations du rayon de titres | `MusicCollectionPage` |
| `collection(_:)` | `browse` pour une collection, `next` pour un mix / une radio | `MusicCollectionPage` |
| `LrcLibClient.lyrics(...)` | `GET lrclib.net/api/get` | `MusicLyrics?` |
| `LrcLibClient.search(...)` | `GET lrclib.net/api/search` | `[LrcLibSearchResult]` |

Les pages `twoColumnBrowseResultsRenderer` lisent les titres dans `secondaryContents`, y compris `musicPlaylistShelfRenderer`. Les pages de continuation fusionnent dans le rayon de lecture principal ; les continuations de rayons associés ne sont pas suivies. `MusicCollectionPage` expose aussi les champs réels `straplineTextOne` (auteur et browse ID) et `secondSubtitle` (nombre de titres / durée) lorsqu’ils sont présents. `totalDurationSeconds` ne calcule un repli que si le rayon de lecture est non vide et si chaque occurrence a une durée ; les doublons sont comptés séparément.

## Identité des occurrences

- `videoID` identifie la vidéo YouTube ; **`queueEntryID` identifie une occurrence** dans une file ou une playlist.
- `MusicSong` inclut `queueEntryID` dans son égalité et son hashage. Les doublons de `videoID` restent donc distincts dans les politiques, les tests et les listes de l’app.
- `YouTubeMusicQueuePolicy` conserve `originalQueueIDs` par occurrence pour restaurer l’ordre après shuffle.
- `YouTubeMusicQueueEditor` et `YouTubeMusicPlaylistPolicy` ciblent les mutations par `queueEntryID`, pas par index ou seul `videoID`. Les ajouts Play next / Add to queue régénèrent l’identifiant de la nouvelle occurrence, conservent les occurrences existantes et réconcilient `originalQueueIDs` sans dédupliquer les `videoID`.
- Les stores `TV/Sources` attendent la complétion des écritures asynchrones avant de retourner le résultat d’une mutation de playlist.

## Radio et prefetch

- `YouTubeMusicRadioPolicy` borne chaque appel à **2 continuations / 100 titres** par défaut, avec plafonds absolus de **5 pages / 250 titres**. Une radio explicite recharge à **5 titres restants**, dédoublonne par `videoID` et token pendant toute la session et plafonne la file à **100 titres**.
- `YouTubeMusicPrefetchPolicy` conditionne le prefetch à un réglage opt-in, une lecture Music, un titre jouable et une occurrence différente du courant.
- `MusicNextItemPrefetcher` côté app conserve au maximum une tâche et un `PlayRequest`, avec annulation par génération et occurrence.
- La radio explicite avance même si l’autoplay global est off ; repeat et shuffle restent respectés. L’état de continuation reste runtime et n’est pas persisté. Ces politiques ne livrent ni gapless, ni crossfade, ni le prefetch coalescé général de la proposition 10C.

## Données locales — schéma 9

Le package contient les modèles et politiques pures du snapshot **schéma 9**, le repository acteur versionné et les migrations v1→v9 :

- réglages allowlistés, récents et 50 positions de reprise ;
- favoris, file Music et ordre original par occurrence ;
- 50 playlists locales de 500 titres maximum ;
- 500 abonnements, 500 entrées d’historique unifié, 500 titres Watch Later et 50 recherches ;
- préférences de vitesse, pistes stables et DVR YouTube ;
- prefetch Music `youtubeMusicPrefetchNext`, **false par défaut** en migration 6→7 ;
- filtres de contenu réversibles : 500 vidéos et 500 chaînes masquées, option Shorts et métadonnée `isShort` optionnelle, ajoutés en migration 7→8 ;
- albums, playlists et artistes enregistrés, 50 par type, ajoutés en migration 8→9 avec `browseID`, `params` et métadonnées validées.

Sur la branche LOT 11, `clearMusicStatisticsSources()` retire seulement les entrées d’historique Music et les favoris utilisés par les statistiques, sans ajouter de champ ni changer le schéma. Le repository sérialise cette mutation et réécrit la copie de secours ; l’historique YouTube, les files et les playlists sont conservés.

Le stockage fichier et la lecture des clés legacy sont injectés depuis `TV/Sources` ; ce package ne fait ni UI, ni player, ni serveur réseau. `YouTubeLocalDataTransfer` encode/décode le snapshot schéma 9 complet pour le transfert QR de la branche LOT 9, avec une limite de **1 Mio**, les clés de premier niveau exactes et le refus de toute normalisation silencieuse. `YouTubeLocalDataRepository.replace(with:)` exige ce snapshot déjà validé et conserve le rollback atomique. Le repository distingue un stockage purgeable, dont le snapshot peut être recréé après purge tvOS, d’un stockage non purgeable où un marqueur sans fichier reste une erreur.

Une enveloppe de secours **v2**, indépendante du schéma 9, copie les collections enregistrées, abonnements, playlists locales, favoris et Watch Later dans UserDefaults, avec migration et repli de lecture de la v1 conservée. Son JSON est borné à **200 Kio** ; au-delà, l’éviction suit la priorité collections enregistrées > abonnements > playlists locales > favoris > Watch Later et les playlists locales sont retirées entières. Les IDs, titres, dates, `params`, l’origine et les `queueEntryID` sont conservés, sans pochette dans la copie compactée : les filtres de contenu ne sont pas restaurés après purge. Le snapshot reste prioritaire et une suppression écrite dans la copie ne ressuscite pas depuis les clés legacy. Voir [docs/youtube-local-data.md](../../docs/youtube-local-data.md) pour l’inventaire, les migrations, l’atomicité, les limites et la confidentialité.

## Tests

```bash
swift test --package-path Packages/YouTubeMusicKit
```

Les fixtures de `Tests/YouTubeMusicKitTests/Fixtures` sont des extraits assainis de réponses publiques réelles : playlist, album, mix et playlist de 171 titres sur deux pages. Leur provenance et les données retirées sont documentées dans [le dossier de fixtures](Tests/YouTubeMusicKitTests/Fixtures/README.md).

Les tests couvrent notamment les collections, radios, prefetch, files, playlists, occurrences dupliquées, migrations jusqu’à v9, filtres de contenu et leurs limites, repository, copie de secours après purge et rollback, cache LrcLib et composition de l’accueil Music. Leur présence ne prouve pas leur exécution sur la révision courante : les sept tests ajoutés au LOT 5, les quatre tests ajoutés au LOT 6, les neuf tests ajoutés au LOT 7, les quatre tests ajoutés au LOT 8, les quatre tests de transfert du LOT 9 et les cinq tests de statistiques du LOT 11 n’ont pas été exécutés, Swift étant absent. Le LOT 6 étend aussi les deux tests de fixtures réelles album / playlist avec les nouveaux champs d’en-tête, sans changer le schéma 8. Commandes, résultats datés et gate Apple TV sont dans [docs/validation.md](../../docs/validation.md).
