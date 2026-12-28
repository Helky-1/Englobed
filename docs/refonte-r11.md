# Refonte R11 — Nettoyage et conformité (sous-lot « interfaces legacy » + audit)

Base : `main` `6081051` (R10 fusionné), 28/12/2026. Branche : `refonte/R11-nettoyage-conformite`.

## Cadre et statut

- **Périmètre réel de ce lot** : à la suite de l'inspection, le périmètre a été **arbitré avec le décideur produit** et réduit à un **sous-lot sûr** : suppression des **quatre interfaces anciennes et de leurs réglages**, des **vues exclusivement legacy** devenues orphelines, et **repassage de l'audit R1** dans le présent document. Le lot complet (alias `Theme`/`MediaTheme`, styles remplacés, Inter) est **différé** en lots suivants — voir « Travaux restants ».
- **R11 est écrite et contrôlée statiquement, non compilée, non testée et non recettée sur Apple TV.** `swift`, `swiftc`, `xcodebuild`, `xcodegen` sont absents du sandbox Linux. Aucune règle T n'est déclarée « vérifiée sur appareil ».
- **Le critère de fin du R11 complet n'est PAS atteint** : une recherche trouve encore **plusieurs design systems** (voir « État réel des design systems »). Atteindre « un seul design system » exige la migration des écrans current encore sur les anciens jetons, planifiée en lots suivants.
- Aucune dépendance, fonction produit, requête, donnée ou logique de lecture n'est ajoutée. Les packages (`Packages/`) et `project.yml` sont **inchangés** (les sources sont incluses par dossier `TV/Sources`, donc les suppressions de fichiers ne demandent aucune édition de projet).

## Suppressions effectuées

### Les quatre interfaces anciennes et leurs réglages

| Interface | Réglage (préférence) | Réglage UI retiré | Code basculé en « roadmap » uniquement |
| --- | --- | --- | --- |
| Navigation YouTube legacy | `youtubeLegacyNavigation` | `SettingsView+YouTube.swift` (ligne « Legacy YouTube navigation ») | `YouTubeLinkView.swift` affiche toujours `YouTubeBrowserView` |
| Lecteur YouTube legacy | `youtubeLegacyPlayer` | `SettingsView+YouTube.swift` (ligne « Legacy YouTube player ») | `PlayerScreen+Skip.swift` : `legacyPlayer: false`, `youTubeUpNextCard` = `YouTubePlayerUpNextRail` toujours |
| En-tête Music legacy | `youtubeMusicLegacyHeader` | `SettingsView+YouTubeMusic.swift` (section « Navigation ») | `MusicView.swift` + `MusicHomeHeaderView.swift` : paramètre `legacy` et branches legacy retirés |
| Now Playing Music legacy | `youtubeMusicLegacyNowPlaying` | `SettingsView+YouTubeMusic.swift` (ligne « Legacy Now Playing ») | `MusicNowPlayingView.swift` + `MusicNowPlayingContentView.swift` : branches `legacyContent` retirées |

- Les **quatre propriétés** sont supprimées de `Preferences.swift` (`youtubeLegacyNavigation`, `youtubeLegacyPlayer`, `youtubeMusicLegacyHeader`, `youtubeMusicLegacyNowPlaying`). **Zéro référence restante** à ces quatre clés dans tout le dépôt.
- `YouTubePlaybackPolicy.usesRoadmapUpNext` (`Packages/YouTubeKit`) **conserve** son paramètre `legacyPlayer` (ses tests unitaires l'utilisent) ; l'appel dans `PlayerScreen+Skip.swift` passe désormais `false`. Les packages ne sont pas modifiés.

### Vues exclusivement legacy supprimées (orphelines prouvées)

Chaque fichier ci-dessous ne définissait **qu'une seule `struct`** (sa vue) et n'avait **plus aucune référence** après les bascules ci-dessus (vérifié par recherche mot-entier sur tout le dépôt, previews inclus) :

- `TV/Sources/YouTubeLegacyBrowserView.swift`
- `TV/Sources/MusicNowPlayingArtworkView.swift`
- `TV/Sources/MusicNowPlayingLyricsView.swift`
- `TV/Sources/MusicNowPlayingControlsView.swift`
- `TV/Sources/MusicNowPlayingBackground.swift`

### Structure morte retirée

- `ChooserPanel` (dans `SettingsChrome.swift`) : panneau de choix utilisé **uniquement** par le legacy Now Playing Music (speed/sleep timer). Orphelin après sa suppression → retiré. La `struct Chooser` (mécanisme de choix des réglages) et `SettingsChooserPanel`/`MusicChooserPanel` sont **conservés** (encore utilisés).

## Conservations volontaires (et pourquoi)

- **`MusicNowPlayingStateView.swift`** : conservé car son enum imbriqué **`MusicNowPlayingStateView.State`** est utilisé par le roadmap (`MusicRoadmapStateView.swift:4`, `MusicNowPlayingView.swift:88`). Seul le corps de la `View` (legacy, `MediaTheme`) est désormais inutilisé ; à traiter au lot de migration des jetons.
- **`MusicNowPlayingOptionsView.swift`** : conservé car utilisé par le roadmap (`MusicNowPlayingTransportView.swift:86`).
- **`SettingsCardShape`, `SettingsTabStyle` (+ `SettingsTabLabel`)** dans `SettingsChrome.swift` : **code mort prouvé** (zéro référence hors de leur fichier) mais ce sont des **« styles remplacés »** génériques, hors du périmètre étroit validé pour ce sous-lot. Ils sont documentés ici pour le lot « styles ».
- **Alias `Theme`/`MediaTheme` (`Theme.swift`)** : **non supprimés** dans ce lot. Ils sont encore utilisés par des **écrans current** (voir ci-dessous) ; les supprimer casserait la compilation. Migration planifiée.
- **Inter (`TV/Fonts/Inter-*.ttf` + `TV/Fonts/OFL.txt`)** : **non retiré**, le prompt le conditionne à « **après accord** » / « après mon accord sur captures ». Inter reste référencé par `EnglobedTheme.fontName`, `DesignSystem/MediaTheme.swift`, `DesignSystem/EnglobedTypography.swift` et `project.yml` (`UIAppFonts`).
- **Plomberie speed/sleep timer** de `MusicNowPlayingView`/`MusicNowPlayingContentView` (`openSpeedChooser`, `openSleepTimerChooser`, `chooser`, `fullScreenCover`) : devenue inutilisée côté roadmap (qui passe par `MusicNowPlayingOptionsView`), mais **conservée** pour ne pas risquer une régression non compilable ici. Elle était déjà inactive sur le chemin roadmap avant ce lot. À nettoyer au lot de migration.

## État réel des design systems (constat honnête)

Contrairement à l'hypothèse de départ (« supprimer les alias suffit »), les anciens jetons restent **porteurs dans des écrans current**, pas seulement legacy :

| Mesure (lignes de code, méthode homogène) | Avant R11 (`main` `6081051`) | Après ce sous-lot |
| --- | ---: | ---: |
| Lignes `MediaTheme.` | 338 / 42 fichiers | 274 / 35 fichiers |
| Lignes `Theme.` (alias) | 201 / 21 fichiers | 167 / 20 fichiers |
| Fichiers utilisant `EnglobedTheme.Design` | 156 | 156 |
| Fichiers référençant `YouTubePresentationMode` | 22 | 22 |

Preuves que les anciens systems restent requis par le **current** :
- `YouTubeBrowserView` (roadmap, current) ouvre `YouTubeDetailView` en `fullScreenCover`, or `YouTubeDetailView` est à `MediaTheme.`=33, `Design`=0.
- `Shell.swift` (navigation principale) est à `Theme.`=28, `Design`=0.
- Le pattern double chemin `YouTubePresentationMode` (`.legacy`/`.roadmap`) reste tissé dans 22 vues partagées (`YouTubeCard`, `YouTubeRow`, `YouTubeShelfRow`, `YouTubeHeroView`, …), chacune portant une branche `MediaTheme` et une branche `Design`. Ce sous-lot ne les a pas modifiées.

**Conséquence** : le critère « une recherche ne trouve plus qu'un seul design system » n'est **pas** atteint. Il sera traité par la migration des écrans restants (lots suivants), puis la suppression des alias et des anciens jetons.

## Audit R1 repassé (T1–T25)

**Méthode et limites (identiques à R1)** : revue **statique** uniquement — ni compilation ni Apple TV. **A** = écart avéré par lecture statique ; **R** = comportement à recetter sur device. Conformément à W6, **aucune règle n'est déclarée « respectée » sans preuve** : les règles dont la conformité dépend du rendu, du focus ou du runtime sont **« non vérifiable »**. Tant que des écrans restent sur les anciens jetons, la conformité globale de plusieurs règles ne peut pas être affirmée.

| Règle | Statut | Raison |
| --- | --- | --- |
| T1 Marges 60/80 + safe area | Non vérifiable | Rendu/safe areas à recetter ; composants `Design` à 80/60 mais écrans non migrés (`Shell`, `MainViewContent`) conservent leurs inserts (A subsistant). |
| T2 Grilles 40/100, largeurs | Non vérifiable | Jetons `Design` (`columnSpacing` 40, `rowSpacing` 100, `gridWidth3–6`) présents ; application écran par écran à mesurer au rendu. |
| T3 Réserve d'agrandissement du focus | Non vérifiable | Débordements/ombre à recetter à la télécommande. |
| T4 Jamais < 23 pt, styles système | Non vérifiable | Écart **A** subsistant : `Theme.xs` (22 pt) et `MediaTheme.font(.metadata)` (24 pt) persistent sur les écrans non migrés ; les composants `Design` utilisent les styles système. Conformité globale après migration + recette. |
| T5 Pas Ultralight/Thin/Light ; texte agrandi | Non vérifiable | Dynamic Type à recetter (plus grands corps). |
| T6 Focus natif | Non vérifiable | Comportements de focus à recetter ; des styles maison subsistent sur écrans non migrés (A). |
| T7 Un seul focalisé, focus blanc | Non vérifiable | Rendu du focus à recetter ; anneaux violets subsistants (`EnglobedFocusStyle`, `MediaFocusStyle`) sur écrans non migrés (A). |
| T8 Tout atteignable, états distincts | Non vérifiable | Parcours télécommande à recetter. |
| T9 Le focus ne bouge jamais seul | Non vérifiable | À recetter (restauration de focus). |
| T10 Plein écran, gestes sur la vidéo | Non vérifiable | À recetter. |
| T11 Retour → écran parent | Non vérifiable | Navigation à recetter. |
| T12 Lecture/Pause | Non vérifiable | À recetter. |
| T13 Aucun geste inventé | Non vérifiable | À recetter. |
| T14 Lecteur conforme au système | Non vérifiable | À recetter (VOD, direct, DVR, YouTube, Twitch). |
| T15 Reprise auto, sortie focus vidéo | Non vérifiable | À recetter. |
| T16 Chargement visible > 2 s | Non vérifiable | À recetter. |
| T17 Ratio d'origine | Non vérifiable | À recetter. |
| T18 Verre réservé commandes/nav | Non vérifiable | Rendu à recetter. |
| T19 Verre avec parcimonie | Non vérifiable | À recetter. |
| T20 Composants/styles système | Non vérifiable | À recetter. |
| T21 `glassEffect` sous `#available(tvOS 26)`, repli `regularMaterial` | Non vérifiable | Compilation tvOS 18/26 et rendu à recetter ; `englobedGlass`/`RefonteGlassModifier` présents statiquement. |
| T22 Verre dessiné en fond (pas sur le contenu) | Non vérifiable | À recetter (risque de blocage de focus signalé). |
| T23 Réduire transparence/animations/contraste | Non vérifiable | À recetter. |
| T24 Libellé VoiceOver, pas de couleur seule | Non vérifiable | À recetter. |
| T25 Mode Allégé, images 256/512 | Non vérifiable | À recetter. |
| Interfaces legacy (objet de ce lot) | Non applicable | Les quatre interfaces et leurs réglages sont **supprimés** ; les règles qui les concernaient n'ont plus d'objet. |

**Bilan de l'audit** : ce sous-lot ne prétend résoudre aucune règle T de rendu/focus. Il **supprime les quatre interfaces legacy** et **réduit la surface des anciens jetons** (`MediaTheme.` −64 lignes, `Theme.` −34 lignes), sans atteindre la conformité globale, qui reste conditionnée à la migration des écrans restants **et** à une recette sur Apple TV.

## Vérifications statiques effectuées

- `python3 scripts/localization/build.py --check-youtube` : **OK, 364 clés / 15 catalogues** (contre 372 avant ; les 8 clés retirées restent orphelines dans `tv-strings.json`, tolérées par le check — nettoyage optionnel des catalogues à planifier). Aucune traduction manquante introduite (aucun `L(` ajouté).
- `git diff --check` : **OK** (aucun espace final ni marqueur de conflit).
- **Zéro référence** mot-entier restante aux types supprimés (`ChooserPanel`, `YouTubeLegacyBrowserView`, `MusicNowPlayingArtworkView/LyricsView/ControlsView/Background`) et aux quatre clés de préférences, sur tout le dépôt.
- Équilibre des accolades contrôlé sur les 10 fichiers modifiés.
- Ces contrôles ne constituent **ni une compilation Swift, ni une exécution des tests, ni une validation du focus ou du rendu**.

## Travaux restants (lots suivants proposés)

1. **Migration `YouTubePresentationMode`** : retirer les branches `.legacy` et le paramètre des ~22 vues partagées (ne garder que le chemin roadmap).
2. **Migration des écrans current restants** de `Theme.`/`MediaTheme.` vers `EnglobedTheme.Design` (Shell, MainViewContent, Places, GuideUIKit, SettingsChrome, YouTubeDetailView/Card/Row, ContentState, etc.), puis **suppression des alias** `Theme.swift` et des anciens jetons (`MediaTheme.swift`, `Theme+Styles.swift`, `Theme+Performance.swift`).
3. **Styles remplacés** : supprimer le code mort prouvé (`SettingsCardShape`, `SettingsTabStyle`, `SettingsTabLabel`) et auditer les 22 `ButtonStyle` restants.
4. **Inter + `OFL.txt`** : uniquement **après accord** du décideur sur captures ; migrer `EnglobedTheme.fontName`/`EnglobedTypography` vers la police système et retirer `UIAppFonts` de `project.yml`.
5. **Nettoyage des catalogues** : retirer les 8 clés orphelines de `tv-strings.json`.
6. **Nouvelles captures** sur Apple TV (impossible dans ce sandbox) et mise à jour de `docs/screenshots/`.

## Recette Apple TV requise

1. Lancer **Actions → Build IPA → Run workflow** sur cette branche au SHA exact de la PR, exécuter les six suites de tests.
2. Installer sur tvOS 26 **et** tvOS 18 ; vérifier que l'app compile et se lance (non établi ici).
3. YouTube : accueil/recherche/fiches/collections, lecture et « À suivre » (le rail `YouTubePlayerUpNextRail` s'affiche désormais toujours).
4. Music : en-tête d'accueil (titre, `SectionPills`, boutons ronds Refresh/Queue), Now Playing roadmap (pochette, paroles, transport), vitesse et minuteur via le panneau d'options.
5. Réglages YouTube / YouTube Music : confirmer la **disparition** des quatre lignes legacy et le bon fonctionnement des réglages restants.
6. Recetter focus, Retour, Dynamic Type, VoiceOver, Réduire la transparence/animations et Mode Allégé.

## Risques restants

- **Compilation non prouvée** : les suppressions chirurgicales (plages de lignes) et les retraits de branches n'ont pas été validés par `swiftc`/`xcodebuild`. Les types opaques de `ViewBuilder`, les previews et les initialiseurs memberwise restent à vérifier par la CI.
- La plomberie speed/sleep timer devenue inactive dans `MusicNowPlayingView`/`MusicNowPlayingContentView` est conservée ; son nettoyage est différé.
- `MusicNowPlayingStateView` (corps de vue legacy) et `SettingsCardShape`/`SettingsTabStyle` (code mort) subsistent tant que les lots de migration ne sont pas faits.
- Les gates CI/device de R0 à R10 restent ouverts ; ce lot ne les clôt pas.
