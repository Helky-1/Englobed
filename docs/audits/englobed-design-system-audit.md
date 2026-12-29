# EnglobeD — Audit du Design System

- **Date** : 29 décembre 2026
- **Commit** : `e8a64b482f2e2568569c0e9799d6c465befcf3ff` (branche `main`)
- **Méthode** : lecture des fichiers de `TV/Sources/DesignSystem/` (43 fichiers), `Theme.swift`, `Theme+Styles.swift`, `Motion.swift`, `ContentState.swift` et comptages lexicaux (`grep`). Aucune compilation.

---

## 1. Verdict

EnglobeD ne possède **pas encore un design system unifié**. Trois systèmes de tokens, trois systèmes de focus et plusieurs familles de composants dupliqués coexistent. La migration engagée par les lots R2–R13 est **avancée mais inachevée** : le nouveau socle (`EnglobedTheme.Design`) est majoritaire en nombre d'appels (332 `Design.font`), mais l'ancien socle reste actif sur des chemins rendus (35 `Theme.font`, focus violets, Inter `fixedSize`).

L'objectif « un seul design system » (prompt de refonte, section 4) n'est pas atteint. La cible reste pertinente ; c'est la **convergence** qui manque, pas la refondation.

## 2. Tokens existants

### 2.1 Les trois espaces de noms

| Token | `EnglobedTheme` (alias `Theme`) | `MediaTheme` (alias) | `EnglobedTheme.Design` |
| --- | --- | --- | --- |
| **Fichier** | `DesignSystem/EnglobedTheme.swift` | `DesignSystem/MediaTheme.swift` | `DesignSystem/RefonteTokens.swift` |
| **Fond** | `#070707` (ou custom) | `surface` #111110 | `#0B0D10` (cible T-spec) |
| **Texte primaire** | `.white` | #F4F2ED | `.white` |
| **Texte secondaire** | gray300 (202) | #C7C3BB | #E3E6EA |
| **Texte tertiaire** | gray400 (143) | #928D84 | #AEB4BD |
| **Accent** | `brand500` #6152DF (ou custom) | `= brand500` | `= brand500` |
| **Focus** | `ring` **#9F92FF violet** | `= Theme.ring` **violet** | `focus` **blanc** |
| **Police** | **Inter** `.custom(..., fixedSize:)` | Inter `.custom(..., relativeTo:)` | **Système** `.system(textStyle)` |
| **Dynamic Type** | **Non** (`fixedSize`) | Partiel (`relativeTo`) | **Oui** (styles sémantiques) |
| **Espacements** | `px()` = CSS × 1.5 (valeurs arbitraires) | 8/16/24/32/48/64 | 8/16/24/40/64 + grille 260/320/410/560 |
| **Rayons** | `px(8)` carte, `px(16)` panneau | 16 carte, 12 row, 14 control | 20 vignette, 32 panneau, 8 badge |
| **Appels restants** | 35 `Theme.font` | 0 `MediaTheme.font`, **18 focus** | 332 `Design.font` |

### 2.2 Métriques parallèles

- `EnglobedMetrics` (`DesignSystem/EnglobedMetrics.swift`) : `scale = 1.5`, `pageMargin = px(40)` = 60, `focusRingWidth = px(3)`, `cardFocusScale = 1.06`, `focusShadowOpacity = 0.32`.
- `EnglobedTheme.Design` : `pageHorizontalMargin = 80`, `pageVerticalMargin = 60`, `cardFocusScale = 1.06`, `commandFocusScale = 1.08`, `focusShadowOpacity = 0.6`, `focusShadowRadius = 50`, `focusReserve = 96`.
- `MediaTheme` : `pageMargin = 64`, `focusReserve = 16`, `focusRingWidth = 4`, `focusShadowRadius = 21`.

Trois valeurs de `pageMargin` (60/64/80) et trois valeurs de `focusReserve` (12/16/96) coexistent. Les cibles T1/T3 (80/60, réserve de focus suffisante) ne sont garanties par aucun mécanisme central unique.

### 2.3 Couleurs codées en dur résiduelles

Le comptage R1 (108 constructions RGB/hex dans 32 fichiers, 350 couleurs standard dans 104 fichiers) n'a pas été revérifié exhaustivement. Des occurrences persistent dans les fichiers lus :

- `EnglobedTheme.swift` : toute la palette gray (normalisé dans le token, acceptable).
- `PrimaryPlayButton.swift` : `Color(red: 198/255, green: 201/255, blue: 206/255)` pour la piste de progression — valeur locale non tokenisée.
- `MainViewContent.swift` : `Color(white: 17/255).opacity(0.95)` pour l'overlay de sortie.
- `ContentState.swift` : `Theme.gray800`, `Theme.px(10)` pour les skeletons.

## 3. Composants existants

### 3.1 Composants du nouveau socle (`Design`, à conserver)

| Composant | Fichier | Rôle | États gérés | Préviews |
| --- | --- | --- | --- | --- |
| `MediaCard` | `DesignSystem/MediaCard.swift` (372 l.) | Carte 16:9 / 2:3 / 1:1 / cercle artiste, progression, badges, sélection | repos, focus, sélectionné, désactivé, texte long, image absente | Oui (7) |
| `ListRow` | `DesignSystem/ListRow.swift` (198 l.) | Ligne de liste avec artwork, eyebrow, progression, metadonnée, chevron | repos, focus, sélectionné, chargement, désactivé | Oui (6) |
| `SectionPills` | `DesignSystem/SectionPills.swift` (142 l.) | Pilules de section/filtre en verre, focus scopé | repos, sélection, désactivé, menu contextuel | Oui (3) |
| `PrimaryPlayButton` | `DesignSystem/PrimaryPlayButton.swift` | Pilule de lecture avec progression et temps restant | avec/sans progression | Oui (2) |
| `CircleGlassButton` | `DesignSystem/CircleGlassButton.swift` | Bouton rond verre (commandes) | glass/plain/prominent, chargement, sélection | Partiel |
| `HeroHeader` | `DesignSystem/HeroHeader.swift` | En-tête de fiche (illustration, dégradés, titre, actions) | résumé chargé/chargement | Partiel |
| `RefonteCommandButtonStyle` + `Body` | `DesignSystem/RefonteCommandButtonStyle.swift`, `RefonteCommandButtonBody.swift` | Style de bouton unifié : focus blanc, scale, ombre, Reduce Motion/Transparency/Contraste | focus, pressé, désactivé, contrasté | via composants |
| `RefonteGlassModifier` / `englobedGlass` | `DesignSystem/RefonteGlassModifier.swift` | Point d'appel unique du verre : `glassEffect` tvOS 26, repli `.regularMaterial`, Reduce Transparency opaque, contraste renforcé | tvOS 26/18, Reduce Transparency, Increase Contrast | Oui (2) |
| `OptionsPanel` | `DesignSystem/OptionsPanel.swift` | Panneau droit en verre | — | Partiel |
| `TransportBar` | `DesignSystem/TransportBar.swift` | Capsule de transport Music | focus par contrôle | Partiel |
| `ActionMenu` | `DesignSystem/ActionMenu.swift` | Menu d'actions | — | — |
| `RefonteArtworkView` | `DesignSystem/RefonteArtworkView.swift` | Image avec placeholder | — | — |
| `RefonteProgressBar` | `DesignSystem/RefonteProgressBar.swift` | Barre de progression | — | — |
| `RefontePageTitle` | `DesignSystem/RefontePageTitle.swift` | Titre de page | — | — |
| `RefonteSkeletonGrid` | `DesignSystem/RefonteSkeletonGrid.swift` | Grille de squelettes | — | — |
| `EnglobedSkeletonView` | `DesignSystem/EnglobedSkeletonView.swift` | Skeleton unitaire (hero/videoCard/poster/square/row) | — | — |
| `EnglobedContentStateView` | `DesignSystem/EnglobedContentStateView.swift` | États de contenu avec skeleton custom | loading/content/empty/error/offline | — |
| `EnglobedMessageStateView` | `DesignSystem/EnglobedMessageStateView.swift` | Message d'état (vide/erreur) | — | — |
| `EnglobedOfflineBanner` | `DesignSystem/EnglobedOfflineBanner.swift` | Bandeau hors ligne sans masquer le cache | — | — |

### 3.2 Composants de l'ancien socle (à résorber)

| Composant | Fichier | Problème |
| --- | --- | --- |
| `SoftPillStyle` | `Theme+Styles.swift` | Inter `Theme.font`, `focusLift` violet ; utilisé dans `ContentStateView` (retry) et les overlays du Shell |
| `CardStyle` | `Theme+Styles.swift` | `focusLift` violet |
| `MediaButtonStyle` | `DesignSystem/MediaButtonStyle.swift` | Ancient Media |
| `MediaCardStyle` | `DesignSystem/MediaCardStyle.swift` | `mediaFocus` violet ; **porte le même nom que la struct `MediaCard`** (confusion) |
| `MediaRowStyle` | `DesignSystem/MediaRowStyle.swift` | Ancient Media |
| `MediaMenuRowStyle` | `DesignSystem/MediaMenuRowStyle.swift` | Ancient Media |
| `MediaFocusStyle` / `mediaFocus` | `DesignSystem/MediaFocusStyle.swift` | Anneau violet, doublon de `EnglobedFocusStyle` |
| `EnglobedFocusStyle` / `focusLift` | `DesignSystem/EnglobedFocusStyle.swift` | Anneau violet, doublon du focus `RefonteCommandButtonStyle` |
| `FocusRing` | `Motion.swift:220-245` | Anneau violet, troisième implémentation du même besoin |
| `EnglobedGlassSurface` | `DesignSystem/EnglobedGlassSurface.swift` | Faux verre (remplissage translucide), doublon de `englobedGlass` |
| `MediaTextFieldStyle` | `DesignSystem/MediaTextFieldStyle.swift` | Anneau violet au focus |
| `ContentStateView` + `ContentSkeletonGrid` + `SkeletonRow` + `Shimmer` | `ContentState.swift` | Doublon des états `Englobed*` ; mélange Theme/Design (DS-05) |
| `MediaContentStateView` | `DesignSystem/MediaContentStateView.swift` | Doublon des états |
| `MediaLoadingView` | `DesignSystem/MediaLoadingView.swift` | Doublon des skeletons |
| `MediaEmptyStateView` / `MediaErrorView` / `MediaNoticeView` | `DesignSystem/Media*.swift` | Doublons des états vide/erreur |
| `RailEntry` / `TopTab` | `Shell.swift:122-231` | Code mort probable de l'ancienne navigation, focus violet |
| `MetaLine` / `MetaChip` / `PlaybackProgressBar` / `BrandLogo` | `Theme+Styles.swift` | Composants ancien socle encore potentiellement utilisés |

### 3.3 Tableau de mutualisation cible

| Besoin | Décision recommandée | Risque de perte de spécificité |
| --- | --- | --- |
| Carte média | **Mutualiser** sur `MediaCard` (struct Design) ; supprimer `MediaCardStyle` | Faible : `MediaCard` couvre 16:9/2:3/1:1/cercle, badges, progression. Les ratios spécifiques IPTV (16:9 chaîne) et Music (1:1 pochette) sont déjà des `Shape` |
| Ligne de liste | **Mutualiser** sur `ListRow` ; supprimer `MediaRowStyle`/`MediaMenuRowStyle` | Moyen : les rows IPTV du guide UIKit ne passent pas par SwiftUI (à conserver UIKit) |
| Boutons/pilules | **Mutualiser** sur `RefonteCommandButtonStyle` ; supprimer `SoftPillStyle`, `MediaButtonStyle` | Faible |
| Focus | **Mutualiser** sur le rendu `RefONTECommandButtonBody` (blanc) ; supprimer `EnglobedFocusStyle`, `MediaFocusStyle`, `FocusRing` | Moyen : vérifier les cartes qui reposaient sur le scale+ombre violet (comportement à recetter) |
| Verre | **Mutualiser** sur `englobedGlass` ; supprimer `EnglobedGlassSurface` et les `.regularMaterial` directs | Faible |
| États de contenu | **Mutualiser** sur une seule vue (recommandation : `EnglobedContentStateView` enriched) ; supprimer `ContentStateView` et `MediaContentStateView` | Moyen : `ContentStateView` a un skeleton différé (180 ms) et un focus retry automatique — conserver ces behaviours dans la cible |
| Skeletons | **Mutualiser** sur `EnglobedSkeletonView` + `RefonteSkeletonGrid` ; supprimer `ContentSkeletonGrid`, `MediaLoadingView`, `Shimmer` (ou porter le shimmer dans la cible) | Faible |
| États vide/erreur | **Mutualiser** sur `EnglobedMessageStateView` ; supprimer `MediaEmptyStateView`/`MediaErrorView`/`MediaNoticeView` | Faible |
| Typographie | **Mutualiser** sur `Design.font` (système) ; supprimer Inter et `Theme.font` | **Élevé** : changement de rendu global ; nécessite recette visuelle complète et accord du décideur (déjà conditionné dans R11/R13) |
| Guide IPTV | **Conserver spécialisé** (UIKit) | Structure UIKit justifiée par les catalogues massifs (décision documentée) |
| Chat Twitch | **Conserver spécialisé** | Contrainte CLAUDE.md « ne pas toucher Twitch » ; lisibilité à recetter |
| Lecteur (chrome) | **Conserver spécialisé** dans ses panneaux mais aligner les tokens sur `Design` | Le chrome lecteur a des gestes et cycles de vie propres (T13, T16) |

## 4. Incohérences démontrées

1. **Focus violet vs blanc** selon le composant (DS-02) — contraire à T7.
2. **Inter `fixedSize` vs police système** selon l'écran (DS-01) — contraire à T4/T5 (Dynamic Type).
3. **`ContentState.swift` mélange les deux** dans un même fichier (DS-05) — contraire à W8.
4. **Trois `pageMargin`** (60/64/80) et trois `focusReserve` (12/16/96).
5. **`.regularMaterial` en contournement** dans `MusicNowPlayingTransportView.swift:78` et `MusicMiniPlayerView.swift:108` (DS-04) — contraire à T21 (point d'appel unique).
6. **Recherche Music en `TextField` maison** vs `.searchable` système ailleurs (TVOS-02).
7. **Noms trompeurs** : `pagePadding()` no-op, `edgeToEdge()` = `scrollClipDisabled()` (UX-03).
8. **Double chemin `YouTubePresentationMode`** : espacements différents selon `.legacy`/`.roadmap` dans `YouTubeLayout.swift`.

## 5. Dette visuelle

| Dette | Volume mesuré | Référence |
| --- | --- | --- |
| Appels `Theme.font` (Inter/fixedSize) restants | 35 | DS-01 |
| Appels `MediaTheme` de focus restants | 18 | R13 tranche 2A |
| ButtonStyles | 7 (contre 22 en R1) | DS-02 |
| Occurrences `YouTubePresentationMode` | 46 | UX-01 |
| Fichiers > 500 lignes | 2 (690, 507) + 7 proches | TECH-01 |
| `.sheet` restants | 1 | TVOS-01 |
| `.task` sans `id` | 1 | TECH-03 |
| Closures `Task { }` à trier | 220 | TECH-03 |
| Références Inter | 5 (`fontName(for:)` + bundle) | DS-01 |
| Clés de localisation | 364 clés / 15 catalogues (parité OK) | — |

## 6. Proposition de structure cible

Une seule source de vérité dans `TV/Sources/DesignSystem/` :

```
DesignSystem/
├── Tokens.swift            (ex-RefonteTokens.swift, renommé ; SEUL espace de noms)
├── Glass.swift             (ex-RefonteGlassModifier.swift ; point d'appel unique)
├── Focus.swift             (rendu focus blanc unifié, ex-RefonteCommandButtonBody)
├── Components/
│   ├── MediaCard.swift
│   ├── ListRow.swift
│   ├── SectionPills.swift
│   ├── PrimaryPlayButton.swift
│   ├── CircleGlassButton.swift
│   ├── HeroHeader.swift
│   ├── OptionsPanel.swift
│   ├── TransportBar.swift
│   ├── ActionMenu.swift
│   ├── ArtworkView.swift
│   ├── ProgressBar.swift
│   └── PageTitle.swift
└── States/
    ├── ContentStateView.swift   (une seule vue, avec skeleton différé et focus retry)
    ├── SkeletonView.swift       (unitaire + grille)
    ├── MessageStateView.swift   (vide/erreur)
    └── OfflineBanner.swift
```

Supprimés après migration : `Theme.swift` (alias), `MediaTheme.swift`, `EnglobedTheme.swift` (tokens absorbés), `EnglobedMetrics.swift`, `EnglobedColorTokens.swift`, `EnglobedTypography.swift`, `EnglobedFocusStyle.swift`, `MediaFocusStyle.swift`, `EnglobedGlassSurface.swift`, `Theme+Styles.swift`, `ContentState.swift` (vues absorbées), `MediaContentStateView.swift`, `MediaLoadingView.swift`, `MediaEmptyStateView.swift`, `MediaErrorView.swift`, `MediaNoticeView.swift`, `MediaButtonStyle.swift`, `MediaCardStyle.swift`, `MediaRowStyle.swift`, `MediaMenuRowStyle.swift`, `MediaTextFieldStyle.swift`, `MediaFocusStyle.swift`, et les composants morts de `Shell.swift`.

> Cette structure cible est une **proposition d'organisation**, pas un plan d'exécution immédiat. Chaque suppression est conditionnée à un inventaire d'usages et à une recette (règle `design-regles.md`).

## 7. Risques de régression

| Risque | Probabilité | Mitigation |
| --- | --- | --- |
| Changement de rendu typographique global (Inter → système) | Élevée | Recette visuelle écran par écran, captures avant/après, accord décideur (déjà exigé par R11/R13) |
| Perte de comportements de focus spécifiques (scale violet → blanc) | Moyenne | Recette Siri Remote de chaque écran migré ; conservation des scales dans les tokens |
| Migration à moitié faite d'un écran (W8) | Moyenne | Migrer écran par écran en entier ; revue de diff par écran |
| Suppression d'un composant encore utilisé | Faible | Inventaire d'usages par `grep` + compilateur CI avant suppression |
| Régression IPTV (guide UIKit) | Faible | Ne pas toucher la structure UIKit ; tokens seulement |
| Régression lecture (PlayerView+Lifecycle 690 l.) | Moyenne | Découpage W4 sans changement de logique ; tests de non-régression lecture |
| Perte de comportements des états (skeleton différé 180 ms, focus retry auto) | Moyenne | Porter ces behaviours dans la vue cible avant suppression des anciennes |
| Dynamic Type : passages de `fixedSize` à styles sémantiques | Moyenne | Recette Dynamic Type extrême (T5) sur les écrans migrés |
