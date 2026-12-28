# Refonte R13 — Design system YouTube/Music, tranche 1 (jetons)

Base : `main` `354fac4` (R12). Branche : `refonte/R13-design-system-media`.

## Statut — à lire avant toute fusion

- **Tranche 1 mergée sur `main` à `cc90a57`** par push fast-forward autorisé par le décideur ; la PR **#86 est MERGED**. Le run [52320088697](https://github.com/Helky-1/Englobed/actions/runs/52320088697) est **vert sur ce SHA exact** : six suites de tests, parité de localisation, build IPA et upload de l’artefact.
- **Recette Apple TV toujours ouverte** : la CI prouve la compilation et les tests du SHA `cc90a57`, pas le rendu. Les choix visuels de la tranche 1 restent à recetter sur device.
- **Tranche 2A séparée** : les jetons de layout et icônes sont traités dans [la fiche dédiée](refonte-r13-tranche2a.md), sur `vibe/r13-media-tranche2-e8ecc3`, puis intégré sur `main` en préservant les correctifs récents ; la CI du merge et la recette device restent ouvertes.
- **Nature du changement** : contrairement à R11/R12 (suppression de code mort), cette tranche **modifie du code vivant** et **change le rendu** (couleurs, typographie Inter→système, rayons). Le résultat visuel est **non validé** et doit être recetté sur Apple TV.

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

## Différé après la tranche 2A (structurel — nécessite le retour compilateur)

- **Double chemin** `YouTubePresentationMode` (~22 vues) et `usesMediaStyle` (`PlayerScreen+Lyrics.swift`) : supprimer les branches legacy.
- **Paramètres de focus hérités** (système de focus remplacé par le focus système) : `focusRing`, `focusRingWidth`, `focusRingOffset`, `focusShadowRadius`, `focusShadowOffset`, `focusReserve`.
- **Arbitrages de layout** : les namespaces `sectionSpacing`, `railSpacing`, `pageMargin`, `rowCornerRadius` et `controlCornerRadius` sont migrés en 2A, mais leurs valeurs restent à arbitrer avec les cibles T1–T8.
- Puis suppression de `DesignSystem/MediaTheme.swift` et de l'alias `MediaTheme` (et à terme `Theme`) une fois les usages de focus migrés et la recette effectuée.

## Table de correspondance à ajuster à la recette

Les choix de correspondance (ex. `surface→opaqueSurface`, `cardCornerRadius→thumbnailRadius` 16→20, `sectionTitle→headline`) sont des **propositions** alignées sur les jetons `Design` ; ils seront confirmés/ajustés à la recette visuelle sur device.
