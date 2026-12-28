# Validation et critères de livraison

Cette fiche est la **source de vérité datée** pour les preuves de validation. Une fonctionnalité présente dans `main` n’est ni automatiquement compilée sur la révision courante, ni recettée sur Apple TV.

## Référentiel de l’audit documentaire

- Date : **23 décembre 2026**.
- Base inspectée : `main` au commit `cd5cfa146bd31c1c4404397b361e29030bcab724`.
- La revue documentaire ne modifie pas le code produit et ne peut pas établir une validation Swift, Xcode ou Apple TV.

## Définitions des statuts

| Statut | Signification |
| --- | --- |
| **Mergé** | Le code est présent dans `main`. Cela ne prouve ni compilation, ni tests, ni comportement device sur la révision courante. |
| **CI validée** | Le workflow GitHub Actions réussit sur le **SHA exact** à livrer, avec les six suites de tests et le build IPA. |
| **Recetté Apple TV** | La checklist device correspondante est exécutée et ses résultats sont consignés. Des fixtures ou une revue statique ne suffisent pas. |
| **Partiel / bloqué** | Une partie du périmètre est absente ou dépend d’une mesure, d’une décision produit ou d’une validation moteur encore ouverte. |

## Refonte R2 du 28 décembre 2026 — fondations du design system

- Branche : `refonte/R2-fondations`, basée sur `main` `5fba14d`. R1 a été poussé sur `main` à la demande explicite de l’utilisateur et la PR #74 est **MERGED**. Statut R2 : **partiel, fondations écrites, non compilées et non recettées**.
- L’instruction explicite « Push sur main et continue les lots » autorise la poursuite malgré les gates ouverts ; elle ne change pas le statut de R0, qui reste **partiel** pour CI verte et captures « avant ».
- `Theme` et `MediaTheme` sont des alias temporaires de `EnglobedTheme`. Les valeurs legacy sont conservées ; les 12 appels `MediaTheme.symbol` sont renommés `MediaTheme.mediaSymbol` pour lever la collision de signature, sans migration visuelle d’écran.
- `EnglobedTheme.Design` ajoute les jetons système Dynamic Type, couleurs, espaces, grilles et focus. `Color.englobedGlass(shape:)` est l’unique point d’appel du nouveau verre, toujours sur `Color.clear`, avec tvOS 26 regular/clear, repli tvOS 18 `.regularMaterial`, transparence réduite opaque `#1C1F25` et contraste renforcé.
- Les composants demandés sont écrits avec previews locales : HeroHeader, PrimaryPlayButton, CircleGlassButton, SectionPills, MediaCard, ListRow, Shelf, TransportBar, OptionsPanel, ActionMenu et états `ContentPhase`. Le verre n’est pas appliqué aux cartes, listes, shelves ou illustrations. Aucun écran métier n’est migré et aucune logique métier, donnée, réseau ou lecture n’est modifiée.
- `RefonteDemoView` est exposé dans une seconde `WindowGroup` uniquement `#if DEBUG`, avec `OptionsPanel` en `fullScreenCover` pour la recette T22. Aucune route de production n’est ajoutée.
- Localisation : **23 clés ajoutées ou complétées dans 15 catalogues**, catalogues régénérés avec les fonctions du script du dépôt ; parité YouTube conservée à **368 clés / 15 catalogues**.
- Contrôles locaux réussis : JSON valide, parité YouTube, `git -c core.whitespace=cr-at-eol diff --check`, délimiteurs et limite de 500 lignes sur **36 fichiers Swift touchés**, motifs focus/cycle de vie sur **23 nouveaux fichiers Swift**, previews présentes pour les **14 composants/ensembles d’états ciblés**, 12 renommages `mediaSymbol`, point unique du verre sur `Color.clear`, présence des 23 clés dans les 15 catalogues et liens relatifs des documents modifiés. Ces contrôles statiques ne constituent pas une compilation.
- **Non compilé, non testé et non recetté sur Apple TV** : `swift`, `swiftc`, `swift-format`, `sourcekit-lsp`, `xcodebuild` et `xcodegen` sont absents. Le workflow manuel « Build IPA » doit être lancé sur `refonte/R2-fondations` ; la session ne réessaie pas le dispatch refusé HTTP 403.
- Recette et risques détaillés dans [la fiche R2](refonte-r2.md) : T22 et contenance du focus, Réduire la transparence, Augmenter le contraste, Réduire les animations, tvOS 18, Dynamic Type, VoiceOver et Mode Allégé. `RefonteArtworkView` devra être branché aux caches/paliers existants avant toute utilisation production ; la couleur de progression blanc/accent reste un arbitrage ouvert.

## Refonte R1 du 28 décembre 2026 — audit statique

- Branche : `refonte/R1-audit`, basée sur `main` `bf3ab6f`. Statut : **audit documentaire statique terminé pour revue produit** ; aucun code produit, donnée, réseau ou logique de lecture modifié. Les comportements sur Apple TV restent à recetter dans les lots R2 à R11.
- Périmètre : **320/320 fichiers Swift** sous `TV/Sources` et `TV/TopShelf` rattachés à un lot (191 UI/extensions UI et 129 supports). Répartition du lot principal : R2 37, R3 9, R4 40, R5 59, R6 56, R7 51, R8 26, R9 6, R10 33, R11 3. Les dépendances inter-lots et les composants partagés sont distingués pour éviter les migrations à moitié faites interdites par W8.
- Documents : `docs/refonte-audit-r1.md` couvre les écrans/domaines, les règles T1–T25, les dépendances et les arbitrages produit ; cinq annexes inventorient les fichiers, les styles, les textes/icônes, les couleurs et le layout. `docs/README.md` indexe les six documents.
- Comptage final : **22 structures `ButtonStyle` / 214 usages**, **279 appels `Theme.font` / 124 `MediaTheme.font` / 1 `EnglobedTheme.font`**, **72 textes sous 23 pt dans 30 fichiers**, **42 appels d’icônes dont 35 hors 30–34 pt**, **108 constructions RGB/hex dans 32 fichiers**, **350 couleurs standard dans 104 fichiers** et **1 464 occurrences lexicales de layout dans 156 fichiers**. Ces mesures lexicales ne constituent ni une compilation ni une mesure de rendu.
- Principales conclusions : deux design systems et des focus violets coexistent ; les marges et grilles s’écartent des cibles ; le verre tvOS 26 et ses replis sont absents ; le spinner du lecteur est immédiat ; plusieurs parcours de focus et de Retour doivent être recettés. L’accueil Stremio sans hero, `.searchable`, les alertes Cancel-first, le mini-lecteur en `safeAreaInset`, les QR sur fond blanc, les paliers image centraux 512/256 et le fenêtrage IPTV sont des points à préserver.
- Arbitrages consignés sans modification silencieuse : `VersionCard` en `ListRow` recommandé, sections de réglages en listes système recommandées, couleur de progression lecteur à confirmer, gestes personnalisés T13 à arbitrer avant R7, « Prevent accidental exit » à proposer désactivé par défaut en R3, action Top Shelf et boutons supplémentaires du mini-lecteur à valider. La fin tronquée du prompt R11 reste à fournir avant R11.
- Contrôles locaux réussis : JSON des traductions valide, parité YouTube **368 clés / 15 catalogues**, `git -c core.whitespace=cr-at-eol diff --check`, **51 liens relatifs** résolus dans 8 documents et **1 207 chemins Swift** cités dans les six documents R1 (dont 558 références avec lignes), inventaire comparé exactement à l’arborescence, **22 styles / 214 usages** et compteurs des annexes vérifiés, six documents R1 sous 500 lignes, analyse des documents sans motif de credential ou d’URL signée. Ces contrôles statiques ne constituent pas une compilation.
- **Non compilé, non testé et non recetté sur Apple TV** : `swift`, `xcodegen` et `xcodebuild` sont absents de l’environnement Linux. Le workflow manuel « Build IPA » doit être lancé par l’utilisateur ; la session ne doit pas réessayer le dispatch refusé HTTP 403.
- R0 demeure **partiel** : la poussée sur `main` et la PR #73 mergée ne prouvent ni CI verte ni captures réunies. L’instruction ultérieure « Push sur main et continue les lots » a autorisé le démarrage de R2 sans clore R0.

## Refonte R0 du 28 décembre 2026 — base saine

- Branche : `refonte/R0-base-saine`, basée sur `main` `7ea927c` (à jour au 28/12/2026), puis poussée sur `main` jusqu’à `bf3ab6f` à la demande explicite de l’utilisateur ; PR #73 **MERGED**. Statut : **partiel** — documents créés et correctif de compilation poussé ; **CI à relancer sur le SHA exact** et captures « avant » à prendre sur Apple TV. La poussée et la fusion ne valent pas validation. R0 n'est pas terminé.
- Documents : `docs/refonte-prompt.md` reproduit intégralement le prompt directeur de la refonte (le message source est tronqué en fin de section R11, au mot « Rep » ; une note de fin de fichier le signale, à compléter dès que la fin du prompt est fournie) ; `docs/refonte-captures-avant.md` liste les captures de référence « avant » à prendre sur Apple TV, un écran par ligne ; l'index `docs/README.md` référence les deux documents.
- Revérification statique initiale de l'état des lieux sur `7ea927c` : le grep brut de 407 occurrences `Theme.font` mélangeait des sous-chaînes et n'était pas un compteur exact. L'audit R1 ci-dessus établit les comptes exacts de fontes et confirme 22 structures `ButtonStyle`, aucun `glassEffect` ni `#available(tvOS …)`, et `fixedSize` dans `EnglobedTheme`.
- CI constatée sur `main` `7ea927c` : le workflow manuel « Build IPA » **échoue** (run [52262364413](https://github.com/Helky-1/Englobed/actions/runs/52262364413), 28/12/2026 09:04 UTC, étape « Unit tests »). EnglobeDCore (196 tests), YouTubeKit (162), StremioKit (66), IPTVKit (103) et TwitchKit (30) passent ; **YouTubeMusicKit ne compile pas** : `YouTubeMusicRadio.swift` utilise `YouTubeVideoID` (type défini dans YouTubeKit) sans `import YouTubeKit`, d'où « cannot find type 'YouTubeVideoID' in scope » et l'erreur de conformité `Equatable` qui en découle. Le build IPA n'a pas été atteint.
- Correctif R0 (seule modification de code du lot) : ajout de `import YouTubeKit` dans `Packages/YouTubeMusicKit/Sources/YouTubeMusicKit/YouTubeMusicRadio.swift`. Tous les autres fichiers du package qui utilisent `YouTubeVideoID` (sources et tests) importent déjà YouTubeKit, et la dépendance du package est déclarée dans son `Package.swift`. **Non compilé localement** (`swift`, `xcodegen` et `xcodebuild` absents de l'environnement Linux) : le correctif doit être validé par le prochain run CI.
- Blocage de session : le déclenchement du workflow manuel a été refusé par GitHub (HTTP 403 `Resource not accessible by integration` sur `actions/workflows/420463025/dispatches`) : le jeton de la session n'a pas la permission `actions: write`. **Action requise côté utilisateur** : relancer « Build IPA » sur `refonte/R0-base-saine` depuis Actions → Build IPA → Run workflow, puis consigner le résultat ici.
- Contrôles locaux réussis : `git -c core.whitespace=cr-at-eol diff --check`, liens relatifs des documents modifiés, diff du correctif limité à une ligne avec fins de ligne CRLF préservées. Ces contrôles statiques ne constituent pas une compilation.
- Captures « avant » : à prendre selon `docs/refonte-captures-avant.md` (build IPA de la branche, Apple TV 4K). Le critère de fin de R0 reste : CI verte sur le SHA de la branche et captures réunies.

## Lot 11 du 27 décembre 2026 — statistiques et mixes Music locaux

- Branche : `vibe/lot-11-local-statistics-eeba1b`, basée sur `main` `c2d20456b596a12d494bb2a2c94076ddad455a41`. Statut : **partiel, local, non compilé et non recetté**. US-11.1 est implémentée ; le lot 12 n’est pas démarré.
- `YouTubeLocalStatisticsPolicy` dérive à la demande les Top titles, Top artists et mixes History / Favorites / artiste depuis les entrées `history` dont `metadata.origin == .music` et depuis `MusicFavorites`. L’historique est validé et dédoublonné par `videoID` ; les favoris peuvent enrichir les métadonnées sans dupliquer le titre. Le score est une **hypothèse produit de récence + boost favoris**, pas un compteur de lectures, car le schéma 9 ne stocke pas de play count. La politique limite les Top à 10 et les mixes à 25 titres avec trois mixes artiste ; la vue affiche au maximum 6 titres et 3 artistes, chacun avec son mix. Les IDs de file sont stables en `statistics-<videoID>`.
- Aucun champ statistique n’est persisté et le snapshot reste au **schéma 9** : aucune migration R5 n’est nécessaire. `clearMusicStatisticsSources()` retire uniquement les entrées d’historique Music et les favoris, puis passe par la mutation sérialisée du repository qui réécrit aussi la copie de secours. L’historique YouTube, les files, les playlists et les autres sections sont conservés. Settings → Music → History ouvre un `fullScreenCover` Cancel-first avec Menu, état d’erreur et focus initial sur Cancel.
- Contrôles locaux réussis : parité YouTube **368 clés / 15 catalogues**, JSON des traductions valide, `git -c core.whitespace=cr-at-eol diff --check`, délimiteurs équilibrés et **9 fichiers Swift** modifiés/ajoutés sous 500 lignes, **36 liens relatifs** dans 6 documents et scan des lignes ajoutées sans motif de credential, cookie, `visitorData` ou URL signée. Ces contrôles statiques ne constituent pas une compilation.
- Tests ajoutés : **cinq tests** dans `YouTubeLocalStatisticsTests.swift` — classement history/favoris et mixes, agrégation artiste et bornes, fusion des métadonnées sans doublon, entrées vides/invalides/YouTube et effacement préservant YouTube/files/playlists/schéma 9. **Aucun n’a été exécuté** : `swift`, `xcodegen` et `xcodebuild` sont absents. Les six suites et le build IPA doivent être lancés avec le workflow manuel « Build IPA » sur la branche.
- Recette device requise : lire des titres Music et ajouter/retirer des favoris, vérifier les Top et mixes ainsi que leur lecture avec la file attendue ; état vide, chargement et erreur locale ; focus Siri Remote au retour, Menu et VoiceOver ; Cancel ne change rien, Clear supprime seulement les sources Music et reste effacé après redémarrage/purge, sans résurrection ; 15 catalogues et smoke tests YouTube, Stremio, IPTV, Twitch et AetherEngine.
- Risque partagé : `YouTubeLocalSnapshot+Updates.swift` et `YouTubeLocalDataCenter.swift` sont communs à YouTube et Music. Le changement est une nouvelle mutation localisée et une lecture dérivée, sans modification du player, du Shell ou des sources Twitch/IPTV/Stremio ; les écritures et restaurations YouTube existants doivent néanmoins être recettées. Retour arrière : ne pas fusionner la branche ou retirer le commit US-11.1, sans migration à annuler.

## Lot 10 du 27 décembre 2026 — SponsorBlock et DeArrow

- Branche : `vibe/lot-10-sponsorblock-dearrow-eeba1b`, basée sur `main` `7317cd47bc9460c1944372feba62e860a6577c16`, puis poussée sur `main` jusqu’à `c2d20456b596a12d494bb2a2c94076ddad455a41`. La PR #69 est **MERGED**. Statut : **mergé, partiel, non compilé localement et non recetté**. US-10.1 est implémentée ; US-10.2 est **BLOQUÉE R4**.
- US-10.1 : les huit catégories déjà modélisées ont un choix **Off / Manual / Automatic** dans Settings → SponsorBlock. Les préférences restent dans les réglages UserDefaults existants, sans changement du snapshot schéma 9 ; l’ancienne clé `youtubeSponsorBlock` est lue comme `sponsor = Automatic` lorsqu’aucune nouvelle valeur n’existe. Seules les catégories actives sont envoyées à `skipSegments`, avec les noms de fil documentés et leurs anciens alias acceptés à la lecture.
- Le mode manuel présente un bouton de saut avec focus Siri Remote, Menu/Retour et libellé VoiceOver, et reste prioritaire sur un segment automatique chevauchant. Le mode automatique consomme l’identifiant du segment avant le seek ; `SponsorBlockSkipPolicy` empêche une seconde consommation et ne réarme qu’après un retour avant le début. Les réponses asynchrones sont rejetées si la requête ou le video ID a changé. Music, directs, trailers et autres sources ne passent pas par ce chemin.
- US-10.2 : aucune réponse DeArrow réelle anonymisée n’est disponible en fixture. Aucun client, parseur, réglage ou cache DeArrow n’a été inventé. Une fixture réelle, puis une revue produit/confidentialité et un spike Apple TV, restent nécessaires.
- Contrôles locaux réussis : parité YouTube **356 clés / 15 catalogues**, JSON des traductions valide, `git -c core.whitespace=cr-at-eol diff --check`, délimiteurs équilibrés et **13 fichiers Swift** modifiés/ajoutés sous 500 lignes. Les déplacements de `PlayerSupport.swift` et `PlayerScreen+YouTubePlayback.swift` ont été comparés mécaniquement au bloc d’origine ; **34 liens relatifs** dans 6 documents sont résolus et le scan des lignes ajoutées ne trouve ni credential ni URL signée. Ces contrôles statiques ne constituent pas une compilation.
- Tests ajoutés : **cinq tests** dans YouTubeKit — modes par catégorie, priorité manuelle sur un chevauchement automatique, migration/round-trip des réglages et alias de fil, consommation unique/réarmement après rewind, et requête multi-catégories avec filtrage de la réponse. **Aucun n’a été exécuté** : `swift`, `xcodegen` et `xcodebuild` sont absents. Les six suites et le build IPA doivent être lancés avec le workflow manuel « Build IPA » sur la branche.
- Recette device requise : vérifier la migration de l’ancien interrupteur, chaque mode et sa persistance après redémarrage ; aucune requête lorsque toutes les catégories sont Off ; bouton manuel avec focus aller/retour, Menu et VoiceOver ; seek automatique unique, rewind volontaire, segments chevauchants et fin de vidéo ; service hors ligne/erreur HTTP avec lecture normale ; réponse obsolète ignorée ; 15 catalogues et smoke tests YouTube Music, Stremio, IPTV, Twitch et AetherEngine. DeArrow n’est pas recetté tant que R4 et les gates produit/confidentialité ne sont pas levés.
- Risque partagé : `PlayerModel`, `PlayerSupport.swift`, `PlayerView+Skip.swift`, `PlayerScreen+Chrome.swift`, `PlayerScreen+Skip.swift` et `PlayerScreen+YouTubePlayback.swift` sont communs à plusieurs sources. Les nouveaux chemins sont conditionnés à YouTube non-Music, non-live et non-trailer, sans nouvelle commande distante ni modification d’IntroDB ; les déplacements R8 sont mécaniquement identiques au code d’origine, mais les non-régressions des autres sources restent obligatoires. Retour arrière : ne pas fusionner la branche, ou retirer le commit US-10.1 et conserver l’ancien réglage `sponsor`.

## Lot 9 du 27 décembre 2026 — sauvegarde locale QR

- Branche : `vibe/lot-09-local-backup-eeba1b`, basée sur `main` `9176cf986afe40dc3f22d777b902fccd43a09a99`, poussée sur `main` jusqu’à `7317cd47bc9460c1944372feba62e860a6577c16`. La PR #68 est **MERGED**. Statut : **mergé, partiel, non compilé localement et non recetté**. US-9.1 exporte/importe le snapshot **schéma 9** complet par deux sessions QR à jeton unique sur le LAN, avec les routes `GET /youtube-local-data/export` et `POST /youtube-local-data/import`, une fenêtre de 3 minutes et une limite de **1 Mio**. Aucun schéma, fixture InnerTube ou dépendance n’est ajouté.
- `YouTubeLocalDataTransfer` impose les clés de premier niveau exactes, le schéma courant, l’égalité avec le snapshot validé et la comparaison canonique récursive ; les fichiers invalides, anciens/futurs, à champs imbriqués inconnus ou trop grands sont refusés. `YouTubeLocalDataRepository.replace(with:)` et `YouTubeLocalDataCenter.replaceForTransfer` sérialisent le remplacement et conservent le rollback existant. L’UI Settings → Données utilise un `fullScreenCover`, Menu et une alerte destructive avec **Cancel** en premier.
- `LocalPairingServer` est découpé en cœur, support et réponses pour rester sous 500 lignes. TMDB/IPTV conservent leurs formulaires et leur limite de 8 Kio ; seule la route d’import YouTube accepte un multipart dont le fichier JSON est borné à 1 Mio, avec des en-têtes et un corps total également bornés. Le jeton est vérifié avant le parsing et consommé après validation du fichier ou de l’export ; la confirmation TV reste obligatoire avant toute écriture.
- Contrôles locaux réussis : JSON des traductions valide, parité YouTube **345 clés / 15 catalogues**, `git -c core.whitespace=cr-at-eol diff --check`, revue brute des délimiteurs et taille des **14 fichiers Swift** modifiés sous 500 lignes, **41 liens relatifs** dans 8 documents et scan de **1 940 lignes ajoutées** sans motif de credential ni URL signée. Ces contrôles statiques ne constituent pas une compilation.
- Tests ajoutés : **sept tests** — quatre de transfert/rollback dans YouTubeMusicKit et trois de limites/multipart dans EnglobeDCore. **Aucun n’a été exécuté** : `swift`, `xcodegen` et `xcodebuild` sont absents. Les six suites et le build IPA doivent être lancés avec le workflow manuel « Build IPA » sur la branche.
- Recette device requise : export puis import du même JSON avec comparaison de toutes les sections ; deux jetons à usage unique, expiration, second usage refusé ; Cancel/Menu/focus/VoiceOver ; fichier invalide, champ inconnu, schéma ancien/futur et dépassement de 1 Mio sans perte ; annulation et échec d’écriture avec rollback ; anciens pairings TMDB/IPTV et smoke tests YouTube, Stremio, IPTV, Twitch et AetherEngine.
- Risque partagé : `LocalPairingServer`, `PairingHTTP`, `YouTubeLocalDataCenter` et le repository sont communs à plusieurs parcours. Le serveur écoute sur le LAN uniquement pendant une session explicite de 3 minutes, sans tunnel ni cloud, mais les anciens pairings et les écritures YouTube/Music doivent être recettés. Le fichier exporté contient des données personnelles et n’est pas chiffré au-delà du HTTP local existant.

## Lot 8 du 27 décembre 2026 — écoute Music et radio

- Branche : `vibe/lot-08-playback-radio-eeba1b`, basée sur `main` `d1deafbd26e5d7b5eb8734bc6187af46b28e24c8`, poussée sur `main` jusqu’à `9176cf986afe40dc3f22d777b902fccd43a09a99`. La PR #67 est **MERGED**. Statut : **mergé, partiel, non compilé localement et non recetté**. US-8.1 et US-8.2 sont commitées séparément (`545632c`, `9a01c88`) ; US-8.3 est implémentée dans `9176cf9`. Aucun schéma ni nouvelle dépendance n’est ajouté.
- US-8.1 : `MusicNowPlayingTransportView` regroupe Previous / Play / Next / Queue / Options. `MusicNowPlayingOptionsView` déplace Shuffle, Repeat, Playback speed et Sleep timer dans des `fullScreenCover` avec Menu et restauration du focus. `MusicNowPlayingControlsView` reste inchangé derrière **Legacy Now Playing**, préférence UserDefaults désactivée par défaut ; le snapshot reste au schéma 9.
- US-8.2 : inspection des sources AetherEngine taguées `7.85.0` (`AetherEngine+NowPlaying.swift`, `SoftwareNowPlaying.swift`, `NowPlayingArbiter.swift` et tests). Le moteur fournit la carte audio, play/pause/toggle, next/previous, la réactivation audio et l’arbitrage des targets. `MusicNowPlayingView` n’active son repli SwiftUI Play/Pause que si `ownsAudioNowPlaying` est faux ; aucun nouvel enregistrement `MPRemoteCommandCenter` n’est ajouté.
- US-8.3 : `YouTubeMusicRadioState` est transporté par `MusicQueuePlayback`, `VersionChoice` et `PlayRequest`, puis propagé à chaque titre. La session recharge à **5 titres restants**, déduplique les `videoID` et tokens pendant toute la session, plafonne la file à **100 titres** et réconcilie `originalQueueIDs`. Une radio explicite avance avec autoplay global off ; repeat et shuffle restent respectés. Les réponses tardives sont rejetées par génération, `seedVideoID` et token. Un token en échec n’est pas rappelé en boucle et Retry le réarme. Tokens et IDs vus restent runtime ; seule la file est persistée et redevient finie après relance.
- Contrôles locaux réussis : JSON des traductions valide, parité YouTube **318 clés / 15 catalogues**, `git -c core.whitespace=cr-at-eol diff --check`, revue brute des délimiteurs et taille des **22 fichiers Swift** du lot sous 500 lignes, identification des **4 nouveaux tests**, **41 liens relatifs** dans 8 documents, scan de **873 lignes ajoutées** sans motif de credential ni URL signée, et absence de changement dans TwitchKit / IPTVKit / StremioKit. Ces contrôles statiques ne constituent pas une compilation.
- Tests ajoutés : **quatre tests** couvrant le owner unique Play/Pause, la reprise de continuation et les tokens vus, le seuil de 5 / plafond / déduplication / autoplay radio, et le rejet des réponses avec génération, seed ou token obsolète. **Aucun n’a été exécuté** : `swift`, `xcodegen` et `xcodebuild` sont absents. Les six suites et le build IPA doivent être lancés avec le workflow manuel « Build IPA » sur la branche.
- Recette device requise : transport et Options avec focus/Menu/VoiceOver ; Legacy Now Playing ; un seul effet par appui Play/Pause/Next/Previous à l’écran et en arrière-plan ; radio explicite de plus de 50 titres avec autoplay global off, absence de doublons, plafond de 100, erreur de continuation puis Retry sans boucle ; smoke tests YouTube, Stremio, IPTV, Twitch et AetherEngine.
- Risque partagé : `PlayRequest`, `PlayFlow`, `MainViewContent+Navigation.swift`, `MusicPlaybackSession` et le `SharedEngine` sont modifiés. Le nouvel état radio est optionnel et sans effet hors Music, mais les parcours des autres sources et la propriété Now Playing doivent être recettés. Les IDs vus croissent pendant une session radio tandis que seule la file est plafonnée.

## Lot 7 du 27 décembre 2026 — bibliothèque et artiste Music

- Branche : `vibe/lot-07-library-artist-eeba1b`, basée sur `main` `8829eb22e0f26c75490f5f7092b711989a292167`, poussée sur `main` jusqu’à `d1deafbd26e5d7b5eb8734bc6187af46b28e24c8`. La PR #66 est **MERGED**. Statut : **mergé, partiel, non compilé localement et non recetté**. US-7.2 reste **BLOQUÉE R4** en attendant une réponse InnerTube réelle anonymisée avec titres phares, albums, singles et artistes similaires. Aucun parseur ou fixture artiste n’a été inventé.
- US-7.1 : `YouTubeMusicSavedCollection` conserve `browseID`, titre, type, `params`, sous-titre, pochette validée et date. Seuls les albums, playlists et artistes connus sont acceptés, avec 50 entrées par type, dédoublonnage par `browseID` et ajout le plus récent en premier. `MusicSaveCollectionButtonView` attend la fin de l’écriture avant de confirmer ; `MusicLibraryView` ajoute les rails Saved albums / Saved playlists / Saved artists avec états vides et routes de collection existantes.
- Persistance R5 : snapshot **schéma 9**, migration 8→9 avec `savedCollections = []`, conservation des fichiers v1 à v8 et refus d’une version future v10. Copie UserDefaults **v2** avec lecture de repli de la clé v1 conservée, migration v1→v2 et priorité **collections enregistrées > abonnements > playlists locales > favoris > Watch Later** dans la limite de 200 Kio. Les pochettes des collections sont omises de la copie compacte. Le repli réel de la clé UserDefaults v1 reste à recetter sur Apple TV ; les tests du package utilisent un stockage mocké.
- Contrôles locaux réussis : JSON des traductions valide, parité YouTube **314 clés / 15 catalogues**, `git -c core.whitespace=cr-at-eol diff --check`, revue brute des délimiteurs et taille des **22 fichiers Swift** modifiés sous 500 lignes, **69 liens relatifs** dans 8 documents, scan de **998 lignes ajoutées** sans motif de credential ni URL signée, et absence de changement dans TwitchKit / IPTVKit / StremioKit. Ces contrôles statiques ne constituent pas une compilation.
- Tests ajoutés : **neuf tests** couvrant validation/route et vignette sans query, dédoublonnage et limites indépendantes, round-trip schéma 9, migration 8→9, migration secours v1→v2 avec champ futur ignoré, priorité de compaction, IDs dupliqués, restauration après purge et conservation du snapshot v8. **Aucun n’a été exécuté** : `swift`, `xcodegen` et `xcodebuild` sont absents. Les six suites et le build IPA doivent être lancés avec le workflow manuel « Build IPA » sur la branche.
- Recette device requise : enregistrer/retirer un album, une playlist et un artiste ; rails et états vides ; ouverture et focus au retour ; limite de 50 par type ; échec d’écriture sans faux succès ; redémarrage puis purge du snapshot avec restauration et non-resurrection ; VoiceOver/Menu et 15 catalogues. US-7.2 n’est pas recette tant que sa fixture R4 manque.
- Risque partagé : le snapshot et `YouTubeLocalDataCenter` / `YouTubeLocalDataLiveStorage` sont aussi utilisés par YouTube. Les smoke tests doivent couvrir abonnements, Watch Later, favoris, files, playlists, historique, réglages et filtres après migration/purge. Aucun fichier source Twitch, IPTV ou Stremio n’est modifié et aucun lecteur partagé n’est touché.

## Lot 6 du 27 décembre 2026 — album, playlist et menu Music

- Branche : `vibe/lot-06-music-collection-eeba1b`, basée sur `main` `87e3104a0f342ed6af62c03065650c76fa8e8b11`, poussée sur `main` jusqu’à `8829eb22e0f26c75490f5f7092b711989a292167`. La PR #65 est **MERGED**. Statut : **mergé, partiel, non compilé localement et non recetté** ; cette intégration ne prouve ni compilation, ni tests, ni comportement device sur le SHA courant.
- US-6.1 : `MusicCollectionPage` expose `author`, `authorBrowseID`, `detailsText` et `totalDurationSeconds`. Le parseur lit les champs réels `straplineTextOne` et `secondSubtitle` des fixtures album / playlist ; aucun auteur n’est inventé lorsque la réponse ne le fournit pas. L’en-tête affiche type, auteur disponible, nombre de titres et durée, avec pochette de repli et pistes numérotées. Le repli de durée exige un rayon non vide et une durée pour chaque occurrence ; les doublons de `videoID` sont comptés séparément. Lecture depuis le titre N avec les occurrences suivantes.
- US-6.2 : Play next insère au début de `upNext`, Add to queue à la fin. Chaque ajout régénère `queueEntryID`, préserve les occurrences et les `videoID` dupliqués, puis réconcilie `originalQueueIDs`. `MusicPlaybackSession.enqueue` attend `load` et la fin de l’écriture avant d’appliquer la file active et de laisser l’UI annoncer le succès ; sans modèle actif, aucune lecture ne démarre. View artist n’apparaît que si un nom et un browse ID réels sont connus.
- US-6.3 : `MusicHomeHeaderView` fournit une barre unique par défaut ; « Legacy Music header » conserve l’ancienne présentation via une préférence UserDefaults indépendante, désactivée par défaut. La file est accessible depuis l’en-tête, le mini-lecteur et « En lecture », avec origine conservée pour restaurer le focus. Aucun changement de snapshot : le schéma reste **8**.
- Refactorisation R8 : `Shell.swift` est découpé en `MainViewContent.swift` et `MainViewContent+Navigation.swift` ; `PlayRequest` est déplacé dans `PlayRequest.swift`. Les `@State` / `@FocusState` restent privés dans `MainView`, les bindings et l’accès inter-fichiers sont explicites, et `PlayRequest.swift` importe `TwitchKit`. Une comparaison mécanique avec les copies d’avant refactorisation vérifie le corps, les méthodes, la navigation, les vues auxiliaires et `PlayRequest`, hormis les transformations de focus et d’accès déclarées et le correctif LOT 6 qui ferme les covers avant d’ouvrir la file.
- Contrôles locaux réussis : parité YouTube **307 clés / 15 catalogues**, JSON des traductions valide, `git -c core.whitespace=cr-at-eol diff --check`, comparaison du code déplacé, revue des délimiteurs, liens documentaires, scan des secrets sur les lignes ajoutées et fichiers Swift modifiés sous 500 lignes.
- Tests ajoutés : un test de durée complète / occurrences dupliquées dans `MusicModelIdentityTests.swift` et trois tests d’ajout / ordre original / persistance schéma 8 dans `YouTubeMusicQueueEditorTests.swift`. Les tests de fixtures réelles `realEditorialPlaylistLoadsTracksWithoutFollowingRelatedContinuation` et `realAlbumLoadsTracksFromSecondaryContents` sont étendus aux nouveaux champs. **Quatre nouveaux tests, non exécutés**, `swift` étant absent ; `xcodegen` et `xcodebuild` sont également absents. Les six suites et le build IPA doivent être lancés avec le workflow manuel « Build IPA » sur la branche.
- Recette device requise : album / playlist / mix avec en-tête complet et repli sans pochette ; Tout lire, Aléatoire et titre N avec doublons ; appui long sans lecture parasite, Play next / Add to queue puis redémarrage, échec d’écriture sans faux succès, View artist ; en-tête unique et legacy ; file depuis les trois origines avec focus restauré ; Menu/VoiceOver et 15 catalogues.
- Risque partagé : `Shell.swift`, `MainViewContent*.swift`, `PlayFlow.swift`, `PlayRequest.swift`, `MusicPlaybackSession.swift` et le mini-lecteur sont modifiés. Les smoke tests doivent couvrir rail/top bar, deep links, focus, Picture-in-Picture, Now Playing, trailers, directs, Stremio, IPTV, Twitch, Music et AetherEngine. Aucun fichier source Twitch, IPTV ou Stremio n’est modifié, mais le type Twitch de `PlayRequest` et le moteur partagé imposent ces vérifications.

## Lot 5 du 27 décembre 2026 — filtres de contenu YouTube

- Branche : `vibe/lot-05-filters-eeba1b`, basée sur `main` `8bdc5af88dfafa1b1fc17fd29b94d5378e6c4efe`, poussée sur `main` jusqu’à `87e3104a0f342ed6af62c03065650c76fa8e8b11`. La PR #64 est **MERGED**. Statut : **mergé, partiel et non recetté** ; cette intégration ne prouve ni compilation ni tests sur le SHA courant. US-5.1 est implémentée dans un commit de story ; US-5.2 reste **bloquée R4** et n’a aucun commit de parseur.
- US-5.1 : « Not interested », « Hide channel » et « Hide Shorts » filtrent les pages Accueil/Explorer/Recherche, collections, abonnements, rails locaux et recommandations Up next. Les pages brutes et continuations sont conservées pour réafficher sans refetch et paginer même lorsque tous les éléments visibles sont masqués. Settings → Content filters permet Unhide et Show Shorts ; un état dédié évite « No subscriptions yet » lorsque tous les abonnements sont masqués.
- Persistance : snapshot **schéma 8**, fichier `snapshot-v8.json`, marqueur `youtube.localData.migrated.v8`, migration 7→8 avec `contentFilters = .empty`, conservation des fichiers v1 à v7 et refus d’une version future v9. Limites : 500 vidéos et 500 chaînes masquées. `isShort` reste optionnel dans les métadonnées locales : une ancienne valeur inconnue n’est pas reclassée.
- Les masquages survivent à un redémarrage, mais **ne sont pas inclus dans la copie UserDefaults v1** et ne sont donc pas garantis après purge du cache. Un lien direct vers une vidéo masquée et une occurrence explicitement mise en file restent lisibles ; l’autoplay choisit seulement dans les recommandations visibles.
- US-5.2 : les onglets Vidéos/Directs/Playlists et le tri de chaîne nécessitent des réponses InnerTube réelles anonymisées avec leurs paramètres. Les fixtures et le client actuels ne les démontrent pas ; aucun parser, paramètre ou fixture n’a été inventé.
- Contrôles locaux réussis : parité YouTube **300 clés / 15 catalogues**, JSON des traductions valide, `git -c core.whitespace=cr-at-eol diff --check`, revue des délimiteurs, liens documentaires et fichiers modifiés sous 500 lignes.
- Tests ajoutés : six tests de politique/schéma dans `YouTubeLocalContentFilterPolicyTests.swift` et un test repository de migration v7→v8 avec écriture, rechargement et idempotence. **Sept tests non exécutés**, `swift` étant absent ; `xcodegen` et `xcodebuild` sont également absents. Les six suites et le build IPA doivent être lancés avec le workflow manuel « Build IPA » sur la branche.
- Recette device requise : masquer/réafficher vidéo, chaîne et Shorts depuis Accueil, Recherche et Up next ; vérifier pagination et focus voisin ; redémarrer sans purge puis purger le cache pour distinguer les deux comportements ; ouvrir un lien direct masqué et une file explicite ; afficher l’état où tous les abonnements sont masqués ; erreur d’écriture avec menu conservé ; VoiceOver/Menu/Retour et 15 catalogues.
- Risque partagé : `PlayerScreen+Chrome.swift`, `PlayerScreen+Skip.swift`, `PlayerScreen+YouTubeInfo.swift` et `PlayerView+YouTubeQueue.swift` sont modifiés. Les nouveaux chemins sont conditionnés à YouTube, mais les smoke tests Stremio, IPTV, Twitch, trailers, directs, Music et AetherEngine restent obligatoires. Aucun fichier Twitch, IPTV ou Stremio n’est modifié.

## Lot 4 du 27 décembre 2026 — lecteur YouTube

- Branche : `vibe/lot-04-player-eeba1b`, basée sur `main` `f2a3223`, poussée sur `main` jusqu’à `8bdc5af88dfafa1b1fc17fd29b94d5378e6c4efe`. La PR #63 est **MERGED** ; cela ne constitue pas une validation Swift ou device du LOT 4.
- Statut : **mergé, partiel**. US-4.1 reste **bloquée R4** ; US-4.2 et US-4.3 sont implémentées en commits séparés, sans compilation, suites Swift, IPA ou recette Apple TV exécutée à cette étape.
- US-4.1 : aucune réponse InnerTube réelle anonymisée contenant `videoDetails.shortDescription` et au moins trois chapitres croissants à partir de `0:00` n’est disponible. Aucun parseur ni fixture inventée n’a été ajouté ; la réponse réelle reste requise.
- US-4.2 : `YouTubeQueuePolicy` insère « Play next » en tête et « Add to queue » en fin, en déplaçant une occurrence existante sans doublon. Le rail horizontal borné à cinq cartes affiche la file avant les suggestions dédupliquées, même quand une file existe déjà. Le clic lit directement ; l’appui long ouvre un `.fullScreenCover` avec les deux actions et Cancel. Le focus utilise l’identifiant stable de la carte et le geste de vitesse rapide est neutralisé seulement sur ce rail roadmap.
- Le réglage UserDefaults « Legacy YouTube player », désactivé par défaut, conserve l’ancienne carte verticale sans changer le snapshot schéma 7.
- US-4.3 : le rail roadmap expose Cancel pendant le compte à rebours et Menu annule également. `YouTubePlaybackPolicy.finishAction` attend la fin du compte à rebours ou empêche l’autoplay après annulation, y compris en présentation legacy. Les directs, trailers, Music, Stremio, IPTV et Twitch conservent leur chemin de fin existant ; aucune commande distante n’est enregistrée.
- Contrôles locaux réussis : parité YouTube **289 clés / 15 catalogues**, JSON des traductions valide, `git diff --check`, revue des délimiteurs, liens documentaires et fichiers modifiés sous 500 lignes.
- Tests ajoutés : quatre tests de file/rail et trois tests de présentation/fin de lecture dans YouTubeKit. **Non exécutés**, `swift` étant absent ; `xcodegen` et `xcodebuild` sont également absents. Les six suites et le build IPA doivent être lancés avec le workflow manuel « Build IPA » sur la branche.
- Recette device requise : clic direct et retour du focus, appui long sans lecture ni vitesse rapide, Play next/Add to queue et réordonnancement sans doublon, priorité de la file à la fin, Cancel avant et après la fin, Menu/VoiceOver, mode legacy, direct inchangé, états vide/erreur/hors ligne et smoke tests Stremio/IPTV/Twitch/AetherEngine.

## Lot 3 du 27 décembre 2026 — navigation et accueil YouTube

- Branche : `vibe/lot-03-navigation-eeba1b`, basée sur `main` `d2ea6b7`, poussée sur `main` à la demande de l’utilisateur jusqu’à `f2a3223`. La PR #62 est **MERGED** ; cela ne constitue pas une validation Swift ou device de LOT 3.
- Statut : **mergé, validation Swift/device en attente**. US-3.1 à US-3.4 sont implémentés en commits séparés, sans compilation, suites Swift, IPA ou recette Apple TV exécutée à cette étape.
- US-3.1 : navigation Accueil, Abonnements, Explorer, Bibliothèque et bouton Recherche ; Musique/Gaming/Infos sont des filtres d’Explorer. `YouTubeLegacyBrowserView` conserve l’ancien navigateur derrière le réglage UserDefaults « Legacy YouTube navigation », indépendant du snapshot schéma 7. Les deep links du Shell sont inchangés.
- US-3.2 : accueil roadmap ordonné Reprendre → nouveautés des abonnements → Related to your history → Pour vous, rayons vides masqués et actions Explorer/Recherche si tout est vide. Le rail utilise la vidéo d’historique la plus récente, le client `/next` et le parseur existants, avec exclusion de la source, dédoublonnage stable et maximum 12 recommandations. Le focus initial cible la carte Reprendre mémorisée, sans réassertion différée.
- US-3.3 : en mode roadmap seulement, les cartes affichent durée, progression locale et métadonnées chaîne/vues/date disponibles, sans badges « Video » ou « YouTube ». Le mode legacy conserve l’ancienne présentation et le schéma reste 7.
- US-3.4 : le menu long roadmap utilise `.fullScreenCover` et `.onExitCommand` ; le bouton de retrait visible est réservé au mode legacy. La confirmation déclare Cancel en premier et le focus est restauré sur la carte voisine après une suppression confirmée, avec repli racine si la liste devient vide.
- Contrôles locaux réussis : parité YouTube **284 clés / 15 catalogues**, JSON des traductions valide, `git diff --check`, revue des délimiteurs et fichiers modifiés sous 500 lignes.
- Tests ajoutés : trois tests de `YouTubeRelatedHistoryPolicy` pour la source, l’exclusion/dédoublonnage et la limite. **Non exécutés**, `swift` étant absent ; `xcodegen` et `xcodebuild` sont également absents. Les six suites et le build IPA doivent être lancés avec le workflow manuel « Build IPA » sur la branche.
- Recette device requise : navigation roadmap et retour legacy, deep links, focus initial et retour sur la même carte, rails chargement/vide/erreur/hors ligne, clic direct sans fiche intermédiaire, appui long sans lecture, Menu/VoiceOver, métadonnées et progression, retrait Watch Later avec Cancel-first et focus voisin, puis smoke tests Stremio/IPTV/Twitch/AetherEngine.

## Lot 0 du 27 décembre 2026 — compilation de `main`

- Branche : `vibe/lot-00-compilation-eeba1b`, basée sur `main` `be2eb4b`.
- Statut : **correctifs statiques non validés par Swift/Xcode**. Le lot n’est ni CI validé ni recetté Apple TV.
- Périmètre : suppression de la valeur par défaut de `YouTubeCard.kindLabel` et passage explicite de `kindLabel` dans ses deux adaptateurs ; remplacement du chaînage optionnel fautif dans `YouTubeCollectionView.actions(for:)`.
- Audit : appels de `YouTubeCard`, propriétés structurelles `let` avec valeur par défaut et chaînages optionnels ajoutés par la refonte inspectés. Aucune autre erreur n’a été corrigée sans diagnostic concret.
- Contrôles locaux réussis : parité YouTube **282 clés / 15 catalogues**, JSON des traductions valide et `git diff --check`.
- Tests Swift, génération Xcode, six suites et build IPA : **non exécutés**, `swift`, `xcodegen` et `xcodebuild` étant absents. Le workflow manuel `Build IPA` doit être lancé sur la branche ; ses résultats restent à consigner ici.

## Lot 1 du 27 décembre 2026 — données justes et durables

- Branche : `vibe/lot-01-donnees-eeba1b`, basée sur `main` `5eec8a7`. Le lot 0 a été intégré par push direct confirmé ; le build OK est **rapporté par l’utilisateur**, sans run GitHub visible à revérifier.
- Statut : **partiel**. US-1.1 et US-1.2 sont **bloquées R4** en attendant une réponse réelle anonymisée avec `fixedColumns`/durées et une avec `gridRenderer`. US-1.4 est implémentée en branche, sans validation Swift ou device.
- US-1.3 : **déjà présente dans `main`** par `fa50ea1`. Cause : les titres étaient lus dans les onglets mais pas dans `twoColumnBrowseResultsRenderer.secondaryContents` / `musicPlaylistShelfRenderer`. Les fixtures réelles et tests existants couvrent 81 titres, 171 titres sur deux pages, les albums et les mixes ; aucune réimplémentation n’a été faite.
- US-1.4 : enveloppe UserDefaults **v1** pour abonnements, playlists, favoris et Watch Later, restauration après purge, non-resurrection des suppressions, rollback snapshot/copie et JSON borné à **200 Kio**. Priorité d’éviction : abonnements > playlists > favoris > Watch Later, playlists entières. Le snapshot reste en **schéma 7** et `MusicLibraryView` affiche chargement/erreur/Réessayer au lieu d’états vides trompes.
- Contrôles locaux réussis : parité YouTube **282 clés / 15 catalogues**, JSON des traductions valide, `git diff --check`, revue des délimiteurs Swift et fichiers modifiés sous 500 lignes.
- Tests ajoutés : round-trip compact, purge, suppressions définitives, occurrences dupliquées, priorité/limite, versions futures et corrompues, échecs d’écriture/relecture avec rollback. **Non exécutés**, `swift` étant absent ; les six suites et le build IPA restent requis.
- Recette device requise : purge du snapshot puis relance, contrôle des quatre listes et de leurs replis de métadonnées, suppression avant une seconde purge, copie invalide avec message/Réessayer, focus/VoiceOver et smoke tests des autres sources.

## Correctif du 27 décembre 2026 — stockage YouTube / Music tvOS

- Branche : `vibe/fix-youtube-tvos-storage-cf3ad8`, basée sur `main` `e47dc67`.
- Statut : **correctif local non validé sur Apple TV**. La capture fournie montre `NSCocoaErrorDomain Code=513` et `NSPOSIXErrorDomain Code=1` lors de la création de `Application Support/EnglobeD/YouTubeLocalData`, avant la résolution du flux.
- Périmètre : écriture des snapshots, checkpoints et du journal dans `Caches/EnglobeD` ; lecture de secours des anciens snapshots ; recréation après purge d’un stockage purgeable ; conservation de `snapshotMissing` pour les stockages non purgeables.
- Contrôles locaux réussis : `git -c core.whitespace=cr-at-eol diff --check`, JSON des traductions valide et parité YouTube **281 clés / 15 catalogues**.
- Tests ajoutés : sélection du répertoire cache, absence de repli en écriture vers `Application Support`, priorité du fichier courant sur le legacy et recréation après purge. **Non exécutés localement**, `swift` étant absent.
- Génération Xcode, suites Swift et build IPA : **non exécutés**, `swift`, `xcodegen` et `xcodebuild` étant absents.
- Recette device requise : installer le build, lancer un contenu YouTube puis Music, vérifier `localData.success` dans le diagnostic, redémarrer l’app et contrôler la conservation des données ; tester aussi la recréation après purge et la lecture d’un ancien snapshot sur simulateur.

## Revue de travail du 24 décembre 2026 — Design System et focus

- Référence intégrée : `main` `913baca` (`Add tvOS design tokens and focus fixes`), dérivant de `8941a20106cfe877b47761a0b333c24d2604eae4`.
- Statut : **présent dans `main`** ; les six suites, l’IPA et la recette Apple TV doivent être rejoués sur le SHA final de la branche qui l’intègre.
- Périmètre : tokens `EnglobedTheme`, focus Music, onglets inactifs, safe areas YouTube/Music et restaurations après suppression.
- Contrôles historiques de cette refonte : parité YouTube **272 clés / 15 catalogues**, JSON des traductions valide et `git diff --check`.
- Tests ajoutés : restauration du focus mini-lecteur/Now Playing et choix du voisin après suppression Watch Later/playlists. **Non exécutés localement**, `swift` étant absent.
- Génération Xcode et build IPA local : **non exécutés**, `xcodegen` et `xcodebuild` étant absents.
- Recette device requise : rail/top bar, changement d’onglet pendant radio/paroles, squelette vers contenu, ouverture/fermeture du mini-lecteur depuis grille et depuis lui-même, transition automatique de titre, suppressions Watch Later/playlists, Reduce Motion/Transparency, VoiceOver et overscan projecteur.

## Revue de branche du 24 décembre 2026 — lots YouTube / Music

- Branche : `vibe/youtube-tv-lots-2860cc`, avec fusion de `origin/main` `913baca` dans le commit `55af4e8`.
- Statut : **travail non mergé et non validé**. Les lots 0, 2, 3, 4, 5 et 6 sont implémentés par commits séparés ; le lot 1 est **bloqué** en attendant un journal réel ou une réponse InnerTube anonymisée.
- Périmètre : diagnostic persistant redacté, lecture directe et menu long, fondations UI, sept onglets YouTube, accueil et préchargement borné, SponsorBlock `sponsor` opt-in off par défaut, accueil Music, menu long Music et indicateurs de chargement.
- Contrôles locaux réussis : parité YouTube **281 clés / 15 catalogues**, JSON des traductions valide, `git diff --check` et contrôle des liens relatifs des documents modifiés.
- Tests ajoutés : métadonnées du résolveur, client SponsorBlock et composition `YouTubeMusicHomePolicy`. **Non exécutés localement**, `swift` étant absent ; leur présence ne prouve pas leur réussite.
- Génération Xcode, six suites et build IPA : **non exécutés**, `swift`, `xcodegen` et `xcodebuild` étant absents. Aucune CI ni recette Apple TV n’est revendiquée pour cette branche.
- Recette device requise : diagnostic après échec et redémarrage, absence de secrets, clic direct depuis chaque entrée, appui long et retour du focus, sept onglets et filtres Tendances, rayons réels/vides, reprise, deep links, SponsorBlock off/on sans boucle, accueil Music, menu long sans lecture parasite, radio/paroles, mini-lecteur dans son périmètre réel, Reduce Motion/Transparency, VoiceOver et smoke tests Stremio/IPTV/Twitch.

## État constaté lors de l’audit du 23 décembre 2026

| Contrôle | Résultat constaté | Portée et limite |
| --- | --- | --- |
| Parité de localisation YouTube | **Réussie** : 272 clés, 15 catalogues | Commande rejouée sur la base `cd5cfa1` |
| JSON des traductions | **Valide** | `scripts/localization/tv-strings.json` |
| Tests Swift locaux | **Non exécutés** | `swift` est absent de l’environnement Linux ; cela ne constitue pas un échec des tests |
| Génération Xcode et build IPA local | **Non exécutés** | `xcodegen` et `xcodebuild` sont absents |
| Dernier succès GitHub Actions consulté | [Run 51389484084](https://github.com/Helky-1/Englobed/actions/runs/51389484084), SHA `f73fd2395086c0da5d1b1bb322e34129dcd56422` | Les six suites et l’IPA ont réussi sur ce SHA historique ; ce succès ne couvre pas les commits postérieurs |
| Révision `cd5cfa1` | **CI et recette Apple TV à rejouer** | Aucun succès CI postérieur à `f73fd23` n’avait été publié au moment de l’audit |
| Apple TV | **Aucune recette courante consignée** | Les anciennes checklists restent à exécuter sur la révision à livrer |

## Commandes de référence

À exécuter depuis la racine du dépôt, sur un poste disposant de la toolchain du projet :

```bash
swift test --package-path Packages/EnglobeDCore
swift test --package-path Packages/YouTubeKit
swift test --package-path Packages/YouTubeMusicKit
swift test --package-path Packages/StremioKit
swift test --package-path Packages/IPTVKit
swift test --package-path Packages/TwitchKit

python3 scripts/localization/build.py --check-youtube
python3 -m json.tool scripts/localization/tv-strings.json >/dev/null
git -c core.whitespace=cr-at-eol diff --check

xcodegen generate
bash scripts/make-ipa.sh
```

`bash scripts/make-ipa.sh` est la forme portable dans ce dépôt : le fichier n’a pas le bit exécutable. La CI GitHub Actions utilise déjà cette forme ; Codemagic rend le script exécutable avant de l’appeler.

Le workflow GitHub Actions `Build IPA` est manuel (`workflow_dispatch`). Codemagic est une voie alternative, mais sa configuration actuelle ne lance que les suites EnglobeDCore, YouTubeKit, StremioKit et IPTVKit : elle ne remplace pas les six suites ci-dessus.

## Gate de livraison produit

Avant de déclarer une révision **CI validée** puis **recettée Apple TV** :

1. Exécuter les six suites, les contrôles de localisation et le build IPA sur le SHA exact, puis conserver les liens ou journaux de résultat.
2. Vérifier les migrations locales v1 à v9, leur idempotence après deux redémarrages, les limites, les collections enregistrées et les filtres après redémarrage/purge et l’absence de données techniques ou de secrets dans les snapshots.
3. Recetter les parcours YouTube et YouTube Music : résolution et expiration des URLs, qualité, pistes, DVR, file et doublons d’occurrences, playlists, mini-lecteur, « En lecture », arrière-plan, paroles, radio rechargée et prefetch.
4. Vérifier le périmètre réel du mini-lecteur : shell et couvertures `PlayFlow` équipées de `musicMiniPlayerOverlay(openQueue:)` ; ne pas le déclarer visible sur toutes les feuilles.
5. Exécuter les smoke tests Stremio, IPTV, Twitch et AetherEngine, puis le focus Siri Remote, VoiceOver, Reduce Motion, Mode Allégé et les 15 catalogues.
6. Ne cocher une fonctionnalité que sur la base d’un résultat observable. À défaut, conserver le statut **mergé**, **partiel** ou **bloqué** et documenter le blocage.

## Maintenance de la documentation

Tout changement de comportement ou de preuve de validation doit mettre à jour, selon le cas :

- le [README racine](../README.md) pour la vision et le périmètre produit ;
- cette fiche pour les résultats datés ;
- [la roadmap YouTube](youtube-roadmap-status.md) pour l’état par capacité ;
- le guide fonctionnel et le README du package concernés ;
- [l’index documentation](README.md) si un document est ajouté, déplacé ou archivé.

Les fiches de lots sont des **archives historiques** : elles ne doivent pas être utilisées comme preuve de l’état courant.
