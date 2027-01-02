# Design System — cartographie des composants

- **État** : photographie statique au 29 décembre 2026, après la convergence DS-2 et les passes « Apple TV épuré » (cartes nues, fiches enrichies et Accueil immersif).
- **Cible** : tvOS 26.6, SwiftUI et Siri Remote.
- **Limite** : ce document décrit les références présentes dans le code ; il ne constitue ni une compilation, ni des tests, ni une recette sur Apple TV.
- **Documents associés** : [fondations et tokens](design-system-foundation.md), [règles graphiques](design-regles.md), [audit de convergence](audits/design-system-convergence.md) et [validation](validation.md).

## 1. Tokens et namespaces

| Espace | Responsabilité | État après DS-2 |
| --- | --- | --- |
| `EnglobedDesign` | Couleurs, typographie système, espacements, dimensions, rayons, matériaux et animations | Namespace privilégié pour les nouveaux appels |
| `EnglobedTheme` | Personnalisation du fond et de l’accent, anciennes métriques et couleurs legacy | Conservé pour les réglages et les appels actifs ; chaîne Inter inactive retirée |
| `Theme` | Alias de `EnglobedTheme` | Encore actif pour `px`, quelques gris et la navigation |
| `MediaTheme` | Alias de `EnglobedTheme` | Encore actif pour les métriques de focus ; couleurs/dimensions média dormantes conservées |

Les fichiers de tokens courants sont dans `TV/Sources/DesignSystem/Tokens/` :

- `EnglobedDesign+Colors.swift` : texte, accent, direct/erreur et contraste sur accent ;
- `EnglobedDesign+Typography.swift` : rôles de fontes système, monospace et icônes ;
- `EnglobedDesign+Layout.swift` : espacements, grilles, rayons, badges et focus ;
- `EnglobedDesign+Materials.swift` : surfaces opaques, bordures, sélections et badges ;
- `EnglobedDesign+Motion.swift` : durées de fondu et prise en compte de Reduce Motion.

La table de correspondance ancien token → nouveau token, avec valeurs et risques, est dans [l’audit DS-2](audits/design-system-convergence.md#4-correspondance-des-tokens-et-couleurs).

## 2. Composants communs et consommateurs

| Composant | Rôle | Consommateurs ou périmètre constatés |
| --- | --- | --- |
| `MediaCard` | Carte de contenu, image dominante, progression et badges | Catalogues, accueil, Direct, Music, Twitch, YouTube et rails ; carte nue `.buttonStyle(.borderless)` + `.hoverEffect(.highlight)` sur l’artwork, texte au focus seul pour les affiches 2:3 (`textOnFocusOnly`) et résumés d’épisode (`footnoteOnFocusOnly`), hauteur réservée |
| `Shelf` | Rail avec titre et contenu, espacement des cartes injectable | Accueil, détail, recherche, Music, YouTube et plusieurs écrans legacy ; 48 pt sur les fiches |
| `SectionHeader` | Titre de section, note et accessoire | `Shelf`, recherche, abonnements YouTube, statistiques Music, réglages et squelettes |
| `SourceBadge` | Badge neutre, Direct ou accent | `MediaCard`, `YouTubeCard` et `WatchedBadge` |
| `QualityBadge` | Badge technique texte seul, 40 pt de haut, contour monochrome et inversion au focus | `VersionBadgeLine` ; fonds pleins réservés à « 4K » et « Dolby Vision », label VoiceOver |
| `ListRow` | Ligne de liste, sélecteur ou action avec métadonnées | Files Music, panneaux, réglages, browser de chaînes et menus YouTube |
| `VersionRowView` | Source sur trois lignes, badges limités à cinq, fichier tronqué au milieu puis trois lignes au focus | `VersionsSourceList` ; métadonnées issues de `StreamTriage`, raison d’indisponibilité et cache explicite |
| `VersionBadgeLine` | Rangée horizontale de cinq `QualityBadge` maximum, sans retour à la ligne | Lignes qualité et audio/langues/taille de `VersionRowView`, dans l’ordre canonique du modèle |
| `SectionPills` | Filtres et sélecteurs en pilules, coche de sélection optionnelle | Détail, Direct, Music, réglages IPTV, versions et navigation YouTube ; sans coche pour les saisons |
| `HeroHeader` | En-tête full-bleed à métriques injectées ; variantes Film 800 pt et Série 640 pt, colonne 860 pt et logo 700 × 200 | Détail Stremio avec dégradé long et bloc bas ; collections et parcours YouTube conservent les métriques standard |
| `PersonCard` | Portrait circulaire fixe de 200 × 200 pt, texte leading dans une réserve de 144 pt et focus natif sur l’artwork | Distribution des fiches ; nom latin TMDB `original_name` si le nom décodé utilise un alphabet non latin |
| `PrimaryPlayButton` | Action de lecture principale, libellé explicite (« Lecture » / « Reprendre » + temps restant) | Headers de détail, collections, Music et guides ; verre au repos, blanc au focus |
| `CircleGlassButton` | Action circulaire secondaire ou contrôle de lecture | Headers, mini-lecteur, Music Now Playing, lecteur et panneaux |
| `OptionsPanel` | Panneau d’options génériques | Music, lecteur et menus YouTube ; plus utilisé par Versions |
| `VersionsView` | Écran plein de choix de source, filtres verticaux de 480 pt et groupes de qualité | `PlayFlow` ; recommandation StreamTriage, focus initial et navigation gauche/droite avec mémoire de position |
| `SettingsPanel` | Panneau de réglages contextuel, verre ou opaque | Réglages et commandes associées |
| `ActionMenu` | Menu d’actions avec modèle `Item` | `SectionPills`, actions de détail et démo DEBUG |
| `TransportBar` | Barre de transport de démonstration | `RefonteDemoView` et previews ; distinct des transports de production |
| `MusicNowPlayingView` | Now Playing Music plein écran (présentation « Roadmap » : artwork, paroles LrcLib, progression, transport groupé) | `PlayFlow` (fullScreenCover, branche `isMusicPlayback`) ; session `MusicPlaybackSession` ; décision produit du 1er janv. 2027 : vitesse/sleep timer via Options uniquement |
| `MusicMiniPlayerView` | Mini-lecteur Music (pochette, titre/artiste, Previous/Play/Next/Queue) | **Une insertion par surface** (cartographie clarifiée LOT 4.7-2-A-R, 1er janv. 2027) : écran principal via `MainViewContent.safeAreaInset` ; surfaces `fullScreenCover` (Versions, Player vidéo, Collection YouTube) via `.musicMiniPlayerOverlay` (`PlayFlow.swift:161, 210, 215`, chacun dans la closure de son cover) ; aucune double insertion simultanée démontrée (finding NP-01 initial invalide, corrigé) |

Les cartes conservent leur image et leur texte comme contenu principal. Aucun `englobedGlass` direct n’est appliqué à `MediaCard`.

## 3. Boutons, focus et interactions

### Styles natifs retenus

Aucun composant n’utilise plus `.buttonStyle(.card)` (plateau gris). `MediaCard` et `SeasonPosterPicker` — les deux seuls fichiers qui l’utilisaient à la vérification lexicale — sont passés à `.buttonStyle(.borderless)` avec `.hoverEffect(.highlight)` sur l’artwork seul : focus natif blanc sur l’image, texte sur le fond de page, aucun second effet de focus.

`ActionMenu`, `EnglobedOfflineBanner` et la démo DEBUG utilisent `.buttonStyle(.bordered)`. Aucun `.buttonStyle(.plain)`, `.buttonStyle(.glass)` ou `.buttonStyle(.glassProminent)` natif n’est actif dans les sources.

### Styles custom encore actifs

| Style | Consommation | Décision |
| --- | --- | --- |
| `RefonteCommandButtonStyle` | Commandes glass, prominent, destructive, plain et surface | Conservé avec ses métriques de commande |
| `MediaButtonStyle` | Actions YouTube et retry de `MediaErrorView` | Conservé ; wrapper `Focused` redondant retiré |
| `MediaRowStyle` | Aucun consommateur (vérifié repo-wide) | **Supprimé le 30/12/2026** (sous-lot A8 du LOT 3.4) ; confirmation compilation Phase 6 |
| `MediaMenuRowStyle` | Aucun consommateur ; alias `MusicSongMenuRowStyle` lui-même sans consommateur ; `YouTubeItemMenuView` utilise `ListRow` | **Supprimé avec son alias le 30/12/2026** (sous-lot A8) ; confirmation compilation Phase 6 |
| `SoftPillStyle` | Notice deep-link de `MainViewContent` | Conservé avec `.focusLift` |
| `LiveTVChromeButtonStyle` | 7 appels Direct (pilules, icônes, menu d'heures, guide) | Exception Direct documentée ; valeurs via `EnglobedMetrics.direct*` (LOT 3.3) |
| `LiveTVCardFocusStyle` | Carte de chaîne Direct (`LiveTV+Card.swift:133`) | Exception Direct documentée ; valeurs via `EnglobedMetrics.direct*` (LOT 3.3) |

`.mediaFocus` n'est appelé que par `MediaButtonStyle` (`MediaButtonStyle.swift:33`) depuis la suppression des styles dormants `MediaRowStyle`/`MediaMenuRowStyle` (sous-lot A8 du LOT 3.4, 30/12/2026) ; le case `.row` de `MediaFocusStyle.Kind`, désormais sans appelant, est conservé par précaution et à évaluer en Phase 6. `.focusLift` reste appelé par `SoftPillLabel`. `EnglobedFocusStyle`, `EnglobedFocusKind`, `FocusRing` et les alias de `Motion.swift` restent donc nécessaires. Depuis le LOT 3.3, toutes les valeurs de focus des styles custom résolvent via `EnglobedMetrics` (variantes `media`/`commande`/`rail`/`direct` et champs carte/bouton existants) ; le socle de focus Direct (`focusFill`/`focusScaleValue`) est mutualisé dans `LiveTVStyle` (sous-lot A9 du LOT 3.4) à comportements strictement identiques. Audit complet des boutons, états pressé/désactivé/sélectionné et arbitrages : [audit boutons LOT 3.4](audits/design-system-buttons-lot-3-4.md) (30 décembre 2026).

La sélection est **blanche translucide** (`selectionColor` blanc par défaut dans `RefonteCommandButtonStyle`, `CircleGlassButton` et `SectionPills`, teinte à `EnglobedDesign.selectionOpacity`) ; le violet (accent) est réservé à la progression et aux badges « vu ». Le badge de sélection de `MediaCard` est un cercle blanc à coche encre.

`MediaFocusStyle` utilise directement `EnglobedDesign.focus`. Son anneau reste blanc, indépendant de l’accent, avec les mêmes largeurs, offsets, ombres et animations. Les anciennes propriétés `MediaTheme.focusRing`, `EnglobedTheme.ringWidth` et `ringOffset` ont été retirées après migration ou absence d’appel. `MediaTextFieldStyle` et `YouTubeSearchBar` ont été supprimés dans le LOT 4.6 A1 après vérification de l’absence de consommateurs ; les champs de recherche utilisent `.searchable`.

Les overlays tvOS utilisent `.fullScreenCover`, pas `.sheet`. La contenance du focus, le clipping, le focus initial et sa restauration restent à recetter à la Siri Remote.

## 4. États d’interface

| Famille | Composants | Responsabilité et utilisation |
| --- | --- | --- |
| États pleins communs | `EnglobedMessageStateView`, `EnglobedOfflineBanner` | Vide, erreur, hors ligne, actions primaire/secondaire et cache hors ligne |
| Conteneur générique | `EnglobedContentStateView` | Skeleton injecté, action empty et offline avec/sans cache ; Detail, Home, Direct, YouTube et démo |
| Conteneur média | `MediaContentStateView` | `MediaLoadingView.Kind`, empty avec icône et erreur/offline inline ; **conservé, aucune référence Swift hors de son propre fichier à `106be98`** |
| États média | `MediaEmptyStateView`, `MediaErrorView`, `MediaLoadingView` | `MediaErrorView` actif (`SearchView+Results.swift:66`) ; `MediaEmptyStateView` et `MediaLoadingView` conservés, consommateurs de production non démontrés ; previews DEBUG distinctes |
| Skeletons communs | `EnglobedSkeletonView`, `RefonteSkeletonGrid` | Formes unitaires et grilles de rails/catalogues |
| Skeletons de rails | `SkeletonRow`, `HomeCatalogSkeletonList` | Titre, nombre de cartes et dimensions de shelf encore utilisés |

À `106be98`, dans les sources Swift, `MediaEmptyStateView` n’est référencé que par `MediaContentStateView`, `MusicNowPlayingStateView` (lui-même sans constructeur courant) et son preview DEBUG ; `MediaLoadingView` seulement par `MediaContentStateView` et ses previews DEBUG. Ces références orphelines et ces previews ne démontrent pas un chemin de production actif, mais ne prouvent pas non plus que les composants sont définitivement inutiles : ils restent conservés. Les pages et collections YouTube utilisent `EnglobedContentStateView`, `YouTubeEmptyState` et `YouTubeInlineErrorView` (`YouTubePageContentView.swift:33,67,85` ; `YouTubeCollectionView.swift:141-151`).

Les fills de squelette utilisent `EnglobedDesign.skeletonSurface`. Les conteneurs actifs ne sont pas fusionnés : leurs callbacks, leurs squelettes, leur gestion du cache et leurs informations utilisateur diffèrent.

`ContentStateView`, `ContentSkeletonGrid`, `ContentSkeletonStyle` et `Motion.skeletonDelayMs` ont été supprimés dans `864c510`. Les références à ces symboles étaient limitées à leurs déclarations et au bloc orphelin. Le skeleton différé de 180 ms et le focus de retry de ce conteneur n’étaient donc pas des comportements actifs à porter ailleurs. `SkeletonRow` et `HomeCatalogSkeletonList` sont conservés.

## 5. Surfaces Liquid Glass

Le point d’entrée commun est `englobedGlass(shape:variant:borderOpacity:)` — extension `View` (auparavant `Color`), implémentée par `RefonteGlassModifier` :

- `.regular` pour les surfaces fonctionnelles ;
- `.clear(overLightContent:)` seulement en preview DEBUG actuellement ;
- surface opaque `#1C1F25` avec Reduce Transparency ;
- bordure renforcée avec Increase Contrast.

Les 11 appels directs de production sur `Color.clear` sont :

- `TransportBar` ;
- `MusicNowPlayingTransportView`, `MusicMiniPlayerView`, `MusicView+Shelves` et `ZapBanner+Layout` ;
- `OptionsPanel`, `SettingsPanel`, `SectionPills`, `PlayerChannelBrowser`, `StremioSignInView` et `TwitchLinkView`.

`RefonteCommandButtonBody` (commandes, dont les boutons et pilules du lecteur) n’utilise plus `Color.clear.englobedGlass` en background : il applique `englobedGlass` **directement sur le label** (apparence `.glass` non focalisée), une seule surface de verre au contenu net, y compris dans le `GlassEffectContainer` du lecteur. Le repli Reduce Transparency reste dans `RefonteGlassModifier`.

Dix modificateurs `.glassEffectTransition(.materialize)` directs sont présents, auxquels s’ajoutent quatre appels paramétrés `.materialize` et deux modificateurs génériques `glassEffectTransition(glassTransition)`. `.identity` reste le défaut de `CircleGlassButton` et `PlayerControlButtons`.

Un seul `GlassEffectContainer(spacing: 20)` existe, autour des `transportControls` dans `TV/Sources/PlayerScreen+Controls.swift`. Son espacement correspond au HStack et le `.focusSection()` reste à l’extérieur.

Aucun `glassEffectID`, `glassEffectUnion`, `.interactive()`, style natif glass, `.regularMaterial`, `.sheet` ou usage actif de `.matchedGeometry` n’est présent. DS-2 n’ajoute aucune de ces API. La sidebar reste le `TabView(.sidebarAdaptable)` système.

## 6. Nettoyage effectué en DS-2

| Élément supprimé ou simplifié | Preuve statique | Commit |
| --- | --- | --- |
| `EnglobedTypography` et anciennes API `font`/`fontName`/`Weight`/`symbol`/`mono` | Aucun consommateur externe ; zéro référence après suppression | `b51e7ff` |
| `MediaTheme.FontRole`, `font` et `mediaSymbol` | Aucun appel lexical | `b51e7ff` |
| `TrailingIconLabel` | Uniquement sa déclaration, aucun `.labelStyle` consommateur | `9ef3394` |
| `ContentStateView`, `ContentSkeletonGrid`, `ContentSkeletonStyle` | Références limitées au bloc orphelin | `864c510` |
| `Motion.skeletonDelayMs` | Seul consommateur dans le conteneur supprimé | `864c510` |
| `MediaTheme.focusRing` | Deux consommateurs migrés vers le même blanc | `5c17f94` |
| `EnglobedTheme.ringWidth` et `ringOffset` | Aucun appel lexical | `5c17f94` |
| Wrappers `Focused` de `MediaButtonStyle` et `MediaRowStyle` | Valeur de focus sans effet sur le rendu | `5c17f94` |

Ces suppressions reposent sur des recherches lexicales dans tous les fichiers Swift, pas sur une analyse de compilation. Les composants encore référencés sont conservés.

## 7. Dette et limites restantes

- 32 appels `Theme.px` et 7 appels `Theme.gray*` restent actifs ; les 5 jetons de focus `MediaTheme` (9 appels) **délèguent à `EnglobedMetrics`** depuis le LOT 3.3.
- Les anciennes couleurs et dimensions sans équivalent exact ne sont pas fusionnées (arbitrages A3/A4 ouverts). Les 30 tokens média dormants ont été **supprimés** (LOT 3.3, A1) et les styles dormants `MediaRowStyle`/`MediaMenuRowStyle` + alias `MusicSongMenuRowStyle` (LOT 3.4, A8).
- Les styles de focus custom restent actifs sur YouTube, Music et la notice deep-link ; leur migration native exige une recette écran par écran.
- Les ressources Inter sont toujours déclarées dans le projet bien qu’aucun appel Swift `.custom` ne subsiste (arbitrage séparé DS-2, hors LOT 3.2/A6).
- Le focus initial des états, le clipping, Dynamic Type, VoiceOver et les contrastes personnalisés ne sont pas validés sur device.
- Le rendu des surfaces verre, leur coût et leur comportement pendant les changements rapides de focus ne sont pas profilés.
- **Sujets différés (30/12/2026)** : A3 (live/error), A4 (autres tokens dormants), A5 (opacités — porte A10/RP-17 et C3/RP-21), A10 **reporté**, A11/A12/A13 **documentées et conservées** (critères de décision + validations visuelles Phase 6 : audit LOT 3.5 §7), RP-14 (échelles de durées), RP-15 (tailles Direct), RP-22 (constats mineurs LOT 3.5), résidu case `.row` de `MediaFocusStyle.Kind` (RP-16). Détail : [registre des risques](audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md).
- Les arbitrages et la recette manuelle sont détaillés dans [l’audit de convergence DS-2](audits/design-system-convergence.md) et les audits [LOT 3.1](audits/design-system-tokens-lot-3-1.md) à [LOT 3.5](audits/design-system-components-lot-3-5.md).

## 8. Fiches enrichies et Accueil — passe du 29 décembre 2026

- `TMDBClient+Credits.swift` décode les crédits, dates de sortie et recommandations du `GET /3/movie/{id}` enrichi. Le cache d’enrichissement passe à `v11` avec le choix du nom latin des acteurs. Les acteurs sont limités à 15 avec photos w185 et les recommandations à 12.
- `LiveTMDBService.recommendations` résout les `external_ids` IMDb par lots de 4 après le premier affichage. `DetailView+Load` ne publie que les items `tt…`, avec les gardes `loadGeneration`, identité et annulation ; sans jeton ou sans identifiant résolu, aucune rangée de titres similaires n’apparaît.
- `StremioUIBridge` alimente `people`, `officialRating`, le pays, la date et le titre original. `personImage` utilise la photo w185 et conserve les initiales comme repli.
- `DetailView+Information.swift` présente uniquement les champs renseignés dans une grille focusable, sans fond de carte. La fiche film suit l’ordre Distribution → Titres similaires → Informations ; la fiche série ne gagne ni similaire ni bloc Informations.
- L’Accueil affiche directement `HomeRowsStack` dans son `ScrollView`, sans en-tête au-dessus de la première rangée « Reprendre ». Le fond conditionné par `artBackground` reste dans `WashBackground`.
- Quatre clés sont ajoutées dans les 15 catalogues : `Direction`, `Writing`, `Country`, `Original title`. Les contrôles et limites datés sont dans [validation](validation.md) ; cette cartographie reste statique et ne vaut pas validation visuelle.
- La passe « air avant densité » limite les nouveaux espacements de 32/48/80 pt aux fiches. `PersonCard` ne porte plus de `.focusable()` sur son conteneur : seul son artwork circulaire est focusable et associé à un `@FocusState` local. Les épisodes passent à 384 pt avec 48 pt d’écart et `.scrollTargetBehavior(.viewAligned)` ; le focus vertical reste à recetter sur Apple TV.
- `VersionsView` n’utilise plus `OptionsPanel` ni les pilules d’addons. `VersionsFilterColumn` et `VersionsSourceList` reçoivent des bindings de focus sans exposer les `@FocusState` privés du parent. Le fond est opaque, y compris sous l’artwork assombri ; Reduce Transparency utilise `opaqueSurface`. La recommandation, les groupes, la restauration du focus et le défilement de 40+ sources restent à recetter sur Apple TV.
- `StreamTriage` et `StreamOption.isPlayableOnTV` sont maintenant dans `StremioKit` pour permettre les tests SPM. Vingt noms de release et les décodages `videoSize` sont couverts dans `StreamTriageTests.swift` ; ces tests sont ajoutés mais non exécutés dans le sandbox Linux. `VersionRowView` n’utilise plus `ListRow` et conserve trois lignes structurées.
- `QualityBadge` remplace `SourceBadge` dans les lignes de sources : texte seul, dimensions tokenisées, deux niveaux d’emphase et inversion au focus. L’ordre reste celui de `ParsedStreamMeta` et de `VersionRow`, avec au plus cinq vues par `HStack`. Le contraste à trois mètres, VoiceOver et l’inversion réelle sur Apple TV restent à recetter.

## 9. Music Now Playing et mini-lecteur — décisions du 1er janvier 2027

Photographie issue de l’audit LOT 4.7-2 (lecture seule) et des décisions produit validées le 1er janvier 2027 ; les décisions complètes et le découpage des lots sont consignés dans [Roadmap YouTube / Music](youtube-roadmap-status.md) (section « LOT 4.7 — 1er janvier 2027 ») et dans la [roadmap technique](EnglobeD_ROADMAP_TECHNIQUE_UX_UI.md) § LOT 4.7.

- **Composants** : `MusicNowPlayingView` (conteneur plein écran, focus, `onExitCommand` / `onPlayPauseCommand`), `MusicNowPlayingContentView`, `MusicNowPlayingTransportView` (Shuffle, Previous, Play/Pause, Next, Queue, Options — `CircleGlassButton`), `MusicNowPlayingOptionsView` (feuille `OptionsPanel` : Shuffle, Repeat, **vitesse et sleep timer — accès unique retenu**, sans raccourci direct), `MusicRoadmap*` (fond, artwork 480 pt, paroles LrcLib synchronisées avec offset, états loading/empty/failed), `MusicPlaybackProgressView`, `MusicMiniPlayerView`.
- **Insertion du mini-player** (description officielle, corrigée par le LOT 4.7-2-A-R) : une **insertion par surface**, et non deux insertions concurrentes sur le même écran — écran principal via `MainViewContent.safeAreaInset` (`MainViewContent.swift:124-135`) ; habillage spécifique des trois surfaces présentées en `fullScreenCover` (Versions, Player vidéo, Collection YouTube) via `.musicMiniPlayerOverlay` (`PlayFlow.swift:161, 210, 215`, chacun dans la closure de son cover, le contenu sous-jacent étant masqué pendant la présentation). Conditions de visibilité inchangées (`YouTubeMusicPlaybackSessionPolicy.shouldShowMiniPlayer` : session active et plein écran absent) ; le modifier porte un `@FocusState` local pour le bouton d’ouverture. **Correction NP-01** : le constat initial de « double insertion structurelle » (P1) est **invalide** (erreur d’audit démontrée par l’audit avec numéros de ligne) ; aucune double apparition simultanée démontrée ; comportement réel sur Apple TV `NOT_VERIFIED`. Action : préserver les deux mécanismes et documenter leur périmètre (LOT 4.7-2-A reformulé : cartographie et non-régression, aucune suppression).
- **Session et persistance** : `MusicPlaybackSession` = source de vérité runtime (model `PlayerModel` → `PlayRequest`) ; `YouTubeLocalDataCenter` (snapshot schéma 9) = persistance (réglages + file) ; **pas de reprise audio automatique après relance** (décision produit) — restauration de la file ≠ reprise audio.
- **Legacy défensif** : l’ancien ensemble de vues Now Playing et la préférence `youtubeMusicLegacyNowPlaying` ont été supprimés intentionnellement en R11 (`2f973254c6b7154953d8e536062b8f0e6127db27`). Cette suppression ne concerne pas les branches Music de `PlayerScreen`/`PlayerView`, conservées temporairement comme legacy défensif (LOT 4.7-2-D) sans retrait avant preuve de non-régression ; les composants d’état orphelins forment une troisième catégorie, conservée séparément (§4 et cleanup ci-dessous).
- **Nettoyage ciblé LOT 4.7-2-B3-2 (intégré et poussé sur `main` dans `106be989cde2fc77752bda104c6152f87b791ac5`)** : les choosers directs et leurs closures de `MusicNowPlayingView`/`MusicNowPlayingContentView` ont été retirés ; `MusicSleepTimerLabel.swift` est supprimé ; les Options (`MusicNowPlayingOptionsView`, `MusicChooserPanel`, `Chooser`) constituent le chemin actif pour vitesse et Sleep Timer. `needsInitialFocus` et `restoreFocusIfNeeded` sont conservés, avec `isChooserPresented: false` sur l’ancien chemin direct. Le catch explicite de `MusicError.cancelled` (`error == .cancelled`) est présent dans `PlayerModel.loadLyrics` (`PlayerView+Skip.swift:146-147`). `MusicNowPlayingStateView`, `MediaContentStateView`, `MediaEmptyStateView` et `MediaLoadingView` restent conservés ; le statut orphelin des composants Media est distingué en §4 et ne vaut pas preuve d’inutilité définitive. Compilation, tests et build `NOT_RUN` (toolchain absente) ; aucun run CI démontré sur `106be98` ; recette Apple TV `NOT_RUN` ; comportement runtime, focus et scroll des paroles `NOT_VERIFIED` ; aucun défaut runtime affirmé sans reproduction.
- **Dépendances et risques tvOS** : focus Siri Remote, transitions glass et lisibilité à distance non recettés sur Apple TV (Phase 6) ; `CircleGlassButton` et `OptionsPanel` sont les composants partagés concernés ; toute retouche du transport ou du mini-player exige une recette device. Cette section reste statique et ne vaut pas validation visuelle.
