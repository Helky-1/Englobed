# Validation et critères de livraison

Cette fiche est la **source de vérité datée** pour les preuves de validation. Une fonctionnalité présente dans `main` n’est ni automatiquement compilée sur la révision courante, ni recettée sur Apple TV.

## Phase 2C lot 1 — corrections Stremio ST-003, ST-006, ST-007, ST-008 (29 décembre 2026)

- **Base** : `main` à `b2ff17e`, arbre initial propre, travail direct sur la branche courante sans commit ni push, conformément à la mission.
- **ST-003** : corrigé par analyse statique, compilation et recette en attente. La branche « requête trop courte » de `SearchView.search()` réinitialise désormais `searching` ; le skeleton ne peut plus persister après un retour à moins de deux caractères.
- **ST-006** : corrigé par analyse statique, compilation et recette en attente. `loadEpisodesStremio` et `mergeTMDBEpisodesIfNeeded` capturent l’identité de la saison (`season?.id`) et la revérifient après chaque `await` TMDB, en plus de la génération et de l’annulation.
- **ST-007** : corrigé par analyse statique, compilation et recette en attente. La branche film de `applyLibraryUserData` affecte `playbackPositionTicks` / `playedPercentage` dans tous les cas (nil explicite sinon) et le cas `lib == nil` réinitialise explicitement la progression et l’état « vu ».
- **ST-008** : corrigé par analyse statique, compilation et recette en attente. `VersionsView.open(_:)` pose un message d’erreur générique pour toute résolution sans requête exploitable (hors annulation), mémorise l’option en échec et expose un bouton « Try again » qui relance la résolution normale ; une garde `opening == nil` interdit les ouvertures concurrentes.
- **Contrôles effectués** : revue statique des diffs, des appelants et des consommateurs (`resumeMs`, `playedPercentage`, rails Continue Watching, `VersionRowView`, `PlayFlow`) ; aucune compilation, aucun test, aucune CI.
- **Non vérifié** : **aucune compilation, aucun type-checking Swift, aucun test automatisé, aucune CI et aucune recette Apple TV**. Détails, choix techniques, risques résiduels et recette manuelle : [Phase 2C lot 1](audits/stremio-phase-2c-lot-1.md).

## Phase 2C — audit statique Stremio (29 décembre 2026)

- **Base inspectée** : `main` à `70618dd403ce6947a7ac14fd09e6257df4b71aa1`, arbre initial propre. Mission documentaire en lecture seule pour le code : aucun fichier Swift modifié, aucune branche créée, aucun commit, push ou merge.
- **Périmètre** : revue statique du Shell et de la navigation, de Home/Discover/Catalog/Search, de Detail et des épisodes, de Versions/PlayFlow/Player, des réglages, des bridges, de StremioKit, du Top Shelf, du Design System/Liquid Glass et de la frontière AetherEngine. Les composants enfants VOD, scrub, sous-titres et IntroDB ont également été inspectés.
- **Livrables** : [audit Stremio Phase 2C](audits/stremio-phase-2c-audit.md) et [roadmap Stremio Phase 2C](audits/stremio-phase-2c-roadmap.md). Trente-cinq constats ST-001 à ST-035 distinguent défaut démontré statiquement, risque probable, hypothèse à recetter et arbitrage produit ; les changements structurants sont soumis à des gates explicites.
- **Contrôles documentaires** : inspection des appelants et références actives, distinction des écrans dormants, revue des identifiants et des liens entre les deux livrables. Il ne s’agit pas de tests fonctionnels.
- **Limites** : aucune validation des signatures du SDK tvOS 26.6, du rendu Liquid Glass, du focus engine, de VoiceOver, de Dynamic Type, des performances ou des réponses réelles des addons/Stremio cloud/TMDB. Le code interne d’AetherEngine n’a pas été audité. Les scénarios Apple TV restent à exécuter après une implémentation séparément validée.
- **Non vérifié** : **aucune compilation, aucun type-checking Swift, aucun build, aucun test automatisé, aucune CI, aucun Instruments et aucune recette sur Apple TV n’ont été lancés**. Aucun changement n’est déclaré compilé, testé ou validé sur appareil.

## Convergence YouTube Legacy/Roadmap — implémentation statique (29 décembre 2026)

- **Base et état** : `7eca4f47477fd511936c1fd3f9d961812e5413b2` ; implémentation statique après « GO ». Trente-quatre fichiers Swift modifiés, deux supprimés, documents mis à jour. Les contrôles ci-dessous ont été effectués avant intégration, sans build ni test.
- **Résultat statique** : `YouTubePresentationMode`, son environnement, les paramètres `presentation:` et les branches Legacy sont retirés. Home/Library restent distincts ; Collection/Detail/History et le menu unifié conservent leurs actions ; Watch Later garde confirmation et focus. `PlayFlow.swift` est inchangé au final.
- **Contrôles effectués** : revue des diffs, appelants et initialiseurs ; zéro référence Swift aux API supprimées ; délimiteurs équilibrés sur 34 fichiers ; aucun fichier Swift modifié > 500 lignes ; `git -c core.whitespace=cr-at-eol diff --check` propre ; liens relatifs vérifiés sur les neuf documents modifiés, aucun lien cassé.
- **Exclusions vérifiées par diff vide** : packages, `PlayFlow.swift`, ponts Stremio/YouTube, stockage et migrations locales, `YouTubePlaybackPolicy.swift` et fichiers orphelins de navigation. Aucun service InnerTube, modèle réseau, règle de recherche/lecture, deep link ou snapshot modifié.
- **Non vérifié** : **aucune compilation, aucun type-checking Swift, aucun test automatisé, aucun build, aucune CI et aucune recette Apple TV**. Aucun test ajouté ou exécuté. Initialiseurs memberwise, inclusion Xcode, rendu, focus, VoiceOver et différences visuelles restent ouverts.
- **Gate de sortie** : les conditions initiales du lot 5 ne sont pas levées. L’intégration sur `main` ne vaut pas validation. Ne pas déclarer la convergence validée ou sans régression avant compilation de toutes les cibles, suites et [recette Apple TV](audits/youtube-convergence-plan.md#6-recette-apple-tv-requise). Détails : [analyse, section 9](youtube-dual-path-analysis.md#9-état-de-la-révision-de-convergence-après-go).

## Phase 2A — stabilisation du Shell et de la navigation tvOS (29 décembre 2026)

- **Base inspectée** : `main` à `e0e9df4`, arbre initial propre. Branche de travail : `vibe/phase-2a-shell-stabilization-4be794`.
- **Commits de code** : `4cd504f` (états et focus Now Playing), `88925ab` (restauration des overlays), `450c471` (Retry du mini-lecteur), `1a40dbe` (Back et deep links), `9bdbcc6` (cibles de focus conditionnelles).
- **Périmètre** : sidebar et sélection, navigation/focus, overlays, mini-lecteur, deep links et bouton Back. Six fichiers Swift de vues modifiés ; aucun store, modèle métier, service, appel réseau, snapshot, migration ou règle de lecture modifié.
- **Résultat** : corrections statiques isolées par lot. Retry n’est plus exposé dans les états Now Playing de chargement/vide, les cibles de focus disparues sont invalidées, la fermeture de file notifie après `onDisappear`, le Retry du mini-lecteur est réconcilié avec Play, le double-Back est désarmé sur les changements observables du Shell et les deep links sont annulables. Un lien Stremio introuvable ou annulé ne force plus Home.
- **Limites explicites** : les présentations locales ne sont pas toutes couvertes par le désarmement central du double-Back ; `DetailArrival`, la notice deep link en overlay, l’erreur auto-dismissée de `PlayFlow` et l’URL unique en attente restent documentés comme risques ou propositions.
- **Preuves détaillées** : [Phase 2A — stabilisation du Shell](audits/phase-2a-shell-stabilization.md).

### Contrôles statiques effectués

- Revue des consommateurs et des diffs après chaque lot, recherche des références de focus/navigation et vérification des fichiers modifiés sous 500 lignes.
- `git -c core.whitespace=cr-at-eol diff --check` après chaque lot et sur le diff final ; zéro `.sheet` dans `TV/Sources` et zéro marqueur de conflit dans les fichiers Swift modifiés.
- Aucune nouvelle clé de localisation. Les liens relatifs des documents ajoutés ou modifiés sont vérifiés.

### Non vérifié

**Aucune compilation, aucun test automatisé, aucun build, aucune CI et aucune recette Apple TV n’ont été lancés**, conformément à la mission. Le type-checking Swift, les signatures du SDK tvOS 26.6, le rendu Liquid Glass, le focus Siri Remote, VoiceOver, Dynamic Type et les performances ne sont pas validés.

### Recette manuelle requise

Exécuter la [recette détaillée et les scénarios Apple TV de la Phase 2A](audits/phase-2a-shell-stabilization.md#13-recette-manuelle-détaillée-requise), notamment les états conditionnels Now Playing, les trois origines de la file, les Retry du mini-lecteur, les interruptions du double-Back et les deep links annulés ou rapprochés. Consigner les résultats dans cette fiche avant toute affirmation de validation.

## Phase DS-2 — convergence partielle du Design System (29 décembre 2026)

- **Base inspectée** : `main` à `053606a`, arbre initial propre. Branche de travail : `vibe/ds2-convergence-85915c`.
- **Commits de code** : `b51e7ff` (typographie), `86ebb96` (tokens), `5c17f94` (focus), `864c510` (états orphelins), `9ef3394` (label orphelin). Les documents courants et l’audit DS-2 sont livrés sur la même branche.
- **Périmètre** : `EnglobedDesign`, `EnglobedTheme`, `Theme`, `MediaTheme`, typographie, couleurs, dimensions, styles de boutons et de focus, états de contenu et surfaces Liquid Glass. Aucun modèle, store, service, appel réseau ou règle de lecture modifié.
- **Résultat** : convergence **partielle**, pas finalisation du Design System. Les anciennes API typographiques inactives et plusieurs blocs orphelins sont retirés ; les tokens strictement équivalents sont migrés ; les systèmes actifs aux responsabilités ou métriques différentes sont conservés.
- **Preuves détaillées** : [audit de convergence DS-2](audits/design-system-convergence.md), [fondations](design-system-foundation.md) et [cartographie des composants](design-system-components.md).

### Contrôles statiques effectués

- Recherche des symboles dans les **760 fichiers Swift** de l’arbre, y compris `TV/Shared`, le Top Shelf et les packages ; revue séparée des consommateurs pour distinguer usage actif et déclaration orpheline.
- Aucune référence restante à `EnglobedTypography`, aux anciennes API `Theme`/`MediaTheme`/`EnglobedTheme` de fonte et de symbole, à `.custom(...)`, à `Inter-` dans Swift, à `TrailingIconLabel`, `ContentStateView`, `ContentSkeletonGrid`, `ContentSkeletonStyle`, `skeletonDelayMs`, `MediaTheme.focusRing` et aux anciens `ringWidth`/`ringOffset`.
- État lexical courant : **334** appels `EnglobedDesign.font`, **15** `mono`, **31** `icon` ; **32** appels `Theme.px`, **7** `Theme.gray*` et **16** appels de métriques `MediaTheme` conservés volontairement.
- Équivalences vérifiées : même calcul pour le fond et l’accent personnalisés ; `px(16) = 24 = space24` ; `px(32) = 48 = sectionSpacing` ; ancien et nouveau chemin de focus aboutissent au blanc.
- Cinq styles `.card`, trois styles `.bordered`, cinq déclarations custom de `ButtonStyle` inventoriées. Les wrappers `Focused` retirés ne changeaient aucun rendu ; le type `Focused` reste utilisé ailleurs.
- Liquid Glass : **12** appels directs de production à `englobedGlass`, **1** `GlassEffectContainer` local, **10** modificateurs `.materialize` directs, zéro `glassEffectID`/`glassEffectUnion`/`.interactive()`/style natif glass/`.regularMaterial`/`.sheet`. Aucun effet ajouté en DS-2.
- `git -c core.whitespace=cr-at-eol diff --check` exécuté après chaque lot de code et après les mises à jour documentaires.

### Non vérifié

**Aucune compilation, aucun test automatisé, aucun build, aucune CI et aucune recette Apple TV n’ont été lancés**, conformément à la mission. Le type-checking Swift, les signatures du SDK tvOS 26.6, l’inclusion Xcode réelle, le rendu Liquid Glass, le focus Siri Remote, Dynamic Type, VoiceOver et les performances ne sont pas validés. Les suppressions reposent sur des recherches lexicales et doivent être confirmées par la compilation de toutes les cibles.

### Recette manuelle requise après compilation

1. Compiler avec Xcode 27.2/SDK tvOS 26.6 l’app, le Top Shelf, les sources partagées et les packages ; exécuter les six suites et les variants AetherEngine requis. Consigner SHA, chaîne d’outils, commandes et résultats.
2. Parcourir tous les univers avec Dynamic Type extrême ; vérifier rôles, graisses, SF Symbols, temps monospace et QR. Les ressources Inter restent déclarées et leur retrait fait l’objet d’un arbitrage séparé.
3. Vérifier les progressions YouTube avec accent par défaut/personnalisé, les dégradés de détail et de `WashBackground` avec fond par défaut/personnalisé, ainsi que les espacements Activity et deep-link.
4. Recetter à la Siri Remote la recherche YouTube, les filtres, pickers, détails, collections, historiques, rows, menus YouTube/Music, le retry média et la notice deep-link : anneau blanc, sélection distincte, absence de clipping, focus initial, Menu et restauration.
5. Provoquer chargement, vide, erreur et offline avec/sans cache sur Detail, Home, Direct et YouTube ; vérifier skeletons, actions, accessibilité et l’absence de régression après suppression du conteneur orphelin.
6. Recetter transport du lecteur, mini-lecteur, Now Playing, `SectionPills`, panneaux Options/Settings, browser de chaînes, connexion Stremio, zapping et notice Music avec Reduce Transparency, Increase Contrast et Reduce Motion.
7. Vérifier sidebar, deep links, Top Shelf, contenance des `fullScreenCover` et profilage Instruments sur une vraie Apple TV avant toute affirmation de performance.

La checklist détaillée, les risques de régression et les arbitrages ouverts sont dans [l’audit DS-2](audits/design-system-convergence.md#10-recette-manuelle-différée).

## Audit statique des découpages W4 et PlayFlow (29 décembre 2026)

- **Base inspectée** : `main`, HEAD et `origin/main` à `d8dfaf9eb305054e35fdec1ad429e505775e39c9` au démarrage, arbre initial propre. Commits audités : `8061e09`, `d674f34`, `d7c9675`. Les corrections et ce rapport sont **non commités** dans l’arbre de travail ; aucune branche, aucun commit, push ou merge n’a été créé.
- **Fichiers examinés** : `PlayerView+Lifecycle.swift`, `PlayerView+Load.swift`, `PlayerView+Recovery.swift`, `ImageCache.swift`, `ImageCache+Support.swift`, `IPTVStore+Playback.swift`, `IPTVStore+PlayRequest.swift`, `PlayerScreen+Lifecycle.swift`, `PlayerScreen+Zap.swift`, `PlayFlow.swift`, `PlayFlow+Types.swift`, ainsi que `PlayRequest.swift`, les déclarations principales de `PlayerModel` / `PlayerScreen` / `IPTVStore`, leurs dépendances de lecture, `project.yml` et `docs/recette-phase2.md`.
- **Contrôles statiques** : comparaison des diffs avec les parents, multisets de lignes normalisées, inventaire lexical des déclarations et commentaires, imports, visibilités, extensions, références croisées et helpers privés, annotations de concurrence, captures et annulations, collisions de noms, marqueurs de conflit, délimiteurs lexicaux et `git -c core.whitespace=cr-at-eol diff --check`.
- **Résultat** : aucune suppression ou réécriture de ligne métier détectée dans le périmètre comparé. Les seuls ajouts structurels sont les extensions et accolades attendues. Aucun import manquant, doublon ou accès cross-file à un helper privé n’est démontrable. Les quatre types support d’`ImageCache` passent de `private` à interne parce que `ImageCache.swift` les consomme depuis l’autre fichier ; aucun ne devient `public`. `PlayMode`, `VersionChoice` et `LastVersions` restent internes et leurs helpers privés restent privés.
- **Anomalies corrigées** : commentaire de `switchLiveURL` attaché à tort à `retryPlayback` ; documentation de `changeChannel` laissée orpheline ; documentations de `VersionChoice` et `LastVersions` supprimées. Cinq fichiers Swift modifiés pour ces seuls commentaires A1–A4, sans changement de code exécutable ni de logique métier. **A5 reste une recommandation non appliquée** : rattacher l’ancien commentaire orphelin à `PlayRequest` demanderait de modifier un fichier modèle, explicitement exclu du périmètre de correction ; validation utilisateur requise.
- **Preuves et registre détaillé** : [Revue statique post-refactoring W4 et PlayFlow](audits/post-refactoring-static-review.md), avec lignes avant/après, impact et validation restante pour chaque anomalie A1–A5 et le constat de visibilité V1.
- **Non vérifiable sans compilation** : type-checking Swift et SDK tvOS, imports et accès effectifs, diagnostics `@MainActor` / `actor` / `Sendable`, inclusion Xcode réelle, ordonnancement des tâches et continuations, rétention mémoire et comportement réseau. **Aucune compilation, aucun test automatisé, aucune CI et aucune recette Apple TV n’ont été lancés.**
- **Risques restant à recetter** : démarrage/stop/retry VOD, YouTube et live ; timeout et anciennes générations ; zapping rapide, prefetch, max-connections, URLs/en-têtes et HLS/TS ; waiters et annulations d’images, limite par hôte, expiration et Mode Allégé ; lecture directe/liste/reprise PlayFlow, YouTube/Music et Picture in Picture. Voir la [checklist de recette Phase 2](recette-phase2.md).

## Phase 1F — nettoyage et cartographie (29 décembre 2026)

- Les appels `EnglobedTheme.Design` ont été migrés mécaniquement vers `EnglobedDesign`, puis l’alias temporaire a été supprimé. Les six fichiers Twitch concernés ne contiennent que ce renommage de namespace, explicitement autorisé ; aucune logique Twitch n’a été modifiée.
- Les déclarations sans consommateur confirmé ont été retirées : `MediaCardStyle`, `CardStyle`, `EnglobedGlassSurface`/`englobedGlassSurface`, `MediaNoticeView`, `EnglobedRailBackground`, `IPTVProviderBadge`, `Shimmer`/`View.shimmer()` et `RefonteCommandButtonStyle.Appearance.card` avec ses branches. Les composants encore référencés ont été conservés.
- La cartographie des tokens, composants, consommateurs, surfaces Liquid Glass et dettes restantes est disponible dans [Design System — cartographie](design-system-components.md). Les documents courants ne présentent plus l’alias comme temporaire ; les audits et fiches R0–R13 restent des archives datées.
- Contrôles statiques effectués : absence de référence Swift à l’alias et aux symboles supprimés, zéro `.sheet`, zéro `.regularMaterial`, un seul `GlassEffectContainer(spacing: 20)` local au lecteur, aucun `glassEffectID`/`glassEffectUnion`/`.interactive()` ajouté, aucun fichier Swift modifié de plus de 500 lignes, aucun marqueur de conflit et `git -c core.whitespace=cr-at-eol diff --check` sans erreur. Le seul `matchedGeometry` restant est un commentaire de `Motion.swift`, pas un usage d’API.
- **Cette phase n’a été ni compilée, ni testée, ni recettée sur Apple TV. Aucun profilage de performance n’a été réalisé.** Les suppressions reposent sur des recherches de références statiques et doivent être confirmées par la compilation.

### Recette manuelle après compilation de la phase 1F

1. Générer le projet Xcode et vérifier tvOS 26.6 pour l’app et le Top Shelf ; compiler le variant AetherEngine par défaut et, si utilisé, `HEIGHT_CHANNELS=on`.
2. Exécuter les six suites et la parité de localisation, puis consigner le SHA, les versions Xcode/tvOS, le variant AetherEngine, les commandes et les résultats dans cette fiche.
3. Vérifier le lancement invité/connecté, un deep link Top Shelf, chaque univers et les lectures VOD, direct, DVR, YouTube, Twitch et Music.
4. Recetter le focus natif `.card` sur les cinq composants migrés, le clipping des rails, la contenance des `fullScreenCover` (appui droite au moins cinq fois), la fermeture par Menu, la restauration du focus et les actions YouTube différées.
5. Vérifier le défilement Dynamic Type du menu YouTube legacy, les titres longs et accessoires de `SectionHeader`, les badges `SourceBadge` sur images, les accents personnalisés et Reduce Transparency.
6. Contrôler les états chargement/vide/erreur/hors ligne, le focus de retry, Reduce Motion et la lisibilité EPG ; vérifier que la suppression de `Shimmer` ne change aucun parcours attendu.
7. Recetter `.materialize` sur les contrôles du lecteur, le mini-lecteur, les panneaux options/réglages et le zapping ; vérifier Reduce Transparency (`#1C1F25`), Increase Contrast, Reduce Motion et l’absence de verre superposé.
8. Vérifier que les panneaux destructifs conservent le focus initial sur Cancel et que le contraste du texte sur `liveFill` reste lisible.
9. Profiler sur une vraie Apple TV avec Instruments avant toute affirmation de performance, en observant notamment les changements rapides de focus, les rails et les overlays simultanés.

## Phase 1E — surfaces Liquid Glass (29 décembre 2026)

- Les transports Music, le mini-lecteur, `TransportBar`, les notices Music, `SectionPills`, `OptionsPanel`, `SettingsPanel`, le browser de chaînes, la connexion Stremio et le banner de zapping utilisent le modificateur verre commun avec `.materialize` local.
- Les effets du transport du lecteur sont regroupés dans un unique `GlassEffectContainer(spacing: 20)` local. Aucun container global, `glassEffectID`, `glassEffectUnion`, `.interactive()` ou transition `.matchedGeometry` n’a été ajouté.
- Les deux derniers `.regularMaterial` des transports Music ont été supprimés. Les boutons verre dans les panneaux déjà verre ont été remplacés par des styles plain ou destructive selon leur rôle ; le retour de `PlayerFailureCard` est également plain.
- La sidebar `TabView(.sidebarAdaptable)` reste système et inchangée. Les panels de confirmation et d’erreur restent opaques lorsque le contraste ou la sécurité de l’action le justifie.
- Vérifications statiques uniquement : **cette phase n’a été ni compilée, ni testée, ni recettée sur Apple TV**. Le rendu du verre, les transitions, la contenance du focus, Reduce Transparency et le coût sur appareil doivent être mesurés et recettés ; aucun profilage n’a été réalisé.

## Phase 1D — états d’interface (29 décembre 2026)

- Les états pleins distinguent désormais l’action principale prominente de l’action secondaire ; les erreurs inline conservent une action secondaire compacte. Les icônes empty/error/offline, titres et messages sont alignés sans changer les callbacks ni le focus.
- `MediaEmptyStateView`, `MediaErrorView`, `YouTubeEmptyState`, `YouTubeInlineErrorView` et l’état failed de Music Now Playing convergent vers ces règles. Les erreurs inline reçoivent une icône et une bordure communes.
- Les skeletons partagent `skeletonSurface`, y compris les grilles legacy, headers, lignes EPG et placeholders de détail. Aucun shimmer ou délai de chargement n’a été ajouté ou modifié.
- Des previews ont été ajoutées pour `MediaEmptyStateView`, `MediaErrorView` et `MediaLoadingView`.
- Vérifications statiques uniquement : **cette phase n’a été ni compilée, ni testée, ni recettée sur Apple TV**. Les transitions de phase, le focus de retry, Dynamic Type, Reduce Motion et la lisibilité des états EPG doivent être recettés.

## Phase 1C — composants communs (29 décembre 2026)

- `SectionHeader` factorise les titres de `Shelf`, les sections de recherche, abonnements et statistiques Music, ainsi que les en-têtes de réglages avec note. Les titres inline avec action et les variantes legacy spécialisées restent distincts.
- `SourceBadge` factorise les badges de `MediaCard`, les badges legacy de `YouTubeCard` et `WatchedBadge` en variantes neutre, Direct et accent, avec Reduce Transparency et dimensions tokenisées.
- Les états sélectionnés des pilules, lignes et boutons partagent `selectionOpacity` et le même repli opaque en Reduce Transparency.
- Vérifications statiques uniquement : **cette phase n’a été ni compilée, ni testée, ni recettée sur Apple TV**. Les previews, les titres longs, les accessoires de section, les badges sur images et les contrastes personnalisés doivent être recettés.

## Phase 1B — focus et interactions (29 décembre 2026)

- Les cartes `MediaCard`, `YouTubeCard`, `YouTubeHeroView`, `YouTubeLocalSubscriptionCardView` et `SeasonPosterPicker` utilisent le style natif `.card` ; les anciens styles custom restent temporairement en place pour le nettoyage 1F.
- Le dernier menu YouTube en `.sheet` utilise désormais `.fullScreenCover`, avec panneau centré, fond explicite, défilement Dynamic Type, sortie par Menu et exécution des actions différées à la fermeture.
- Le helper `PressHold` zero-size du menu legacy est masqué à VoiceOver. L’action destructive du panneau de statistiques Music possède une apparence dédiée ; le focus initial reste sur Cancel.
- `.scrollClipDisabled()` protège désormais les rails d’épisodes, d’historique, Up next et les pilules du lecteur contre le clipping du focus.
- Vérifications statiques uniquement : **cette phase n’a été ni compilée, ni testée, ni recettée sur Apple TV**. La contenance du focus, le style `.card`, la restauration après fermeture et le contraste destructif doivent être recettés à la Siri Remote.

## Cible courante — Phase 1A (29 décembre 2026)

- La cible minimale est désormais **tvOS 26.6**, sans fallback visuel pour les versions antérieures.
- La Phase 1A a fait l’objet de vérifications statiques uniquement : **aucune compilation, aucun test automatisé, aucune CI et aucune validation sur Apple TV n’ont été lancés**.
- Les mentions de tvOS 18 ou tvOS 26 dans les sections R0–R13 ci-dessous sont des recettes historiques. Elles ne définissent plus la cible supportée.
- Les fondations, les risques et la recette de cette phase sont détaillés dans [Design System — fondations tvOS 26.6](design-system-foundation.md).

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

## Refonte R13 du 28 décembre 2026 — Design system YouTube/Music

- **Tranche 1** : branche `refonte/R13-design-system-media`, mergée sur `main` à `cc90a576bd9881a314f2f0502648ddc88f396c1e` par push fast-forward autorisé ; PR **#86 MERGED**. Le run [52320088697](https://github.com/Helky-1/Englobed/actions/runs/52320088697) est **CI validée sur ce SHA exact** : six suites de tests, parité YouTube **364 clés / 15 catalogues**, build IPA et upload de l’artefact réussis. **Recetté Apple TV : non**, le rendu et le focus restent à vérifier sur device.
- **Tranche 2A** : branche `vibe/r13-media-tranche2-e8ecc3`, version initiale `5e411b0e8f5dfa5a9819c942d71d00afdf2d1107` avec le run [52324792064](https://github.com/Helky-1/Englobed/actions/runs/52324792064) **vert sur ce SHA exact** : six suites de tests, parité de localisation, build IPA et upload de l’artefact. Intégrée ensuite sur `main` par merge en préservant les correctifs récents ; les conflits de `MediaLoadingView.swift` et `YouTubeLocalSubscriptionCardView.swift` sont résolus en conservant les mises en page flexibles de `main`. **Statut actuel : CI du merge à exécuter et recette Apple TV non faite.** Fiche et recette : [R13 tranche 2A](refonte-r13-tranche2a.md).
- **Suite ouverte** : focus hérité, doubles chemins `YouTubePresentationMode`/`usesMediaStyle`, arbitrages de layout, sphère `Theme`, suppression des alias et recette device. Inter et `OFL.txt` restent subordonnés à l’accord utilisateur et aux captures.

## Refonte R10 du 28 décembre 2026 — Réglages et écrans annexes

- Branche : `refonte/R10-settings-annexes`, basée sur `main` `f33a3e6881529402649e393ba11e2c29f36d03dc`. Statut R10 : **partiel, écrans écrits et contrôlés statiquement, non compilés, non testés et non recettés**, livrés par PR draft sans push sur `main`. R11 n’est pas démarré.
- Périmètre : deux `List` groupées pour les 11 pages de réglages, lignes communes `ListRow`, choix et journaux opaques, panneaux QR/commandes en verre avec replis, connexion Stremio/invité et diagnostic YouTube. Les marges sont 80/60 pt, le changement de page se fait au clic et les QR utilisent 360 pt avec code Title2 monospacé à 57 pt. Top Shelf est relu mais inchangé.
- Preuves métier : **43 déclarations comparées**, dont 42 strictement identiques ; `refreshYouTubeRecentsCount()` change seulement de visibilité. Les stockages IPTV/TMDB, `LocalPairingServer*`, préférences, stores de diagnostic, packages et `TV/TopShelf/ContentProvider.swift` sont sans diff. Les libellés des 11 pages et les occurrences d’appels réseau/pairing/transfert sont conservés.
- Localisation : aucune clé ajoutée par rapport aux **916 littéraux `L()`** ; parité **372 clés / 15 catalogues**. Contrôles locaux : `git diff --check`, délimiteurs, **27 fichiers Swift sous 500 lignes** (maximum 397), ordre de **110 appels** de composants, `.task(id:)`, absence de `UserDefaults`, textes localisés, **59 liens relatifs** et scan sans motif de secret.
- **Non compilé, non testé et non recetté sur Apple TV** : `swift`, `swiftc`, `xcodebuild`, `xcodegen` et `sourcekit-lsp` sont absents. Le workflow manuel « Build IPA » doit être lancé sur `refonte/R10-settings-annexes` au SHA exact de la PR.
- Recette et risques détaillés dans [la fiche R10](refonte-r10.md) : inventaire de chaque réglage, focus des deux listes, addons/IPTV, QR/Keychain, export/import, diagnostic, deep links invité, Top Shelf, Dynamic Type extrême, Réduire transparence/animations, contraste, Mode Allégé, tvOS 18/26 et CI sur le SHA exact.

## Refonte R9 du 28 décembre 2026 — Twitch

- Branche : `refonte/R9-twitch`, basée sur `main` `28663e3d87f4364f994abb54662c759df93e6f4f`, puis poussée sur `main` à `f33a3e6881529402649e393ba11e2c29f36d03dc`. La PR **#82 est MERGED** le 28/12/2026 à 12:23:17 UTC. Statut R9 : **mergé, partiel, écrans contrôlés statiquement mais non compilés, non testés et non recettés sur `f33a3e6`**. R10 est livrée séparément sur `refonte/R10-settings-annexes`.
- Périmètre : parcours Following/Recommended/Trending/Categories, carte Twitch partagée avec la recherche, états chargement/vide/erreur/hors ligne, liaison Device Flow, colonne de chat opaque et overlay publicitaire. Les streams utilisent des cartes 16:9 de 410 pt ; les catégories conservent leur box art 2:3 de 260 pt. Le chat utilise 25/29 pt et le code de liaison du monospace Title2 à 57 pt.
- Les corps de **10 fonctions ou propriétés métier** sont mécaniquement identiques à la base : rechargement et catégories, Device Flow/QR, anti-pub et VOD-delay. `TwitchItemBridge.swift`, `PlayerView+Twitch.swift`, `PlayerScreen+Controls.swift`, `PlayerScreen+Panels.swift` et `PlayerScreen+Overlays.swift` sont sans diff. Les filtres et closures de lecture de la recherche sont conservés ; aucun appel Helix, HLS ou IRC n’est ajouté ou supprimé.
- Localisation : aucune clé ajoutée par rapport aux **916 littéraux `L()`** de la base ; parité **372 clés / 15 catalogues**. Contrôles locaux : `git diff --check`, délimiteurs, **9 fichiers Swift sous 500 lignes** (maximum 490), revue des initialiseurs, `.task(id:)`, absence de `UserDefaults`, textes localisés et scan sans motif de secret. Les images passent par `CachedImage`, avec plafond de décodage 512 px et 256 px en Mode Allégé.
- **Non compilé, non testé et non recetté sur Apple TV** : `swift`, `swiftc`, `xcodebuild`, `xcodegen` et `sourcekit-lsp` sont absents. Le workflow manuel « Build IPA » doit être lancé sur `refonte/R9-twitch` ou `main` au SHA `f33a3e6881529402649e393ba11e2c29f36d03dc`.
- Recette et risques détaillés dans [la fiche R9](refonte-r9.md) : parcours et lecture en un clic, retour sur la même carte, Device Flow/Cancel/Retry/réauthentification, chat IRC et VoiceOver, qualité/publicité/VOD-delay, focus, états hors ligne, Dynamic Type extrême, Réduire transparence/animations, contraste, Mode Allégé, tvOS 18/26 et CI sur le SHA exact.

## Refonte R8 du 28 décembre 2026 — IPTV, guide et zapping

- Branche : `refonte/R8-iptv`, basée sur `main` `90a7a7fb64b6658b94f307176127fe1e77c318b8`, puis poussée sur `main` à `28663e3d87f4364f994abb54662c759df93e6f4f`. La PR **#81 est MERGED** le 28/12/2026 à 12:10:41 UTC. Statut R8 : **mergé, partiel, écrans contrôlés statiquement mais non compilés, non testés et non recettés sur `28663e3`**. R9 est ensuite mergée à `f33a3e6` et R10 est livrée séparément sur `refonte/R10-settings-annexes`.
- Périmètre : accueil Direct et cartes 16:9, catégories en `SectionPills`, guide UIKit et repli SwiftUI, fiche programme, bandeau de zapping en verre et navigateur de chaînes du lecteur en `ListRow`. Les marges centrales sont 80/60 pt, les textes utilisent les styles sémantiques et le focus des commandes est blanc à contenu sombre.
- Les corps de **70 fonctions et types métier** sont mécaniquement identiques à la base. Six différences sont limitées à la cible de logos, aux métriques du guide et aux animations du rail. Aucun appel `prefetchEPG`, `refreshEPG`, `epgPrefetch.request`, `pagedChannelIds` ou `reload` n’est ajouté ou supprimé dans le diff.
- Les bornes IPTV sont conservées : fenêtre UI softCap 400 / 128, pages SQLite 200, cache guide 64 × 3 pages, cache EPG 400 × 16 et logos 64/128/256/512 avec plafond 256 en Mode Allégé. Les listes de chaînes restent virtualisées ; la fluidité d’un très grand catalogue et le coût des timelines EPG isolées restent à mesurer sur appareil.
- Localisation : aucune clé ajoutée ou retirée ; parité **372 clés / 15 catalogues**. Contrôles locaux : `git diff --check`, délimiteurs, **21 fichiers Swift sous 500 lignes** (maximum 478), `.task(id:)`, absence de `UserDefaults`, textes localisés, comparaison métier et scan sans motif de secret. Les API UIKit douteuses ont été corrigées statiquement : suppression de `titleNumberOfLines` et usage de `UIAccessibility.isDarkerSystemColorsEnabled`.
- **Non compilé, non testé et non recetté sur Apple TV** : `swift`, `swiftc`, `xcodebuild` et `xcodegen` sont absents. Le workflow manuel « Build IPA » doit être lancé sur `refonte/R8-iptv` au SHA exact de la PR.
- Recette et risques détaillés dans [la fiche R8](refonte-r8.md) : catalogue massif, absence de chargement EPG supplémentaire, focus du guide et du navigateur, zapping et disparition du bandeau, cache hors ligne, Dynamic Type/VoiceOver, Réduire transparence/animations, contraste, Mode Allégé, tvOS 18/26 et CI sur le SHA exact.

## Refonte R7 du 28 décembre 2026 — Lecteur vidéo

- Branche : `refonte/R7-player`, basée sur `main` `c4dc03c328ee771208a0b459bd1c562fc7e1bb42`, puis poussée sur `main` à `90a7a7fb64b6658b94f307176127fe1e77c318b8` ; `origin/main` a été revérifié à ce SHA. La PR **#80 est MERGED** le 28/12/2026 à 11:35:02 UTC. Statut R7 : **mergé, partiel, habillage contrôlé statiquement mais non compilé, non testé et non recetté sur `90a7a7f`**. R8 et R9 sont ensuite mergées, respectivement à `28663e3` et `f33a3e6` ; R10 est livrée séparément sur `refonte/R10-settings-annexes`.
- Périmètre : titre en bas à gauche, commandes rondes, pilules de panneaux, progression blanche continue ou segmentée par chapitres, temps monospacés, direct/DVR, skip, Up next, attente différée de 2 secondes et erreurs harmonisées. `VideoSurface` conserve `scaleAspectFit` ; aucun fichier `PlayerView*` n’est modifié.
- Les corps de **36 fonctions** et **28 propriétés calculées** de lecture, scrub, skip, autoplay, zapping, panneaux, file et DVR sont mécaniquement identiques à R6. `toggleTwitchChat()` reprend les instructions de la closure existante ; seuls les jetons visuels de `liftShare`, les images et les tâches à identifiant stable changent de forme.
- W8 : les branches legacy Up next/paroles et les anciens styles restent derrière leurs gates ou pour R11. Sur `main` courant, `ZapBanner` et `PlayerChannelBrowser` sont migrés par R8 ; `TwitchChatOverlay` est migré par R9 sur `main` ; R10 est livrée séparément. Leur coexistence avec le nouveau chrome est un risque de recette, pas une validation acquise.
- Localisation : aucune clé ajoutée ou retirée ; parité **372 clés / 15 catalogues**. Contrôles locaux : `git diff --check`, délimiteurs, **28 fichiers Swift sous 500 lignes**, ordre de **36 appels** de composants, `.task(id:)`, textes localisés, comparaison métier et scan sans motif de secret. Ces contrôles statiques ne constituent pas une compilation.
- **Non compilé, non testé et non recetté sur Apple TV** : `swift`, `swiftc`, `xcodebuild` et `xcodegen` sont absents. Le workflow manuel « Build IPA » doit être lancé sur `refonte/R7-player` ou `main` au SHA `90a7a7fb64b6658b94f307176127fe1e77c318b8` ; la session ne réessaie pas le dispatch refusé HTTP 403.
- Recette et risques détaillés dans [la fiche R7](refonte-r7.md) : Retour panneau → habillage → lecteur pour VOD/direct/DVR/YouTube/Twitch, reprise, seek, chapitres, sous-titres, zapping sans EPG supplémentaire, attente de 2 s/freeze-frame, focus restauré, skip/autoplay, chat Twitch, Dynamic Type/VoiceOver, Réduire transparence/animations, contraste, Mode Allégé, tvOS 18/26 et CI sur le SHA exact.

## Refonte R6 du 28 décembre 2026 — YouTube Music

- Branche : `refonte/R6-music`, basée sur `main` `f30a4e137c55ef45630b62a7dacb94e3637e5df4`, puis poussée sur `main` à `c4dc03c328ee771208a0b459bd1c562fc7e1bb42` ; `origin/main` a été revérifié à ce SHA. La PR **#79 est MERGED** le 28/12/2026 à 11:14:03 UTC. Statut R6 : **mergé, partiel, écrans contrôlés statiquement mais non compilés, non testés et non recettés sur `c4dc03c`** ; ses gates CI/device restent ouverts. R7, R8 et R9 sont ensuite mergées, respectivement à `90a7a7f`, `28663e3` et `f33a3e6` ; R10 est livrée séparément sur `refonte/R10-settings-annexes`.
- Périmètre : accueil, Explorer, recherche avec état initial explicite, bibliothèque, albums/playlists/artistes, « En lecture », paroles, progression, transport, file, options, menus, playlists locales et mini-lecteur. Cartes 260 pt, pochette de collection 480 pt, pochette Now Playing 560/320 pt et capsule mini-lecteur 120 pt.
- Les fonctions de lecture, Previous/Next/replay, file, favoris, Watch later, radio, playlists, sauvegarde et restauration du focus sont mécaniquement identiques à R5 pour les fonctions existantes. `playAll()` et `shuffle()` reprennent les closures R5. Aucun fichier `Player*` ou package n’est modifié.
- Legacy Now Playing conserve son contenu complet et `MusicNowPlayingControlsView` inchangé. Le gate Legacy header reste limité à son ancien composant ; sa coexistence avec la page migrée est documentée comme un point W8 à recetter, pas comme une validation acquise. Le mini-lecteur conserve son `safeAreaInset`.
- Localisation : une clé ajoutée, `Start typing to search YouTube Music.`, dans les 15 catalogues ; aucune clé retirée et format positionnel anglais existant conservé. JSON valide et parité **372 clés / 15 catalogues**.
- Contrôles locaux réussis : `git diff --check`, délimiteurs et limite de 500 lignes sur **34 fichiers Swift**, ordre de **36 appels `ListRow`**, comparaison mécanique des fonctions métier, absence de `.sheet` dans `Music*.swift`, `.task(id:)`, textes localisés et scan sans motif de secret. Ces contrôles statiques ne constituent pas une compilation.
- **Non compilé, non testé et non recetté sur Apple TV** : `swift`, `swiftc`, `xcodebuild` et `xcodegen` sont absents. Le workflow manuel « Build IPA » doit être lancé sur `refonte/R6-music` ou `main` au SHA `c4dc03c328ee771208a0b459bd1c562fc7e1bb42` ; la session ne réessaie pas le dispatch refusé HTTP 403.
- Recette et risques détaillés dans [la fiche R6](refonte-r6.md) : cartes et collections, recherche, playlists, Play all/Shuffle, paroles et transport, un seul effet Play/Pause, file et menus, focus des couvertures, mini-lecteur/safe area, Legacy Now Playing/header, Dynamic Type/VoiceOver, Réduire transparence/animations, contraste, Mode Allégé, tvOS 18/26 et CI sur le SHA exact.

## Refonte R5 du 28 décembre 2026 — YouTube

- Branche : `refonte/R5-youtube`, basée sur `main` `c4b98712efb60fcd8c93407726034f0b6812b663`, puis poussée sur `main` à `f30a4e137c55ef45630b62a7dacb94e3637e5df4` ; `origin/main` a été revérifié à ce SHA. R4 est poussée à `c4b9871` et la PR **#77 est MERGED** le 28/12/2026 à 10:37:02 UTC. La PR R5 **#78 est MERGED** le 28/12/2026 à 10:57:50 UTC. Statut R5 : **mergé, partiel, écrans contrôlés statiquement mais non compilés, non testés et non recettés sur `f30a4e1`** ; ses gates CI/device restent ouverts.
- Périmètre : accueil YouTube avec hero Reprendre conditionnel et accès à l’historique conservé, quatre `SectionPills`, recherche `.searchable`, Abonnements/Explorer/Bibliothèque, cartes `MediaCard` 410 × 230,625 pt, fiche et collections avec `HeroHeader`, Up next/`ListRow`, Play all/Follow et menu roadmap en `OptionsPanel`/`fullScreenCover`.
- W8 : les branches legacy des composants partagés et le `.sheet` du menu legacy sont conservés. Le lecteur reste à R7, Music à R6, le diagnostic/transfert à R10 et les interfaces legacy à R11. Aucune dépendance, requête, donnée, fonction produit ou logique de lecture n’est ajoutée.
- Les fonctions de navigation, recherche, détails, Up next, reprise, pagination, Play all, filtres et Watch later sont mécaniquement identiques à `HEAD`, ainsi que les propriétés calculées de filtrage et de visibilité. Seuls présentation, prefetch image, états et focus déclaratif changent. Un bandeau hors ligne conserve le contenu cache visible.
- Localisation : trois clés entrent dans le périmètre YouTube, aucune n’est retirée. Les deux durées `%@h %@m` et `%@m` sont ajoutées au catalogue anglais et leurs traductions existantes à `tv-strings.json` ; `Something went wrong.` était déjà présent partout. JSON valide et parité **371 clés / 15 catalogues**.
- Contrôles locaux réussis : `git diff --check`, délimiteurs et limite de 500 lignes sur **41 fichiers Swift**, revue des initialiseurs et de l’ordre des arguments, progressions 0…1, comparaison mécanique des fonctions métier et scan des lignes ajoutées sans motif de secret. Ces contrôles statiques ne constituent pas une compilation.
- **Non compilé, non testé et non recetté sur Apple TV** : `swift`, `swiftc`, `xcodebuild` et `xcodegen` sont absents. Le workflow manuel « Build IPA » doit être lancé sur `refonte/R5-youtube` ou `main` au SHA `f30a4e137c55ef45630b62a7dacb94e3637e5df4` ; la session ne réessaie pas le dispatch refusé HTTP 403.
- Recette et risques détaillés dans [la fiche R5](refonte-r5.md) : ordre des rayons/filtres/appui long, clic direct et retour sur la même carte, absence de double hero, visibilité et focus du champ `.searchable` avec le toolbar R3, fiche/collection/pagination, menu et focus voisin, hors ligne cache, titres longs/Dynamic Type/VoiceOver, safe areas, Réduire transparence/animations, contraste, Mode Allégé, tvOS 18/26 et CI sur le SHA exact.

## Refonte R4 du 28 décembre 2026 — Stremio, recherche et versions

- Branche : `refonte/R4-stremio`, basée sur `main` `0414f085c8acf287a5f353b1ccfc9f3ec125c40b`, puis poussée sur `main` à `c4b98712efb60fcd8c93407726034f0b6812b663` ; PR **#77 MERGED** le 28/12/2026 à 10:37:02 UTC. Statut R4 : **mergé, partiel, écrans contrôlés statiquement mais non compilés, non testés et non recettés sur ce SHA** ; ses gates CI/device restent ouverts.
- Périmètre : Home sans hero avec ordre et `RailFocusMemory` conservés, cartes 16:9 et affiches 260/320/410, Discover/Catalog/Favourites avec Title2 et `SectionPills`, Search système avec états explicites et résultats IPTV/Stremio Live/Twitch migrés dans cet écran seulement, Detail avec HeroHeader/saisons/épisodes/casting, et Versions en panneau droit de 800 pt avec `ListRow`.
- W8 : les écrans R4 et leurs états sont migrés ensemble. Les écrans principaux IPTV et Twitch restent pour R8/R9. `personImage` reste `nil`, aucune requête casting/EPG/Twitch n’est ajoutée et aucun package, lecteur, Guide UIKit, YouTube ou Music n’est modifié.
- Versions est découpé en quatre fichiers. `load`, `open`, `clock` et `VersionRow.make` sont mécaniquement identiques à `HEAD`. `LastVersions.get` est lu dans `.task(id:)`, la version reprise est cochée et le focus déclaratif vise la version reprise ou la première lisible. La présentation `fullScreenCover` de `PlayFlow` est inchangée.
- Les artworks de production utilisent `CachedImage` et les paliers existants 256/512 px. Les previews et le gate trailer sont conservés. Réduire la transparence rend opaque les sélections, badges, pistes et le scrim de Versions ; le verre reste sur `englobedGlass`/`Color.clear`.
- Localisation : exactement trois clés Swift ajoutées et aucune retirée ; **3 clés R4 / 15 catalogues** et parité YouTube conservée à **368 clés / 15 catalogues**. JSON valide.
- Contrôles locaux réussis : `git -c core.whitespace=cr-at-eol diff --check`, délimiteurs et limite de 500 lignes sur **40 fichiers Swift**, revue des signatures/progressions 0…1, comparaison mécanique des fonctions métier à `HEAD` (seule la cible de prefetch image de Search change), et périmètre Git sans package/données/réseau/lecteur. Ces contrôles statiques ne constituent pas une compilation.
- **Non compilé, non testé et non recetté sur Apple TV** : `swift`, `swiftc`, `xcodebuild` et `xcodegen` sont absents. Le workflow manuel « Build IPA » doit être lancé sur le SHA `c4b98712efb60fcd8c93407726034f0b6812b663` (`refonte/R4-stremio` ou `main`) ; la session ne réessaie pas le dispatch refusé HTTP 403.
- Recette et risques détaillés dans [la fiche R4](refonte-r4.md) : 30 cartes rapides, titres longs/images absentes/Dynamic Type, ordre et focus Home, previews/Mode Allégé, retour Detail/lecteur, saisons/Menu/VoiceOver, états Search, Versions et coche, safe areas avec sidebar/mini-lecteur, centrage des états, Réduire transparence/animations, contraste, tvOS 18/26 et absence de chargement EPG supplémentaire.

## Refonte R3 du 28 décembre 2026 — navigation système

- Branche : `refonte/R3-navigation`, basée sur `main` `daecd39`, puis poussée sur `main` jusqu’à `0414f085c8acf287a5f353b1ccfc9f3ec125c40b` ; PR **#76 MERGED** le 28/12/2026 à 10:09:49 UTC. Statut : **mergé, partiel, navigation contrôlée statiquement mais non compilée, non testée et non recettée sur ce SHA**. La poursuite fait suite à l’instruction utilisateur « Push sur main et continue les lots » ; R0 reste ouvert pour CI/captures et R2 pour compilation/tvOS 18/transparence/T22.
- `MainViewContent` utilise `TabView(selection:)` et `.tabViewStyle(.sidebarAdaptable)` avec neuf destinations : Recherche, Accueil, Découvrir, Direct, Vidéos, Musique, Twitch, compte existant et Réglages. Chaque entrée a un `Label` texte + SF Symbol. Les `rawValue`, les sept pages de démarrage et le mapping des pages sont conservés.
- Un `NavigationStack` par place utilise le dictionnaire `paths` parent. `mountedPlaces`, `isShellPlaceActive`, les environnements de navigation/lecture, `playFlow`, les deep links, les notifications et `exitAction` sont conservés. Le mini-lecteur reste dans le `safeAreaInset` parent. Les resets différés et le focus manuel du rail/top bar sont retirés du Shell ; le système possède désormais le chrome et son focus.
- Safe areas : suppression des paddings/mask/ignoresSafeArea globaux du Shell, correctif central des helpers utilisés par 34 fichiers, retrait des compensations du backdrop Stremio et des inserts hauts YouTube. Les 19 usages directs de `pageMargin`/`pageInset` et les `ignoresSafeArea` propres aux pages restent à migrer dans R4–R10 ; aucun rendu T1 n’est revendiqué.
- Le réglage Rail/Top bar est conservé mais ne pilote plus le chrome R3 : il est temporairement visible sans effet et son sort attend la validation utilisateur. `RailButtonStyle`, `RailEntry`, `TopTab` et les métriques legacy restent pour R11. **Prevent accidental exit reste à `true` par défaut** ; le passage proposé à `false` n’est pas appliqué.
- Contrôles locaux réussis : JSON valide, parité YouTube **368 clés / 15 catalogues**, `git -c core.whitespace=cr-at-eol diff --check`, délimiteurs et limite de 500 lignes sur **9 fichiers Swift**, ordre des onglets/pages de démarrage, comparaison du code de navigation et des routes à `HEAD`, présence des environnements/mini-lecteur et périmètre sans package/données/réseau/lecteur. Ces contrôles statiques ne constituent pas une compilation.
- **Non compilé, non testé et non recetté sur Apple TV** : `swift`, `swiftc`, `xcodebuild` et `xcodegen` sont absents. Le workflow manuel « Build IPA » doit être lancé sur `refonte/R3-navigation` ; la session ne réessaie pas le dispatch refusé HTTP 403.
- Recette et risques détaillés dans [la fiche R3](refonte-r3.md) : focus et Retour avec la sidebar, conservation position/path, montage et gel des onglets, deep links, mini-lecteur/file/Now Playing, safe areas, Dynamic Type/VoiceOver, tvOS 18/26 et smoke tests Stremio/IPTV/Twitch/YouTube/Music. La coexistence réelle du `TabView` avec le mini-lecteur est un point bloquant à mesurer, non un dysfonctionnement affirmé.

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
