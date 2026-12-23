# YouTube Music — mode invité

Navigateur **YouTube Music** dans EnglobeD, sans compte Google : accueil, explorer,
recherche filtrée, pages de collection (album / playlist / artiste / mix), bibliothèque
locale avec favoris et playlists créables, file d'attente avec « up next » et radio auto,
paroles via LrcLib.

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
MusicPlaybackSession ──► MusicNowPlayingView / MusicMiniPlayerView
        │  unique PlayerModel + SharedEngine / AetherEngine
        ▼
File « up next » via LiveStartupPlan.loadExtras
```

- `Packages/YouTubeMusicKit` ne contient ni SwiftUI, ni player, ni OAuth. Son HTTP
  est injectable (`YouTubeHTTPPerforming` de YouTubeKit) et ses tests n'utilisent
  pas le réseau.
- Les albums et playlists lisent `twoColumnBrowseResultsRenderer.secondaryContents`,
  `musicShelfRenderer` et `musicPlaylistShelfRenderer`. Les continuations du rayon de
  titres sont suivies et fusionnées dans la file de lecture ; celles des rayons associés
  sont ignorées. Les mixes et radios ouvrent leur file par `next`, pas par `browse`.
- Un titre musical garde un id `youtube:video:` : **la résolution du flux, le retry
  et le player sont ceux du link player YouTube**, sans duplication. Le type
  `MusicTrack` le distingue pour la file d'attente et l'UI.
- `PlayRequest.isMusicPlayback` active dans `LiveStartupPlan` le seul `loadExtras`
  (file « up next ») — sans IntroDB, sous-titres addons ni écriture bibliothèque
  Stremio. `MusicPlaybackSession` enchaîne les titres Music par le même
  résolveur InnerTube ; `PlayerScreen` reste utilisé pour les autres sources.

## Points d'entrée

| Entrée | Comportement |
| --- | --- |
| Onglet Music (rail) | Accueil (carrousels invité), Explorer (humeurs & genres, nouveautés, charts), Recherche, Bibliothèque locale (favoris et playlists) |
| Carte collection | Page collection : en-tête, Tout lire / Aléatoire, liste des titres, rayons associés |
| Ligne de titre | Lecture ; file = titres suivants du rayon ; bouton « … » : radio, paroles, album |
| Radio | `next` avec `RDAMVM<videoId>` (audio only) ; le premier titre joue, la file suit |
| Paroles | LrcLib (`track_name` / `artist_name` / `album_name` / `duration`) ; 404 → « pas de paroles » |

## Invariants player

- Une lecture musicale n'écrit **jamais** dans la bibliothèque Stremio
  (`loadEpisodeIDs` désactivé) et ne déclenche ni IntroDB ni sous-titres addons.
- La file d'attente musicale alimente le « up next » du player : avance manuelle
  (carte ou Now Playing) ou automatique si « Lecture automatique de la file » est
  activé dans les réglages YouTube Music. Cette préférence est off par défaut et
  indépendante de Stremio et de YouTube.
- Les radios et mixes suivent au maximum **2 continuations et 100 titres** par appel
  par défaut, avec des plafonds absolus de 5 pages et 250 titres. Les `videoID` sont
  dédoublonnés entre les pages et un token déjà vu stoppe la boucle. Cela ne constitue
  ni une radio infinie ni une lecture gapless.
- Le prefetch du titre suivant est **opt-in et off par défaut**. Il conserve au maximum
  une requête en vol et un `PlayRequest` en mémoire, avec annulation par génération et
  par occurrence. Les URLs signées ne sont ni persistées ni journalisées. Gapless et
  crossfade restent exclus tant qu’un spike AetherEngine/Apple TV ne les a pas validés.
- **Link player YouTube** : le « up next » propose la première recommandation de la
  vidéo courante (endpoint `next` de www.youtube.com, client WEB — `YouTubeUpNextClient`
  dans YouTubeKit, renderers `lockupViewModel` / `compactVideoRenderer` /
  `playlistPanelVideoRenderer`). La recommandation se joue par le même résolveur et
  enchaîne ses propres recommandations. Les bandes-annonces n'ont pas d'up next.
- Les titres Music partagent la chaîne de trois clients et les secours du résolveur.
  Leur qualité vidéo maximale et leur vitesse ont des réglages indépendants de YouTube ;
  Auto reste le défaut. La lecture est `audioOnly` : l’effet réel du cap vidéo sur les
  renditions HLS/progressive et le son doit être mesuré sur Apple TV, sans prétendre
  à un réglage de bitrate audio qui n’existe pas.
- Les URLs YouTube restent temporaires : le retry du player résout à nouveau la
  vidéo (chemin YouTube existant, inchangé).
- Le mode invité Stremio (`GuestMainView`) ne monte **pas** la page Music.

## Mini-lecteur et « En lecture » — lot 7 statique

`EnglobeDTVApp` possède l’unique `MusicPlaybackSession`, qui retient le `PlayerModel`
et réutilise `SharedEngine`. Le mini-lecteur est posé dans le shell et les destinations
`NavigationStack` ; « En lecture » réutilise le même modèle sans reload. Les previews
`CardPreview` et toute nouvelle lecture non Music sont exclus pendant une session active.

**Périmètre lot 4 :** le mini-lecteur reste dans le Shell et est aussi posé dans les
couvertures du `PlayFlow` (choix de version, player et collection YouTube). Ouvrir Now
Playing depuis une couverture ferme d’abord celle-ci et annule toute lecture de version
en attente, pour éviter deux présentations concurrentes. Les feuilles système autres que
ce flux ne sont pas toutes couvertes ; le focus et la superposition restent à valider sur
Apple TV. Une nouvelle lecture non Music arrête la session. Les politiques historiques et
la recette différée sont documentées dans [`youtube-lot7-now-playing.md`](youtube-lot7-now-playing.md).
Radio infinie et gapless restent reportés. **Le code n’est ni compilé ni validé sur Apple TV
dans l’environnement de développement.**

## Lecture en arrière-plan

- Les titres YouTube Music utilisent `LoadOptions.audioOnly` d’AetherEngine, y compris au premier plan : les clips vidéo ne sont pas affichés.
- Quand « Audio en arrière-plan » est activé, le backend audio conserve la lecture quand l’app passe en arrière-plan ; `UIBackgroundModes: audio` était déjà déclaré dans `project.yml`.
- Now Playing publie le titre, les artistes, l’album et la pochette, avec play/pause et les commandes de file next/previous.
- L’historique de file est borné par « Taille de l’historique » (50 titres par défaut), y compris après diminution de la limite. Les commandes previous/next conservent les titres à venir et la préférence de récents YouTube.
- « Audio en arrière-plan » active la continuation et Now Playing. Off désactive le drapeau de lecture d’arrière-plan d’AetherEngine et met la lecture en pause lors du passage en arrière-plan ; le comportement écran verrouillé et les interruptions restent à valider sur Apple TV.
- Le moteur étant partagé, une lecture non musicale ou l’arrêt d’un titre Music réinitialise le ownership Now Playing et les métadonnées audio.

## Paroles synchronisées

- Au démarrage d'un titre musical, `PlayerModel.loadLyrics()` interroge LrcLib
  (titre / artistes / album / durée de l'item) uniquement si « Paroles synchronisées »
  est activé. Off ne lance aucune recherche, masque l'action des menus Music et affiche
  une explication localisée ; sans paroles, rien ne change. Le player et la feuille
  partagent un cache mémoire de 50 entrées avec TTL de 6 h.
- Un bouton **« Lyrics »** apparaît dans les contrôles du player quand des paroles
  existent : panneau latéral (`PlayerPanel.lyrics`, `LyricsPanelView`) avec la
  **ligne courante surlignée** et **défilement automatique** suivant la position
  (lecture de `PlayerClock`, ~4 Hz — seule la vue paroles se redessine). Le nouvel
  écran « En lecture » réutilise le même composant et affiche un état vide localisé
  si aucune parole n’existe.
- Les paroles non synchronisées (texte simple LrcLib) s'affichent sans surlignage.
  Now Playing et la feuille proposent un offset local borné à ±120 s, recalculé depuis
  les paroles originales.
- La feuille de paroles de la page Music (menu « … » d'un titre) permet une recherche
  manuelle titre/artiste et le choix parmi les candidats LrcLib. Le mapping audio↔clip,
  les providers supplémentaires et la recette device sont détaillés dans
  [`youtube-lot6-lyrics.md`](youtube-lot6-lyrics.md) ; aucun mapping n’est activé sans spike.

## Données locales et file persistée

Le schéma 7 conserve les favoris, les playlists locales, les réglages Music allowlistés et la file technique courante/historique, l’historique de lecture unifié YouTube / Music, « À regarder plus tard » et les préférences YouTube dans [`youtube-local-data.md`](youtube-local-data.md). Une playlist contient jusqu’à 500 occurrences et la bibliothèque jusqu’à 50 playlists ; aucune synchronisation cloud n’est ajoutée. Les préférences avancées de pistes YouTube ne s’appliquent pas à Music. Les lectures Music explicites enregistrent leur origine, leurs dates et leur progression valide sans doublon par `videoID`. La file est enregistrée lors d'actions de lecture explicites ; sa restauration ne lance aucune lecture ni résolution réseau. Le gestionnaire du lot 7 permet réordonnancement, retrait, vidage et rejeu explicites ; le mini-lecteur Shell + destinations Music et « En lecture » sont synchronisés avec la file par `YouTubeLocalDataCenter.didChange`, sans persister de session technique ; les playlists utilisent le champ allowlisté `musicPlaylists`. Leurs limites et recettes sont dans [`youtube-lot7.md`](youtube-lot7.md) et [`youtube-lot7-now-playing.md`](youtube-lot7-now-playing.md). Radio infinie et gapless restent reportés. **L’import téléphone/QR est reporté par décision produit**, sans serveur ni synchronisation.

## Validation

Les tests du package sont hermétiques. Les collections utilisent des extraits assainis
de réponses publiques réelles : playlist éditoriale, album, mix et playlist de 171 titres
sur deux pages. Leur provenance est documentée dans `Packages/YouTubeMusicKit/Tests`.

À valider sur macOS / Apple TV :

1. `swift test --package-path Packages/YouTubeMusicKit` et
   `swift test --package-path Packages/YouTubeKit`.
2. `xcodegen generate` puis build de l'app avec le graphe YouTubeMusicKit ↔ YouTubeKit.
3. Ouverture réelle d'une playlist, d'un album et d'un mix ; « Tout lire » et « Aléatoire ».
4. Playlist de plus de 100 titres jusqu'au dernier, sans doublon de focus ni page ignorée.
5. Création d’une playlist locale, ajout d’un doublon, retrait de la bonne occurrence,
   lecture de toute la playlist et conservation après deux redémarrages.
6. Accueil / Explorer / Recherche réels contre l'API.
7. Lecture audio HLS / progressive via AetherEngine, en-têtes HTTP conservés.
8. Enchaînement « up next » de la file et radio RDAMVM de bout en bout.
9. Paroles LrcLib (LRC synchronisé et texte simple).
10. Lecture audio avec écran éteint / app en arrière-plan, pochette et commandes Now Playing,
    interruptions audio, next/previous et enchaînement de toute la file sur Apple TV.
11. Continuations radio réelles, arrêt sur token répété, prefetch off/on, annulation au
    changement de file et mesure du nombre de requêtes et de la mémoire sur Apple TV.

## Limites connues

- Pas de compte Google : pas de favoris cloud, likés, historique cloud ni abonnements distants ; les favoris, playlists, l’historique local unifié et « À regarder plus tard » restent disponibles sur l’Apple TV.
- Téléchargements exclus par décision produit ; pas de WebDAV / Navidrome, Party mode ou Last.fm.
  Le sleep timer local est disponible dans Now Playing ; égaliseur, normalisation et
  skip-silence restent subordonnés à leur validation moteur.
- Paroles : une seule langue à la fois (celle retournée par LrcLib) et pas de
  traduction automatique. La recherche manuelle et l’offset sont locaux ; les providers
  supplémentaires et le mapping audio↔clip restent hors périmètre validé.
- Lecture audio-only, y compris au premier plan : les clips vidéo ne sont pas affichés.
- API InnerTube non officielle : profils client et réponses à revalider sur device.
- Ordre des recommandations : l'extraction suit des chemins JSON explicites (les
  dictionnaires Swift n'itèrent pas dans l'ordre du document) ; une forme de réponse
  inconnue retombe sur un parcours profond à l'ordre « au mieux ».
