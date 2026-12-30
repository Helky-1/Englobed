# LOT 3.1 — Audit et cartographie détaillée des tokens du Design System

> **Date :** 30 décembre 2026 — **Base :** `main` @ `5dff32e`, branche `vibe/lot-3-1-tokens-82a11d`
> **Statut : `IMPLEMENTED` (documentaire) + `STATICALLY_REVIEWED` + `NOT_RUN`** — audit statique exécuté ; aucune compilation, aucun test, aucun rendu validé. Aucun composant SwiftUI modifié.
> **Périmètre :** inventaire des tokens existants, usages, duplications, incohérences, architecture cible proposée et arbitrages. Conformément au LOT 3.1 de la roadmap : couleurs, typographies, espacements, tailles, rayons, élévations, bordures, animations, opacités, états de focus.
> **Documents associés :** [fondations](design-system-foundation.md), [composants](design-system-components.md), [règles graphiques](design-regles.md), [audit DS-2](audits/design-system-convergence.md), [registre des risques](REGISTRE_RISQUES_VALIDATION_DIFFEREE.md).

---

## 1. Méthode et sources inspectées

Revue lexicale intégrale des déclarations et comptage des consommateurs dans `TV/Sources` (et `Packages` pour la typographie). Sources lues intégralement :

- `TV/Sources/DesignSystem/Tokens/` : `EnglobedDesign.swift`, `+Colors`, `+Layout`, `+Materials`, `+Motion`, `+Typography` ;
- `TV/Sources/DesignSystem/` : `EnglobedTheme.swift`, `EnglobedColorTokens.swift`, `EnglobedMetrics.swift`, `MediaTheme.swift`, `EnglobedFocusKind.swift`, `EnglobedFocusStyle.swift`, `MediaFocusStyle.swift`, `HeroHeaderMetrics.swift`, `RefonteGlassVariant.swift` ;
- `TV/Sources/` : `Theme.swift` (alias), `Theme+Styles.swift`, `Theme+Performance.swift`, `Motion.swift`, `LiveTVStyle.swift`, `GuideUIKitTheme.swift` ;
- Documentation existante : `design-system-foundation.md`, `design-system-components.md`, `design-regles.md`.

**Limite :** comptages lexicaux (`grep`), pas un analyseur Swift. Un token déclaré sans consommateur lexical est dit « dormant » — à confirmer par compilation en Phase 6 avant toute suppression.

## 2. Carte des namespaces (état réel)

| Namespace | Fichier | Rôle réel constaté | Usages actifs |
|---|---|---|---|
| `EnglobedDesign` | `DesignSystem/Tokens/*` | Source privilégiée : couleurs, typo, layout, matériaux, motion | Très actif (ex. `primaryText` 145, `background` 118, `space24` 205) |
| `EnglobedTheme` | `DesignSystem/EnglobedTheme.swift` | Personnalisation accent/fond, `metrics`, `colors`, gris, navigation | `metrics` 4, `colors` 2, `brand500` 2, `background` 1 |
| `Theme` | `Theme.swift` (`typealias = EnglobedTheme`) | Alias legacy | `px` 32, gris 7, `apply` 2, `refreshNavigationInsets` 1 |
| `MediaTheme` | `Theme.swift` (alias) + `MediaTheme.swift` (extension) | **5 tokens focus actifs ; ~35 tokens dormants** | 9 appels au total (focus uniquement) |
| `Motion` | `Motion.swift` | Durées, ressorts, helpers d'animation, `FocusRing`, `focusLift` | Actif (`ease` 9, `fast` 6, `base` 4…) |
| `LiveTVStyle` | `LiveTVStyle.swift` | Exception produit **Direct** (violet), bornée | 10 fichiers `LiveTV+*`/`GuideUIKit*` uniquement |
| `GuideUIKitTheme` | `GuideUIKitTheme.swift` | Contexte **UIKit** du guide EPG (Dynamic Type `UIFontMetrics`) | Actif (18 `font`, 12 `surface`…) |
| `HeroHeaderMetrics` | `DesignSystem/HeroHeaderMetrics.swift` | Métriques injectées du header (standard/film/series) | Actif (variantes documentées) |

## 3. Inventaire par catégorie

### 3.1 Couleurs

**`EnglobedDesign` (actif) :** `ink` #0B0D10 (38) · `primaryText` #F4F6F8 (145) · `secondaryText` #E3E6EA (75) · `tertiaryText` #AEB4BD (75) · `overlaySecondaryText` #CFD5DC (**1**, quasi dormant) · `focus` blanc (13) · `live` #FF7373 (5) · `liveFill` #C93632 (5) · `error` #FF7373 (15) · `onAccent` dynamique WCAG (2) · `background`/`accent` dynamiques personnalisables (118/38) · `defaultBackground`/`defaultAccent` (1 chacun, consommés par `EnglobedTheme`).

**`EnglobedTheme` :** gris `gray200` #D1D1D1 (2), `gray400` #8F8F8F (2), `gray800` #1C1C1C (1), `gray900` #101010 (2) — **actifs** ; `gray300`, `gray500`, `gray700`, `star` — **dormants (0 usage)**. Échelle sautée : pas de `gray600`.

**`EnglobedColorTokens` (struct `colors`)** : 15 champs déclarés ; **seuls `focusRing` et `error` sont lus** (via `EnglobedTheme.colors`, 2 appels). `surface`, `glass`, `glassElevated`, `glassFade`, `scrim`, `border`, `textPrimary`… dormants.

**`MediaTheme.swift` (extension `EnglobedTheme`)** : échelle de texte parallèle `textPrimary` #F4F2ED, `textSecondary` #C7C3BB, `textTertiary` #928D84, `surface` #111110, `surfaceElevated` #1D1C1A, `textOnPrimary`, `border` 0.1 — **tous dormants (0 usage)**. Valeurs **différentes** de l'échelle `EnglobedDesign` : piège de divergence si réactivation.

**`LiveTVStyle` (Direct, exception documentée)** : palette violet `#7B68F5`/`#8B7BFF`/`#9F92FF`, fonds `#10132A`→`#0A0C16`, halo `#2A2358`, textes `#F4F6F8`/`#AEB4C8`/`#D9DCF0`. Bornée aux fichiers Direct — conforme à `design-regles.md`. À noter : `LiveTVStyle.textPrimary` #F4F6F8 est **strictement identique** à `EnglobedDesign.primaryText` mais redéclaré.

**En dur hors tokens :** `MainViewContent.swift:159,176` — `Color(white: 17/255).opacity(0.95/0.96)` (proche de `colors.glassElevated` 0.97, dormant). Les autres `Color(red:)` hors tokens sont des couleurs **calculées** (logos de chaîne, sous-titres, chat Twitch) — légitimes.

### 3.2 Typographie

- `EnglobedDesign.FontRole` : 8 rôles (`title1`…`caption2`) mappés sur les styles système Dynamic Type ; `font` **317 appels**, `mono` **15**, `icon` **32** (recomptés le 30/12/2026, dépôt entier).
- **Correction de comptage importante (D15)** : les « 18 appels `Theme.font` » de l'audit initial sont en réalité **18 appels `GuideUIKitTheme.font`** (UIKit, guide EPG). La recherche à limite de mot `Theme\.font` retourne **zéro** occurrence : il n'existe **aucun appel `Theme.font` SwiftUI**. Le LOT 3.2 doit être recadré en conséquence (voir §6, A6).
- `GuideUIKitTheme.font` : tailles de base UIKit propres (76/57/48/38/31/25/23/29 pt) + `UIFontMetrics` — contexte borné justifié (guide UIKit).

### 3.3 Espacements

`EnglobedDesign` : `space8` 148 · `space16` 189 · `space24` 205 · `space32` 5 · `space40` 34 · `space48` 3 · `space64` 16 · `space80` 2 — échelle 8→80 active et cohérente avec `design-regles.md`. Alias : `sectionSpacing = space48` (2), `railSpacing = 32` (1). Marges : `pageHorizontalMargin` 80 (10), `pageVerticalMargin` 60 (12) — safe area selon `design-regles.md`.

**Quatre notions de marge coexistent** : `EnglobedDesign.pageMargin` 64 (1 usage), `MediaTheme.pageMargin` 64 (dormant), `EnglobedMetrics.pageMargin` = px(40) = 60 (**dormant**), `pageHorizontalMargin` 80 (actif). Rôles à documenter.

`Theme.px` : 32 appels restants (dimensions custom sans équivalent de rôle démontré, documenté DS-2). Espacements `MediaTheme` (`cardSpacing`, `contentSpacing`, `compactSpacing`) : dormants.

### 3.4 Tailles et dimensions

Grilles de cartes : `gridWidth4` 410 (22), `gridWidth6` 260 (13), `gridWidth5` 320 (3), `gridWidth3` 560 (1) — conforme à la règle « 410/320/260 ». `videoCardSize` 384×216 (1 usage Design ; doublon dormant dans MediaTheme). `collectionArtworkSize` 252 (**0 usage** Design, dormant MediaTheme), `songRowHeight` 108 (**0 usage** Design), `songArtworkSize` 84 (2). Contrôles : `controlHeight` 60 (2), `primaryControlHeight` 72 (2) — doublons dormants dans MediaTheme. Badges : `qualityBadgeHeight` 40 (1), `badgeRadius` 8 (13), paddings badge (1–2 usages chacun). `HeroHeaderMetrics` : variantes standard/film/series documentées et actives. `GuideUIKitTheme` : `rowHeight` 144, `labelWidth` 480, `preferredHourWidth` 330, logos 96×56/120×68 — actifs, contexte UIKit. `LiveTVStyle` : `cardMinHeight` 250, `logoTileSize` 128×76, `menuWidth` 320… — actifs, bornés Direct.

### 3.5 Rayons

| Token | Valeur | Usages | Note |
|---|---|---|---|
| `EnglobedDesign.thumbnailRadius` | 20 | 43 | actif |
| `EnglobedDesign.panelRadius` | 32 | 28 | actif |
| `EnglobedDesign.rowCornerRadius` | 12 | 4 | actif ; doublon dormant MediaTheme (12) |
| `EnglobedDesign.controlCornerRadius` | 14 | 6 | actif ; doublon dormant MediaTheme (14) |
| `EnglobedDesign.badgeRadius` | 8 | 13 | actif ; doublon dormant MediaTheme `badgeCornerRadius` (8) |
| `EnglobedMetrics.cardCornerRadius` | px(8) = 12 | 1 (via `EnglobedFocusKind`) | actif focus |
| `EnglobedMetrics.panelCornerRadius` | px(16) = 24 | 0 | **dormant** |
| `MediaTheme.cardCornerRadius` | 16 | 0 | **dormant — valeur différente de metrics (12)** |
| `LiveTVStyle.cardCornerRadius` / `logoTileRadius` / `menuRowRadius` | 22 / 16 / 16 | actifs | exception Direct documentée |

### 3.6 Élévations (ombres de focus) — fragmentation majeure

| Source | Opacité | Rayon | Décalage | Consommateur |
|---|---|---|---|---|
| `EnglobedMetrics` | 0.32 | px(14) = 21 | px(8) = 12 | `EnglobedFocusStyle` (`focusLift`) |
| `MediaTheme` (+ 0.32 en dur dans le style) | 0.32 | 21 | 12 | `MediaFocusStyle` (`mediaFocus`) — **mêmes valeurs, autre source** |
| `EnglobedDesign+Layout` | **0.6** | **50** | **24** | `RefonteCommandButtonBody.swift:23-25` (commandes) |
| `LiveTVStyle` | 0.40 | 30 | 18 | Direct (exception documentée) |
| En dur | 0.55 | 90 | 40 | `MusicRoadmapArtworkView.swift:43` |

Quatre sources de valeurs pour un même rôle « ombre de focus », dont deux paires identiques déclarées deux fois (metrics vs MediaTheme).

### 3.7 Bordures

`EnglobedDesign.border` blanc 0.21 (**20 usages, actif**) vs `EnglobedTheme.colors.border` blanc **0.1** (dormant) vs `MediaTheme.border` 0.1 (dormant) — **deux valeurs, une seule active**. `EnglobedMetrics.borderWidth` px(1) = 1.5 : dormant. `LiveTVStyle.focusBorderWidth` 3 : actif (Direct). `SoftPillStyle` : contour blanc 0.28/0 **en dur** (`Theme+Styles.swift:36`).

### 3.8 Animations

Deux échelles de durées coexistent :
- `Motion` : `fast` 0.15 (6), `base` 0.25 (4), `slow` 0.4 (1), ressorts focus 0.3/0.8 et contenu 0.35/0.9, `hero` 0.25, `place` 0.2, `heroDebounceMs` 350, `staggerStep` 0.035 — actif, documenté « toute animation UI passe par ici » ;
- `EnglobedDesign+Motion` : `fadeFast` **0.2** (1), `fadeBase` 0.25 (9), `fadeSlow` **0.3** (1) + helper `animation(reduceMotion:duration:)` utilisé dans `PlayerScreen+Chrome.swift` (5+ appels) — **valeurs fast/slow différentes de Motion** (0.2 vs 0.15 ; 0.3 vs 0.4), alors que le commentaire de `Motion` prétend centraliser ;
- `MediaFocusStyle` : `easeOut(0.18)` **en dur** (`MediaFocusStyle.swift:44`) ;
- `LiveTVStyle.menuAnimationDuration` 0.25 (Direct).

### 3.9 Opacités

- Sélection : token `selectionOpacity` 0.28 (3) / `selection` (2) vs **0.18 en dur** (`Theme+Styles.swift:31`, SoftPill) vs 0.32 (`LiveTVStyle.categorySelected`).
- Piste de progression : `progressTrack` 0.35 (8) vs **0.15/0.25 en dur** (`Theme+Styles.swift:56,63`, `PlaybackProgressBar`) vs 0.20 (`LiveTVStyle.progressTrack`).
- Verre/scrim : `colors.glass*`/`scrim` dormants ; `MainViewContent.swift` 0.95/0.96 en dur.
- **41 occurrences de `.opacity(0…)` en dur** hors DesignSystem/LiveTV/Guide — principaux contributeurs : `ArtWash.swift` (0.55/0.4), `PlayerScreen+Controls.swift` (0.55/0.82/0.85), `MusicChooserPanel.swift` (0.6), `MusicRoadmapArtworkView.swift` (0.55), `SeasonPosterPicker.swift` (0.85/0.12). Une partie est contextuelle (dégradés de protection de lecture) ; une partie devrait être tokenisée.

### 3.10 États de focus

Cinq implémentations de focus coexistent : natif (`.card`, `.borderless` + `.hoverEffect` — privilégiées par `design-regles.md`), `EnglobedFocusStyle` (`focusLift`, basé metrics), `MediaFocusStyle` (`mediaFocus`, basé MediaTheme + scales **en dur** 1.06/1.05), `FocusRing` seul (`Motion.swift`), styles Direct (`LiveTVCardFocusStyle`/`LiveTVChromeButtonStyle`, exception violet documentée), plus l'ombre/échelle custom de `RefonteCommandButtonBody`.

Valeurs de focus fragmentées : scales metrics 1.06/1.05 vs `MediaFocusStyle` en dur identiques vs `EnglobedDesign.commandFocusScale` **1.08** (commandes) vs LiveTV 1.03/0.98 ; anneaux metrics 4.5/3 vs MediaTheme **4/4** vs LiveTV 3 ; réserves `EnglobedDesign.focusReserve` **96** (`EpisodeRail.swift:27`) vs `MediaTheme.focusReserve` **16** (`mediaFocusReserve`, 2 usages). Le détail des styles relève du LOT 3.3 ; les **tokens** sont inventoriés ici.

## 4. Duplications et incohérences — registre des constats

| ID | Pri | Constat | Preuve | Impact |
|---|---|---|---|---|
| D1 | **P2** | `MediaTheme.swift` : ~35 tokens **dormants** (couleurs, espacements, dimensions) ; seuls 5 tokens focus sont utilisés (9 appels) | §2, §3 | Code mort ; piège de double source |
| D2 | P3 | `EnglobedColorTokens` : 13 champs sur 15 dormants | §3.1 | Structure quasi morte |
| D3 | P3 | Gris `gray300/500/700` et `star` dormants ; `gray600` inexistant | §3.1 | Échelle incomplète/inutilisée |
| D4 | P3 | `EnglobedDesign+Layout` : `collectionArtworkSize`, `songRowHeight`, `cardFocusScale` **0 usage** ; ~15 tokens à 1 usage | §3.3/3.4 | Tokens morts ou quasi morts |
| D5 | P3 | `live` et `error` **même valeur** #FF7373, deux tokens | `EnglobedDesign+Colors.swift:16,18` | Duplication de valeur (sémantique à préserver) |
| D6 | **P2** | Deux échelles de texte parallèles (Design vs MediaTheme) aux valeurs différentes | §3.1 | Divergence latente si réactivation |
| D7 | P3 | `border` 0.21 actif vs 0.1 dormant (×2) | §3.7 | Double source |
| D8 | **P2** | Ombres de focus : 4 sources de valeurs (dont 2 paires identiques) | §3.6 | Rendu focus non garanti homogène |
| D9 | **P2** | Scales de focus : metrics vs dur vs 1.08 vs 1.03 | §3.10 | Idem |
| D10 | **P2** | `focusReserve` 96 vs 16 | §3.10 | Reserves de focus incohérentes |
| D11 | **P2** | Anneaux de focus 4.5/3 vs 4/4 vs 3 | §3.10 | Idem |
| D12 | **P2** | Deux échelles de durées (0.15/0.25/0.4 vs 0.2/0.25/0.3) + 0.18 en dur | §3.8 | Commentaire « toute animation passe par Motion » contredit |
| D13 | **P2** | Opacités sélection/piste en dur multiples (0.18/0.28/0.32 ; 0.15/0.25/0.35/0.20) | §3.9 | États selected/progress non unifiés |
| D14 | P3 | Capsules verre en dur `MainViewContent.swift:159,176` (0.95/0.96) proches de `glassElevated` 0.97 dormant | §3.1/3.9 | Valeurs flottantes |
| D15 | **P1** | **Erreur de comptage de l'audit initial** : les « 18 `Theme.font` » sont 18 `GuideUIKitTheme.font` (UIKit) ; zéro `Theme.font` SwiftUI | §3.2 | **Recadrage du LOT 3.2 nécessaire** |
| D16 | P3 | `LiveTVStyle.textPrimary` #F4F6F8 redéclare `EnglobedDesign.primaryText` | `LiveTVStyle.swift` | Duplication dans le fichier Direct |
| D17 | P3 | Quatre notions de `pageMargin` (64/64/60/80) aux rôles non documentés | §3.3 | Confusion possible |
| D18 | P3 | Deux chemins de couleur hex : `Color(hex:)` privé (`LiveTVStyle.swift`) vs `JSON.color` (`EnglobeDCore`, utilisé par `EnglobedTheme.apply`) | §3.1 | Duplication utilitaire |

## 5. Architecture cible proposée (proposition — arbitrages requis)

**Principes :** une source de vérité par rôle ; des tokens **sémantiques** (rôle) plutôt que des valeurs ; des exceptions **bornées et documentées** ; aucune valeur de design en dur dans les vues.

1. **`EnglobedDesign` reste le namespace unique SwiftUI** pour couleurs-rôles, espacements, rayons, durées, opacités et tokens de focus. C'est déjà le cas pour l'essentiel ; la cible consiste à n'y laisser que des tokens **actifs** et à y rapatrier les rôles aujourd'hui dispersés.
2. **`EnglobedTheme` réduit à deux responsabilités** : la personnalisation (accent/fond custom, `apply`, insets de navigation) et `EnglobedMetrics` comme **source unique des valeurs de focus** (scales, ombres, anneaux, réserves), consommée par tous les styles (`EnglobedFocusStyle`, `MediaFocusStyle`, commandes). Les valeurs aujourd'hui en dur dans `MediaFocusStyle` et `RefonteCommandButtonBody` y deviennent des variantes nommées (`focusShadowCommand`, etc.).
3. **`MediaTheme.swift` : arbitrage A1** — migrer les 5 tokens focus actifs vers `EnglobedMetrics` puis supprimer le fichier et l'alias, **ou** le conserver explicitement comme « variantes média » documenté. État actuel (35 tokens dormants) non soutenable.
4. **Suppression des tokens dormants** (D1–D4, `panelCornerRadius`, `borderWidth`, champs `colors` inutilisés…) selon la méthode DS-2 : recherche de références puis suppression, **confirmée par compilation en Phase 6**.
5. **Exceptions bornées conservées** : `LiveTVStyle` (violet Direct — décision produit existante, à ne pas supprimer) et `GuideUIKitTheme` (contexte UIKit Dynamic Type). Dans les deux cas, **référencer les tokens globaux lorsque les valeurs sont identiques** (ex. D16) au lieu de redéclarer.
6. **Tokenisation progressive des valeurs en dur** (D13/D14 et les 41 `.opacity`) : d'abord les rôles récurrents (scrims de lecture, sélection, pistes), pas les dégradés contextuels uniques.
7. **Règle d'ajout** : tout nouveau token = rôle sémantique + consommateur identifié + documentation dans `design-system-foundation.md` ; toute suppression suit la méthode DS-2.

## 6. Arbitrages nécessaires (décisions utilisateur)

- **A1** — Sort de `MediaTheme.swift` et de l'alias `MediaTheme` (migration des 5 tokens focus puis suppression, ou conservation documentée).
- **A2** — Valeurs cibles du focus (ombres, scales, anneaux, réserves) : quelle échelle retenir par classe de composant (carte / bouton / commande / Direct) ? Tranché en LOT 3.3 sur la base de cette cartographie.
- **A3** — `live`/`error` (D5) : token de base commun + deux alias sémantiques, ou conservation telle quelle documentée.
- **A4** — Validation de la suppression des tokens dormants (D1–D4) — à confirmer par compilation en Phase 6.
- **A5** — Priorité de tokenisation des opacités en dur (D13/D14) : quels rôles en premier ?
- **A6** — **Recadrage du LOT 3.2** : la typographie SwiftUI a déjà une source unique (`EnglobedDesign.font`, 317 appels) ; les 18 appels restants sont UIKit (`GuideUIKitTheme.font`). Le LOT 3.2 devient : documenter la frontière SwiftUI/UIKit et traiter les rôles custom restants, au lieu d'une convergence « 18 exceptions Theme.font ».
- **A7** — Rappel : l'exception violet du Direct est une **décision produit documentée** (`design-regles.md`) ; la cible la préserve.

## 7. Limites

Revue lexicale sans compilation : les statuts « dormant » sont des absences de consommateur lexical, à confirmer en Phase 6 avant suppression. Aucune valeur de rendu, de contraste réel ou de focus n'est validée sur appareil. Les ratios de contraste cités dans `design-system-foundation.md` sont des calculs sRGB statiques.

---

## 8. Addendum — préparation LOT 3.3 (30 décembre 2026)

- **D10 reclassé** : les réserves 96 et 16 ne sont **pas une incohérence**. Rôles confirmés par lecture des consommateurs : `EnglobedDesign.focusReserve` (96) = `contentMargins(.trailing, …, for: .scrollContent)` du rail horizontal d'épisodes (`EpisodeRail.swift:27`, avec `.scrollClipDisabled()`) — réserve de défilement pour éviter le clipping de l'échelle et de l'ombre de la carte focalisée ; `MediaTheme.focusReserve` (16) = padding local (`YouTubeSectionPicker.swift:34` et helper `mediaFocusReserve()` sans consommateur). Deux mécanismes et deux contextes différents : différence fonctionnelle justifiée, à préserver (arbitrage A2).
- **Rectificatif D1** : comptage précis de `MediaTheme.swift` = **35 tokens déclarés, dont 5 actifs (focus) et 30 dormants** (et non « ~35 dormants sur ~40 »). Les 30 dormants ont été revérifiés repo-wide (patterns `MediaTheme.`/`Theme.`/`EnglobedTheme.`, zéro référence ; aucune référence non-Swift ; aucune dépendance inter-tokens non qualifiée).
- **Arbitrages validés par l'utilisateur (30 décembre 2026)** : A1 = option 2 (suppression des dormants `MediaTheme` dans le LOT 3.3, 5 tokens focus conservés à valeur identique, alias inchangé) ; A2 = option 2 (centralisation des valeurs de focus dans `EnglobedMetrics` avec variantes nommées par rôle, valeurs strictement identiques, pas de remplacement par le focus natif dans ce lot) ; A6 = option 1 (LOT 3.2 recadré : documentation frontière SwiftUI/UIKit + inventaire des tailles en dur, sans migration UIKit→SwiftUI ni touche aux ressources Inter).
- **Limite inchangée** : toutes les suppressions et délégations restent à confirmer par compilation en Phase 6.
