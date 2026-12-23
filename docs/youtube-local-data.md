# Données locales YouTube / YouTube Music — socle du lot 4

## Périmètre livré et blocage tvOS

Cette branche livre **uniquement le socle de persistance locale** : snapshot unifié, repository acteur, migration des données existantes, réglages allowlistés et persistance technique de la file Music. Elle ne livre ni export, ni import, ni interface de transfert, ni gestion de file du lot 7.

La vérification des API Apple a bloqué le volet fichier avant toute UI :

- [`fileImporter`](https://developer.apple.com/documentation/swiftui/view/fileimporter(ispresented:allowedcontenttypes:oncompletion:)) et [`fileExporter`](https://developer.apple.com/documentation/swiftui/view/fileexporter(ispresented:document:contenttype:defaultfilename:oncompletion:)-32vwk) sont disponibles sur iOS/iPadOS/macOS/visionOS, pas tvOS ;
- [`UIDocumentPickerViewController`](https://developer.apple.com/documentation/uikit/uidocumentpickerviewcontroller), [`UIDocumentInteractionController`](https://developer.apple.com/documentation/uikit/uidocumentinteractioncontroller), [`UIActivityViewController`](https://developer.apple.com/documentation/uikit/uiactivityviewcontroller) et [`ShareLink`](https://developer.apple.com/documentation/swiftui/sharelink) ne listent pas tvOS dans leurs plateformes ;
- les [règles Apple de gestion de fichiers](https://developer.apple.com/design/human-interface-guidelines/file-management) indiquent que tvOS ne fournit pas d'interface de navigation dans les documents.

Il n'existe donc pas de parcours système tvOS 18 fiable pour récupérer un JSON puis choisir un fichier à importer. Suivant la décision produit prise dans la conversation, cette PR est une livraison partielle « Fondations seules ». Aucun bouton factice, serveur, tunnel, QR de transfert ou synchronisation cloud n'a été ajouté. Le format d'export, les règles de conflit d'import, leurs résumés et les catalogues associés restent à faire après le choix d'un mécanisme de transfert.

## Inventaire au commit de référence `5ce0e25`

`origin/main` était toujours à `5ce0e25` après `git fetch origin main`. Les constats du brief sont confirmés, avec les précisions ci-dessous.

| Donnée | Clé / état initial | Modèle et ordre | Écrivains / lecteurs initiaux | Limite initiale | Sensibilité et migration |
| --- | --- | --- | --- | --- | --- |
| Récents YouTube | `UserDefaults.youtube.recentVideoIDs` | `[String]`, validés en `YouTubeVideoID`, dédoublonnés, plus récent d'abord | `YouTubeRecentsStore` ; navigateur YouTube et Settings | `youtube.maxRecents`, défaut 8 | IDs de visualisation personnels ; validation, dédoublonnage et limite réappliqués pendant la migration |
| Progression YouTube | `UserDefaults.youtube.progress.v1` | JSON `[String: YouTubeProgress]` ; `positionMs`, `durationMs`, `updatedAt` | `YouTubeProgressStore` ; détail, démarrage et retry du player | 50 entrées, éviction des `updatedAt` les plus anciens, ID croissant à égalité | Positions personnelles ; entrées invalides, terminées ou sous 5 s écartées, puis limite de 50 |
| Favoris Music | `UserDefaults.youtubeMusic.favorites.v1` | JSON `MusicFavorites.songs` ; dédoublonnage par `videoID`, premier exemplaire conservé ; ajout en tête | `MusicFavoritesStore` ; vues Music et menu d'un titre | Aucune limite de nombre | Titres, artistes, album, browse IDs et pochette personnels ; ordre et première métadonnée préservés |
| File Music | `PlayRequest.item`, `queue`, `youTubeQueueHistory`, uniquement en mémoire | Item courant, titres à venir, historique du plus récent au plus ancien | `PlayFlow`, `MusicItemBridge`, transitions de `PlayerScreen` ; lecture par player et Now Playing | File à venir sans limite fixe ; historique borné au démarrage et pendant les transitions par `youtubeMusicMaxHistory`, défaut 50 | Métadonnées musicales personnelles ; nouvelle persistance dans le snapshot, sans `MediaSource` ni URL de flux |

### Réglages allowlistés

| Réglage | Emplacement initial | Défaut / lecture initiale | Destination `schemaVersion = 1` |
| --- | --- | --- | --- |
| Lecture auto YouTube | clé `EnableYouTubeAutoPlay` dans `englobed.prefs.configuration` | `false` ; `Preferences.autoplayYouTubeNext` | `settings.youtubeAutoplayNext` |
| Nombre de récents | `youtube.maxRecents` | 8 si absent ou non positif | `settings.youtubeMaxRecents` |
| Qualité préférée | `youtube.preferredQuality` | `nil` = Auto ; itags 137, 136, 135, 134, 133, 160 | `settings.youtubePreferredQualityItag` |
| Sous-titres live | `youtube.liveCaptions` | `true` | `settings.youtubeLiveCaptions` |
| Lecture auto de la file Music | `youtubeMusic.autoplayNext` | `false` | `settings.youtubeMusicAutoplayNext` |
| Paroles synchronisées | `youtubeMusic.lyrics` | `true` | `settings.youtubeMusicLyrics` |
| Audio en arrière-plan | `youtubeMusic.backgroundAudio` | `true` | `settings.youtubeMusicBackgroundAudio` |
| Taille de l'historique Music | `youtubeMusic.maxHistory` | 50 si absent ou non positif | `settings.youtubeMusicMaxHistory` |

L'ancienne clé `youtube.autoplayNext` est bien inutilisée : elle est conservée mais **non migrée**. Les dictionnaires `englobed.prefs.custom` et `englobed.prefs.configuration` ne sont pas migrés en bloc. Aucune donnée Stremio, IPTV ou Twitch n'est lue par le nouveau repository, hors lecture ponctuelle de la seule clé YouTube dans la configuration legacy.

## Snapshot et source de vérité

`YouTubeLocalSnapshot` est `Codable`, `Equatable` et `Sendable`. Ses sections sont exactement :

- `schemaVersion` (`1`) ;
- `settings` (huit clés ci-dessus) ;
- `recents` ;
- `progress` ;
- `favorites` ;
- `musicQueue` (`current`, `upNext`, `history`).

Les identifiants stables sont `YouTubeVideoID` et les browse IDs déjà portés par `MusicSong`. Le snapshot ne contient ni `PlayRequest`, ni `MediaSource`, ni URL de flux/manifeste/sous-titre, ni en-tête HTTP, token, cookie, credential, `visitorData`, journal ou diagnostic. `MusicSong.thumbnailURL` conserve uniquement l'URL de pochette déjà présente dans les métadonnées Music.

`YouTubeLocalDataRepository`, acteur dans `YouTubeMusicKit`, possède le snapshot persistant et sérialise lectures, migrations et écritures. `YouTubeLocalDataCenter`, `@MainActor` dans l'app, expose des caches observables séparés par domaine (`settings`, `recents`, `progress`, `favorites`, `musicQueue`) pour ne pas invalider les favoris à chaque progression ; il n'écrit pas directement dans `UserDefaults` et ne fait pas d'I/O dans un `body`. Les politiques de récents, progression, favoris, limites et transitions restent pures dans les packages. `YouTubeMusicKit` dépend déjà de `YouTubeKit` : aucun package ni cycle de dépendance n'a été ajouté.

Limites nouvelles explicitement documentées, car le brief ne les fixait pas : récents et historique réglables bornés à **1…1000**, file à venir persistée limitée à **1000 titres**, snapshot limité à **2 Mio**. La progression reste limitée à 50. La file courante en mémoire n'est pas tronquée par cette limite de persistance. Les écritures de progression sont regroupées pendant 5 s, avec écriture immédiate sur les événements de fin du player.

## Stockage durable et atomicité

Emplacement : `Application Support/EnglobeD/YouTubeLocalData/snapshot-v1.json`, jamais `Caches`.

1. Le repository valide et normalise tout le snapshot, l'encode avec des clés triées, puis relit et compare le JSON avant écriture.
2. `YouTubeLocalDataLiveStorage` écrit un fichier temporaire unique dans le même répertoire.
3. Le fichier temporaire est marqué `isExcludedFromBackup`, puis déplacé ou remplacé atomiquement avec `FileManager.replaceItemAt`.
4. Le cache n'est mis à jour qu'après succès du remplacement. Une erreur laisse le snapshot précédent en place.
5. Le répertoire et les fichiers reçoivent `isExcludedFromBackup`, API disponible sur tvOS 9+. Il s'agit d'une indication au système, pas d'une garantie de backups ; aucun iCloud, backend ou sync automatique n'est configuré.

La suppression de l'app ou une suppression système du conteneur peut encore effacer le snapshot et les `UserDefaults`. L'exclusion de backup limite le risque de synchronisation cloud implicite, mais une sauvegarde manuelle devra être définie avec le futur mécanisme d'export. Une terminaison brutale de l'app peut également perdre les positions encore dans la fenêtre de regroupement de 5 s ; les événements de fin du player déclenchent normalement le flush.

## Migration legacy

Au premier chargement sans snapshot :

- les trois anciennes clés réelles et les huit réglages allowlistés sont lus et validés ;
- l'ordre et le dédoublonnage des récents/favoris sont conservés ;
- les positions valides conservent leurs dates, puis la politique de reprise et l'éviction des plus anciennes sont appliquées ;
- la file legacy est vide, car aucune file n'existait sur disque. **Une file active dans l’ancien processus ne peut pas être récupérée lors de la mise à jour** : seules les files jouées avec la nouvelle version seront persistées ;
- le nouveau fichier est entièrement écrit et relu avant que `youtube.localData.migrated.v1` soit posé.

La migration est idempotente : un second lancement relit le fichier et ne réapplique pas les anciennes clés. Un JSON legacy structurellement corrompu interrompt la migration sans écrire le fichier ni le marqueur ; un lancement ultérieur peut réessayer. Un snapshot existant corrompu n'est jamais écrasé par les anciennes données. Si le marqueur existe mais que le fichier a disparu, le repository signale `snapshotMissing` au lieu de remigrer silencieusement des clés potentiellement obsolètes.

**Aucune ancienne clé n'est supprimée dans ce lot.** Pour revenir à l'IPA précédent, celui-ci relit les clés legacy telles qu'elles étaient à la migration ; les changements effectués ensuite dans le nouveau snapshot ne sont pas réinjectés dans `UserDefaults`. Réinstaller la nouvelle version dans le même conteneur conserve le fichier et permet de reprendre ces changements. Supprimer l'app supprime aussi ce retour arrière.

## File Music et absence d'autoplay

`MusicItemBridge` conserve maintenant le `MusicSong` complet dans l'item, ce qui évite de perdre les browse IDs lors de la persistance. `PlayerScreen.start` enregistre la file seulement lors d'un démarrage ou d'une transition explicitement demandés. Une file dont il manque des métadonnées n'est pas partiellement enregistrée.

`MusicItemBridge.restoredItems` et `YouTubeMusicQueueRestorePolicy` reconstruisent les valeurs et les transitions previous/next sans résoudre d'URL et sans démarrer le player. Aucun appel de restauration n'est fait au lancement. Cette PR ne crée pas l'action utilisateur de restauration : lorsqu'elle sera ajoutée dans le périmètre UI approprié, elle devra résoudre à nouveau InnerTube après un appui explicite. L'autoplay de la file reste soumis au réglage existant et ne peut pas être déclenché par la seule lecture du snapshot.

## Vérification

Des tests hermétiques ont été ajoutés dans `YouTubeMusicKit` pour le round-trip, l'allowlist, les limites, la migration et son idempotence, les corruptions, le marqueur, l'atomicité, les écritures concurrentes et les transitions d'une file restaurée. Ils n'ont **pas été exécutés dans l'environnement Linux de développement**, où `swift`, `xcodebuild` et `xcodegen` sont absents. Il ne faut donc pas déduire de leur présence que le package ou l'app compile.

Sur macOS, exécuter :

```bash
swift test --package-path Packages/YouTubeMusicKit
swift test --package-path Packages/YouTubeKit
swift test --package-path Packages/StremioKit
swift test --package-path Packages/IPTVKit
swift test --package-path Packages/TwitchKit
swift test --package-path Packages/EnglobeDCore
xcodegen generate
scripts/make-ipa.sh
```

La recette Apple TV doit notamment couvrir deux redémarrages après migration, l'absence de doublon/réordonnancement, une corruption legacy avec nouvel essai, les limites après diminution des réglages, la conservation des autres domaines, la file sans autoplay et les transitions previous/next après une future action explicite de restauration. Les scénarios d'export/import réel restent bloqués tant qu'un mécanisme de transfert n'est pas choisi.
