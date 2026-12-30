# LOT 3.5 — Composants partagés : audit et architecture cible

> **Date :** 30 décembre 2026 — **Base :** `main` @ `5dff32e` + `badc8ec` / `47ef15c` / `47aeb1a` / `7b5e200` / `83e8eb8`, branche `vibe/lot-3-5-composants-82a11d`
> **Statut : `IMPLEMENTED` (audit documentaire) + `STATICALLY_REVIEWED` + `NOT_RUN`** — audit lexical exécuté ; **aucun code Swift modifié** (toutes les pistes d'évolution modifient un contrat de rendu ou d'accessibilité et nécessitent un arbitrage + recette, voir §5) ; aucune compilation, aucun test, aucun rendu validé.
> **Périmètre (roadmap LOT 3.5)** : étudier les composants partagés (noms de la roadmap = propositions ; conventions réelles prises comme référence) : cartes, en-têtes, états, skeletons, badges, rows, pilules, progressions. Cohérence avec les tokens LOT 3.1 et les métriques de focus LOT 3.3. Pas de mutualisation artificielle, spécificités fonctionnelles préservées.

---

## 1. Inventaire par famille (consommateurs vérifiés repo-wide)

| Famille | Composants | Consommateurs | État de mutualisation |
|---|---|---|---|
| **Cartes** | `MediaCard` (338 l., variantes `textOnFocusOnly`/`footnoteOnFocusOnly`, `.borderless`+`.hoverEffect`) | **16 fichiers** | **Déjà mutualisé** : `YouTubeCard` (157 l.), `TwitchCard`, `MusicSongCard` **composent `MediaCard`** ; `PersonCard`, `EpisodeCard`, `SeeAllCatalogCard`, `YouTubeLocalSubscriptionCardView`, carte Direct = variantes métier à 1 consommateur chacune |
| **En-têtes** | `SectionHeader` (9), `HeroHeader` + `HeroHeaderMetrics` (6), `SettingsSectionHeader`, `RefontePageTitle`, en-têtes Music | — | **Déjà mutualisé** : `SettingsSectionHeader` = wrapper de `SectionHeader` (padding + a11y) ; `HeroHeader` à métriques injectées (variantes standard/film/series justifiées) |
| **États plein écran** | `EnglobedMessageStateView` (160 l., kinds empty/error/offline, actions primaire/secondaire, focusScope, a11y) | **19 fichiers** | Socle commun ; `YouTubeEmptyState` = **wrapper** de `EnglobedMessageStateView(.empty)` (6 consommateurs) |
| **États inline / erreur** | `MediaErrorView`, `YouTubeInlineErrorView` (10), `MusicQueueErrorView`, `EnglobedOfflineBanner` | voir §3 C2 | **Duplications réelles** (C2) |
| **États média** | `MediaEmptyStateView`, `MediaLoadingView` (5 kinds), `MediaContentStateView`, `EnglobedContentStateView` | 1–2 externes + usage interne DS | **Duplication partielle** (C1) ; `MediaLoadingView` consommé via `MediaContentStateView` |
| **Skeletons** | `EnglobedSkeletonView` (17), `SkeletonRow`/`HomeCatalogSkeletonList` (dans `ContentState.swift`), `RefonteSkeletonGrid` (5), `VersionsSkeletonList` (1), `MediaLoadingView`, `TwitchLoadingView` | — | Socle `EnglobedSkeletonView` mutualisé ; pattern « shelf de skeletons » dupliqué (C4) |
| **Badges** | `SourceBadge` (2), `QualityBadge` (4), `WatchedBadge` (1), `VersionBadgeLine` | — | **Déjà mutualisé** : `WatchedBadge` = wrapper `SourceBadge(.accent)` ; `QualityBadge` = rôle technique distinct (doc DS) |
| **Rows** | `ListRow` (**30 fichiers**), `ItemRow`, `YouTubeRow`, `VersionRowView`, `MusicQueueRowView`, rows Direct/UIKit | — | `ListRow` = row unifiée (dont `YouTubeItemMenuView`, `YouTubeInlineErrorView`, `MusicQueueErrorView`) ; rows métier spécialisées justifiées |
| **Pilules** | `SectionPills` (17), `YouTubeRoadmapActionPill` | — | Composant partagé actif ; variante YouTube spécifique |
| **Progressions** | `RefonteProgressBar` (**12**), `PlaybackProgressBar` (**1** : `SeasonPosterPicker.swift:45`), `PlayerProgressViews`, `MusicPlaybackProgressView` | — | **Contrats divergents** (C3) |
| **Messages d'erreur métier** | `MusicErrorMessage`, `YouTubeDiscoveryErrorMessage` (enums Error → texte localisé) | — | Logique métier, **pas** une duplication de vues — justifié |

## 2. Conformité tokens / focus (LOT 3.1 / 3.3)

- Tous les composants lus utilisent les tokens `EnglobedDesign` (couleurs, espacements, rayons) et les styles de focus centralisés : `MediaCard` = natif `.borderless`+`.hoverEffect` ; boutons d'action des états = `RefonteCommandButtonStyle` (métriques `command*`) ; retry `MediaErrorView` = `MediaButtonStyle` (métriques `media*`) ; `YouTubeInlineErrorView`/`MusicQueueErrorView` = `ListRow`.
- **Écart mineur (C5)** : tailles d'icônes d'état **en dur dans les composants** — `EnglobedMessageStateView.Kind.iconSize` (48/34/32), `MediaEmptyStateView` `icon(48)`, `MediaErrorView` `icon(32)` ; divergence **32 vs 34** pour l'icône d'erreur entre les deux présentations. Ces valeurs ne sont pas des tokens (LOT 3.1).

## 3. Constats (duplications réelles vs variantes justifiées)

| ID | Pri | Constat | Preuves | Proposition |
|---|---|---|---|---|
| C1 | **P2** | `MediaEmptyStateView` ≈ `EnglobedMessageStateView(kind: .empty)` **sans actions** : même icône 48 tertiaire, titre `title3` bold, message `body` secondaire maxWidth 720 ; différences de rendu : padding horizontal `railSpacing` vs `space64`, pas de `focusScope`/`focusSection`/`accessibilityElement`, `frame(maxWidth:)` seul | `MediaEmptyStateView.swift` vs `EnglobedMessageStateView.swift` ; 1 consommateur externe : `MusicNowPlayingStateView.swift:26` | **A11** : migrer le consommateur vers `EnglobedMessageStateView(.empty, title:message:systemImage:)` puis supprimer `MediaEmptyStateView` — **avec recette visuelle** (les différences de padding/focus/a11y sont réelles) |
| C2 | **P2** | **3 vues d'erreur inline** : `MediaErrorView` (carte opaque + bouton `MediaButtonStyle` + focusScope ; 1 consommateur `SearchView+Results.swift:56`), `YouTubeInlineErrorView` (`ListRow` + message offline via `NetworkReachability` ; 10 consommateurs), `MusicQueueErrorView` (`ListRow` + binding de focus ; file Music). Les deux dernières sont des wrappers `ListRow` quasi identiques | fichiers lus intégralement | **A12** : arbitrer une unification sur `ListRow` avec options (message offline, binding de focus, icône) **ou** documenter les variantes comme justifiées ; recette visuelle requise |
| C3 | **P2** | **2 barres de progression aux contrats divergents** : `RefonteProgressBar` (progression **0…1** bornée, `GeometryReader`, `accessibilityHidden(true)`, couleurs tokens injectables, hauteur 7, **12 consommateurs**) vs `PlaybackProgressBar` (progression **0…100**, `scaleEffect` — choix perf documenté « pas de GeometryReader par cellule », `accessibilityValue` %, piste **blanc 0.15/0.25 en dur** liée à A5, hauteur `Theme.px(4)`, **1 consommateur** `SeasonPosterPicker.swift:45`) | `RefonteProgressBar.swift`, `Theme+Styles.swift:52-75` | **A13** : arbitrer un contrat unique (probablement 0…1 + `scaleEffect` + valeur a11y + couleurs tokens) **avec recette visuelle** ; lié à **A5** pour les opacités |
| C4 | P3 | `TwitchLoadingView` réimplémente le pattern « titre + HStack de skeletons » de `SkeletonRow` (`ContentState.swift:29`) | `TwitchLoadingView.swift` vs `ContentState.swift` | Documenter ; **ne pas toucher** — univers Twitch soumis à restriction du dépôt (hors compilation/crash) ; arbitrage futur explicite |
| C5 | P3 | Tailles d'icônes d'état en dur dans les composants, divergence 32/34 pour l'erreur | §2 | Tokeniser dans un micro-lot ultérieur (avec A11/A12 ou séparément) |
| C6 | P3 | `ContentState.swift` (129 l.) mélange `NetworkReachability`, `SkeletonRow`, `HomeCatalogSkeletonList`, `ScreenContentState` — responsabilités multiples | `ContentState.swift` | Territoire **LOT 2.2** (découpage par responsabilités) ; documenté ici, pas traité |

**Variantes justifiées — ne pas mutualiser :** cartes par univers (adapters de `MediaCard` avec métadonnées/interactions propres), `HeroHeader` à métriques injectées, kinds de `MediaLoadingView`, messages d'erreur métier (enums), rows métier (`VersionRowView` 3 lignes, rows Direct/UIKit), `SectionPills` vs `YouTubeRoadmapActionPill`.

## 4. Architecture cible (constat + proposals)

L'architecture est **déjà largement mutualisée** (cartes via `MediaCard`, rows via `ListRow`, états plein écran via `EnglobedMessageStateView`, badges via `SourceBadge`, skeletons via `EnglobedSkeletonView`, commandes via `RefonteCommandButtonStyle`). La cible n'est donc **pas** une refonte : c'est (1) résorber les 3 duplications résiduelles C1/C2/C3 via les arbitrages A11/A12/A13 avec recette visuelle, (2) tokeniser les tailles d'icônes d'état (C5), (3) laisser les variantes métier documentées telles quelles. Aucune fusion artificielle.

## 5. Étape B — résultat

**Aucun changement de code Swift**, pour la même raison de gouvernance qu'au LOT 3.4 : chaque piste (C1/C2/C3) modifie un **contrat de rendu ou d'accessibilité** (padding, focus, a11y, échelle de progression, technique de remplissage) et n'est donc pas « incontestable » sans recette — elles sont proposées comme arbitrages **A11/A12/A13**. Action documentaire réalisée : présent audit + mise à jour de la roadmap et du registre (RP-19 à RP-22). Aucune divergence documentation/code nouvelle détectée dans `design-system-components.md` §4 (table des états conforme au code).

## 6. Critères d'acceptation, risques, validations

- **Critères (audit) :** inventaire par famille avec consommateurs vérifiés ✓ ; duplications réelles distinguées des variantes justifiées ✓ ; cohérence tokens/focus LOT 3.1/3.3 vérifiée ✓ ; proposals d'arbitrages argumentées ✓.
- **Risques de régression :** nuls pour le livrable documentaire ; A11/A12/A13 modifieraient le rendu → recette visuelle obligatoire en Phase 6 avant/après.
- **Validations `NOT_RUN` jusqu'en Phase 6 :** compilation, rendu des états vides/erreur/chargement, focus des actions d'état, accessibilité (VoiceOver des états et progressions), recette des univers concernés (Music, Search, YouTube, SeasonPosterPicker, Twitch).

---

## 7. Addendum — décisions A11/A12/A13 (30 décembre 2026)

L'utilisateur **ne valide pas les mutualisations** proposées. Décision pour les trois sujets : **conserver les implémentations actuelles**, documenter les différences et les consommateurs (§1–§3 du présent audit), et définir ci-dessous les **critères de décision** et les **validations visuelles de Phase 6** qui permettraient de réévaluer une évolution. C4–C6 restent documentaires ; territoire Twitch et `ContentState.swift` **non touchés**. Risques maintenus au registre (RP-19/RP-20/RP-21, RP-22).

### A11 — `MediaEmptyStateView` vs `EnglobedMessageStateView(.empty)` : conservation

- **Différences documentées** (§3 C1) : padding horizontal `railSpacing` (32) vs `space64` (64), `frame(maxWidth:)` seul vs `maxWidth/maxHeight`, absence de `focusScope`/`focusSection`/`accessibilityElement(children: .contain)`, pas de support d'actions. Consommateur : `MusicNowPlayingStateView.swift:26`.
- **Critères de décision pour une éventuelle consolidation future** : (a) les différences de rendu sont mesurées indiscernables à 3 m sur Apple TV ; (b) le focus Siri Remote et VoiceOver de l'écran Now Playing sont entièrement couverts par le socle `EnglobedMessageStateView` ; (c) aucune régression de layout en Dynamic Type extrême et Reduce Transparency.
- **Validations Phase 6** : captures avant/après de `MusicNowPlayingStateView` (état vide) ; parcours focus complet à la Siri Remote ; VoiceOver (traversal et annonces) ; Dynamic Type extrême ; Reduce Transparency/Increase Contrast. Tant que ces validations ne sont pas consignées dans `docs/validation.md`, les deux implémentations restent.

### A12 — vues d'erreur inline : conservation

- **Différences documentées** (§3 C2) : `MediaErrorView` = carte opaque + bouton `MediaButtonStyle` + `focusScope`/`prefersDefaultFocus` (consommateur `SearchView+Results.swift:56`) ; `YouTubeInlineErrorView` = `ListRow` + message offline piloté par `NetworkReachability` (10 consommateurs) ; `MusicQueueErrorView` = `ListRow` + binding de focus de la file. Accessibilité et gestion du focus différentes.
- **Critères de décision** : une unification n'est envisageable que si un composant unique reproduit **sans régression** les trois comportements : focus initial du retry, message offline contextuel, binding de focus de la file Music.
- **Validations Phase 6** : recette Search (erreur inline + retry au focus), YouTube (erreur inline online/offline), file Music (erreur + focus retry) ; VoiceOver des trois présentations ; captures comparées. En l'état, les différences fonctionnelles et d'accessibilité sont **préservées**.

### A13 — barres de progression : conservation des deux contrats

- **Différences documentées** (§3 C3) : échelle 0…1 vs 0…100, `GeometryReader` vs `scaleEffect` (choix performance cellules), `accessibilityHidden` vs `accessibilityValue` %, couleurs tokens vs blanc 0.15/0.25 en dur, hauteurs 7 vs `Theme.px(4)`. Consommateurs : 12 vs 1 (`SeasonPosterPicker.swift:45`).
- **Interdiction actée** : ne pas modifier échelles, opacités, animations ou rendus dans ce lot. A5 (opacités) reste ouvert et traité séparément.
- **Critères de décision pour une éventuelle unification future** : arbitrage explicite de l'échelle, de la technique de remplissage (avec mesures Instruments sur cellules), de l'accessibilité (annonce de la valeur % ou non) et des couleurs ; seulement ensuite une migration du consommateur unique.
- **Validations Phase 6** : recette `SeasonPosterPicker` (progression de visionnage) et des 12 consommateurs de `RefonteProgressBar` (cartes, lecteur, `PrimaryPlayButton`) ; mesures Instruments du coût `GeometryReader` par cellule vs `scaleEffect` ; VoiceOver (annonce ou non de la valeur %) ; Reduce Motion.
