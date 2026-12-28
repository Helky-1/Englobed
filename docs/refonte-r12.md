# Refonte R12 — Nettoyages sûrs (styles remplacés morts + clés orphelines)

Base : `main` `2f97325` (R11 fusionné), 28/12/2026. Branche : `refonte/R12-nettoyages-surs`.

## Cadre et statut

- Lot « nettoyages sûrs d'abord », arbitré avec le décideur produit après la mise sur `main` du sous-lot R11. Périmètre : **styles remplacés dont le code mort est prouvé** + **clés de localisation orphelines** laissées par R11. La migration `Theme`/`MediaTheme` vers `EnglobedTheme.Design` reste planifiée en lots suivants.
- **Non compilé, non testé, non recetté sur Apple TV** (toolchain Swift/Xcode absente du sandbox). Contrôles statiques uniquement.
- Aucune dépendance, fonction produit ou logique métier modifiée. Il s'agit uniquement de **suppression de code mort prouvé** (zéro référence) et de clés de catalogue inutilisées.

## Styles remplacés supprimés (code mort prouvé)

Chaque type ci-dessous n'avait **aucune référence** dans tout le dépôt (recherche mot-entier, previews inclus) : seulement sa définition. La distinction mot-entier/sous-chaîne a été vérifiée (ex. `RowStyle` ≠ `MediaRowStyle`).

| Fichier | Types supprimés | Preuve |
| --- | --- | --- |
| `TV/Sources/PlayerLegacyControlStyles.swift` | **fichier entier** : `SkipStyle`, `BigPlayStyle`, `ControlIconStyle`, `PanelRowStyle`, `PlayerControlA11yLabel` | les 4 styles et le modifier n'étaient utilisés que dans ce fichier |
| `TV/Sources/Theme+Styles.swift` | `PrimaryPillStyle`, `SecondaryPillStyle`, `UnifiedPillStyle` (+`UnifiedPillLabel`), `CircleIconStyle` (+`CircleIconLabel` +`OptionalAccessibilityLabel`), `RowStyle` | définition seule pour chacun |
| `TV/Sources/SettingsChrome.swift` | `SettingsCardShape`, `SettingsTabStyle` (+`SettingsTabLabel`) | définition seule (déjà repérés morts en R11) |
| `TV/Sources/Shell.swift` | `RailButtonStyle` | définition seule ; `RailEntry` construit son focus sans l'utiliser |
| `TV/Sources/LiveTV+Rows.swift` | `LiveTVCategoryRowStyle` | définition seule ; les `.buttonStyle(` du fichier utilisent `RefonteCommandButtonStyle` |

### Conservés car encore utilisés (ou hors périmètre « styles »)

- `SoftPillStyle` (`MainViewContent.swift:162`, `ContentState.swift:177`) et `CardStyle` (`SeasonPosterPicker.swift:60`).
- `PlaybackProgressBar` (`YouTubeCard`, `YouTubeRow`, `SeasonPosterPicker`) et `BrandLogo` (`GuestMainView`, `StremioSignInView`).
- Les styles `Media*` (`MediaButtonStyle`, `MediaCardStyle`, `MediaRowStyle`, `MediaMenuRowStyle`, `MediaFocusStyle`, `MediaTextFieldStyle`) : encore utilisés par des écrans current sur l'ancien système — leur sort est lié à la migration `MediaTheme` (lot suivant).
- `MetaLine` / `MetaChip` (`Theme+Styles.swift`) : **vues mortes constatées** (zéro référence externe) mais ce ne sont pas des `ButtonStyle` ; laissées en place pour garder le lot centré sur les styles — à retirer au lot suivant.

## Clés de localisation orphelines supprimées

R11 avait retiré des appels `L()` sans purger le catalogue. Sept clés sont devenues **inutilisées dans tout le dépôt** (vérifié par regex `L("…")` sur tous les `.swift`, Packages inclus) et présentes dans `scripts/localization/tv-strings.json` ; elles y ont été retirées :

- `Legacy YouTube navigation`, `Legacy YouTube player`
- `Legacy Music header`, `Legacy Now Playing`
- `Now Playing` (la clé seule ; `L("Open Now Playing")` dans `MusicMiniPlayerView.swift:43` est une clé **distincte**, conservée)
- `Restores the previous Music header with separate title, section and action rows.`
- `Restores the previous Now Playing controls with separate setting buttons.`

La clé `Navigation` (section retirée en R11) n'a **pas** été touchée : elle est encore utilisée ailleurs. Le fichier a été réécrit avec le même format (`json.dumps(ensure_ascii=False, indent=2, sort_keys=False)`) : le diff ne contient **que** les 7 blocs supprimés (112 suppressions, 0 insertion).

## Vérifications statiques effectuées

- **Zéro référence** mot-entier restante à tous les types supprimés (dépôt entier).
- Équilibre des accolades sur les 4 fichiers modifiés : `Theme+Styles` 31/31, `SettingsChrome` 37/37, `Shell` 43/43, `LiveTV+Rows` 31/31.
- Jonctions de blocs relues (aucune ligne conservée supprimée, aucun bloc orphelin).
- `python3 scripts/localization/build.py --check-youtube` : **OK, 364 clés / 15 catalogues** (inchangé après retrait des styles — ceux-ci ne portaient aucun `L()` propre — et après purge des 7 clés).
- `git diff --check` : OK. Scan sans secret.
- Ces contrôles ne constituent **ni une compilation Swift, ni une exécution des tests, ni une validation du rendu**.

## Travaux restants (lots suivants)

1. Migration `YouTubePresentationMode` (~22 vues partagées) puis migration des écrans current `Theme.`/`MediaTheme.` vers `EnglobedTheme.Design`, et suppression des alias — pour atteindre « un seul design system ».
2. Sort des styles `Media*` (liés à la migration `MediaTheme`).
3. Retrait des vues mortes `MetaLine`/`MetaChip`.
4. **Inter + `OFL.txt`** : toujours **bloqué en attendant l'accord explicite** du décideur « sur captures » (Apple TV requise, absente du sandbox).
5. Nouvelles captures sur Apple TV.

## Recette requise

- Lancer **Actions → Build IPA** sur cette branche, exécuter les six suites, installer sur tvOS 26 et tvOS 18.
- Vérifier que `main` compile dès maintenant (R11 y a été poussé non compilé) **avant** de fusionner ce lot.
- Contrôler les écrans touchés indirectement : navigation (Shell), Direct IPTV (LiveTV), réglages, lecteur — aucun changement fonctionnel attendu, uniquement du code mort retiré.

## Risques restants

- Compilation non prouvée : les suppressions par plages de lignes n'ont pas été validées par `swiftc`/`xcodebuild`. Les contrôles statiques (références, accolades, jonctions) réduisent ce risque sans l'annuler.
- `main` est actuellement non validé (R11 poussé sans compilation) : toute recette doit commencer par confirmer que `main` compile.
