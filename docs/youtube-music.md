# YouTube Music — mode invité

Navigateur **YouTube Music** dans EnglobeD, sans compte Google : accueil, explorer,
recherche filtrée, pages de collection (album / playlist / artiste / mix), file
d'attente avec « up next » et radio auto, paroles via LrcLib.

Référence architecturale : le module Music de
[NuvioPlusIPTV](https://github.com/homelessbrian/NuvioPlusIPTV) (BitChord / Nuvio One,
GPL-3.0) — **aucun code importé** ; implémentation Swift clean-room, comme YouTubeKit
l'a fait pour SmartTube. L'API InnerTube est **non officielle** : les réponses
peuvent changer sans préavis.

## Architecture

```text
MusicView / MusicCollectionView
        │  MusicStore (@Observable, MainActor)
        ▼
YouTubeMusicKit                     LrcLibClient
client InnerTube WEB_REMIX          GET lrclib.net/api/get
music.youtube.com/youtubei/v1       (paroles LRC / texte)
(browse, search, next)
        │  MusicSong (video ID YouTube)
        ▼
MusicItemBridge ──► MediaItem `youtube:video:<id>`, type `MusicTrack`
        │  playMusic (environnement) ──► VersionChoice(queue:) ──► PlayFlow
        ▼
YouTubeItemBridge ──► YouTubeResolver (YouTubeKit) ──► PlayRequest
        │  isMusicPlayback = true
        ▼
PlayerScreen / AetherEngine  (+ file « up next » via LiveStartupPlan.loadExtras)
```

- `Packages/YouTubeMusicKit` ne contient ni SwiftUI, ni player, ni OAuth. Son HTTP
  est injectable (`YouTubeHTTPPerforming` de YouTubeKit) et ses tests n'utilisent
  pas le réseau (21 tests mockés).
- Un titre musical garde un id `youtube:video:` : **la résolution du flux, le retry
  et le player sont ceux du link player YouTube**, sans duplication. Le type
  `MusicTrack` le distingue pour la file d'attente et l'UI.
- `PlayRequest.isMusicPlayback` active dans `LiveStartupPlan` le seul `loadExtras`
  (file « up next ») — sans IntroDB, sous-titres addons ni écriture bibliothèque
  Stremio. `PlayerScreen.playOnYouTube` enchaîne le titre suivant par le même
  résolveur InnerTube.

## Points d'entrée

| Entrée | Comportement |
| --- | --- |
| Onglet Music (rail) | Accueil (carrousels invité), Explorer (humeurs & genres, nouveautés, charts), Recherche |
| Carte collection | Page collection : en-tête, Tout lire / Aléatoire, liste des titres, rayons associés |
| Ligne de titre | Lecture ; file = titres suivants du rayon ; bouton « … » : radio, paroles, album |
| Radio | `next` avec `RDAMVM<videoId>` (audio only) ; le premier titre joue, la file suit |
| Paroles | LrcLib (`track_name` / `artist_name` / `album_name` / `duration`) ; 404 → « pas de paroles » |

## Invariants player

- Une lecture musicale n'écrit **jamais** dans la bibliothèque Stremio
  (`loadEpisodeIDs` désactivé) et ne déclenche ni IntroDB ni sous-titres addons.
- La file d'attente musicale alimente le « up next » du player : avance manuelle
  (carte) ou automatique si « Lecture automatique de l'épisode suivant » est activé
  dans les réglages (préférence existante, off par défaut).
- **Link player YouTube** : le « up next » propose la première recommandation de la
  vidéo courante (endpoint `next` de www.youtube.com, client WEB — `YouTubeUpNextClient`
  dans YouTubeKit, renderers `lockupViewModel` / `compactVideoRenderer` /
  `playlistPanelVideoRenderer`). La recommandation se joue par le même résolveur et
  enchaîne ses propres recommandations. Les bandes-annonces n'ont pas d'up next.
- Les URLs YouTube restent temporaires : le retry du player résout à nouveau la
  vidéo (chemin YouTube existant, inchangé).
- Le mode invité Stremio (`GuestMainView`) ne monte **pas** la page Music.

## Lecture en arrière-plan

- Les titres YouTube Music utilisent `LoadOptions.audioOnly` d’AetherEngine, y compris au premier plan : les clips vidéo ne sont pas affichés.
- Le backend audio conserve la lecture quand l’app passe en arrière-plan ; `UIBackgroundModes: audio` était déjà déclaré dans `project.yml`.
- Now Playing publie le titre, les artistes, l’album et la pochette, avec play/pause et les commandes de file next/previous.
- L’historique de file est borné à 50 titres. Les commandes système reprises par l’app conservent les titres à venir et la préférence de récents YouTube.
- Le moteur étant partagé, une lecture non musicale ou l’arrêt d’un titre Music réinitialise le ownership Now Playing et les métadonnées audio.

## Paroles synchronisées

- Au démarrage d'un titre musical, `PlayerModel.loadLyrics()` interroge LrcLib
  (titre / artistes / album / durée de l'item) ; sans paroles, rien ne change.
- Un bouton **« Lyrics »** apparaît dans les contrôles du player quand des paroles
  existent : panneau latéral (`PlayerPanel.lyrics`, `LyricsPanelView`) avec la
  **ligne courante surlignée** et **défilement automatique** suivant la position
  (lecture de `PlayerClock`, ~4 Hz — seule la vue paroles se redessine).
- Les paroles non synchronisées (texte simple LrcLib) s'affichent sans surlignage.
- La feuille de paroles de la page Music (menu « … » d'un titre) reste disponible
  pour consulter les paroles hors lecture.

## Validation et spike restant

Sur le poste Windows de développement :

- `swift test --package-path Packages/YouTubeMusicKit` : **21 tests mockés passent**
  (parseur sur fixtures modélisées d'après une vraie réponse `FEmusic_home`, client
  InnerTube, LrcLib).
- `swift test --package-path Packages/YouTubeKit` : **16 tests passent**, dont 9 nouveaux
  pour `YouTubeUpNextClient` (fixtures modélisées d'après une vraie réponse `next` de
  www.youtube.com — renderers `lockupViewModel`).
- `LiveStartupPlan` (EnglobeDCore) : 9 tests passent en package isolé (up-next link
  player, file musicale, trailer sans extras, comportement Stremio inchangé).
- Les fichiers app modifiés/créés passent `swiftc -parse` (validation syntaxique).
- Xcode, XcodeGen, le SDK tvOS et une Apple TV ne sont pas disponibles ici :
  **aucun build app ni test device n'a été exécuté**.

À valider sur macOS / Apple TV :

1. `xcodegen generate` puis build de l'app avec le graphe YouTubeMusicKit ↔ YouTubeKit.
2. Accueil / Explorer / Recherche réels contre l'API (les fixtures de tests sont
   modélisées sur une vraie réponse home ; les formes `search` / `next` / pages
   collection suivent les structures documentées et le parseur de référence).
3. Lecture audio HLS / progressive via AetherEngine, en-têtes HTTP conservés.
4. Enchaînement « up next » de la file et radio RDAMVM de bout en bout.
5. Paroles LrcLib (LRC synchronisé et texte simple).
6. Traductions FR des nouvelles chaînes (`L()` retombe sur l'anglais en l'état :
   `TV/Localization` n'a pas été modifié, conformément aux contraintes du repo).
7. Lecture audio avec écran éteint / app en arrière-plan, pochette et commandes Now Playing,
   interruptions audio, next/previous et enchaînement de toute la file sur Apple TV.

## Limites connues

- Pas de compte Google : pas de bibliothèque perso, likés, historique ni abonnements.
- Pas de télécharges, WebDAV / Navidrome, Party mode, Last.fm, égaliseur ni sleep
  timer (présents dans NuvioPlusIPTV, hors scope ici).
- Paroles : une seule langue à la fois (celle retournée par LrcLib) ; pas de
  traduction ni de recherche manuelle de paroles.
- Lecture audio-only, y compris au premier plan : les clips vidéo ne sont pas affichés.
- API InnerTube non officielle : profils client et réponses à revalider sur device.
- Ordre des recommandations : l'extraction suit des chemins JSON explicites (les
  dictionnaires Swift n'itèrent pas dans l'ordre du document) ; une forme de réponse
  inconnue retombe sur un parcours profond à l'ordre « au mieux ».
