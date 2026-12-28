# Refonte R13 — Design system YouTube/Music, tranche 1 (jetons)

Base : `main` `354fac4` (R12). Branche : `refonte/R13-design-system-media`.

## Statut — à lire avant toute fusion

- **Tranche 1 sur 2** de la migration de la sphère YouTube/Music (`MediaTheme.` → `EnglobedTheme.Design`). **Non compilée, non recettée** : cette session ne peut ni compiler ni déclencher la CI (`workflow_dispatch` refusé, HTTP 403 — permission `actions: write` absente du jeton).
- **Nature du changement** : contrairement à R11/R12 (suppression de code mort), cette tranche **modifie du code vivant** et **change le rendu** (couleurs, typographie Inter→système, rayons). Le résultat visuel est **non validé** et doit être recetté sur Apple TV.
- **Validation requise** : lancer **Build IPA** sur cette branche (action manuelle, à faire par le décideur) + recette device. Les erreurs de compilation éventuelles sont à me remonte pour correction.

## Ce qui est migré (tranche 1, type-safe)

Application scriptée d'une table de correspondance sur 33 fichiers (224 remplacements), cibles `EnglobedTheme.Design` toutes existantes et de type compatible :

| `MediaTheme.` | → `Design.` | Remarques |
| --- | --- | --- |
| `textPrimary` / `textSecondary` / `textTertiary` | `primaryText` / `secondaryText` / `tertiaryText` | couleurs du système cible |
| `textOnPrimary` | `ink` | |
| `surface` / `surfaceElevated` | `opaqueSurface` | surface de carte |
| `border` / `accent` / `error` | `border` / `accent` / `error` | |
| `contentSpacing` / `compactSpacing` / `cardSpacing` | `space16` / `space8` / `space24` | valeurs identiques |
| `cardCornerRadius` / `badgeCornerRadius` | `thumbnailRadius` / `badgeRadius` | 16→20, 8→8 |
| `font(.role[, .weight])` | `font(.roleMappé[, .weight])` | `hero→title1`, `pageTitle→title2`, `sectionTitle→headline`, `body→body`, `metadata→caption1` ; graisses `.regular/.medium/.semibold` compatibles `Font.Weight` |

Vérifications statiques : zéro artefact de renommage, accolades équilibrées sur les 33 fichiers, `build.py --check-youtube` OK (364 clés), `git diff --check` OK. **Cela ne prouve ni la compilation ni le rendu.**

## Différé à la tranche 2 (structurel — nécessite le retour compilateur)

- **Double chemin** `YouTubePresentationMode` (~22 vues) et `usesMediaStyle` (`PlayerScreen+Lyrics.swift`) : supprimer les branches legacy.
- **Membres `CGSize`/tailles** : `videoCardSize`, `collectionArtworkSize`, `songArtworkSize`, `songRowHeight`, `controlHeight`, `primaryControlHeight`, `controlHorizontalPadding`…
- **Paramètres de focus hérités** (système de focus remplacé par le focus système) : `focusRing`, `focusRingWidth`, `focusRingOffset`, `focusShadowRadius`, `focusShadowOffset`, `focusReserve`.
- **Arbitrages de layout** : `sectionSpacing`, `railSpacing`, `pageMargin`, `rowCornerRadius`, `controlCornerRadius`.
- `mediaSymbol` → `Design.icon`.
- Puis suppression de `DesignSystem/MediaTheme.swift` et de l'alias `MediaTheme` (et à terme `Theme`) une fois les usages migrés.

## Table de correspondance à ajuster à la recette

Les choix de correspondance (ex. `surface→opaqueSurface`, `cardCornerRadius→thumbnailRadius` 16→20, `sectionTitle→headline`) sont des **propositions** alignées sur les jetons `Design` ; ils seront confirmés/ajustés à la recette visuelle sur device.
