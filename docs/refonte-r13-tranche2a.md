# Refonte R13 — Design system YouTube/Music, tranche 2A

Base : `main` `cc90a57` (tranche 1 et correctifs de build validés par la CI).
Branche : `vibe/r13-media-tranche2-e8ecc3`.

## Statut

- **Tranche 2A partielle, contrôlée statiquement, non compilée et non recettée sur Apple TV** à la création de cette fiche.
- Le run [52320088697](https://github.com/Helky-1/Englobed/actions/runs/52320088697) est **vert sur `cc90a57`** : six suites de tests, parité de localisation, build IPA et upload de l’artefact. Cette preuve concerne `main`, pas le nouveau diff de la tranche 2A.
- Le run [52324792064](https://github.com/Helky-1/Englobed/actions/runs/52324792064) est **vert sur le SHA initial `5e411b0`** de la PR, avant l’intégration des correctifs récents.
- **Statut actuel : tranche intégrée sur `main` par merge, avec les correctifs récents préservés. La CI du merge et la recette Apple TV restent à faire.**

## Périmètre appliqué

La version initiale de la PR remplaçait 44 appels `MediaTheme` dans 19 fichiers Swift, sans changement de logique métier, de navigation, de lecture ou de données. Après intégration de `main`, les refactorisations flexibles ont absorbé certains de ces appels ; seuls les remplacements encore pertinents sont conservés.

| Ancien appel | Nouvelle cible | Nombre | Valeur conservée |
| --- | --- | ---: | --- |
| `MediaTheme.mediaSymbol(size)` | `EnglobedTheme.Design.icon(size)` | 6 | même appel `.system(size:weight:)` pour les appels migrés |
| `MediaTheme.controlHorizontalPadding` | `EnglobedTheme.Design.space24` | 5 | 24 pt |
| `MediaTheme.sectionSpacing` | `EnglobedTheme.Design.sectionSpacing` | 4 | 48 pt |
| `MediaTheme.railSpacing` | `EnglobedTheme.Design.railSpacing` | 4 | 32 pt |
| `MediaTheme.pageMargin` | `EnglobedTheme.Design.pageMargin` | 1 | 64 pt |
| `MediaTheme.rowCornerRadius` | `EnglobedTheme.Design.rowCornerRadius` | 3 | 12 pt |
| `MediaTheme.controlCornerRadius` | `EnglobedTheme.Design.controlCornerRadius` | 3 | 14 pt |
| `MediaTheme.controlHeight` | `EnglobedTheme.Design.controlHeight` | 4 | 60 pt |
| `MediaTheme.primaryControlHeight` | `EnglobedTheme.Design.primaryControlHeight` | 2 | 72 pt |
| `MediaTheme.videoCardSize` | `EnglobedTheme.Design.videoCardSize` | 4 | 384 × 216 pt |
| `MediaTheme.collectionArtworkSize` | `EnglobedTheme.Design.collectionArtworkSize` | 5 | 252 pt |
| `MediaTheme.songArtworkSize` | `EnglobedTheme.Design.songArtworkSize` | 2 | 84 pt |
| `MediaTheme.songRowHeight` | `EnglobedTheme.Design.songRowHeight` | 1 | 108 pt |

Les jetons ajoutés dans `DesignSystem/RefonteTokens.swift` reprennent les valeurs existantes afin de ne pas introduire d’arbitrage visuel silencieux. Leur nom ne préjuge pas de leur valeur finale : les écarts avec les cibles T1–T8 restent à arbitrer et à recetter.

`DesignSystem/MediaTheme.swift`, l’alias `MediaTheme` et les déclarations historiques sont **conservés dans cette tranche**. Cela évite de supprimer des déclarations partagées par les alias sans compilateur local.

## Hors périmètre / suite

- 18 appels `MediaTheme` de focus restent : `focusReserve` (9), `focusRingWidth` (3), `focusRingOffset` (2), `focusRing` (2), `focusShadowRadius` (1), `focusShadowOffset` (1). Leur migration vers le focus système et les valeurs `Design.focusReserve = 96`, `Design.focusShadowRadius = 50`, `Design.focusShadowY = 24` nécessite un lot et une recette dédiés.
- Les doubles chemins `YouTubePresentationMode` et `usesMediaStyle` ne sont pas modifiés.
- La sphère `Theme` (Shell, IPTV, Stremio, réglages et composants partagés) reste à migrer séparément.
- La suppression de `MediaTheme.swift` et des alias n’est pas revendiquée.
- Inter, `OFL.txt` et les nouvelles captures restent soumis à l’accord utilisateur et à un appareil Apple TV.

## Vérifications locales effectuées

- Script de remplacement avec compteurs attendus : **44/44** ; comparaison du contenu de chaque fichier modifié avec la transformation attendue : aucun écart.
- Recherche des anciens appels non-focus : **0 occurrence** ; recherche des appels `MediaTheme` restants : **18**, tous listés ci-dessus.
- Archive de `HEAD` inspectée pour les références directes via `MediaTheme`, `Theme` et `EnglobedTheme`, y compris les accès sur plusieurs lignes.
- Accolades équilibrées dans les fichiers modifiés ; aucun fichier touché ne dépasse 500 lignes.
- `git diff --check` : OK.
- `python3 scripts/localization/build.py --check-youtube` : **YouTube localization parity OK: 364 keys, 15 catalogues**.
- Aucun fichier de `TwitchKit`, `TwitchLiveView`, `TwitchChatOverlay`, `TwitchLinkView`, `TwitchItemBridge`, IPTVKit ou StremioKit modifié.

## Validation encore requise

1. Lancer **Build IPA** sur le merge intégré à `main` et conserver le run.
2. Vérifier sur Apple TV les cartes YouTube, collections, recherche, menus, états Music et skeletons, y compris focus, Dynamic Type, Réduire les animations/transparence et Mode Allégé.
3. Arbitrer les valeurs de layout avec les cibles T1–T8 avant de supprimer les anciens jetons.
4. Traiter ensuite le focus, les doubles chemins de présentation, puis la sphère `Theme` dans des lots séparés.

**Compilation et tests CI validés uniquement sur le SHA initial `5e411b0` ; le merge actuel n’a pas encore de run CI et n’est pas recetté sur Apple TV.** `swift`, `swiftc`, `xcodebuild` et `xcodegen` sont absents du sandbox Linux. Les contrôles statiques ci-dessus ne constituent pas une compilation.
