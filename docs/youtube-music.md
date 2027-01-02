# YouTube Music — mode invité

Navigateur **YouTube Music** dans EnglobeD, sans compte Google : accueil, Explorer, recherche filtrée, collections (album / playlist / artiste / mix), bibliothèque locale avec favoris, playlists, collections enregistrées, statistiques et mixes dérivés, file d’attente, radio explicite rechargée, mini-lecteur, « En lecture » et paroles via LrcLib.

Référence architecturale : le module Music de [NuvioPlusIPTV](https://github.com/homelessbrian/NuvioPlusIPTV) (BitChord / Nuvio One, GPL-3.0) — **aucun code importé** ; implémentation Swift clean-room. L’API InnerTube est **non officielle** : les réponses peuvent changer sans préavis.

L’état courant par capacité est dans [la roadmap](youtube-roadmap-status.md). Les preuves de compilation, CI et recette device sont dans [validation.md](validation.md).

## Architecture

```text
MusicView / MusicCollectionView / MusicLibraryView
        │  MusicStore (@Observable, MainActor)
        ▼
YouTubeMusicKit                     LrcLibClient
client InnerTube WEB_REMIX          GET lrclib.net/api/get et /api/search
music.youtube.com/youtubei/v1       paroles LRC / texte et candidats
(browse, search, next)
        │  MusicSong (video ID YouTube + queueEntryID)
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

- `Packages/YouTubeMusicKit` ne contient ni SwiftUI, ni player, ni OAuth. Son HTTP est injectable (`YouTubeHTTPPerforming` de YouTubeKit) et ses tests n’utilisent pas le réseau.
- `YouTubeMusicHomePolicy` filtre la reprise Music avec progression valide, déduplique les titres rapides par `videoID` et ne conserve que les rayons de collections non vides. Les limites sont 8 titres en reprise et 24 titres rapides ; la grille horizontale compte 4 lignes.
- Sur la branche LOT 11, `YouTubeLocalStatisticsPolicy` dérive les Top titles / Top artists et les mixes History / Favorites / artiste depuis l’historique Music et les favoris, sans appel réseau ni persistance supplémentaire. `MusicStatisticsView` les présente dans la Bibliothèque et réutilise `onPlaySong` pour lancer le mix choisi.
- Les albums et playlists lisent `twoColumnBrowseResultsRenderer.secondaryContents`, `musicShelfRenderer` et `musicPlaylistShelfRenderer`. Les continuations du rayon de titres sont suivies et fusionnées dans la file de lecture ; celles des rayons associés sont ignorées. Les mixes et radios ouvrent leur file par `next`, pas par `browse`.
- Un titre musical garde un id `youtube:video:` : la résolution du flux, le retry et le player sont ceux du link player YouTube, sans duplication. Le type `MusicTrack` le distingue pour la file d’attente et l’UI.
- `PlayRequest.isMusicPlayback` active dans `LiveStartupPlan` le seul `loadExtras` de file « up next » — sans IntroDB, sous-titres addons ni écriture bibliothèque Stremio.

## Points d’entrée et contrôles

| Entrée | Comportement |
| --- | --- |
| Onglet Music | Accueil, Explorer (humeurs & genres, nouveautés, charts), Recherche et Bibliothèque locale |
| Accueil | Reprise locale bornée à 8 titres, jusqu’à 24 titres rapides dédupliqués sur une grille horizontale de 4 lignes, puis carrousels de collections ; rayons vides masqués |
| Carte collection | Page collection : type, auteur lorsqu’il est fourni, nombre de titres et durée totale, pochette avec repli `music.note`, Tout lire / Aléatoire, pistes numérotées et rayons associés |
| Ligne de titre | Lecture depuis le titre N avec les occurrences suivantes, doublons compris ; appui long : Play next, Add to queue, View artist lorsque son browse ID est connu, radio, paroles, album et actions de bibliothèque, avec action VoiceOver équivalente |
| Bibliothèque | Sur la branche LOT 11 : Top titles / Top artists et mixes History / Favorites / artiste dérivés localement, puis favoris, jusqu’à 50 playlists locales et jusqu’à 50 albums / playlists / artistes enregistrés de chaque type ; ajout / retrait local |
| File d’attente | `current`, `upNext` et `history` ; réordonner, retirer, vider, effacer l’historique et rejouer explicitement |
| Mini-lecteur | Lecture/pause, ouverture de « En lecture », précédent/suivant lorsqu’une cible réelle existe et accès à la file avec restauration du focus |
| « En lecture » | Métadonnées, progression, paroles, transport groupé et options dans un menu ; vitesse et Sleep Timer via Options uniquement. L’ancien ensemble de vues « Legacy Now Playing » a été supprimé intentionnellement en R11 (`2f973254`) |
| Radio | `next` avec `RDAMVM<videoId>` puis tokens en audio only ; rechargement à 5 titres restants, déduplication de session et file de 100 titres |

**Distinction Legacy :** la suppression R11 concerne l’ancien ensemble de vues Now Playing et sa préférence, pas les branches Music défensives encore présentes dans `PlayerScreen`/`PlayerView`. `MusicNowPlayingStateView` et les composants Media orphelins forment une troisième catégorie, conservée séparément ; l’absence de consommateur de production démontré ne prouve pas leur inutilité définitive.

## Identité des occurrences et mutations

- `videoID` identifie la vidéo YouTube ; **`queueEntryID` identifie une occurrence** dans une file ou une playlist.
- `MusicSong` inclut `queueEntryID` dans son égalité et son hashage. Les listes SwiftUI et les actions de file / playlist utilisent cette identité d’occurrence plutôt que le seul `videoID`, `listItemID` ou index.
- Deux occurrences du même titre peuvent donc être affichées, déplacées ou supprimées indépendamment. Une suppression ciblée ne doit pas retirer l’autre occurrence.
- `musicQueue.originalQueueIDs` conserve l’ordre d’origine par `queueEntryID` pour restaurer l’ordre après shuffle.
- Les stores de playlists attendent la complétion de l’écriture asynchrone avant de retourner leur résultat. L’UI ne doit pas annoncer un succès à partir d’un état antérieur à la fin de l’écriture.
- Play next insère la nouvelle occurrence au début de `upNext` ; Add to queue l’ajoute à la fin. Les deux régénèrent son `queueEntryID`, attendent l’écriture du schéma courant et n’annoncent le succès qu’après celle-ci. Une lecture active conserve son identité d’occurrence ; sans lecture active, la file est seulement persistée.
- La restauration d’une file ne lance aucune lecture et ne résout aucune URL. Les actions de lecture et de rejeu restent explicites.

## Invariants player

- Une lecture musicale n’écrit **jamais** dans la bibliothèque Stremio et ne déclenche ni IntroDB ni sous-titres addons.
- L’avance automatique de la file est désactivée par défaut et indépendante de Stremio et de YouTube. Une radio explicitement lancée avance même si ce réglage est off ; repeat et shuffle restent respectés. Les commandes manuelles restent disponibles lorsqu’une cible existe.
- Chaque appel radio ou mix suit au maximum **2 continuations et 100 titres** par défaut, avec des plafonds absolus de **5 pages et 250 titres**. Pour une radio explicite, la session recharge à **5 titres restants**, conserve les `videoID` et tokens vus pendant toute la session et plafonne la file à **100 titres**. Une réponse tardive est rejetée si la génération, la radio ou le token a changé.
- Le prefetch du titre suivant est **opt-in et off par défaut**. Il conserve au maximum une requête en vol et un `PlayRequest` en mémoire, avec annulation par génération et par occurrence. Les URLs signées ne sont ni persistées ni journalisées.
- Le prefetch Music ne constitue pas le prefetch coalescé général de la proposition 10C et ne livre ni gapless ni crossfade.
- Le « up next » YouTube non Music utilise la première recommandation de l’endpoint `next` de www.youtube.com. Les bandes-annonces n’ont pas d’up next.
- Les titres Music partagent la chaîne de quatre clients et les secours du résolveur. Leur qualité vidéo maximale et leur vitesse ont des réglages indépendants de YouTube ; Auto reste le défaut.
- La lecture est `audioOnly` : l’effet réel du cap vidéo sur les renditions HLS/progressive et le son doit être mesuré sur Apple TV, sans le présenter comme un réglage de bitrate audio.
- Les URLs YouTube restent temporaires : le retry du player résout à nouveau la vidéo.
- Le mode invité Stremio (`GuestMainView`) ne monte pas la page Music.

## Mini-lecteur et « En lecture » — périmètre réel

`EnglobeDTVApp` possède l’unique `MusicPlaybackSession`, qui retient le `PlayerModel` et réutilise `SharedEngine`. Une nouvelle lecture non Music arrête la session Music avant d’utiliser le moteur partagé.

Le mini-lecteur est intégré :

- dans le **shell principal**, via `safeAreaInset` ;
- dans les couvertures `PlayFlow` qui appliquent `musicMiniPlayerOverlay(openQueue:)` : choix de version, player et collection YouTube.

Dans les deux cas, `YouTubeMusicPlaybackSessionPolicy.shouldShowMiniPlayer` conditionne sa visibilité. La file s’ouvre depuis l’en-tête Music, le mini-lecteur ou « En lecture » ; les covers `PlayFlow` et leurs reprises en attente sont fermées avant l’ouverture, et l’origine est conservée pour restaurer le focus au bouton ou à la carte au retour. « En lecture » réutilise le même modèle sans reload et masque le mini-lecteur pendant sa présentation. Les previews inline `CardPreview` sont annulées et désactivées tant qu’une session Music est active ; elles ne reprennent pas automatiquement à la fin.

**Limite :** toutes les autres feuilles et `fullScreenCover` ne sont pas équipées du modifier. Sur ces présentations sans nouvelle lecture, l’audio peut continuer sans mini-lecteur visible. Il ne faut donc pas documenter une visibilité universelle. Le focus, les transitions et la conservation audio restent à recetter sur Apple TV.

### LOT 10 intégré et LOT 11 en cours — 27 décembre 2026

Le LOT 10 est **fusionné sur `main` par la PR #69** au commit `c2d2045` : les huit catégories SponsorBlock modélisées ont des modes Off / Manual / Automatic. US-10.2 DeArrow reste **BLOQUÉE R4** sans fixture réelle anonymisée. Les tests et la recette device du LOT 10 restent requis.

La branche `vibe/lot-11-local-statistics-eeba1b` ajoute US-11.1 : Top titles / Top artists et mixes History / Favorites / artiste dans la Bibliothèque, calculés à la demande depuis l’historique Music et les favoris. Le score est une hypothèse de **récence + boost favoris**, pas un play count ; la politique limite les Top à 10 et les mixes à 25 titres avec trois mixes artiste ; la vue affiche au maximum 6 titres et 3 artistes. Aucun champ n’est ajouté au snapshot schéma 9. Cinq tests sont ajoutés mais **non exécutés** ; la parité réussit avec **368 clés / 15 catalogues**.

**US-7.2 reste BLOQUÉE (R4)** : aucune réponse InnerTube réelle anonymisée de page artiste contenant titres phares, albums, singles et artistes similaires n’est fournie. Aucun parseur ni fixture inventée n’a été ajouté.

## Lecture en arrière-plan

- Les titres YouTube Music utilisent `LoadOptions.audioOnly` d’AetherEngine, y compris au premier plan : les clips vidéo ne sont pas affichés.
- Quand « Audio en arrière-plan » est activé, le backend audio conserve la lecture quand l’app passe en arrière-plan ; `UIBackgroundModes: audio` est déclaré dans `project.yml`.
- Now Playing publie le titre, les artistes, l’album et la pochette. AetherEngine 7.85.0 enregistre play/pause/toggle et next/previous ; le repli SwiftUI Play/Pause est désactivé quand `ownsAudioNowPlaying` est vrai pour éviter une double commande.
- L’historique de file est borné par « Taille de l’historique » — 50 titres par défaut, 1 000 maximum — y compris après diminution de la limite.
- Si le réglage est off, la lecture est mise en pause lors du passage en arrière-plan. Le comportement écran verrouillé, les appels et les interruptions restent à valider sur Apple TV.
- Le moteur étant partagé, une lecture non musicale ou l’arrêt d’un titre Music réinitialise la propriété Now Playing et les métadonnées audio.

## Paroles synchronisées

- Au démarrage d’un titre musical, `PlayerModel.loadLyrics()` interroge LrcLib `/api/get` uniquement si « Paroles synchronisées » est activé. Off ne lance aucune recherche automatique.
- Le player et la feuille partagent un cache acteur en mémoire de **50 entrées**, TTL **6 h** (maximum 24 h), pour les recherches exactes `/get`. Les réponses sont bornées à **1 Mio** et les 404 ne sont pas mis en cache.
- Un bouton **« Lyrics »** apparaît dans les contrôles quand des paroles existent : ligne courante surlignée et défilement suivant `PlayerClock`. « En lecture » réutilise le même composant et affiche un indicateur pendant `PlayerModel.loadLyrics()`, puis un état vide localisé si nécessaire. Les menus radio/paroles des navigateurs affichent aussi leur chargement.
- Les paroles non synchronisées s’affichent sans surlignage. Now Playing et la feuille proposent un offset local borné à **±120 s**, recalculé depuis les paroles originales ; il n’est pas persisté.
- La feuille Music permet une recherche manuelle `/api/search` avec titre, artiste optionnel et au maximum **20 candidats**, puis une sélection explicite. Une génération de requête empêche une ancienne réponse d’écraser une action plus récente.
- LrcLib reste le seul provider réseau. Aucun mapping audio↔clip, provider supplémentaire, gapless ou crossfade n’est activé sans spike AetherEngine/Apple TV. Le contexte historique est conservé dans [l’archive paroles](youtube-lot6-lyrics.md).

## Données locales — schéma 9

Le snapshot conserve les favoris, 50 playlists locales de 500 occurrences maximum, jusqu’à 50 enregistrements par type (albums, playlists et artistes), les 13 réglages allowlistés, la file technique courante/historique, l’historique de lecture unifié YouTube / Music, « À regarder plus tard », les abonnements, les recherches, les préférences YouTube et les filtres de contenu YouTube. La taille totale est bornée à **2 Mio**.

Une copie de secours UserDefaults **v2**, avec repli et migration depuis **v1**, conserve une version compacte des collections enregistrées, abonnements, playlists, favoris et Watch Later après une purge du cache. Elle est bornée à **200 Kio**, avec priorité **collections enregistrées > abonnements > playlists locales > favoris > Watch Later**. Les pochettes des collections et les métadonnées secondaires ne sont pas copiées ; les filtres de contenu et les autres sections ne sont pas garantis par cette copie. La clé v1 est conservée pour le retour arrière.

Les lectures Music explicites enregistrent leur origine, leurs dates et leur progression valide sans doublon d’historique par `videoID`. Sur la branche LOT 11, ces entrées Music et les favoris alimentent les statistiques à la demande ; aucune statistique n’est écrite dans le snapshot. **Clear statistics data** confirme puis supprime ces deux sources Music seulement, en conservant l’historique YouTube, les files et les playlists ; la mutation réécrit la copie de secours comme toute autre écriture. La file est enregistrée lors d’actions explicites ; sa restauration ne lance aucune lecture ni résolution réseau. Les URLs de flux, tokens, en-têtes, `PlayerModel`, `PlayRequest`, `MediaSource` et sessions techniques ne sont pas persistés. La continuation radio et les IDs vus restent runtime ; seule la file de 100 titres est sauvegardée et redevient finie après relance.

Inventaire et migrations : [youtube-local-data.md](youtube-local-data.md). Sur la branche LOT 9, l’export/import QR local utilise le snapshot complet schéma 9, une limite de 1 Mio et une confirmation avant remplacement, sans tunnel ni synchronisation cloud.

## Validation

Les tests du package sont hermétiques. Les collections utilisent des extraits assainis de réponses publiques réelles ; leur provenance est documentée dans [les fixtures](../Packages/YouTubeMusicKit/Tests/YouTubeMusicKitTests/Fixtures/README.md).

La recette sur macOS / Apple TV doit couvrir :

1. Les suites YouTubeMusicKit et YouTubeKit, la génération Xcode et le build IPA sur le SHA exact.
2. L’ouverture réelle d’une playlist, d’un album et d’un mix ; type, auteur disponible, nombre de titres, durée totale, pochette de repli et numéros de piste ; « Tout lire », « Aléatoire » et lecture depuis le titre N avec la file attendue, doublons compris.
3. Une playlist de plus de 100 titres jusqu’au dernier, sans doublon de focus ni page ignorée.
4. La création d’une playlist, l’ajout de deux occurrences du même titre, le retrait de la bonne occurrence et la conservation après deux redémarrages.
5. Le résultat des mutations asynchrones après la fin réelle de l’écriture, y compris en cas d’échec.
6. Accueil / Explorer / Recherche réels contre l’API et lecture audio HLS / progressive via AetherEngine ; reprise locale, titres rapides sur quatre lignes, carrousels et absence de rayon factice.
7. File, radio RDAMVM rechargée à 5 titres restants, plus de 50 titres sans coupure, déduplication, plafond de 100, retry après erreur et absence de gapless simulé ; prefetch off/on et indicateur pendant le chargement.
8. Paroles LrcLib LRC et texte, recherche manuelle, cache, offset, indicateurs de chargement, focus et défilement des paroles sur Apple TV, et absence de fuite des requêtes dans les logs.
9. Clic sur un titre, appui long sur la même ligne sans lecture parasite, Play next / Add to queue / View artist, confirmation seulement après l’écriture, action VoiceOver équivalente et retour du focus après fermeture du menu.
10. En-tête Music unique et mode legacy, transport « En lecture » et menu Options avec focus restauré, vitesse et Sleep Timer via Options uniquement sans raccourci direct, file depuis l’en-tête / mini-lecteur / « En lecture », arrière-plan, écran éteint, Now Playing, interruptions et next/previous ; smoke tests de navigation, deep links, Picture-in-Picture, Stremio, IPTV, Twitch et AetherEngine après les changements PlayFlow / PlayRequest.
11. Focus Siri Remote, VoiceOver, Reduce Motion, Reduce Transparency, Mode Allégé, préchargement borné et 15 catalogues.
12. **LOT 7** : enregistrer puis retirer un album, une playlist et un artiste ; vérifier les trois rails et leurs états vides, l’ouverture d’une collection, la limite de 50 par type, la conservation après redémarrage et après purge du snapshot, sans résurrection d’un retrait. La page artiste enrichie US-7.2 n’est pas recette tant que sa fixture réelle R4 manque.
13. **LOT 8** : un appui sur Play/Pause, Next ou Previous ne doit agir qu’une fois, à l’écran comme en arrière-plan ; ouvrir Options, modifier chaque réglage, fermer avec Menu et vérifier le focus. Laisser une radio explicite dépasser 50 titres avec autoplay global off, puis simuler une erreur de continuation et utiliser Retry sans boucle.
14. **LOT 9** : exporter par QR, importer le même JSON dans une seconde session et comparer toutes les sections ; vérifier Cancel, Menu, focus, expiration, second usage refusé, fichier invalide/trop grand sans perte et rollback après échec d’écriture. Recetter aussi les anciens pairings TMDB/IPTV.
15. **LOT 11** : après des lectures Music et des favoris, vérifier les Top titles / Top artists, les mixes et la file lancée ; tester l’état vide, le focus au retour, Menu et VoiceOver. Annuler ne change rien ; confirmer Clear statistics data efface seulement l’historique Music et les favoris, sans ressuscitation après redémarrage/purge, et conserve YouTube, les files et les playlists.

Commandes et statut daté : [validation.md](validation.md).

## Limites connues

- Pas de compte Google : pas de favoris cloud, likés, historique cloud ni abonnements distants.
- Téléchargements exclus ; pas de WebDAV / Navidrome, Party mode ou Last.fm.
- Paroles : une seule langue à la fois, pas de traduction automatique ; providers supplémentaires et mapping audio↔clip hors périmètre validé.
- Lecture audio-only, y compris au premier plan.
- API InnerTube non officielle : profils client et réponses à revalider sur device.
- Ordre des recommandations : extraction par chemins JSON explicites ; une forme inconnue retombe sur un parcours profond à l’ordre « au mieux ».
- Radio explicite rechargée avec file de 100 titres et IDs vus conservés pendant la session ; pas de gapless / crossfade, égaliseur, normalisation ou skip-silence validé.
