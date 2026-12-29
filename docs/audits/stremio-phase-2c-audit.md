# EnglobeD — Audit Stremio Phase 2C

- **Date d’analyse :** 29 décembre 2026
- **Révision inspectée :** `70618dd403ce6947a7ac14fd09e6257df4b71aa1` (`main`, aligné sur `origin/main` au départ)
- **État Git initial :** arbre de travail propre ; aucune modification locale à préserver
- **Nature :** revue statique du code et de la documentation, strictement en lecture seule pour le code
- **Cible déclarée par le dépôt :** tvOS 26.6+ ; AetherEngine `exact: 7.85.0`
- **Document associé :** [Roadmap Phase 2C](stremio-phase-2c-roadmap.md)

> Aucun fichier Swift n’a été modifié. Aucune compilation, aucun type-checking, aucun test automatisé, aucune CI, aucun Instruments et aucune recette sur Apple TV n’ont été exécutés. Les références de lignes ci-dessous décrivent cette révision, pas un comportement observé sur appareil.

## 1. Résumé exécutif

### 1.1 Ce qui existe réellement

Stremio est intégré au Shell natif d’EnglobeD par une sidebar adaptable et un `NavigationStack` par univers. Les parcours actifs sont la connexion par QR code, l’accueil, Discover, les catalogues, la recherche transverse, la fiche détail, les saisons/épisodes, le choix des versions, le lecteur et les réglages. La lecture passe par `PlayFlow`/`PlayerScreen` puis AetherEngine.

Les choix produit actuels sont visibles dans le code et doivent être préservés :

- pas de Hero sur l’accueil Stremio ;
- une section « Continuer à regarder » déjà présente, fusionnée ou séparée selon `mergeNextUp` ;
- pas d’accueil transversal consolidé supplémentaire ;
- des univers Stremio, IPTV, Twitch, YouTube et YouTube Music distincts ;
- une sidebar native permanente ;
- des affiches distantes et des cartes média comme éléments visuels dominants.

`FavouritesView` et `ActivityView` existent, mais aucun montage actif ni route ne les expose dans le Shell inspecté. `SeasonPosterPicker` et `ItemBackdrop` n’ont pas non plus de consommateur actif trouvé. Ils sont donc documentés comme dormants, pas comme des écrans utilisables ni comme du code à supprimer.

### 1.2 Points solides à conserver

- `MediaCard` et le style `.card` donnent une base cohérente aux affiches et au focus.
- `CachedImage`/`RemoteImage` centralisent le chargement, le downsampling et le cache des visuels distants.
- Les tokens sombres correspondent aux références produit : fond `#0B0D10`, surface `#1C1F25`, accent `#9F92FF`, focus blanc et textes clairs (`TV/Sources/DesignSystem/Tokens/EnglobedDesign.swift:4-5`, `EnglobedDesign+Colors.swift:6-11`, `EnglobedDesign+Materials.swift:4`).
- `OptionsPanel` gère `onExitCommand` ; les confirmations additives utilisent un bouton Cancel avant l’action destructive.
- Les présentations plein écran utilisent `.fullScreenCover`, cohérent avec les patterns tvOS du dépôt.
- Home et Detail possèdent des gardes de génération/chargement et Home expose un diagnostic détaillé des rangées.
- Le modificateur de verre existant gère déjà Reduce Transparency et Increase Contrast (`TV/Sources/DesignSystem/RefonteGlassModifier.swift:3-39`). Il n’est pas nécessaire de créer une nouvelle abstraction.

### 1.3 Conclusion

L’enjeu n’est pas de réinventer Stremio, mais de fiabiliser les identités asynchrones, les états d’erreur, la sémantique bibliothèque et quelques cibles de focus. Deux sujets sont des **candidats P0 conditionnels** : la portée réelle de « Remove from continue watching » sur la bibliothèque cloud, et l’inaccessibilité de Favoris/Activité si ces parcours sont attendus. Ils nécessitent respectivement une confirmation de sémantique Stremio et un arbitrage produit avant correction ou exposition.

Les corrections les plus urgentes après ces confirmations sont ST-003 (skeleton de recherche persistant), ST-006 (épisodes d’une ancienne saison), ST-007 (progression film obsolète) et ST-008/ST-010 (erreurs silencieuses ou confondues avec du vide).

### 1.4 Légende de preuve et priorités

- **D — défaut démontré statiquement :** le chemin de code ou l’algorithme est visible. Cela ne prouve pas encore son rendu ou sa fréquence sur Apple TV.
- **R — risque probable :** le défaut dépend d’un enchaînement, de données ou d’une concurrence particulière.
- **H — hypothèse à recetter :** seul un appareil, le focus engine, le rendu ou Instruments peut trancher.
- **P — arbitrage produit requis :** l’impact ou le comportement attendu n’appartient pas à la seule lecture technique.
- **P0 :** perte de données, blocage ou parcours impossible démontré ; ici, certains P0 restent conditionnels à une confirmation produit/sémantique.
- **P1 :** problème fonctionnel ou UX majeur.
- **P2 :** incohérence UX/UI ou problème de focus significatif.
- **P3 :** esthétique, maintenabilité ou confort.

## 2. Cartographie des fichiers

### 2.1 Convention de lecture

Les chemins sont abrégés ainsi : `TV/` = `TV/Sources/`, `DS/` = `TV/Sources/DesignSystem/`, `SK/` = `Packages/StremioKit/Sources/StremioKit/`, `Core/` = `Packages/EnglobeDCore/Sources/EnglobeDCore/`. Les chemins préfixés `./TV/` désignent exceptionnellement la racine `TV/`, hors `TV/Sources`.

La complexité estime les états, la concurrence et les responsabilités visibles, pas seulement le nombre de lignes. Le risque de régression estime l’impact d’une modification future. « Parent/enfant » décrit les consommateurs et composants SwiftUI ou les appelants principaux, pas une hiérarchie de classes.

### 2.2 Entrée, session, Shell et navigation

| Fichier | Responsabilité inspectée | Dépendances ; parents / enfants | Complexité | Risque de régression |
|---|---|---|---|---|
| `TV/TVApp.swift` | Choisit `StremioSignInView`, `GuestMainView` ou `MainView` selon `session.stage` ; déclare aussi les visuels de marque partagés. | `Session`, Shell ; parent racine / connexion et Shell. | Moyenne | Élevé : conditionne tout démarrage. |
| `TV/Shell.swift` | Host du Shell authentifié et de ses dépendances d’environnement. | `TVApp`, `Session` ; parent `TVApp` / `MainViewContent`. | Moyenne | Élevé. |
| `TV/Places.swift` | Définit les `Place`, les titres/icones et contient `ActivityView` ainsi que ses groupes de jours. | Shell, library, `PlayFlow` ; parent Shell / pages ; Activity actuellement non monté. | Élevée | Élevé si la navigation ou Activity change. |
| `TV/MainViewContent.swift` | `TabView(.sidebarAdaptable)`, état du place courant, paths, overlays et choix de lecture. | `Session`, routes ; parent Shell / pages et player. | Élevée | Élevé. |
| `TV/MainViewContent+Sidebar.swift` | Construction et comportement de la sidebar native. | `Place`, préférences ; parent `MainViewContent` / entrées sidebar. | Moyenne | Élevé pour tous les univers. |
| `TV/MainViewContent+Navigation.swift` | Monte Home, Discover, Search et les autres univers ; gère sélection, deep links et ouverture de lecture. | Routes, `PlayFlow`, Stremio ; parent Shell / toutes les pages. Account ouvre `SettingsView(start: .account)`. | Élevée | Élevé. |
| `TV/NavigationRoutes.swift` | `Route`, `DetailArrival`, environnement `openRoute`, destinations item/catalog et état de focus épisode. | `MediaItem`, Detail, Catalog ; parent Shell / Detail et CatalogBrowse. | Élevée | Élevé. |
| `TV/Session.swift` | Stage d’authentification, clé de session, addons et services partagés. | StremioKit, préférences ; parent environnement / bridges et vues. | Élevée | Élevé : état global. |
| `TV/StremioServicesHost.swift` | Assemble les services Stremio live utilisés par `Session`. | SK repository/catalog/meta/library/streams/subtitles/TMDB ; parent Session / services. | Moyenne | Élevé. |
| `TV/StremioSignInView.swift` | Connexion Stremio par QR code, TTL de 10 minutes, polling toutes les 2 s, invité et retry. | Auth Stremio, QR ; parent `TVApp` / `SettingsQRCodeView`. | Moyenne | Élevé : accès au compte. |
| `TV/SettingsQRCodeView.swift` | Présente le QR/code et son chargement dans les flux de liaison. | CoreImage/UIKit ; parent SignIn et réglages / visuel QR. | Faible à moyenne | Moyen. |
| `Core/DeepLinkParse.swift` | Analyse les liens `englobed://item/<id>` et `englobed://play/<id>`. | Top Shelf, navigation ; parent liens / `openDeepLink`. | Moyenne | Élevé pour les liens externes. |
| `Core/ShellStateRestore.swift` | Snapshot/restauration du place et de contexte Shell. | Préférences ; parent Main / restauration. | Moyenne | Moyen à élevé. |
| `Core/InteractionGate.swift` | Anti-double-acceptation des interactions rapprochées. | Shell, Detail, deep links ; parent actions / décision d’acceptation. | Faible | Élevé si les ouvertures changent. |
| `TV/Theme+Styles.swift` | Styles et composants visuels partagés du Shell. | Tokens ; parent plusieurs écrans / arrière-plans et textes. | Moyenne | Moyen. |

### 2.3 Accueil, catalogues, Discover et recherche

| Fichier | Responsabilité inspectée | Dépendances ; parents / enfants | Complexité | Risque de régression |
|---|---|---|---|---|
| `TV/Home.swift` | Écran d’accueil, état global, activité et cycle de chargement. | `HomeStore`, bridges ; parent Shell / `Home+Stack`. | Élevée | Élevé. |
| `TV/Home+Load.swift` | Chargement concurrent borné, SWR, génération, rangées et ouverture de secours. | Catalogues, library, `PlayFlow` ; parent Home / HomeStore et Detail. | Élevée | Élevé. |
| `TV/Home+Stack.swift` | Ordre réel : Continue, Next up, Upcoming, catalogues et skeletons ; aucun Hero. | Rows, `SeeAllCatalogCard` ; parent Home / rails. | Moyenne | Élevé pour la hiérarchie Home. |
| `TV/HomeStore.swift` | État observable des rangées, erreurs, chargement et rapport Home. | SK `HomeRowsReport` ; parent Home / stack. | Élevée | Élevé. |
| `TV/HomeRow.swift` | Déclare une rangée Home et `HomeCompactLayout`, dont les largeurs d’affiches. | Items, préférences ; parent Home / ItemRow. | Moyenne | Moyen à élevé. |
| `TV/ItemRow.swift` | Rail horizontal paresseux, cartes, prefetch et navigation détail. | `PosterLink`, `PosterGrid`, MediaCard ; parent Home/Search / cartes. | Moyenne | Élevé pour le focus et les images. |
| `TV/Home+WideRow.swift` | Variante de rail large et prefetch associé. | Items, artwork ; parent Home / cartes larges. | Moyenne | Moyen. |
| `TV/Home+LiveRow.swift` | Rail live et cartes de chaînes pour les contenus compatibles. | IPTV/Stremio Live ; parent Home/Search / ChannelCard. | Moyenne | Moyen. |
| `TV/PosterLink.swift` | Transforme un item en carte cliquable et ouvre la route appropriée. | `MediaItem`, `openRoute` ; parent rails/grilles / Detail ou lecture. | Moyenne | Élevé. |
| `TV/PosterGrid.swift` | Grille lazy, pagination visuelle et prefetch d’images globalement partagé. | `PosterLink`, cache image ; parent Discover/Catalog/Search/Favourites / cartes. | Élevée | Élevé. |
| `TV/SeeAllCatalogCard.swift` | Carte « voir tout » qui émet `Route.catalog`. | Catalog, route ; parent Home / CatalogBrowse. | Faible | Faible à moyen. |
| `TV/CatalogBrowseView.swift` | Grille paginée d’un catalogue ouvert depuis Home. | Catalog service, PosterGrid ; parent route Catalog / cartes. | Élevée | Élevé. |
| `TV/DiscoverView.swift` | Filtres, catalogues, grille, reload et pagination de Discover. | SK catalogs, préférences ; parent Shell / filtres et PosterGrid. | Élevée | Élevé. |
| `TV/DiscoverView+Filters.swift` | Menus type/addon/catalogue/extras et cible `focusedFilter`. | Manifests, `SectionPills` ; parent Discover / menus. | Élevée | Élevé pour le focus. |
| `TV/SearchView.swift` | `.searchable`, minimum 2 caractères, debounce 500 ms, recherches concurrentes et fusion des sources. | Stremio, IPTV, Twitch ; parent Shell / `SearchResultsGrid`. | Élevée | Élevé. |
| `TV/SearchView+Results.swift` | Sections IPTV, Stremio Live, Twitch et catalogues ; états initial/loading/vide/erreur. | Rails, PosterGrid, states ; parent Search / résultats. | Élevée | Élevé. |
| `TV/SortFilterBar.swift` | Contrôle de tri utilisé notamment par Favoris. | `SectionPills` ; parent Favourites / menus de tri. | Moyenne | Moyen. |
| `TV/FavouritesView.swift` | Grille des favoris, tri et rechargements ; implémenté mais non monté. | Library bridge, PosterGrid ; aucun parent actif / PosterGrid. | Moyenne | Moyen tant que dormant ; élevé si exposé. |

### 2.4 Détail, saisons, épisodes et actions bibliothèque

| Fichier | Responsabilité inspectée | Dépendances ; parents / enfants | Complexité | Risque de régression |
|---|---|---|---|---|
| `TV/DetailView.swift` | Fiche film/série, états, actions, trailer et chargements. | Header/Sections/Load, `PlayFlow` ; parent route / toutes les sections Detail. | Élevée | Élevé. |
| `TV/DetailView+Header.swift` | `HeroHeader` de détail, lecture/reprise/restart/trailer et gate d’interaction. | MediaItem, library, PrimaryPlayButton ; parent Detail / actions header. | Élevée | Élevé. |
| `TV/DetailView+Sections.swift` | Saisons, épisodes, casting et similaires ; changement de saison et choix épisode. | TMDB, EpisodeRail, PersonCard ; parent Detail / rails. | Élevée | Élevé. |
| `TV/DetailView+Load.swift` | SWR meta/TMDB, génération, fusion bibliothèque et progression. | SK meta/library/TMDB ; parent Detail / état de la fiche. | Très élevée | Très élevé. |
| `TV/DetailView+Library.swift` | Favoris, watched/unwatched et notifications de changement. | Library sync, ItemMenu ; parent Detail / actions bibliothèque. | Élevée | Très élevé : données cloud. |
| `TV/DetailSheetCache.swift` | Cache SWR des fiches pour conserver un seed entre ouvertures. | MediaItem/meta ; parent Detail / Header et Load. | Moyenne | Élevé. |
| `TV/EpisodeRail.swift` | Rail lazy des épisodes, sélection, scroll et focus demandé. | EpisodeCard, DetailArrival ; parent Detail / EpisodeCard. | Élevée | Élevé pour le focus. |
| `TV/EpisodeCard.swift` | Carte épisode, image, numéro, progression et action. | MediaCard, artwork ; parent EpisodeRail / PlayFlow. | Moyenne | Moyen à élevé. |
| `TV/SeasonPosterPicker.swift` | Sélecteur visuel de saison déclaré. | Artwork ; aucune référence active trouvée hors déclaration. | Faible | Dormant ; ne pas supprimer sans arbitrage. |
| `TV/PersonCard.swift` | Carte casting avec style de focus, sans destination active. | Artwork distant ; parent Detail / aucune navigation. | Faible | Moyen pour le parcours Remote. |
| `TV/ItemMenu.swift` | Menu contextuel : lecture, favori, watched et retrait du Continue. | Library sync, LastVersions ; parent Detail/Home / actions cloud. | Élevée | Très élevé. |
| `TV/MediaItem.swift` | Modèle UI unifié, types film/série/épisode/live et identifiants Stremio. | SK meta/stream, autres bridges ; parent toutes les vues / Detail et PlayFlow. | Très élevée | Très élevé. |
| `TV/PlaybackModels.swift` | Modèles partagés de lecture et de progression. | Player, PlayFlow ; parent lecture / vues et services. | Élevée | Élevé. |
| `TV/PlayRequest.swift` | Requête de lecture transmise au player. | VersionChoice, MediaItem ; parent PlayFlow / PlayerScreen. | Moyenne | Élevé. |

### 2.5 Versions, résolution des flux et lecteur

| Fichier | Responsabilité inspectée | Dépendances ; parents / enfants | Complexité | Risque de régression |
|---|---|---|---|---|
| `TV/Versions.swift` | État des versions, filtres, reload, preload vide et ouverture d’un flux. | Streams, PlayFlow ; parent Detail/Home / Versions UI. | Très élevée | Très élevé. |
| `TV/VersionsView+UI.swift` | `OptionsPanel`, refresh, filtres resume/addon et liste des flux. | VersionRow, SectionPills, CircleGlassButton ; parent Versions / lignes. | Élevée | Élevé. |
| `TV/VersionRow.swift` | Modèle de ligne et tri/triage d’une version. | StremioStream, StreamTriage ; parent Versions / VersionRowView. | Moyenne | Élevé. |
| `TV/VersionRowView.swift` | Ligne de flux, métadonnées addon et état playable/désactivé. | Buttons, badges ; parent Versions UI / ouverture. | Moyenne | Élevé pour le focus. |
| `TV/PlayFlow.swift` | Résolution du choix, preload de version, overlay d’erreur et ouverture du player. | Versions, PlayerScreen, library ; parent nombreuses vues / Player. | Très élevée | Très élevé. |
| `TV/PlayFlow+Types.swift` | `VersionChoice`, identité UUID et préférences de lecture. | MediaItem, Preferences ; parent PlayFlow / Player. | Élevée | Élevé. |
| `TV/StremioStreamBridge.swift` | Convertit les flux Stremio en choix de lecture UI. | SK streams, MediaItem ; parent Versions/PlayFlow / VersionChoice. | Élevée | Très élevé. |
| `TV/StreamTriage.swift` | Classe et filtre les types de flux pour la présentation. | StremioStream ; parent Versions / lignes. | Moyenne | Moyen à élevé. |
| `TV/PlayerScreen.swift` | Écran player, états de démarrage, chrome, panneaux et actions Remote. | PlayerView/Model, AetherEngine ; parent PlayFlow / PlayerView et panels. | Très élevée | Très élevé. |
| `TV/PlayerScreen+Lifecycle.swift` | Démarrage/arrêt, progression, bibliothèque et cycle de vie. | AetherEngine, library ; parent PlayerScreen / engine et sync. | Très élevée | Très élevé. |
| `TV/PlayerScreen+Panels.swift` | Pistes audio/sous-titres, épisodes et panneaux du player. | Tracks, library ; parent PlayerScreen / sélecteurs. | Très élevée | Très élevé. |
| `TV/PlayerScreen+Skip.swift` | Intro skipping et demande de focus du prochain épisode. | IntroDB, routes ; parent PlayerScreen / DetailArrival. | Élevée | Élevé. |
| `TV/PlayerScreen+Chrome.swift` | Apparition/disparition et état du chrome. | PlayerChromeTypes, Motion ; parent PlayerScreen / contrôles. | Élevée | Élevé pour le focus. |
| `TV/PlayerScreen+Controls.swift` | Commandes play/pause, navigation et actions Remote. | PlayerModel ; parent PlayerScreen / chrome. | Élevée | Très élevé. |
| `TV/PlayerScreen+Gestures.swift` | Gestes et commandes tactiles/Remote additionnelles. | PlayerModel ; parent PlayerScreen / contrôles. | Moyenne | Élevé. |
| `TV/PlayerScreen+Overlays.swift` | Overlays et messages du player. | États player ; parent PlayerScreen / messages. | Moyenne | Élevé. |
| `TV/PlayerChromeTypes.swift` | Types d’état du chrome et des panneaux. | PlayerScreen ; parent player / toutes les extensions. | Moyenne | Élevé. |
| `TV/PlayerView.swift` | Représente la vue du moteur et porte `PlayerModel`. | AetherEngine ; parent PlayerScreen / engine. | Très élevée | Très élevé. |
| `TV/PlayerView+Lifecycle.swift` | `start`, `stop`, `finish`, flush de progression et appel `engine.stop`. | AetherEngine, library ; parent PlayerView / engine. | Très élevée | Très élevé. |
| `TV/PlayerView+Load.swift` | Chargement de la requête et préparation du média. | PlayRequest, engine ; parent PlayerView / Lifecycle. | Élevée | Très élevé. |
| `TV/PlayerView+Skip.swift` | Calcul/application des sauts dans le moteur. | IntroDB, engine ; parent PlayerView / playback. | Élevée | Élevé. |
| `TV/PlayerView+VOD.swift` | Traduit les préférences custom en `VODPlaybackPreferences`, résout `VODPlaybackPolicy` et applique les `LoadOptions`. | Preferences, AetherEngine ; parent PlayerView+Load / engine VOD. | Élevée | Très élevé ; à préserver. |
| `TV/PlayerView+PlaybackPhase.swift` | Traduit les phases moteur en started/paused/waiting et pilote watchdogs ainsi que les logs live. | AetherEngine, LivePlaybackPolicy ; parent engine / PlayerChrome. | Élevée | Très élevé. |
| `TV/PlayerView+Recovery.swift` | Timeouts de startup/stall, échec avec `engine.stop`, retry VOD/live/YouTube et générations de recovery. | AetherEngine, IPTV/YouTube ; parent PlayerScreen / Lifecycle. | Très élevée | Très élevé. |
| `TV/PlayerView+Scrub.swift` | Scrub/swipe/seek, vitesse, previews, lift des sous-titres, pistes et ticks de progression. | AetherEngine, StremioKit, overlay ; parent Chrome/Controls / engine. | Très élevée | Très élevé, dont ST-031 à ST-034. |
| `TV/PlayerExtras.swift` | `StatsOverlay` périodique et délégué PiP avec restauration ou stop du même `PlayerModel`. | AetherEngine, AVKit ; parent PlayerChrome/PiP / engine. | Élevée | Très élevé ; exception PiP de ST-013. |
| `TV/PlayerControlButtons.swift` | `PlayerCapsuleButton`, `PlayerCircleTextButton` et `PlayerFailureCard` avec Retry/Back. | CommandButton, PlayerFocus ; parent PlayerScreen/Chrome / actions. | Moyenne | Élevé pour le focus. |
| `TV/PlayerProgressViews.swift` | Labels de temps, piste de progression/chapitres et overlay de preview du scrub. | PlayerClock/ScrubState ; parent Controls / chrome. | Élevée | Élevé, dont ST-031. |
| `TV/PlayerDelayedContent.swift` | Retarde l’affichage du contenu de chargement de deux secondes avec `.task(id: isLoading)`. | SwiftUI ; parent PlayerScreen/Waiting / loading. | Faible | Moyen. |
| `TV/PlayerWaitingOverlay.swift` | Overlay d’attente/rebuffer avec progression moteur ou freeze frame. | AetherEngine, PlayerDelayedContent ; parent PlayerChrome / waiting. | Moyenne | Élevé. |
| `TV/PlayerScreen+SkipBadge.swift` | Accumule les skips VOD, affiche le badge temporisé et calcule l’heure de fin. | SkipAccumulator, Motion ; parent PlayerChrome / feedback. | Moyenne | Moyen. |
| `TV/PlayerChapterRow.swift` | Bouton de chapitre avec artwork distant ou image moteur chargée par `.task(id: chapter.id)`. | CachedImage, PlayerModel ; parent PlayerPanel / seek. | Moyenne | Élevé. |
| `TV/Shared/SubtitleOverlayView.swift` | `UIView` qui dessine les cues texte/image, leur position, style et lift sans interaction utilisateur. | AetherEngine, UIKit ; parent PlayerModel / rendu des sous-titres. | Très élevée | Très élevé, dont ST-032 à ST-034. |
| `TV/PlayerSupport.swift` | Helpers partagés du player. | Player, MediaItem ; parent plusieurs extensions / helpers. | Moyenne | Moyen. |
| `TV/Tracks.swift` | Sélection et modélisation des pistes audio/sous-titres. | AetherEngine, SK subtitles ; parent panels / engine. | Élevée | Très élevé. |
| `Core/LiveStartupPlan.swift` | Plan de démarrage spécifique au live. | Player live ; parent Player / démarrage engine. | Moyenne | Élevé pour IPTV/live, à préserver pour la VOD. |
| `Core/IntroDBCache.swift` | Cache mémoire/disque, TTL, index LRU et records de segments IntroDB. | IntroDBClient ; parent Client / cache. | Élevée | Élevé ; hors refactor Phase 2C. |
| `Core/IntroDBClient.swift` | Acteur de fetch, déduplication en vol, prefetch, retry/cooldown 429, cache négatif et statistiques. | HTTP, cache, decode, validate ; parent PlayerSkip / IntroDB. | Très élevée | Très élevé, dont ST-035. |
| `Core/IntroDBDecode.swift` | Décode les payloads JSON et les bornes start/end en secondes ou millisecondes. | IntroDBClient/Models ; parent Client / segments. | Moyenne | Élevé, dont ST-035. |
| `Core/IntroDBHTTP.swift` | Protocole HTTP, implémentation URLSession éphémère et mock avec délai. | IntroDBClient ; parent Client / transport. | Moyenne | Élevé. |
| `Core/IntroDBModels.swift` | Segments, requête IMDb/saison/episode, clé de cache, stats et sources de fetch. | Client/Cache/Validate ; parent IntroDB / modèles. | Moyenne | Élevé. |
| `Core/IntroDBQueryResolve.swift` | Normalise les IDs IMDb/Stremio/TMDB et construit les requêtes film/épisode. | MediaItem/PlayerSkip ; parent Player / Client. | Élevée | Très élevé pour les relations d’ID. |
| `Core/IntroDBSkipLogic.swift` | Logique pure de segment visible, consommation et cible de seek. | PlayerScreen+Skip ; parent Chrome / engine. | Faible à moyenne | Élevé pour le skip. |
| `Core/IntroDBValidate.swift` | Normalise les durées, rejette les segments invalides et fusionne les chevauchements/sources. | IntroDBClient/Models ; parent Client / Skip. | Élevée | Très élevé pour les règles de skip. |
| `TV/IntroDB.swift` | Façade UI/application des données IntroDB. | Core IntroDB ; parent Player / Skip. | Moyenne | Élevé. |

### 2.6 Réglages Stremio

| Fichier | Responsabilité inspectée | Dépendances ; parents / enfants | Complexité | Risque de régression |
|---|---|---|---|---|
| `TV/Settings.swift` | Shell des réglages et sélection de page. | `SettingsPage` ; parent Shell / pages de réglages. | Moyenne | Moyen à élevé. |
| `TV/SettingsPage.swift` | Pages playback, audio, subtitles, interface, theme, account, data, etc. | Toutes les pages ; parent Settings / sections. | Faible | Moyen. |
| `TV/SettingsView+Account.swift` | Compte Stremio, déconnexion et informations de session. | Session ; parent Settings / auth. | Moyenne | Élevé. |
| `TV/SettingsView+Addons.swift` | Liste, activation, ajout/suppression et confirmation des addons. | Addon repository/préférences ; parent Account/Settings / manifests. | Élevée | Très élevé. |
| `TV/SettingsView+Playback.swift` | Lecture, prochain épisode et option de preload des versions. | Preferences, PlayFlow ; parent Settings / comportement lecture. | Élevée | Élevé. |
| `TV/SettingsView+Interface.swift` | Langue, accueil, grilles, taille d’affiches et épisodes. | Preferences, HomeCompactLayout ; parent Settings / Home/Search/Discover. | Élevée | Élevé. |
| `TV/SettingsView+Subtitles.swift` | Langues, mémorisation, mode et apparence des sous-titres. | Preferences, Tracks ; parent Settings / Player. | Élevée | Élevé. |
| `TV/SettingsView+Data.swift` | Cache, logs bibliothèque, diagnostic Home et réimport Stremio. | Library, diagnostics ; parent Settings / données locales. | Très élevée | Très élevé. |
| `TV/AddonLocalPrefs.swift` | Préférences locales d’activation des addons. | UserDefaults/Preferences ; parent Addons / catalogues. | Moyenne | Élevé. |
| `TV/TMDBSettings.swift` | Configuration de la clé/du service TMDB. | Preferences, TMDB ; parent Settings / Detail. | Moyenne | Élevé ; aucun secret reproduit ici. |
| `TV/Preferences.swift` | Préférences observables et cache de valeurs. | `PrefKey` ; parent environnement / toutes les vues. | Élevée | Très élevé. |
| `TV/PrefKey.swift` | Clés persistées et accès UserDefaults sous-jacent. | Preferences ; parent préférences / stockage. | Élevée | Très élevé. |

### 2.7 Bridges Stremio, artwork et états partagés

| Fichier | Responsabilité inspectée | Dépendances ; parents / enfants | Complexité | Risque de régression |
|---|---|---|---|---|
| `TV/StremioUIBridge.swift` | Conversions meta/item et décorations communes à l’UI Stremio. | SK meta, MediaItem ; parent Home/Search/Detail / cartes. | Élevée | Très élevé. |
| `TV/StremioLibraryBridge.swift` | Lookup et construction des items bibliothèque, choix d’ID et décorations. | SK library ; parent toutes les vues Stremio / état watched/favori. | Très élevée | Très élevé. |
| `TV/StremioLibraryBridge+Board.swift` | Construction/enrichissement du board bibliothèque. | Library items, meta ; parent Continue/Favourites / grilles. | Élevée | Très élevé. |
| `TV/StremioLibraryBridge+Continue.swift` | Fusion et ordre de Continue watching/Next up. | Library, épisodes ; parent Home / rails Continue. | Très élevée | Très élevé. |
| `TV/StremioLibraryBridge+Episodes.swift` | Relations série/saison/épisode, progression et favori épisode. | Library sync, meta ; parent Detail/Player / épisodes. | Très élevée | Très élevé. |
| `TV/StremioLibraryBridge+Diagnostics.swift` | Diagnostic des données bibliothèque. | Library ; parent Settings Data / logs. | Moyenne | Moyen. |
| `TV/RemoteImage.swift` | `CachedImage`, chargement distant, cache et refresh au retour. | ImageCache, ArtURL ; parent cartes/artwork / image. | Élevée | Élevé. |
| `TV/ImageCache.swift` | Cache mémoire/disque et politique de chargement. | RemoteImage, prefetch ; parent images / artwork. | Élevée | Élevé. |
| `TV/ImageCache+Support.swift` | Calculs de pixels, requêtage et helpers du cache. | ImageCache ; parent RemoteImage/PosterGrid / cache. | Moyenne | Moyen. |
| `TV/ArtURL.swift` | Construction de l’URL d’art et choix de largeur. | Stremio/TMDB/IPTV ; parent RemoteImage / cache. | Moyenne | Élevé pour les images. |
| `TV/ArtWash.swift` | Traitement visuel d’arrière-plan dérivé de l’artwork. | Artwork ; parent Detail/Home / arrière-plan. | Moyenne | Moyen. |
| `DS/RefonteArtworkView.swift` | Cadre, placeholder et contenu de l’artwork. | CachedImage, tokens ; parent MediaCard/Hero / RemoteImage. | Moyenne | Élevé. |
| `TV/CardPreview.swift` | Aperçu enrichi d’une carte, métadonnées et trailer automatique. | AVPlayer, Motion ; parent cartes / trailer. | Élevée | Élevé. |
| `TV/ItemBackdrop.swift` | Arrière-plan de fiche déclaré. | Artwork ; aucun consommateur actif trouvé. | Faible | Dormant. |
| `DS/EnglobedContentStateView.swift` | Bascule loading/empty/error/success avec transition. | Message/skeleton states ; parent Home/Discover/Detail / contenu. | Moyenne | Élevé. |
| `DS/EnglobedMessageStateView.swift` | Message vide/erreur/offline et action Retry. | Tokens, buttons ; parent plusieurs écrans / action utilisateur. | Moyenne | Moyen. |
| `DS/EnglobedOfflineBanner.swift` | Bandeau offline avec action. | Reachability ; parent Search/autres / Retry. | Faible | Faible. |
| `DS/EnglobedSkeletonView.swift` | Brique de skeleton accessible masquée. | Tokens, Motion ; parent RefonteSkeletonGrid / chargement. | Faible | Faible. |
| `DS/RefonteSkeletonGrid.swift` | Grille de skeletons pour Home/Search/Discover/Catalog. | EnglobedSkeletonView ; parent écrans / loading. | Moyenne | Moyen. |

### 2.8 Design System réellement utilisé par les parcours Stremio

| Fichier | Responsabilité inspectée | Dépendances ; parents / enfants | Complexité | Risque de régression |
|---|---|---|---|---|
| `DS/MediaCard.swift` | Carte média, artwork, badges, progression, focus et accessibilité. | Artwork, focus, tokens ; parent PosterLink/rails / carte Stremio. | Très élevée | Très élevé : composant transverse. |
| `DS/Shelf.swift` | Titre de section et rail horizontal lazy ou état vide. | SectionHeader, MessageState ; parent Home/Search / contenus. | Moyenne | Élevé. |
| `DS/SectionHeader.swift` | Titre et accessoire de section. | Typographie ; parent Shelf/Search / titre. | Faible | Moyen. |
| `DS/SourceBadge.swift` | Badge de source avec variantes opaque/transparente. | Tokens, Reduce Transparency ; parent cartes / badge. | Moyenne | Moyen. |
| `DS/HeroHeader.swift` | En-tête de **détail**, pas Hero ajouté à Home. | Artwork, PrimaryPlayButton ; parent Detail / actions. | Très élevée | Très élevé. |
| `DS/PrimaryPlayButton.swift` | Action principale Play/Resume et valeur de progression accessible. | CommandButton ; parent HeroHeader / PlayFlow. | Moyenne | Élevé. |
| `DS/CircleGlassButton.swift` | Bouton circulaire verre, label et état sélectionné. | Glass, focus ; parent Versions/Addons / action. | Moyenne | Élevé si le verre change. |
| `DS/ListRow.swift` | Ligne de réglage/liste, sélection et progression accessible. | Tokens, focus ; parent Settings/Player / lignes. | Élevée | Élevé. |
| `DS/SectionPills.swift` | Sélecteurs à pilules, labels, traits sélectionnés et actions. | Glass, focus ; parent Discover/Versions / filtres. | Élevée | Élevé. |
| `DS/OptionsPanel.swift` | Panneau plein écran avec titre, verre et `onExitCommand`. | Glass ; parent Versions / contenu et fermeture Remote. | Moyenne | Élevé. |
| `DS/ActionMenu.swift` | Définit `ActionMenu.Item`, utilisé par Detail et SectionPills ; la vue `ActionMenu` elle-même n’a que des références de démo trouvées. | Buttons, tokens ; parent Detail/SectionPills / actions ; vue dormante hors démo. | Moyenne | Moyen. |
| `DS/RefonteCommandButtonStyle.swift` | Style des commandes principales/secondaires. | CommandBody, focus ; parent tous les boutons / style. | Moyenne | Élevé. |
| `DS/RefonteCommandButtonBody.swift` | Rendu focused, échelle, matière et Reduce Motion/Transparency. | Tokens, Motion ; parent CommandStyle / bouton. | Élevée | Élevé. |
| `DS/RefonteGlassModifier.swift` | Unique modificateur `englobedGlass`, variantes et fallbacks accessibilité. | Glass natif tvOS 26 ; parent OptionsPanel/SignIn/autres / surface. | Moyenne | Très élevé si modifié globalement. |
| `DS/RefonteGlassVariant.swift` | Variantes regular/clear du verre existant. | RefonteGlassModifier ; parent modificateur / rendu. | Faible | Élevé. |
| `DS/RefontePageTitle.swift` | Titre de page utilisé par Discover, CatalogBrowse, Settings et Favoris dormant. | Typographie ; parent pages / titre. | Faible | Faible. |
| `DS/RefonteProgressBar.swift` | Barre de progression visuelle masquée aux technologies d’assistance. | Tokens ; parent MediaCard/ListRow / progression. | Faible | Moyen. |
| `DS/EnglobedFocusStyle.swift` | Anneau/élévation de focus et Reduce Motion, exposé via `Motion.focusLift` et `Theme+Styles`. | Motion, metrics ; parent Theme+Styles/Motion / focus partagé. | Moyenne | Très élevé. |
| `DS/EnglobedFocusKind.swift` | Types et métriques de focus. | FocusStyle ; parent cartes/contrôles / style. | Faible | Élevé. |
| `TV/Motion.swift` | Durées, springs, apparitions et prise en compte de Reduce Motion. | SwiftUI ; parent cartes/écrans / animations. | Élevée | Élevé. |
| `DS/Tokens/EnglobedDesign.swift` | Fond et accent par défaut, accès aux tokens. | Theme ; parent tout le DS / couleurs. | Faible | Très élevé. |
| `DS/Tokens/EnglobedDesign+Colors.swift` | Textes clairs, focus blanc, erreur et contraste du texte sur accent. | UIKit, ContrastRatio ; parent vues / texte. | Moyenne | Élevé. |
| `DS/Tokens/EnglobedDesign+Layout.swift` | Largeurs de grille, espacements et rayons. | Layout ; parent PosterLink/grilles / dimensions. | Moyenne | Élevé. |
| `DS/Tokens/EnglobedDesign+Materials.swift` | Surface opaque `#1C1F25` et skeleton. | Colors ; parent verre/cartes / surface. | Faible | Élevé. |
| `DS/Tokens/EnglobedDesign+Motion.swift` | Animations conditionnées par Reduce Motion. | Motion ; parent composants / animation. | Faible | Moyen. |
| `DS/Tokens/EnglobedDesign+Typography.swift` | Échelle typographique partagée. | SwiftUI ; parent textes / styles. | Faible | Élevé. |
| `DS/EnglobedTheme.swift` | Thème personnalisable et tokens de couleur. | Preferences ; parent EnglobedDesign / couleurs. | Élevée | Très élevé. |
| `DS/EnglobedMetrics.swift` | Métriques de focus et dimensions. | Focus styles ; parent composants / metrics. | Moyenne | Élevé. |
| `DS/EnglobedColorTokens.swift` | Structure des tokens background/surface/accent/focus. | Theme ; parent Design / palette. | Faible | Élevé. |

Les autres fichiers `Media*Style`, `MediaTheme` ou états legacy du dossier Design System ne sont pas présumés utilisés par Stremio sans référence active. `MediaFocusStyle.swift` est seulement référencé par ces styles legacy et `TransportBar.swift` par la démo dans les références trouvées ; ils ne doivent pas être refactorés dans cette mission. Les extensions Player propres à YouTube, Twitch, Music, Anime ou au zap IPTV ne sont pas non plus présumées actives pour la VOD Stremio.

### 2.9 Package StremioKit

| Fichier | Responsabilité inspectée | Dépendances ; parents / enfants | Complexité | Risque de régression |
|---|---|---|---|---|
| `SK/AddonManifest.swift` | Manifeste addon, ressources, types et catalogues. | Repository/catalogs ; parent Settings/Discover / services. | Élevée | Très élevé. |
| `SK/AddonRepositoryLive.swift` | Installation, persistance et rafraîchissement des addons. | HTTP, manifests ; parent ServicesHost / Session. | Élevée | Très élevé. |
| `SK/AddonURLBuilder.swift` | Construction des URLs de manifest/catalog/meta/stream/subtitles. | Path encoding ; parent tous les services / HTTP. | Élevée | Très élevé. |
| `SK/CatalogServiceLive.swift` | Catalogues, recherche et meta, agrégation des addons et conversion des erreurs en tableaux. | HTTP, manifests, TMDB ; parent Home/Discover/Search/Detail / modèles. | Très élevée | Très élevé. |
| `SK/HomeCatalogFetchPolicy.swift` | Politique et concurrence de chargement des rangées Home. | Catalog service ; parent HomeStore / requêtes. | Élevée | Élevé. |
| `SK/HomeRowsReport.swift` | Rapport de succès/échec par rangée Home. | Home policy/store ; parent Home / Settings Data. | Moyenne | Moyen. |
| `SK/LibraryItem.swift` | Modèle persisté bibliothèque, progression, `removed`, `temp` et watched. | LibrarySync, bridges ; parent toutes les fonctions library / UI. | Très élevée | Très élevé. |
| `SK/LibrarySyncLive.swift` | Pull/push, debounce, disque, board, alias et mutations watched/favori/Continue. | HTTP, disque, LibraryItem ; parent Session / bridges et ItemMenu. | Très élevée | Critique : données locales/cloud. |
| `SK/StreamServiceLive.swift` | Récupération des streams par addon ; erreurs actuellement réduites à `[]`. | HTTP, manifests ; parent Versions / StreamTriage. | Élevée | Très élevé. |
| `SK/StremioAuthModels.swift` | Modèles de lien, utilisateur et erreurs d’authentification. | Auth HTTP ; parent SignIn/Session / auth. | Moyenne | Élevé. |
| `SK/StremioEnvelope.swift` | Décodage des enveloppes de réponse Stremio. | HTTP, services ; parent services / modèles. | Moyenne | Élevé. |
| `SK/StremioHTTPClient.swift` | Transport HTTP, décodage et erreurs API. | Foundation ; parent tous les services / réseau. | Élevée | Très élevé. |
| `SK/StremioISO8601.swift` | Parsing/formatage des dates Stremio. | Modèles ; parent meta/library / dates. | Faible | Moyen. |
| `SK/StremioMeta.swift` | Méta film/série/épisode, vidéos et relations d’ID. | Catalog/TMDB/bridges ; parent Detail/Home / MediaItem. | Très élevée | Très élevé. |
| `SK/StremioPathEncoding.swift` | Encodage des identifiants dans les chemins d’URL. | URLBuilder ; parent services / réseau. | Moyenne | Élevé. |
| `SK/StremioServices.swift` | Protocoles et façade des services Stremio. | ServicesHost ; parent Session / implementations live. | Élevée | Très élevé. |
| `SK/StremioStream.swift` | Modèle de stream, sous-titres et métadonnées de flux. | StreamService/bridge ; parent Versions / PlayFlow. | Élevée | Très élevé. |
| `SK/StremioSubtitle.swift` | Modèle de piste de sous-titre. | SubtitleService/Tracks ; parent Player / pistes. | Moyenne | Élevé. |
| `SK/SubtitleServiceLive.swift` | Récupération des sous-titres ; erreurs actuellement réduites à `[]`. | HTTP, streams ; parent Player / Tracks. | Élevée | Très élevé. |
| `SK/TMDBClient.swift` | Requêtes TMDB et erreurs. | HTTP, settings ; parent Detail / episodes/meta. | Élevée | Élevé. |
| `SK/TMDBClient+Cache.swift` | Cache des réponses TMDB. | TMDBClient ; parent Detail / chargement. | Moyenne | Élevé. |
| `SK/TMDBClient+Helpers.swift` | Helpers de requête et mapping TMDB. | TMDBClient/Models ; parent Detail / meta. | Moyenne | Moyen à élevé. |
| `SK/TMDBModels.swift` | Modèles de réponse TMDB. | TMDBClient/StremioMeta ; parent services / UI. | Élevée | Élevé. |
| `SK/WatchedBitfield.swift` | Encodage compact de l’état vu des saisons/épisodes. | LibraryItem/bridge ; parent library / Detail. | Élevée | Très élevé. |

### 2.10 Top Shelf, ressources et frontière AetherEngine

| Fichier | Responsabilité inspectée | Dépendances ; parents / enfants | Complexité | Risque de régression |
|---|---|---|---|---|
| `./TV/Shared/TopShelfStore.swift` | Fournit les contenus Continue/Next up au Top Shelf. | Library bridge ; parent extension Top Shelf / ContentProvider. | Élevée | Élevé. |
| `./TV/TopShelf/ContentProvider.swift` | Section Top Shelf et deep links vers item/play. | TopShelfStore, DeepLink ; parent tvOS / Shell. | Moyenne | Élevé. |
| `Packages/AetherEngineFeatures/Package.swift` | Déclare la dépendance AetherEngine `exact: 7.85.0` et tvOS 26.6. | Package manager ; parent Player / engine. | Faible | Critique si modifié hors mission. |
| `Packages/AetherEngineFeatures/Sources/AetherEngineFeatures/AetherEngineFeatures.swift` | Réexporte AetherEngine et expose les composants optionnels compilés. | AetherEngine ; parent PlayerView / engine. | Faible | Très élevé. |
| Assets et ressources | Aucun asset d’image Stremio/addon/TMDB dédié trouvé dans `TV`. Les affiches viennent du réseau ; les icônes utilisent SF Symbols et les tokens/composants partagés. `Logo.imageset` est générique, pas un asset Stremio spécifique. | RemoteImage, Design System ; parent cartes/écrans / visuel. | Variable | Ne pas ajouter de nouveaux assets sans besoin validé. |

Le code source d’AetherEngine est une dépendance externe : son fonctionnement interne n’a pas été audité. La frontière inspectée est `PlayerView`/`PlayerModel` et les appels `start`, `stop`, `finish` et de pistes.

## 3. Inventaire des écrans et parcours réels

| Écran/parcours | État | Point d’entrée | Résultat |
|---|---|---|---|
| Connexion Stremio | Actif si aucune session | `TVApp` selon `session.stage` | QR code, polling, retry, expiration ou mode invité. |
| Accueil Stremio | Actif | Place `.home` | Continue/Next up/Upcoming puis catalogues ; pas de Hero. |
| Catalogues / voir tout | Actif | `SeeAllCatalogCard` → `Route.catalog` | Grille paginée CatalogBrowse. |
| Discover | Actif | Place `.discover` | Filtres type/addon/catalogue/extras et grille paginée. |
| Recherche | Actif et transverse | Place `.search`, `.searchable` | Résultats IPTV, Stremio Live, Twitch et catalogues. |
| Détail film | Actif | `Route.item` depuis carte/deep link | Meta, actions, casting, similaires, lecture. |
| Détail série | Actif | `Route.item` | Meta, saisons, épisodes, progression, actions. |
| Saisons et épisodes | Actifs dans Detail | Sélecteur de saison et `EpisodeRail` | Chargement TMDB et lecture d’un épisode. |
| Bibliothèque / favoris dans Detail | Actif | Actions Header/ItemMenu | Favori, watched/unwatched et état de progression. |
| Continue watching / Next up | Actif | Home et Top Shelf | Reprise, suppression via ItemMenu, deep links. |
| Favoris (écran dédié) | Implémenté, inaccessible | Aucune route/montage actif | `FavouritesView` dormant. |
| Historique / Activity | Implémenté, inaccessible | Aucune route/montage actif | `ActivityView` dormant ; pas d’autre écran History actif trouvé. |
| Sources et addons | Actif | Settings Account/Addons | Activation, ajout, suppression, manifests. |
| Sélection des flux | Actif | Detail/Home/PlayFlow → Versions | Filtres, resume/restart, choix du stream. |
| Sous-titres | Actif | Settings Subtitles et panneaux Player | Préférences puis choix de piste pendant la lecture. |
| Lecteur VOD/live | Actif | `VersionChoice` via `.playFlow` | Chargement, lecture, chrome, pistes, prochain épisode. |
| Réglages Stremio | Actif | Places Account/Settings | Compte, addons/TMDB, playback, interface, sous-titres, données. |
| Top Shelf | Actif via l’extension tvOS | Continue/Next up système | Ouverture fiche ou lecture par deep link. |
| Profils locaux | Aucun écran actif trouvé | — | Aucun sélecteur à ajouter ; `Session.asking`/`askWho` n’a pas de consommateur UI trouvé. |

## 4. Analyse UX/UI par écran

### 4.1 Connexion Stremio

1. **Fonction et entrée :** lier un compte Stremio par QR code ou continuer sans compte ; `TVApp` monte `StremioSignInView`.
2. **Structure et hiérarchie :** `ZStack` avec `WelcomeBackground`, puis titre, instruction, QR, statut, erreur et deux commandes dans un panneau verre centré.
3. **Siri Remote/focus :** un `focusScope`, `prefersDefaultFocus` sur Réessayer si expiré sinon sur « Continue without Stremio » ; les boutons utilisent le style de commande existant.
4. **États :** `creating` alimente le QR loading ; `code` affiche l’attente ; `expired` et `error` affichent les échecs ; succès par `session.signIn`. Le polling est annulé à la disparition et recréé par `.task(id: retryToken)`.
5. **Transition :** le panneau utilise `.glassEffectTransition(.materialize)` ; le succès change le stage de session et donc l’écran racine.
6. **UX/UI :** parcours clair et sans profil local. Le texte d’aide du mode invité mentionne le player YouTube, ce qui est exact pour ce mode mais ne décrit pas toutes les limites d’un usage sans Stremio ; libellé à arbitrer, pas un bug démontré. Accessibilité du QR et focus après expiration à recetter.

### 4.2 Accueil Stremio

1. **Fonction/entrée :** retrouver la reprise et parcourir les catalogues ; Place `.home`.
2. **Structure :** `HomeView` délègue l’état à `HomeStore`, le contenu à `ScreenContentState` puis `Home+Stack` ; rails paresseux et cartes.
3. **Hiérarchie :** Continue watching fusionné ou séparé selon `mergeNextUp`, Next up, Upcoming, catalogues ; aucun Hero principal.
4. **Remote/focus :** cartes `.card`, rails horizontaux et navigation vers Detail ; le Shell possède un gate d’interaction, mais Home lance aussi des tâches locales d’ouverture.
5. **États :** skeleton par rangée, état global vide/erreur, rapport détaillé des rangées et rechargement au retour/changement watched.
6. **Transitions :** navigation dans le `NavigationStack` Home ; player via `PlayFlow` ; conservation du path par place.
7. **Problèmes :** ST-001 pour le retrait du Continue, ST-009 pour les ouvertures concurrentes, ST-021 pour les tailles, ST-023 pour le prefetch et ST-026 pour le fallback de lecture. Ne pas ajouter de Hero ni dupliquer Continue.

### 4.3 Discover et Catalogue

1. **Fonction/entrées :** Discover par la sidebar ; Catalogue par « voir tout » sur Home.
2. **Structure :** filtres dans `DiscoverView+Filters`, grille `PosterGrid`, chargements dans `DiscoverView` ; CatalogBrowse est plus simple avec un `task(id: catalog.id)`.
3. **Hiérarchie :** filtres au-dessus d’une grille dominante d’affiches ; skeletons initiaux et de pagination.
4. **Remote/focus :** menus à pilules et grille ; Discover stocke `focusedFilter`.
5. **États :** Discover distingue globalement loading, offline, empty et `loadError` ; CatalogBrowse affiche skeleton puis empty, sans état d’erreur distinct.
6. **Transitions :** changement de filtres recharge la grille ; CatalogBrowse est poussé dans le path.
7. **Problèmes :** ST-004 (course reload/more), ST-005 (offset/déduplication), ST-010 (erreur réseau transformée en vide), ST-015 (cible de focus conditionnelle), ST-021 (largeurs différentes de Home/Search).

### 4.4 Recherche

1. **Fonction/entrée :** recherche transverse par `.searchable`, à partir de deux caractères.
2. **Structure :** `SearchView` temporise 500 ms, lance Stremio/Twitch/IPTV concurremment, décore les metas avec la bibliothèque puis fusionne ; `SearchResultsGrid` sépare les sources.
3. **Hiérarchie :** rails Live TV, Channels et Twitch seulement s’ils sont non vides, puis Movies/Shows/autres ou grille combinée selon `combineSearch`.
4. **Remote/focus :** `focusScope` et default focus sur Search ; chaque rail et la grille ont des `focusSection`.
5. **États :** SWR conserve les anciens résultats pendant la frappe ; initial, skeleton, empty, offline et erreur sont prévus. Le filtre `!$0.isChannel` ne supprime pas les lives Stremio : `isChannel` concerne IPTV et `isStremioLive` est filtré séparément.
6. **Transitions :** live vers `VersionChoice`, catalogue vers Detail via `PosterLink`.
7. **Problèmes :** ST-003 peut laisser le skeleton après retour à un caractère ; ST-010 masque une partie des erreurs de sources ; ST-021 réutilise le layout compact Home.

### 4.5 Détail film et série

1. **Fonction/entrée :** consulter les métadonnées et agir sur un titre ; `Route.item`, carte, deep link ou fallback de lecture.
2. **Structure :** `DetailView` compose Header, Sections, Load et Library ; `DetailSheetCache` fournit un seed SWR.
3. **Hiérarchie :** `HeroHeader` de détail dominant, actions principales, puis saisons/épisodes, casting et similaires. Ce Hero appartient à Detail et ne remet pas en cause l’absence de Hero Home.
4. **Remote/focus :** PrimaryPlayButton et commandes, menu contextuel, rails d’épisodes/casting/similaires ; header protégé par `InteractionGate`, épisodes avec tâche directe.
5. **États :** loading avec seed, erreur avec Retry, contenu partiel SWR ; library et TMDB enrichissent progressivement la fiche.
6. **Transitions :** trailer et player en `.fullScreenCover` ; Versions via `PlayFlow` ; retour dans le path existant.
7. **Problèmes :** ST-006 (ancienne saison), ST-007 (progression film), ST-011 (alias d’ID), ST-017 (focus prochain épisode), ST-020/ST-030 (casting), ST-001/ST-012 (actions bibliothèque).

### 4.6 Versions et sélection des flux

1. **Fonction/entrée :** choisir une source vidéo après Play/Resume ; ouvert depuis Detail, Home ou deep link.
2. **Structure :** `VersionsView` possède rows/error/opening ; `VersionsView+UI` compose `OptionsPanel`, refresh, SectionPills et VersionRowView.
3. **Hiérarchie :** panneau flottant, filtres resume/addon puis liste des flux et métadonnées addon.
4. **Remote/focus :** `onExitCommand` du panel, default focus calculé depuis `defaultVersionID`, lignes non playable désactivées.
5. **États :** chargement, rows vides, erreur, opening et refresh ; certaines erreurs de flux sont transformées en liste vide en amont.
6. **Transitions :** `.fullScreenCover`, puis ouverture AetherEngine ; refresh et ouverture utilisent des `Task` locales.
7. **Problèmes :** ST-008 (échec silencieux), ST-009 (double ouverture/reload), ST-010 (erreur=vide), ST-016 (focus initial/asynchrone), ST-018 (glass-on-glass), ST-014 (preload sans effet).

### 4.7 Lecteur et sous-titres

1. **Fonction/entrée :** lire le `PlayRequest` résolu par PlayFlow.
2. **Structure :** `PlayerScreen` et ses extensions entourent `PlayerView`/`PlayerModel` ; chrome, contrôles, gestes, panneaux, skip et overlays sont séparés.
3. **Hiérarchie :** vidéo dominante, chrome temporairement visible, panneaux secondaires pour audio/sous-titres/épisodes.
4. **Remote/focus :** commandes play/pause, navigation, panneaux et prochain épisode ; les détails du focus engine nécessitent une recette physique.
5. **États :** chargement différé, timeout de startup avec stop moteur et Retry dans `PlayerView+Recovery`, lecture, waiting/rebuffer, chrome, erreurs et fin ; progression synchronisée avec la bibliothèque.
6. **Transitions :** ouverture/fermeture de cover, épisode suivant et retour Detail avec `DetailArrival.focusNextEpisode`.
7. **Problèmes :** ST-011/ST-012 (état bibliothèque), ST-013 (stop VOD à la disparition), ST-017 (focus suivant), ST-010 (sous-titres erreur=vide), ST-031 (preview de scrub obsolète), ST-032 à ST-034 (accessibilité du lift et des cues), ST-035 (décodage IntroDB mis en cache comme vide). Ne pas modifier le moteur ou les règles de lecture dans cette phase.

### 4.8 Continue watching, Favoris et Activity

- **Continue watching :** actif sur Home et Top Shelf. Sa suppression est liée à `LibrarySyncLive.removeFromContinueWatching`, dont la sémantique `removed` doit être confirmée avant tout patch (ST-001).
- **Favoris :** `FavouritesView` propose tri et PosterGrid, mais n’est monté nulle part (ST-002). Avant toute exposition, corriger le tri `.added/.released/.rating` qui ne compare pas les valeurs correspondantes (ST-027) et les états loading/error absents (ST-028).
- **Activity :** `ActivityView` groupe les entrées par jour et par série, mais n’est pas monté (ST-002). Son texte vide est `.focusable()` sans action (ST-029).
- **Décision :** ne supprimer aucun de ces écrans et ne pas les exposer sans validation produit. Ne pas créer un nouvel accueil pour les rendre visibles.

### 4.9 Réglages Stremio

1. **Fonction/entrée :** Account et Settings dans le Shell.
2. **Structure :** pages séparées pour compte/addons, playback, interface, sous-titres et données ; composants `ListRow`, boutons et panneaux existants.
3. **Hiérarchie :** réglages groupés par univers, sans fusion des univers.
4. **Remote/focus :** lignes et boutons focusables ; suppression addon avec Cancel puis action destructive.
5. **États :** préférences observables pour la plupart des réglages ; certaines valeurs statiques sont relues dans des bodies (ST-024). Logs et diagnostic Home disponibles dans Data.
6. **Transitions :** navigation dans Settings, panneaux de confirmation/diagnostic.
7. **Problèmes :** ST-014 expose un preload sans implémentation ; ST-024 pour les accès UserDefaults ; toute modification des données/réimport est hors périmètre.

## 5. Analyse SwiftUI, performance et accessibilité

### 5.1 Architecture et propriétés

- Les écrans principaux concentrent responsabilités et concurrence : `DetailView+Load`, `DiscoverView`, `Versions.swift`, `PlayFlow.swift`, `PlayerScreen+Lifecycle` et `StremioLibraryBridge+Episodes`. Une extraction n’est recommandée que si elle isole une responsabilité ou une identité asynchrone, pas pour réduire mécaniquement les lignes.
- `@Environment(Session.self)` et `@Environment(Preferences.self)` évitent beaucoup de passages de dépendances. Les `@State` locaux pilotent néanmoins des tâches qui peuvent survivre à un changement de requête ; les gardes doivent porter sur une génération complète, pas seulement sur un booléen `loading`.
- `@FocusState` est utilisé localement pour les épisodes/filtres, tandis que `DetailArrival.focusNextEpisode` transporte une demande globale. Toute centralisation supplémentaire serait structurante et soumise à validation.
- Les modificateurs conditionnels et les multiples extensions de Player augmentent le coût de revue. Ne pas fusionner ces fichiers pendant un lot UX.
- Les accès statiques à UserDefaults dans `ItemMenu`, `PlayFlow`, `PlayFlow+Types` et `SettingsView+Addons` contredisent la règle du dépôt (ST-024). Ils sont distincts des `prefs.flag` adossés au cache observable `Preferences.custom`.

### 5.2 Identité et recalculs

- `ForEach(row.items)`, `ForEach(items)` et les grilles supposent des `Identifiable` uniques. La déduplication après pagination est incomplète dans Discover/Catalog et absente dans certains mappings Home : ST-005.
- `VersionChoice.id` est un UUID. Réaffecter un choix crée une nouvelle identité, ce qui est utile pour ouvrir une cover mais impose de borner les doubles tâches : ST-009.
- Les changements de saison, de filtres et de terme de recherche doivent invalider toutes les tâches précédentes. Les gardes actuelles sont partielles : ST-003, ST-004 et ST-006. Dans le scrub, la réponse de preview ne vérifie pas non plus que `previewWanted` correspond toujours aux secondes demandées : ST-031.
- Les notifications `watchStateChanged` lancées dans des `Task` non structurées peuvent publier après disparition ou dans le désordre : ST-025. `RemoteImage.refreshOnReturn` avec `.task(id:)` est le pattern à privilégier.

### 5.3 Performance — risques, pas mesures

- Les rails/grilles utilisent des conteneurs lazy et les images passent par un cache avec downsampling : base saine.
- `PosterGrid` partage une `static var task` de prefetch entre tous les rails ; toute grille peut annuler le prefetch d’une autre (ST-023). Aucun gain ou ralentissement n’est mesuré.
- Home borne sa concurrence et Detail met en cache les fiches ; Discover/Catalog/Versions doivent surtout corriger les requêtes concurrentes avant toute optimisation visuelle.
- Les trailers automatiques ajoutent un `AVPlayer` par aperçu potentiel. Leur politique Reduce Motion est déficitaire (ST-019), mais le nombre de players actifs et l’impact mémoire doivent être mesurés avec Instruments plus tard.
- Aucun chiffre de FPS, mémoire, temps de chargement ou réseau n’est affirmé dans cet audit.

### 5.4 Accessibilité

**Déjà présent :** labels de cartes et boutons principaux, valeurs de progression, traits sélectionnés, contenu des panneaux combiné/contenu, skeletons et artwork décoratif masqués, Reduce Motion dans les styles de focus et animations, Reduce Transparency et Increase Contrast dans le verre et plusieurs composants.

**Défauts démontrés :** trailer automatique qui ignore Reduce Motion (ST-019), cartes casting focusables sans action (ST-020), texte vide Activity focusable sans action mais dormant (ST-029), animation de lift des sous-titres qui ignore Reduce Motion (ST-032). Le rendu UIKit des cues n’expose pas de représentation accessible et sa taille ne lit pas Dynamic Type ; l’impact VoiceOver/Dynamic Type reste à recetter (ST-033/ST-034).

**À recetter, sans les déclarer bugs :** ordre VoiceOver des rails et overlays, annonce des changements asynchrones, lisibilité à distance des textes tertiaires sur artwork, Dynamic Type dans les cartes à largeur fixe, contraste réel des badges sur images, Reduce Transparency sur chaque surface et restauration du focus VoiceOver après fermeture. Les couleurs de tokens ne constituent pas une mesure de contraste du rendu final.

## 6. Analyse focus et navigation

### 6.1 Ce qui est sain

- Un `NavigationStack` par `Place` conserve les paths et évite un accueil consolidé.
- La sidebar native est le point d’entrée permanent.
- Les covers plein écran et `OptionsPanel.onExitCommand` fournissent des sorties Remote explicites.
- Les gates du Shell limitent certaines doubles interactions et les deep links peuvent être annulés.

### 6.2 Risques à corriger ou recetter

- **Filters Discover :** un menu focalisé peut disparaître sans réconciliation de `focusedFilter` (ST-015, R/H).
- **Versions :** le default focus peut viser une ligne non playable ou ne pas être réconcilié à l’arrivée des rows (ST-016, R/H).
- **Épisode suivant :** un Bool global, un `scrollTo` et une affectation de focus sont enchaînés dans un rail lazy ; une navigation interrompue peut laisser une demande ancienne (ST-017, R/H, déjà signalé en Phase 2A).
- **PlayFlow error :** overlay auto-dismissé sans politique de focus dédiée ni `onExitCommand` (ST-022, R/H, déjà signalé en Phase 2A).
- **Casting :** arrêts Remote sans action (ST-020, D).
- **Player VOD :** la disparition n’appelle pas `model.stop()` hors channel ; le comportement réel dépend du cycle de cover et des appels `finish` (ST-013, R/H).
- **Double ouverture :** `.disabled(opening != nil)` ne protège pas avant le début d’une `Task` et `open` n’a pas de garde propre (ST-009, R/H).

Il ne faut pas ajouter des `DispatchQueue.main.asyncAfter` pour « réparer » le focus. Corriger d’abord l’identité de la cible et le cycle de vie ; toute réassertion globale ou nouveau système de routes de focus requiert une proposition séparée.

## 7. Audit Design System et Liquid Glass

### 7.1 Fondations

| Élément | Constat statique | Recommandation |
|---|---|---|
| Couleurs | Les défauts correspondent à `#0B0D10`, `#1C1F25`, `#9F92FF`, focus blanc et textes clairs. | Réutiliser les tokens ; ne pas introduire de couleurs Stremio parallèles. |
| Typographie | Échelle centralisée, titres de section et textes secondaires réutilisés. | Harmoniser seulement les écarts démontrés à l’écran ; recetter Dynamic Type. |
| Espacements/rayons | Tokens de layout et métriques partagés. | Ne pas créer de valeurs locales supplémentaires sans raison. |
| Cartes/affiches | `MediaCard` domine et porte focus, badges, progression et accessibilité. | Préserver la dominance des affiches ; pas de verre sur les posters. |
| Boutons/badges | CommandButton, CircleGlassButton, SourceBadge et SectionPills existants. | Composer ces composants avant toute nouvelle abstraction. |
| États | ContentState, MessageState, OfflineBanner et skeletons existants. | Étendre les états d’erreur fonctionnels avant de changer leur apparence. |
| Transitions | Motion prend globalement en compte Reduce Motion, sauf le trailer automatique. | Corriger ST-019 sans supprimer le réglage de trailer existant. |

### 7.2 Liquid Glass : opportunités et limites

- **Constat :** Versions empile le verre d’`OptionsPanel`, un `CircleGlassButton` et des `SectionPills` elles-mêmes verre (ST-018). C’est une hiérarchie de surfaces contraire aux règles du dépôt ; le rendu exact reste à recetter.
- **Correction proposée :** conserver une surface verre pour le panneau, rendre les contrôles enfants plain/opaques avec les styles existants. Bénéfice : lisibilité, focus blanc plus net et moins de superposition de matériaux. Risque : changement visuel transverse si les composants partagés sont modifiés ; préférer une variation locale d’apparence.
- **Menus contextuels/panneaux :** utiliser `OptionsPanel`, `ActionMenu` et `englobedGlass` existants. Ne pas créer un nouveau modifier.
- **Contrôles secondaires :** le verre est pertinent pour une action flottante isolée, pas pour chaque ligne de flux ou chaque pilule dans un panneau déjà verre.
- **Sélecteurs et overlays :** privilégier une surface et une hiérarchie opaque/verre claire. Pas de container global verre autour de l’écran.
- **Sidebar et rails :** ne pas appliquer de verre à toute la sidebar ou à tous les rails. Les affiches doivent rester directement lisibles.
- **Transitions :** `.glassEffectTransition(.materialize)` est déjà utilisé à la connexion ; toute généralisation doit être recettée avec Reduce Motion/Transparency.

Pour chaque évolution future : problème utilisateur, composant, bénéfice, approche SwiftUI et risque devront être documentés dans le lot concerné. Aucune nouvelle abstraction de verre n’est justifiée par les constats actuels.

## 8. Analyse fonctionnelle et risques métier

### 8.1 Addons, catalogues et métadonnées

Les manifests pilotent les catalogues, types, metas, streams et sous-titres. Home possède une politique de concurrence et un rapport par rangée ; Discover/Catalog/Search n’ont pas un équivalent aussi explicite. Les services transforment plusieurs erreurs en `[]`, ce qui empêche l’UI de distinguer vide et échec (ST-010). Toute évolution des protocoles StremioKit est un changement de contrat à valider séparément.

### 8.2 Identifiants et relations film/série/épisode

`StremioMeta` et `LibrarySyncLive.item(matching:)` contiennent déjà une logique d’alias tt/tmdb et d’ancres. Plusieurs chemins utilisent pourtant un lookup exact `library.item(id:)` puis choisissent un ID de bibliothèque différent (ST-011). Le risque est une duplication tt/tmdb et une progression/watched divisée, conditionnelle aux identifiants réellement renvoyés par les addons.

Les épisodes dépendent de la série, du numéro de saison et de TMDB. La course ST-006 peut associer visuellement les épisodes d’une ancienne saison à la nouvelle. Les mappings doivent préserver les identifiants stables et ne pas dédupliquer par titre.

### 8.3 Bibliothèque, favoris, historique et reprise

`LibrarySyncLive` persiste localement puis pousse au cloud avec debounce. `removed` filtre le board et sert aussi de favori dans le bridge ; `temp` est décodé mais aucun usage actif n’a été trouvé. `markWatched`, `markUnwatched`, `setInLibrary` et `removeFromContinueWatching` modifient ce champ selon des sémantiques à clarifier. ST-001 ne doit donc pas être corrigé par une suppression naïve d’affectation.

Les erreurs de push/disque sont avalées et les notifications UI de succès sont inconditionnelles (ST-012). C’est un risque de divergence local/cloud, pas une perte de données démontrée. La progression film conserve d’anciennes valeurs optionnelles après reset (ST-007).

### 8.4 Streams, sous-titres et AetherEngine

La résolution des streams et des sous-titres aboutit à Versions/Tracks puis AetherEngine. Les tableaux vides peuvent représenter une vraie absence de source ou une erreur réseau/JSON. L’UI ne doit pas promettre « aucune version » sans connaître cette distinction.

La frontière moteur est sensible : `PlayerView+VOD.swift` applique `VODPlaybackPolicy`, `PlayerView+Recovery.swift` gère timeout/retry et `PlayerModel.stop()` flush la progression puis appelle `engine.stop`. ST-013 demande une recette du cycle de vie et une validation produit avant modification, en préservant PiP/Music et les spécificités live. Dans IntroDB, un décodage 2xx invalide est transformé en tableau vide puis mis en cache négatif (ST-035). Aucun changement de partage engine, de règle de reprise ou de skip n’est proposé dans cette mission.

### 8.5 Concurrence et annulation

Les défauts récurrents sont des tâches non structurées, des booléens `loading` partagés entre reload/more et des gardes qui ne couvrent pas toute la requête. La correction doit utiliser l’annulation structurée (`.task(id:)`), une génération ou une identité complète catalogue+extras+saison+terme, et une vérification après chaque await. Cela ne justifie pas une réécriture générale des stores.

## 9. Registre des problèmes priorisés

Les corrections sont des **propositions**. Les niveaux D/R/H/P indiquent précisément ce qui est établi. « Latent » concerne un défaut dans un écran actuellement non exposé.

### 9.1 Candidats P0 et problèmes fonctionnels majeurs

| ID | Pri. | Preuve | Écran / référence | Description, conséquence et cause probable | Correction proposée |
|---|---|---|---|---|---|
| **ST-001** | **P0 conditionnel** | **D + P** | Detail/Home ; `TV/Sources/ItemMenu.swift:181-187`, `Packages/StremioKit/Sources/StremioKit/LibrarySyncLive.swift:45-50,244-282`, `TV/Sources/StremioLibraryBridge+Episodes.swift:376,389` | « Remove from continue watching » écrit aussi `removed = true`, qui filtre le board et détermine `isFavorite`. **Conséquence si cette sémantique est confirmée :** perte du favori/bibliothèque et push cloud. **Cause :** progression et inclusion bibliothèque partagent un champ ; `temp` est décodé sans usage actif trouvé. | Confirmer `removed`/`temp` avec le comportement Stremio ; séparer réinitialisation de progression et inclusion bibliothèque ; préserver favori et état cloud ; fixtures et recette cloud avant patch. |
| **ST-002** | **P0 si parcours attendus, sinon arbitrage P** | **D + P** | Favoris/Activity ; `TV/Sources/FavouritesView.swift:5`, `TV/Sources/Places.swift:82`, `TV/Sources/MainViewContent+Navigation.swift:75-86`, `TV/Sources/NavigationRoutes.swift:7-12,81-94` | Les types sont implémentés mais aucun montage/route ne les expose ; `Home+Stack.swift:41` indique « Pas de bouton Activity ici ». **Conséquence :** aucun parcours Remote ne les atteint s’ils sont attendus. **Cause :** écrans non raccordés au Shell. | Arbitrer si ces écrans doivent être exposés et où, en réutilisant l’existant. Ne pas les supprimer ni les monter automatiquement. |
| **ST-003** | P1 | **D** | Recherche ; `TV/Sources/SearchView.swift:54-57,63-65`, `TV/Sources/SearchView+Results.swift:32-49` | Après une recherche active, revenir à moins de 2 caractères retourne sans remettre `searching = false` ; l’ancienne tâche annulée ne réinitialise pas le nouvel état. **Conséquence :** skeleton potentiellement indéfini. **Cause :** garde courte hors du `defer` et absence de génération d’état explicite. | Réinitialiser l’état pour chaque génération/requête courte ; seule la tâche courante peut terminer `searching`. |
| **ST-004** | P1 | **D** | Discover ; `TV/Sources/DiscoverView.swift:145,170-173,256-260,284-307` | `more()` non structuré et `reload()` refusé pendant `loading`. **Conséquence :** changement de filtre peut empêcher le nouveau reload puis laisser l’ancien `more()` publier avec les anciens extras. **Cause :** booléen partagé et garde après await limitée au catalogue. | Identité complète catalogue+extras, annulation/génération pour reload et more, garde après chaque await. |
| **ST-005** | P1 | **D algorithme + R déclencheur** | Discover/Catalog/Home ; `TV/Sources/DiscoverView.swift:287,306`, `TV/Sources/CatalogBrowseView.swift:71-83`, `TV/Sources/Home+Load.swift:186-192`, `TV/Sources/ItemRow.swift:41` | `skip = items.count` est calculé après déduplication alors que l’offset serveur doit compter le brut récupéré ; les doublons internes à la page ne sont pas filtrés. **Conséquence :** répétitions, offset incorrect, arrêt de pagination ou IDs dupliqués dans `ForEach`. **Cause :** offset et identité UI dérivés des items uniques affichés. | Conserver un offset brut par requête ; dédupliquer par ID stable en préservant le premier avant publication SwiftUI. |
| **ST-006** | P1 | **D** | Detail série ; `TV/Sources/DetailView+Sections.swift:20-24`, `TV/Sources/DetailView+Load.swift:318-346,355-369` | Le chargement capture `seasonNumber` mais après await ne vérifie que la génération globale et l’annulation, pas la saison courante. **Conséquence :** ancienne réponse TMDB peut écraser les épisodes de la nouvelle saison. **Cause :** identité de requête incomplète dans `loadEpisodes` et `mergeTMDBEpisodesIfNeeded`. | `.task(id: season?.id)` ou génération par saison et garde d’identité après chaque await, y compris dans la fusion. |
| **ST-007** | P1 | **D** | Detail film ; `TV/Sources/DetailView+Load.swift:219-231`, `Packages/StremioKit/Sources/StremioKit/LibrarySyncLive.swift:257-264` | La branche film ne remet pas `playbackPositionTicks`/`playedPercentage` à `nil` lorsque le nouvel état est à zéro, contrairement à la branche série. **Conséquence :** ancien Resume/pourcentage après unwatched/reset. **Cause :** affectations conditionnelles sans branche else explicite. | Affecter les optionnels dans tous les cas et revoir le cas `lib == nil`. |
| **ST-008** | P1 | **D** | Versions ; `TV/Sources/Versions.swift:132-150` | Dans `guard let request else`, seules les références YouTube définissent une erreur ; les autres échecs retournent sans message. **Conséquence :** clic sans retour ni Retry. **Cause :** branche d’erreur limitée à un cas particulier. | Ajouter un état d’erreur générique avec Retry sans changer la résolution des flux. |
| **ST-009** | P1 | **R/H** | Versions/Detail/Home ; `TV/Sources/VersionsView+UI.swift:31-34,83-100`, `TV/Sources/Versions.swift:33,132-136`, `TV/Sources/PlayFlow+Types.swift:17-24`, `TV/Sources/DetailView+Header.swift:106-126`, `TV/Sources/DetailView+Sections.swift:31-34` | Ouverture lancée dans une Task avant que `.disabled` ne s’applique, pas de garde `opening == nil` dans `open`, refresh sans génération et UUID de choix renouvelé. **Conséquence possible :** doubles résolution/ouverture ou publications anciennes ; épisodes/Home contournent certains gates. **Cause :** protection réactive plutôt que garde synchrone et tâches non bornées. | Borner open/reload par état et génération, appliquer le gate existant aux chemins équivalents ; recetter les doubles clics. Ne pas déclarer un double player observé. |
| **ST-010** | P1 | **D** | Catalogues/Search/Versions/Player ; `Packages/StremioKit/Sources/StremioKit/StreamServiceLive.swift:50-72`, `SubtitleServiceLive.swift:31-41`, `CatalogServiceLive.swift:368-384,485-498`, `TV/Sources/VersionsView+UI.swift:118-124`, `TV/Sources/CatalogBrowseView.swift:38-47` | Erreurs HTTP/réseau/JSON transformées en `[]`. **Conséquence :** « No playable versions » ou catalogue vide au lieu d’une erreur ; Retry/diagnostic trompeurs. **Cause :** contrats de service non throwing et `catch` renvoyant un tableau vide. | Résultat typé succès/vide/erreur et erreurs partielles par addon. Lot de contrat StremioKit séparé et validé. |
| **ST-011** | P1 | **R** | Player/Detail/PlayFlow ; `TV/Sources/PlayerScreen+Lifecycle.swift:157-168`, `TV/Sources/PlayerScreen+Panels.swift:365-367`, `TV/Sources/PlayFlow.swift:412`, `Packages/StremioKit/Sources/StremioKit/LibrarySyncLive.swift:54-117`, `TV/Sources/StremioLibraryBridge.swift:24-27` | Lookups par ID exact alors qu’un crosswalk tt/tmdb/ancres existe ailleurs ; le choix `existing?._id ?? preferredLibraryID ?? seriesID` peut créer une autre ligne. **Conséquence conditionnelle :** progression et watched divisés. **Cause :** chemins qui ne réutilisent pas `item(matching:)`. | Réutiliser le crosswalk existant ; fixtures tt/tmdb/épisodes avant modification. |
| **ST-012** | P1 | **R** | Detail/ItemMenu/Settings Data ; `Packages/StremioKit/Sources/StremioKit/LibrarySyncLive.swift:223-233,343-360,381-401`, `TV/Sources/ItemMenu.swift:181-187,218-223`, `TV/Sources/DetailView+Library.swift` | `try?` sur push et erreurs disque ignorées ; notifications `watchStateChanged` après await sans état d’erreur. **Conséquence possible :** divergence local/cloud sans information ; en échec immédiat, disque déjà sauvegardé et aucun retry planifié. **Cause :** erreurs converties en silence et UI notifiée inconditionnellement. | Exposer un résultat d’échec, politique de retry et état UI honnête ; ne pas qualifier de perte démontrée. Validation métier requise. |
| **ST-013** | P1 | **R/H** | Player VOD ; `TV/Sources/PlayerScreen.swift:194-203`, `TV/Sources/PlayerView+Lifecycle.swift:176-233` | `onDisappear` ne stoppe le modèle que pour `item.isChannel`. **Conséquence possible :** si une cover est fermée extérieurement sans `finish`, AetherEngine VOD reste actif. **Cause :** arrêt dépendant d’un finish explicite et condition live dans onDisappear. | Recetter fermeture externe, Back, deep link concurrent, PiP/Music ; faire valider toute modification du cycle de vie et préserver le flush de progression. |

### 9.2 Focus, UX, Design System et accessibilité

| ID | Pri. | Preuve | Écran / référence | Description, conséquence et cause probable | Correction proposée |
|---|---|---|---|---|---|
| **ST-014** | P2 | **D** | Settings Playback/Detail ; `TV/Sources/SettingsView+Playback.swift:7-8`, `TV/Sources/DetailView.swift:165-167`, `TV/Sources/Versions.swift:158-160` | « Find versions when a title opens » est exposé et expliqué, mais `VersionSearches.start` est vide. **Conséquence :** réglage sans effet, désactivé par défaut. **Cause :** point d’entrée factice non implémenté. | Plus tard, implémenter avec cache/annulation bornée, ou soumettre le retrait du réglage à validation ; ne pas le supprimer unilatéralement. |
| **ST-015** | P2 | **R/H** | Discover ; `TV/Sources/DiscoverView.swift:41,158-169`, `TV/Sources/DiscoverView+Filters.swift:128-148` | Les menus addon/extras sont conditionnels et les changements de filtres ne réconcilient pas `focusedFilter`. **Conséquence possible :** saut de focus si la cible disparaît. **Cause :** état de focus conservé après suppression de sa vue. | Invalider/réattribuer la cible lors du changement de filtres ; recette Remote des combinaisons de menus. |
| **ST-016** | P2 | **R/H** | Versions ; `TV/Sources/Versions.swift:40-45`, `TV/Sources/VersionRowView.swift:29-40`, `TV/Sources/VersionsView+UI.swift:83-100` | `defaultVersionID` peut retomber sur une ligne non playable ; pas de réconciliation explicite à l’arrivée asynchrone des rows. **Conséquence possible :** focus initial absent ou sur contrôle désactivé. **Cause :** default calculé sur la première ligne sans filtrer l’actionabilité ni suivre les rows. | Choisir la première ligne réellement actionable et réconcilier le focus après chargement/filtre ; recette torrent-only et arrivée progressive. |
| **ST-017** | P2 | **R/H** | Player → Detail ; `TV/Sources/NavigationRoutes.swift:14-18`, `TV/Sources/PlayerScreen+Skip.swift:191-197`, `TV/Sources/DetailView+Load.swift:295-308`, `TV/Sources/EpisodeRail.swift:28-32` | Demande `focusNextEpisode` globale, consommée/effacée au chargement ; `scrollTo` et focus enchaînés dans un `LazyHStack`. **Conséquence possible :** demande ancienne ou focus lazy incertain après interruption. **Cause :** Bool non identifié et cible lazy. Déjà signalé Phase 2A. | Recetter d’abord ; toute demande identifiée portée par la route est une proposition structurante séparée. |
| **ST-018** | P2 | **D hiérarchie + H rendu** | Versions ; `TV/Sources/DesignSystem/OptionsPanel.swift:29-34`, `TV/Sources/Versions.swift:48-55`, `TV/Sources/VersionsView+UI.swift:27-34,44-72`, `TV/Sources/DesignSystem/CircleGlassButton.swift:12`, `TV/Sources/DesignSystem/SectionPills.swift:27-33` | Panneau verre contenant bouton verre et pilules verre. **Conséquence possible :** lisibilité/focus moins nets. **Cause :** composition de trois surfaces qui appliquent chacune leur matériau. | Une seule surface verre ; enfants plain/opaques avec composants existants ; recette du rendu et du focus. |
| **ST-019** | P2 | **D** | Cartes/Detail ; `TV/Sources/CardPreview.swift:39,149-160` | `startTrailer()` ne teste pas `reduceMotion` et lance `AVPlayer.play()` ; le son dépend de `chrome.trailerSound`. **Conséquence :** mouvement non essentiel malgré Reduce Motion. **Cause :** environnement utilisé pour les animations mais pas pour le démarrage du player. | Désactiver le trailer automatique sous Reduce Motion ou exiger une action explicite, sans supprimer le réglage existant. |
| **ST-020** | P2 | **D** | Detail casting ; `TV/Sources/PersonCard.swift:39-49`, `TV/Sources/DetailView+Sections.swift:80-90` | `.focusable()`, scale et shadow sans `Button` ni action. **Conséquence :** jusqu’à 30 arrêts Siri Remote sans destination. **Cause :** style interactif appliqué à une vue non interactive. | Retirer le focus non interactif plutôt qu’inventer une destination ; conserver le texte accessible par combinaison. |
| **ST-021** | P2 | **D + P** | Home/Search/Discover/Catalog ; `TV/Sources/HomeRow.swift:13-26`, `TV/Sources/SearchView+Results.swift:114-115,140-146`, `TV/Sources/PosterLink.swift:21-34`, `TV/Sources/DesignSystem/Tokens/EnglobedDesign+Layout.swift:31-33` | Small et Medium valent tous deux 260 sur Home/Search ; PosterLink utilise 410/320/260 selon les paliers pour Discover/Catalog. **Conséquence :** incohérence inter-écrans et réglage peu distinct. **Cause :** deux systèmes de largeur. Le compact Home est intentionnel dans l’historique, pas une régression prouvée. | Arbitrer entre compact intentionnel et tokens communs avant tout changement de layout. |
| **ST-022** | P2 | **R/H** | PlayFlow ; `TV/Sources/PlayFlow.swift:91-118` | Erreur bottom overlay avec Retry puis auto-dismiss après `displayDuration`, sans `@FocusState` dédié, focus initial/restauration ou `onExitCommand`. **Conséquence possible :** focus perdu. **Cause :** overlay temporisé sans propriétaire de focus. Déjà documenté Phase 2A. | Définir la politique de focus et de sortie ; toute nouvelle présentation est structurante et soumise à validation. |
| **ST-026** | P2 | **R** | Home/PlayFlow série ; `TV/Sources/PlayFlow.swift:407-412`, `TV/Sources/Home+Load.swift:35-47` | En échec de meta pour une série, `playChoice` retourne un `VersionChoice` pour la série au lieu de `nil`. **Conséquence possible :** Home n’ouvre pas la fiche de secours prévue et cherche des streams pour la série. **Cause :** valeur de secours non nil dans la branche d’échec. | Retourner le fallback attendu en échec meta et couvrir le cas par une fixture ; ne pas changer la résolution nominale. |
| **ST-027** | P1 latent | **D** | Favoris dormant ; `TV/Sources/FavouritesView.swift:36-52`, `Packages/StremioKit/Sources/StremioKit/LibrarySyncLive.swift:45-50` | Seul `.name` compare réellement les noms. `.added/.released/.rating/.runtime` inversent seulement un board déjà trié par `lastWatched`/`_mtime`. **Conséquence :** released/rating ne trient pas leurs valeurs si l’écran est exposé. **Cause :** switch sans comparateurs pour ces cas. | Avant exposition, implémenter les comparateurs par champ et fixtures de tri. |
| **ST-028** | P2 latent | **D** | Favoris dormant ; `TV/Sources/FavouritesView.swift:19-33,36-52` | `try?` ignore le pull, `loaded` ne distingue pas erreur et chargement initial. **Conséquence :** pas de vrai état loading/error si l’écran est exposé. **Cause :** erreur avalée et booléen unique. | Ajouter des états explicites avant de rendre l’écran accessible. |
| **ST-029** | P3 latent | **D** | Activity dormant ; `TV/Sources/Places.swift:116-122` | Le texte d’état vide est `.focusable()` sans action. **Conséquence :** arrêt Remote non interactif si Activity est exposé. **Cause :** focus appliqué à un texte statique. | Retirer le focus du texte ; conserver un état vide non interactif. |
| **ST-030** | P3 | **D** | Detail casting ; `TV/Sources/DetailView+Sections.swift:95-97` | `personImage` retourne toujours `nil`. **Conséquence :** les cartes casting ne peuvent pas afficher la photo prévue par ce chemin. **Cause :** helper factice non branché à une source. | Soit brancher une source d’image existante validée, soit simplifier visuellement la carte sans ajouter de requête dans cette phase. |

### 9.3 Maintenabilité et performance

| ID | Pri. | Preuve | Écran / référence | Description, conséquence et cause probable | Correction proposée |
|---|---|---|---|---|---|
| **ST-023** | P3 | **R** | Rails/grilles ; `TV/Sources/PosterGrid.swift:63-92`, `TV/Sources/ItemRow.swift:51-56`, `TV/Sources/Home+WideRow.swift:47` | Une seule `static var task` de prefetch est annulée par chaque `near()` et par la disparition de n’importe quelle grille. **Conséquence possible :** rails visibles annulant les prefetch voisins. **Cause :** tâche globale partagée entre tous les consommateurs. Aucun impact mesuré. | Scope par rail/requête puis mesure Instruments ultérieure ; ne pas annoncer un gain avant mesure. |
| **ST-024** | P3 | **D** | ItemMenu/PlayFlow/Addons ; `TV/Sources/ItemMenu.swift:49-50`, `TV/Sources/PlayFlow.swift:47-63`, `TV/Sources/PlayFlow+Types.swift:29-31`, `TV/Sources/SettingsView+Addons.swift:42`, `TV/Sources/PrefKey.swift` | Lectures UserDefaults via des getters statiques appelées dans des `body`. **Conséquence :** violation de la règle dépôt et risque de recalculs non observables cohérents. **Cause :** état persisté lu directement au lieu d’être injecté. | Lire les préférences dans l’état observable/initialisation et injecter la valeur ; ne pas confondre avec le cache observable `Preferences.custom`. |
| **ST-025** | P3 | **R** | Home/Detail/Favourites/Activity ; `TV/Sources/ItemMenu.swift:218-223`, `TV/Sources/RemoteImage.swift:47-68` | `reloadOnWatchChange` fait `onReceive` puis `Task { await action() }` sans annulation liée à la vue ni génération. **Conséquence possible :** chargements concurrents aboutissant dans le désordre. **Cause :** notification hors cycle de vie structuré. | Utiliser un modifier `.task(id:)` ou équivalent annulé comme `refreshOnReturn`, avec génération si nécessaire. |

### 9.4 Lecteur partagé — compléments issus de l’inspection des composants enfants

| ID | Pri. | Preuve | Écran / référence | Description, conséquence et cause probable | Correction proposée |
|---|---|---|---|---|---|
| **ST-031** | P2 | **D algorithme + R visibilité** | Player scrub ; `TV/Sources/PlayerView+Scrub.swift:35-48`, `TV/Sources/PlayerProgressViews.swift:131-196` | Après `await picture(at:)`, seule la présence d’une cible est vérifiée avant `setPreview(image)`. **Conséquence possible :** une image ancienne est publiée pour la nouvelle position jusqu’à l’arrivée de la suivante, avec travail decoder supplémentaire. **Cause :** absence de garde `previewWanted == seconds` ou de génération après await. | Ne publier que si la demande et la cible correspondent encore ; sinon enchaîner directement sur la dernière demande. Recetter le scrub rapide et la libération des decoders. |
| **ST-032** | P2 | **D** | Player sous-titres ; `TV/Sources/PlayerView+Scrub.swift:127-155`, `TV/Sources/PlayerScreen+Chrome.swift:316-369`, `TV/Sources/PlayerScreen+Controls.swift:67-72` | `liftSubtitles` anime toujours pendant 300 ms par une boucle de 16 ms ; les appelants connaissent `reduceMotion` mais le transmettent pas. **Conséquence :** mouvement non essentiel malgré Reduce Motion. **Cause :** animation portée par le modèle sans paramètre d’accessibilité. | Appliquer directement la cible sous Reduce Motion ou passer explicitement ce choix au modèle ; préserver le lift fonctionnel et les réglages de position. |
| **ST-033** | P2 | **D absence + H impact** | Player sous-titres ; `TV/Sources/Shared/SubtitleOverlayView.swift:53-71,82-108,124-175` | Les cues sont dessinés dans `draw(_:)` sans `isAccessibilityElement`, label ou valeur dans le fichier. **Conséquence possible :** VoiceOver ne peut pas lire les sous-titres custom. **Cause :** rendu UIKit purement graphique sans représentation accessible. | Recetter avec VoiceOver et le player natif ; si confirmé, exposer le texte des cues courants sans annoncer chaque tick horloge. |
| **ST-034** | P2 | **D algorithme + H impact** | Player sous-titres ; `TV/Sources/Shared/SubtitleOverlayView.swift:202-247,250-262` | La taille est calculée depuis la hauteur vidéo et `look.scale`, sans `contentSizeCategory` ni équivalent Dynamic Type. **Conséquence possible :** texte trop petit ou trop grand avec les réglages d’accessibilité. **Cause :** métrique purement géométrique et échelle manuelle. | Recetter Larger Text/Dynamic Type ; si confirmé, ajouter un facteur borné qui compose avec l’échelle utilisateur sans casser le placement. |
| **ST-035** | P2 | **D** | Player skip IntroDB ; `Packages/EnglobeDCore/Sources/EnglobeDCore/IntroDBClient.swift:164-210`, `IntroDBDecode.swift:66-69`, `IntroDBCache.swift:71-77` | `(try? IntroDBDecode.decode(data)) ?? []` transforme un 2xx malformé en liste vide, puis `cache.put(... isEmpty: true)` le conserve comme réponse négative. **Conséquence :** des marqueurs pourtant disponibles peuvent rester absents jusqu’à expiration du cache après une réponse transitoirement invalide. **Cause :** erreur de décodage confondue avec absence réelle de segments. | Dans un lot technique validé séparément, distinguer erreur de décodage et vide réel, ne pas mettre en cache le premier comme négatif et incrémenter les stats d’erreur ; ne pas changer les règles de skip. |

## 10. Roadmap par lots

La roadmap détaillée, avec dépendances, risques, critères d’acceptation et recettes, est dans [stremio-phase-2c-roadmap.md](stremio-phase-2c-roadmap.md).

Ordre recommandé :

1. **Sécurité des données et blocages actifs :** ST-001 après confirmation, ST-003, ST-006, ST-007, ST-008.
2. **Identité asynchrone et erreurs :** ST-004, ST-005, ST-009 à ST-012, ST-014, ST-025, ST-026, ST-031, ST-035.
3. **Favoris/Activity — gate produit préalable :** ST-002, ST-027, ST-028, ST-029.
4. **Focus et navigation — propositions structurantes séparées :** ST-013, ST-015, ST-016, ST-017, ST-020, ST-022.
5. **Hiérarchie visuelle et composants communs :** ST-021, ST-023, ST-024, ST-030.
6. **Liquid Glass, accessibilité et finitions :** ST-018, ST-019, ST-032 à ST-034 et recette VoiceOver/Dynamic Type/contrastes.

## 11. Risques, limites et scénarios de recette manuelle

### 11.1 Limites

- Revue statique à un SHA donné ; pas de compilation ni validation des signatures du SDK tvOS 26.6.
- Aucun test automatisé, build, CI, Instruments ou appareil Apple TV.
- Le focus engine, le rendu Liquid Glass, VoiceOver, Dynamic Type et les performances ne sont pas observés.
- Le code interne d’AetherEngine et les réponses réelles des addons/TMDB/Stremio cloud ne sont pas audités.
- Les références historiques R4/Phase 2A ont servi de pistes ; les constats principaux ont été revérifiés dans le code courant.
- Les fichiers dormants ne prouvent ni une intention produit ni une fonctionnalité accessible.

### 11.2 Recette manuelle ultérieure

Ces scénarios sont à exécuter seulement après implémentation validée et build par l’utilisateur :

1. **ST-001 :** sur un titre favori avec progression, utiliser uniquement « Remove from continue watching » ; vérifier sur Apple TV puis Stremio Web que la progression est réinitialisée sans perdre le favori/bibliothèque, et réciproquement pour un titre non favori.
2. **ST-003 :** lancer « ab », attendre le skeleton puis revenir à « a » ; l’état initial doit remplacer le skeleton. Répéter hors ligne et avec réponses lentes.
3. **ST-004/005 :** changer type/addon/extras pendant pagination ; vérifier aucun mélange d’anciens résultats, aucun ID dupliqué et un offset continu avec un addon renvoyant des doublons.
4. **ST-006 :** passer rapidement de la saison 1 à la saison 2 avec TMDB ralenti ; les épisodes et le focus doivent rester ceux de la saison 2.
5. **ST-007 :** démarrer un film, revenir, marquer unwatched/reset ; Resume et pourcentage doivent disparaître sur Detail et Home.
6. **ST-008/010 :** addon hors ligne, timeout, JSON invalide et catalogue réellement vide ; chaque cas doit avoir un message et un Retry distincts.
7. **ST-009 :** double-clic Play/Resume et refresh pendant ouverture ; une seule résolution/player, focus cohérent à la fermeture.
8. **ST-011/012 :** contenu disponible sous IDs tt et tmdb, épisode puis série ; vérifier une seule ligne bibliothèque, progression commune et message/retry en échec cloud.
9. **ST-013 :** fermer le player par Back, deep link concurrent et interruption système ; vérifier arrêt VOD, flush de progression et absence de régression PiP/Music/live.
10. **ST-015/016 :** parcourir tous les filtres Discover et un addon ne renvoyant que des flux non playables ; aucun focus perdu ou sur contrôle désactivé.
11. **ST-017/022 :** épisode suivant, interruption avant arrival Detail, erreur PlayFlow avec Retry et auto-dismiss ; focus visible et logique au retour.
12. **ST-018/019 :** Versions avec Reduce Transparency/Increase Contrast ; trailers avec Reduce Motion et son activé/désactivé.
13. **ST-020/029/030 :** casting et états vides ; aucun arrêt Remote sans action et aucun texte essentiel inaccessible.
14. **Accessibilité globale :** VoiceOver sur Home, Search, Detail, Versions et Player ; Dynamic Type, Reduce Motion, Reduce Transparency, Increase Contrast et contraste des badges sur images claires/sombres.
15. **ST-031 :** scrubber rapidement avant/après et changer de direction pendant la génération des vignettes ; la preview doit correspondre à la position courante et les decoders doivent être libérés.
16. **ST-032 à ST-034 :** afficher/masquer le chrome avec Reduce Motion ; lire des cues texte, rich text et image avec VoiceOver et Larger Text/Dynamic Type ; vérifier position, annonce et lisibilité sans modification des règles de piste.
17. **ST-035 :** répondre une fois avec un JSON 2xx malformé puis une réponse IntroDB valide avant expiration du TTL ; le second fetch doit pouvoir obtenir les marqueurs et ne pas conserver le premier comme vide négatif.
18. **Performance :** après correction seulement, Instruments sur défilement des rails, prefetch, trailers, scrub et changement de saison ; consigner les mesures au lieu de les extrapoler.

## 12. Recommandation finale

### À corriger immédiatement après confirmation

- **ST-001 d’abord**, mais seulement après confirmation de la sémantique `removed`/`temp` et avec recette cloud : c’est le seul sujet à potentiel de perte de données.
- **ST-003, ST-006, ST-007 et ST-008** : défauts actifs, localisés et à forte conséquence utilisateur.
- Préparer ensuite **ST-004/ST-005/ST-010** comme un lot de cohérence asynchrone/erreurs, sans refactor backend implicite.

### Ce qui peut attendre

- ST-018, ST-021, ST-023, ST-024, ST-030 et les finitions visuelles.
- Les optimisations de performance tant qu’elles ne sont pas mesurées.
- Les refactorings de découpage de vues sans bénéfice de responsabilité ou de stabilité.

### Ce qui nécessite une validation produit explicite

- Exposition de Favoris/Activity et leur emplacement (ST-002), après correction de leurs défauts latents.
- Sémantique bibliothèque/cloud de ST-001 et politique de retry de ST-012.
- Layout compact Small/Medium (ST-021), focus global du prochain épisode (ST-017), présentation de l’erreur PlayFlow (ST-022), cycle de vie VOD (ST-013) et évolution du protocole d’erreurs StremioKit (ST-010).
- Implémentation ou retrait du réglage de preload ST-014.

### Ce qui ne doit surtout pas être modifié

- Ne pas ajouter de Hero à Home, dupliquer Continue watching ou créer un accueil transversal consolidé.
- Ne pas ajouter de sélecteur de profil local.
- Ne pas fusionner les univers ou supprimer une fonctionnalité pour simplifier l’UI.
- Ne pas remplacer la sidebar native, les chemins de navigation existants ou les composants de carte sans preuve.
- Ne pas modifier pendant cette mission les stores, modèles, services, appels réseau, snapshots, règles métier, AetherEngine ou le lecteur.
- Ne pas supprimer `FavouritesView`, `ActivityView`, `SeasonPosterPicker` ou `ItemBackdrop` sous prétexte qu’ils sont dormants.
- Ne pas créer de nouvelle abstraction Liquid Glass ou appliquer du verre aux affiches, à toute la sidebar ou à tous les rails.

**Recommandation de sortie :** traiter d’abord la sémantique bibliothèque et les cinq défauts actifs localisés, puis faire valider séparément les changements structurants. Aucun lot ne doit être déclaré compilé, testé ou validé sur Apple TV avant les contrôles manuels de l’utilisateur.
