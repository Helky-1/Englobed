# LOT 4.5 — Lecteur vidéo : arbitrages senior SwiftUI / UX Apple TV

> **Date :** 31 décembre 2026<br>
> **Base inspectée :** `main` @ `40f2afecaeecf605bf0784ca3f493a0afec7d4f7`<br>
> **Statut :** `STATICALLY_REVIEWED` + `NOT_RUN` (compilation, type-check, tests Swift, localisation, recette Apple TV et mesures Instruments).<br>
> **Code Swift modifié :** aucun. Seul le présent rapport est créé. Aucun commit, push, merge, checkout, reset, rebase ou cherry-pick.<br>
> **Verdict :** **PRÊT POUR DÉCISION** — les arbitrages et les corrections proposées sont documentés ; aucune implémentation n’est autorisée par ce rapport.

---

## 1. Résumé exécutif

Le précontrôle Git est fiable : branche `main`, HEAD local et distant identiques, aucune avance ni retard et working tree initialement propre. L’ancien audit (`f81a61e`) reste très largement exact sur les lignes C1–C5, car les commits postérieurs ne touchent pas le lecteur ; ils modifient la recherche et la documentation.

Les arbitrages recommandés sont les suivants :

| Arbitrage | Recommandation senior |
|---|---|
| **A1 — valeurs visuelles C1/C2** | **Tokenisation partielle, à valeurs strictement identiques**, limitée aux rôles récurrents (scrims et pistes). Ne pas transformer les paddings 300/240 en tokens : les remplacer dans un sous-lot séparé par la géométrie déjà mesurée. Ne pas changer 36, les opacités ou les dimensions cible sans captures Apple TV. |
| **A2 — contrats de progression C3** | **Statu quo architectural**. Les contrats VOD/chapitres, DVR et EPG sont justifiés. Ne pas rouvrir la fusion RP-21/A13, déjà non validée. Corriger séparément l’accessibilité de la timeline VOD et réutiliser les politiques pures existantes. |
| **A3 — masquage et focus C4** | **Corriger maintenant la sémantique et VoiceOver**, pas ajouter un réglage de délai. La surface doit annoncer « Show controls » et non « Play » ; le masquage automatique et les vols de focus non modaux doivent être neutralisés avec VoiceOver ; la timeline VOD doit exposer une action adjustable. Le délai de 5 s hors VoiceOver reste inchangé en attendant la recette. |
| **A4 — `UnattendedPlays` C5** | **Supprimer le statique global** et porter le compteur par la session `PlayerScreen`, avec un point unique d’enregistrement des entrées utilisateur. Le conserver dans `PlayerChrome` ou `PlayerModel` serait incorrect, car les identités changent à chaque épisode. |

Cinq constats complémentaires, absents de l’ancien audit, justifient des sous-lots séparés : annulation incomplète des tâches de scrub (`C6`), chargement Épisodes sans issue (`C7`), message audio faux quand zéro piste est connue (`C8`), chrome actif derrière la carte d’erreur (`C9`) et valeurs techniques absentes affichées avec des placeholders (`C10`).

**Limites :** aucune compilation, aucun test et aucune recette n’ont été exécutés. Le focus réel, VoiceOver, les contrastes, le clipping, Dynamic Type et les courses asynchrones restent à valider sur Apple TV. Les points non observables statiquement sont explicitement marqués `NOT_RUN`.

---

## 2. État Git initial

### 2.1 Précontrôles exécutés avant l’analyse

| Contrôle | Résultat initial |
|---|---|
| Branche courante | `main` |
| SHA HEAD | `40f2afecaeecf605bf0784ca3f493a0afec7d4f7` |
| Upstream | `origin/main` |
| Avance / retard local | `0` / `0` (`git rev-list --left-right --count HEAD...@{upstream}`) |
| Distant réellement interrogé | `git ls-remote origin refs/heads/main` retourne le même SHA `40f2afecaeecf605bf0784ca3f493a0afec7d4f7` |
| Working tree | Propre : `git status --short --branch` affiche uniquement `## main...origin/main` |
| Modifications locales | Aucune au démarrage |
| Remotes | `origin` = `https://github.com/Helky-1/Englobed` (fetch et push) |
| Derniers commits | `40f2afe` LOT 4.6, `1cd563d` audit LOT 4.6, `41829ab` audit LOT 4.5, `f81a61e` LOT 2.4, `fdd6958` roadmap LOT 2.3/2.4 |

Commandes principales :

```bash
git branch --show-current
git rev-parse HEAD
git status --short --branch
git rev-list --left-right --count HEAD...@{upstream}
git ls-remote origin refs/heads/main
git log -5 --oneline --decorate
git diff --name-status f81a61e759c033d31c8a6e3eae9015fc4c889536..HEAD
```

Le diff depuis la base de l’ancien audit ne contient aucun changement des fichiers `Player*`, `LivePlaybackBar.swift`, `YouTubeDVR*`, `Preferences*` ou `SettingsView+Playback.swift`. La seule suppression dans `DesignSystem` est `MediaTextFieldStyle.swift`, liée à la recherche et sans rapport avec le lecteur.

**Aucune opération interdite n’a été effectuée.** L’état initial permet donc une analyse fiable ; aucun arrêt n’était nécessaire.

### 2.2 Documents et outils

- Lus intégralement : `CLAUDE.md`, `docs/EnglobeD_ROADMAP_TECHNIQUE_UX_UI.md`, `docs/audits/lot-4-5-lecteur.md`, `docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md`, `docs/validation.md`, ainsi que `README.md` et `docs/design-regles.md`.
- **`AGENTS.md` est absent** à la racine et aucun autre `AGENTS.md` n’existe sous `/workspace`. Sa lecture demandée a été tentée ; ce n’est pas un blocage, `CLAUDE.md` étant présent et applicable.
- `swift`, `xcodebuild` et `xcodegen` sont absents du sandbox. En conséquence : compilation, type-check, tests Swift et génération Xcode sont `NOT_RUN`.

---

## 3. Périmètre réellement audité

### 3.1 Code lu

Les **44 fichiers `TV/Sources/Player*.swift`**, soit **7 938 lignes**, ont été lus intégralement. Le périmètre historique de l’audit initial a aussi été recalculé : **37 fichiers / 7 248 lignes** pour `PlayerScreen*`, `PlayerView*`, `PlayerProgressViews`, `PlayerControlButtons`, `LivePlaybackBar`, `YouTubeDVRTrack` et `PlayerExtras`. Le maximum reste `PlayerScreen+Panels.swift` à 490 lignes.

Petite divergence documentaire sans impact technique : le découpage actuel du périmètre historique est **15 fichiers `PlayerScreen*` et 17 `PlayerView*`**, et non 17/15 comme indiqué dans l’ancien audit ; le total de 37 fichiers et 7 248 lignes est, lui, exact.

Ont également été inspectés :

- `LivePlaybackBar.swift`, `YouTubeDVRTrack.swift`, `YouTubeDVRTimeLabel.swift`, `YouTubeReturnToLiveButton.swift` ;
- `PlayerChannelBrowser.swift`, `PlayerChannelBrowser+Row.swift`, `PressHold.swift`, `SwipeScrub.swift` ;
- `YouTubePlayerUpNextRail.swift`, `YouTubePlayerQueueMenu.swift`, `ZapBanner.swift`, `ZapBanner+Layout.swift` ;
- `Preferences.swift`, `Preferences+Anime.swift`, `SettingsView+Playback.swift` ;
- les composants et tokens `CircleGlassButton`, `OptionsPanel`, `ListRow`, `RefonteCommandButtonStyle`, `RefonteCommandButtonBody`, `RefonteProgressBar`, `MediaErrorView`, `EnglobedMessageStateView`, `EnglobedMetrics`, `EnglobedDesign+Layout`, `EnglobedDesign+Materials`, `Theme+Styles` ;
- les politiques et tests pures `PlayButtonInfo`, `ProgrammeProgress`, `ChapterAtPosition`, `SkipAccumulator`, `YouTubeDVRPolicy`, `PlaybackStartup`, ainsi que l’étude de tests `docs/audits/lot-2-5-etude-tests-lecteur.md` ;
- `project.yml` : seules les targets applicative `EnglobeD` et extension `EnglobeDTopShelf` sont déclarées (`project.yml:33-43`, `project.yml:114-120`), sans target de tests applicatif.

### 3.2 Sujets couvus

- Overlay et ordre des couches, contrôles fréquents et panneaux secondaires.
- Timeline VOD/chapitres/buffer/scrub, DVR YouTube, EPG live et interactions de seek.
- Transport, qualité, vitesse, audio, sous-titres, synchronisation et informations techniques.
- Focus initial, focus de retour, Siri Remote, Menu, browser de chaînes, Up next et accessibilité statique.
- Temporisation du chrome, HUD canal, badges, notices et compte à rebours.
- États de démarrage, attente différée, freeze-frame, erreur, chargement, vide et données absentes.
- Responsabilités `PlayerScreen` / `PlayerChrome` / `PlayerModel`, isolation `@MainActor`, tâches, annulations, état global et testabilité.
- Cohérence avec les tokens, les composants et les règles tvOS du projet (`docs/design-regles.md:5-28`).

### 3.3 Objectifs de la fiche initiale

- **Commandes fréquentes / réglages avancés : confirmé.** Le transport direct est dans `transportControls` (`PlayerScreen+Controls.swift:233-301`) et les réglages sont derrière `panelPills` (`PlayerScreen+Controls.swift:304-330`).
- **Vue technique facultative : confirmée.** `StatsOverlay` existe (`PlayerExtras.swift:11-56`) et `YouTubePlayerInfoPanel` existe (`PlayerScreen+YouTubeInfo.swift:3-100`). Il ne faut pas en créer une troisième.
- **« N’afficher que les informations réellement disponibles » : non confirmé strictement.** Les placeholders de `StatsOverlay` (`PlayerExtras.swift:39-53`) et le message « one audio track » affiché quand la liste est vide (`PlayerScreen+Panels.swift:94-96`) sont des contre-exemples. Voir C8 et C10.
- **Retour de focus des panneaux : présent statiquement.** `closePanel()` restaure `panelReturnFocus` (`PlayerScreen+Gestures.swift:62-68`) et `OptionsPanel` ferme par `.onExitCommand` (`TV/Sources/DesignSystem/OptionsPanel.swift:38-41`). Le comportement réel reste `NOT_RUN`.

### 3.4 Exclusions et limites

Pas d’audit interne d’AetherEngine, pas de modification Twitch, pas de changement de manifeste, pas de mesure de performance et pas de recette device. Les signatures `engine.*` ne sont pas revalidées : RS-03/VD-04 restent ouverts (`docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md:68-69`).

---

## 4. Vérification des constats C1 à C5

### C1 — Valeurs visuelles codées en dur

**Verdict : confirmé, mais tous les littéraux n’ont pas la même criticité.**

**Lignes actuelles exactes :**

- dégradés `0.55` et `0.82`, hauteur 520 : `PlayerScreen+Controls.swift:28`, `PlayerScreen+Controls.swift:77-82` ; le même couple de scrims existe aussi dans `ZapBanner+Layout.swift:12-17` ;
- paddings liés au chrome `300` / `240` : `PlayerScreen+Chrome.swift:311`, `PlayerScreen+SkipBadge.swift:33` ;
- padding horizontal `36` : `PlayerControlButtons.swift:23`, hors de l’échelle documentée (`docs/design-regles.md:10` et `TV/Sources/DesignSystem/Tokens/EnglobedDesign+Layout.swift:4-11`) ;
- tête 14, pistes 12/16 et espacement de chapitre 6 : `PlayerProgressViews.swift:37`, `PlayerProgressViews.swift:47-54` ;
- aperçu 320×260 : `PlayerProgressViews.swift:136-137`, avec frame et offset fixes `:191-192` ;
- overlay canal, opacité `0.16`, largeur 320 et cadre 520 : `PlayerScreen+Overlays.swift:135-157` ;
- logo 64×36 : `LivePlaybackBar.swift:90`. Les tokens de logo existants ont d’autres formats (`GuideUIKitTheme.swift:8-11`), donc aucun ne doit être substitué artificiellement.

**Impact UX :** les scrims et les trois niveaux de piste influencent la lisibilité sur image claire ; les paddings 300/240 peuvent créer chevauchement ou vide selon la hauteur réelle du chrome ; la tête de 14 pt et l’aperçu fixe doivent être évalués à trois mètres et en Dynamic Type. Le contraste et le clipping réels sont `NOT_RUN`.

**Impact maintenance :** les rôles sont dispersés et deux scrims identiques sont déjà dupliqués dans le bandeau de zap. En revanche, une dimension locale unique n’est pas automatiquement un défaut ; la tokeniser ne corrige ni son adaptation ni sa sémantique.

**Risques de régression :** une tokenisation à valeur identique est à faible risque ; changer 0.30/0.35, 36, 300/240 ou les frames peut modifier focus, layout, sous-titres lift et lisibilité. La géométrie initiale peut aussi produire un saut si elle est mal introduite.

**Correction proportionnée :** voir A1 — tokens pour rôles récurrents à l’identique, layout mesuré dans un sous-lot distinct, aucun changement esthétique non arbitré.

### C2 — Opacités de piste 0.30/0.35

**Verdict : confirmé, avec une nuance importante : la valeur 0.35 existe déjà sous forme de token.**

- piste de base `0.30` et buffer `0.35` dans `ProgressTrack`, y compris les chapitres : `PlayerProgressViews.swift:69-75`, `PlayerProgressViews.swift:82-88` ;
- DVR `0.30` : `YouTubeDVRTrack.swift:30` ;
- EPG live `0.30` : `LivePlaybackBar.swift:109-114` et `PlayerScreen+Overlays.swift:149-154` ;
- token existant `EnglobedDesign.progressTrack = Color.white.opacity(0.35)` : `TV/Sources/DesignSystem/Tokens/EnglobedDesign+Materials.swift:9`, consommé notamment par `RefonteProgressBar` (`TV/Sources/DesignSystem/RefonteProgressBar.swift:3-7`).

**Impact UX :** la distinction base/buffer/position est utile au seek, mais son contraste réel sur vidéo et en Increase Contrast/Reduce Transparency n’est pas mesuré. Le `ZapTrack` possède déjà un repli Reduce Transparency (`ZapBanner+Layout.swift:225-233`), que les pistes du lecteur citées n’ont pas.

**Impact maintenance :** dupliquer les littéraux empêche une politique commune. Remplacer aveuglément la base 0.30 par le token 0.35 changerait cependant le rendu et confondrait les rôles « track » et « buffer ».

**Risques :** changement visuel non arbitré, contraste insuffisant ou au contraire piste trop présente, doubles annonces si l’accessibilité est modifiée en même temps.

**Correction proportionnée :** créer des rôles sémantiques distincts à valeur identique dans A1, puis arbitrer séparément A5/RP-21 et les replis d’accessibilité. Ne pas profiter de la tokenisation pour changer les opacités.

### C3 — Contrats de progression spécialisés

**Verdict : inventaire confirmé ; défaut architectural non confirmé.**

| Contrat | Fonctionnement actuel | Preuve |
|---|---|---|
| `ProgressTrack` | Secondes/durée, chapitres, buffer, cible de scrub, tête de lecture, valeur VoiceOver en % | `PlayerProgressViews.swift:30-128` |
| `YouTubeDVRTrack` | `ClosedRange<Double>`, position bornée, retard sur le direct, action adjustable | `YouTubeDVRTrack.swift:24-54` |
| `RefonteProgressBar` | Fraction 0…1 bornée, couleur injectable, `GeometryReader`, masquée à VoiceOver | `TV/Sources/DesignSystem/RefonteProgressBar.swift:3-25` |
| EPG live | `RefonteProgressBar` non interactive dans `LivePlaybackBar` et `ChannelLiveOverlay` | `LivePlaybackBar.swift:103-127`, `PlayerScreen+Overlays.swift:149-157` |
| `PlaybackProgressBar` | Contrat distinct 0…100 et `scaleEffect`, hors lecteur, un consommateur `SeasonPosterPicker` | `Theme+Styles.swift:42-74`, `SeasonPosterPicker.swift:45` |

Le compte lexical actuel hors déclaration/preview de `RefonteProgressBar` est de **12 fichiers consommateurs / 13 appels**, cohérent avec RP-21 (`docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md:49`).

**Impact UX :** les spécialisations rendent des services différents ; les fusionner dégraderait chapitres, buffer ou DVR. Le vrai écart est que la timeline VOD n’a pas d’`accessibilityAdjustableAction`, contrairement au DVR (`PlayerProgressViews.swift:60-63` vs `YouTubeDVRTrack.swift:45-54`).

**Impact maintenance :** une vue universelle à options ajouterait de la complexité. Les calculs métier sont déjà isolés et testables : `ProgrammeProgress.swift:5-18`, `YouTubeDVRPolicy.swift:3-32`, `ChapterAtPosition.swift:19-32`.

**Risques :** changement d’échelle, coût `GeometryReader` dans les cellules, régression des chapitres/DVR et double annonce VoiceOver.

**Correction proportionnée :** statu quo documenté en A2, correction VoiceOver ciblée en A3, aucune fusion RP-21.

### C4 — Masquage fixe à 5 s et comportement VoiceOver

**Verdict : confirmé et renforcé par le code actuel.**

- `wake()` programme `Task.sleep(for: .seconds(5))`, puis `hide()` si lecture non pause, sans panneau/erreur/scrub/browser : `PlayerScreen+Gestures.swift:29-37` ;
- `hide()` force `focus = .surface` : `PlayerScreen+Gestures.swift:21-26` ; tout changement de focus réarme le délai : `PlayerScreen+Chrome.swift:367` ;
- aucun réglage de délai dans la section Player controls : `SettingsView+Playback.swift:40-56` ;
- la surface porte le trait bouton et le label « Play » : `PlayerScreen+Chrome.swift:172-179`, alors que `handleSurfaceTap()` ne fait que `reveal(.play)` et ne toggle pas la lecture : `PlayerScreen+Gestures.swift:160-165` ;
- la timeline VOD expose label/valeur mais aucune action adjustable : `PlayerProgressViews.swift:60-63`, alors que le DVR en expose une : `YouTubeDVRTrack.swift:45-54` ;
- Select sur la timeline VOD toggle aussi la pause : `PlayerScreen+Controls.swift:219`, en double avec le bouton transport dédié `:235-242` ;
- des offres non modales peuvent déplacer automatiquement le focus (`skip`, SponsorBlock, Up next) : `PlayerScreen+Chrome.swift:392-445`.

**Impact UX :** le label/action « Play » est un défaut sémantique confirmé statiquement. Le masquage survient toutes les 5 s sans nouvelle interaction pendant la lecture ; il peut interrompre la décision ou la lecture VoiceOver. L’arbre VoiceOver et le focus engine réels restent `NOT_RUN`, mais l’absence d’action adjustable VOD est certaine.

**Impact maintenance :** la politique temporelle est intégrée à la vue et difficile à tester sans target applicatif. Les tâches du chrome sont en outre incomplètement annulées, voir C6.

**Risques :** vol de focus, action VoiceOver trompeuse, pause accidentelle pendant un seek, régression du parcours Menu et des offres Up next.

**Correction proportionnée :** A3 — libellé fidèle, masquage et vols de focus non modaux neutralisés avec VoiceOver, action adjustable VOD, politique pure pour les gardes ; pas de nouveau réglage utilisateur pour l’instant.

### C5 — `UnattendedPlays.count` statique global

**Verdict : confirmé ; la conclusion de l’ancien audit « pas de défaut démontré » est invalidée.**

- variable mutable statique globale `@MainActor` : `PlayerScreen+Overlays.swift:8-10` ;
- lecture et incrément dans le seuil automatique : `PlayerScreen+Skip.swift:201-219` ;
- remise à zéro seulement dans `input()` : `PlayerScreen+Skip.swift:13-14` ;
- ni `PlayerScreen.start` ni son `onDisappear` ne réinitialisent le compteur : `PlayerScreen.swift:155-204` ;
- toutes les pressions ne passent pas par `input()` : le bouton Play/Pause appelle directement `model.togglePause()` (`PlayerScreen+Controls.swift:235-242`), Stats toggle directement (`:295-300`) et `open()` ne l’appelle pas (`PlayerScreen+Gestures.swift:54-60`).

**Impact UX :** une session ultérieure peut hériter du compte de la précédente et afficher « Are you still watching? » trop tôt ; même dans une session, certaines pressions ne réarment pas le compteur. Le défaut est limité au chemin non YouTube `playOn(auto:)` avec `stillWatching > 0` (`PlayerScreen+Skip.swift:207-216`). La limite vaut 3 par défaut (`Preferences.swift:229-230`) mais l’autoplay non YouTube est désactivé par défaut (`Preferences.swift:264-265`), donc la fréquence est conditionnelle.

**Impact maintenance :** `@MainActor` sérialise les accès mais ne donne pas de propriétaire de session et empêche des tests isolés. Le statique partage également l’état entre instances.

**Risques :** prompt prématuré, compteur non réarmé, régression du binge watching si le compteur est déplacé au mauvais niveau.

**Correction proportionnée :** A4 — état possédé par `PlayerScreen`, enregistrement centralisé des entrées, conservation à travers les changements d’identité VOD et réinitialisation à la nouvelle session.

### 4.6 Constats complémentaires C6 à C10

Ces points ne modifient pas les arbitrages A1–A4 ; ils nécessitent des décisions et sous-lots distincts.

| ID | Constat et preuves | Verdict / impact | Correction proposée |
|---|---|---|---|
| **C6 — P2** | `stop()` annule load/recovery/watchdogs mais pas `scrubTask` ni `liftTask` (`PlayerView+Lifecycle.swift:193-231`, déclarations `PlayerView.swift:398-417`). `endScrub()` et `endSwipe()` peuvent appeler `seek(to:)`, qui lance `engine.seek` sans garde `stopped`/génération (`PlayerView+Scrub.swift:75-114`). Le `onDisappear` du chrome ne déconnecte que Twitch (`PlayerScreen+Chrome.swift:364-366`) alors que sept tâches y sont stockées (`:38-82`). | **Omission confirmée statiquement ; seek tardif plausible, non reproduit.** Risque sur le moteur partagé et rétention temporaire. | Annuler les tâches chrome à la disparition ; annuler scrub/lift dans `stop()` **sans provoquer de seek** ; ajouter une garde `stopped`/génération avant `engine.seek`. Préserver le flush `progressSyncTask` volontairement non annulé (`PlayerView+Lifecycle.swift:215-217`). |
| **C7 — P2** | Si `episodes.isEmpty`, le panneau affiche un `ProgressView` focusable (`PlayerScreen+Panels.swift:131-137`). `loadEpisodes()` retourne silencieusement sur garde ou `try?` (`:356-369`), et `initialFocusID` continue de viser `episodes:loading` (`:241-246`). | **Confirmé.** Échec réseau, métadonnée absente ou liste réellement vide peuvent laisser un spinner sans fin, sans Retry ni explication. | Introduire des phases loading/loaded/empty/error, un reload par `.task(id:)`, `MediaErrorView` pour l’erreur inline (`TV/Sources/DesignSystem/MediaErrorView.swift:3-43`) et un état vide explicite ; adapter le focus initial. |
| **C8 — P2** | `model.audioTracks.isEmpty` affiche « This version has one audio track » (`PlayerScreen+Panels.swift:94-96`). | **Confirmé.** Zéro piste connue n’équivaut pas à une piste unique ; l’information est fausse quand les métadonnées sont absentes ou pas encore disponibles. | Distinguer zéro / une / plusieurs pistes. Pour zéro, afficher une indisponibilité honnête et localisée ; ne pas inventer une piste. Adapter `initialFocusID` (`:221-235`). |
| **C9 — P2** | La carte d’échec est ajoutée (`PlayerScreen+Chrome.swift:237`) tandis que les contrôles normaux restent rendus si `shown && !hasOpenPanel`, sans condition `failure == nil` (`:240-258`) ; la surface reste focusable selon les mêmes critères incomplets (`:172-179`). Les boutons Retry/Back n’ont pas de focus initial explicite (`PlayerControlButtons.swift:96-100`). | **Rendu simultané confirmé ; évasion de focus plausible, `NOT_RUN` sur device.** L’utilisateur peut voir et potentiellement activer le transport derrière l’erreur. | Faire de l’erreur un état exclusif : masquer/désactiver chrome et surface, donner le focus initial à Retry avec les API natives, préserver Menu et Up/Down live. Recetter le retour de focus après Retry. |
| **C10 — P3** | `StatsOverlay` affiche « – » pour taille/codec/décodeur/audio absents et ajoute systématiquement plusieurs lignes (`PlayerExtras.swift:39-53`). | **Confirmé.** Cela ne fabrique pas de valeur, mais ne satisfait pas littéralement « n’afficher que les informations réellement disponibles ». | Arbitrage produit : filtrer les lignes indisponibles (recommandé pour respecter la fiche) ou assumer explicitement des placeholders de diagnostic. Ne pas mélanger ce choix à A1. |

---

## 5. Analyse détaillée des arbitrages A1 à A4

### A1 — Tokeniser le chrome et les pistes (C1/C2)

#### A. État actuel

Les valeurs et symboles sont ceux de C1/C2 : `topBar`/`bottomBar` (`PlayerScreen+Controls.swift:7-83`), `chromeTrailingLayer` (`PlayerScreen+Chrome.swift:276-313`), `skipBadgeOverlay` (`PlayerScreen+SkipBadge.swift:27-36`), `PlayerCapsuleButton` (`PlayerControlButtons.swift:3-40`), `ProgressTrack`/`ScrubPreviewOverlay` (`PlayerProgressViews.swift:30-198`), `YouTubeDVRTrack` (`YouTubeDVRTrack.swift:24-54`), `LivePlaybackBar` (`LivePlaybackBar.swift:63-127`) et `ChannelLiveOverlay` (`PlayerScreen+Overlays.swift:104-161`).

La géométrie utile existe déjà : `controlsTop` et `viewportHeight` (`PlayerScreen+Chrome.swift:53-67`), alimentés par `onGeometryChange` dans `bottomBar` (`PlayerScreen+Controls.swift:67-72`) et dans le chrome (`:321-326`).

#### B. Problème

- **Technique :** duplication confirmée pour les scrims et les pistes ; couplage confirmé des offsets 300/240 à une hauteur supposée fixe.
- **UX/UI :** lisibilité et chevauchement possibles, mais non mesurés. Gravité **P3** pour la dette visuelle ; le volet accessibilité des contrastes reste à évaluer en Phase 6.
- **Fréquence :** permanente à chaque affichage du chrome ; les chevauchements dépendent du contenu, de la langue et de Dynamic Type.

#### C. Proposition senior

1. **Sous-lot tokenisation seule :** ajouter dans `EnglobedDesign+Materials` des rôles récurrents à valeurs strictement identiques, par exemple `playerScrimTop` 0.55, `playerScrimBottom` 0.82, `playerProgressTrack` 0.30 et `playerProgressBuffer` 0.35. Les utiliser dans `PlayerScreen+Controls`, `ZapBanner+Layout`, `PlayerProgressViews`, `YouTubeDVRTrack`, `LivePlaybackBar` et `ChannelLiveOverlay`. Ne pas modifier le token existant `progressTrack` 0.35 (`EnglobedDesign+Materials.swift:9`).
2. **Dimensions réellement partagées :** ne centraliser dans `EnglobedDesign+Layout` que les métriques communes VOD/DVR (tête 14, piste 12, zone 16). Laisser l’aperçu 320×260 et le logo 64×36 comme métriques locales nommées tant qu’ils n’ont pas de second consommateur justifié.
3. **Sous-lot layout séparé :** calculer les offsets 300/240 à partir de `controlsTop` et `viewportHeight`, avec une marge existante, au lieu de créer des tokens `300`/`240`. Conserver le comportement masqué actuel et éviter tout saut initial.
4. **Padding 36 :** ne pas le changer dans le sous-lot token. Arbitrer 32 ou 40 après captures ; un token nommé conservé à 36 ne ferait que masquer l’écart à l’échelle.
5. Réutiliser les tokens déjà corrects (`primaryText`, `opaqueSurface`, `space*`, `thumbnailRadius`) plutôt que de créer des alias.

#### D. Alternatives

- **Tout tokeniser à l’identique :** écartée, car elle globalise des métriques locales et fige le couplage 300/240 au lieu de le résoudre.
- **Uniformiser immédiatement les opacités, paddings et tailles :** écartée, aucune preuve de rendu ne justifie une cible esthétique.
- **Créer un `PlayerChromeStyle` local :** acceptable si A5 reporte les tokens globaux, sur le modèle de `ZapBannerMetrics` (`ZapBanner.swift:254-268`) ; la présente recommandation privilégie néanmoins `EnglobedDesign` pour les rôles réellement récurrents, conformément à `docs/design-regles.md:6`.

#### E. Critères d’acceptation

- Table avant/après démontrant que chaque couleur et dimension migrée est strictement identique.
- Zéro changement de `EnglobedDesign.progressTrack` et des contrats de progression.
- Aucun littéral de scrim/piste dupliqué dans les sites d’appel migrés.
- Captures avant/après à 1920×1080, VOD avec/sans chapitres, DVR, IPTV avec/sans EPG, Up next et Skip badge.
- Aucun chevauchement ni saut initial avec les offsets mesurés ; focus et sous-titres lift inchangés fonctionnellement.
- Compilation des deux variants et recette Reduce Transparency / Increase Contrast / Reduce Motion : `NOT_RUN` à ce stade.

#### F. Risques et validations matérielles

Risque de recopie, de confusion track/buffer, de saut de layout et de régression du focus. Validation sur Apple TV physique à trois mètres, avec image claire/sombre, titres longs, Dynamic Type extrême et tous les états du chrome. Toute modification de `RefonteProgressBar` partagé exige en plus la recette de ses 12 fichiers consommateurs.

### A2 — Contrats de progression (C3)

#### A. État actuel

Les quatre contrats sont détaillés en C3 : `ProgressTrack`, `YouTubeDVRTrack`, `RefonteProgressBar` et `PlaybackProgressBar`. Le lecteur utilise aussi `LivePlaybackBar` et `ChannelLiveOverlay` pour l’EPG. Les politiques pures existantes sont `ProgrammeProgress`, `YouTubeDVRPolicy`, `ChapterAtPosition` et `PlayButtonInfoBuilder.accessibilityPercentText` (`PlayButtonInfo.swift:123-127`), déjà testée (`PlayButtonInfoTests.swift:207-218`).

#### B. Problème

- **Technique :** pas de défaut démontré par la multiplication des vues ; les entrées et comportements diffèrent réellement.
- **UX/UI :** défaut confirmé d’accessibilité VOD, pas de défaut de seek Siri Remote démontré statiquement. Gravité **P3** pour l’architecture, **P2** pour le volet VoiceOver.
- **Fréquence :** toute lecture VOD pour le rendu ; seulement les utilisateurs VoiceOver pour l’action adjustable manquante.

#### C. Proposition senior

1. **Conserver les vues spécialisées** et documenter la matrice de C3. Ne pas fusionner RP-21/A13, dont la non-validation est consignée (`docs/audits/design-system-components-lot-3-5.md:75-80`).
2. **Corriger VOD dans A3 :** injecter la même closure de skip que celle utilisée par `onMoveCommand`, avec `input()` / `performSkip()` / `wake()`, et exposer `.accessibilityAdjustableAction` comme le DVR.
3. **Réutiliser le formateur existant** `PlayButtonInfoBuilder.accessibilityPercentText` au lieu de dupliquer le calcul local de `PlayerProgressViews.swift:96-104` ; conserver le repli « 0 % » quand la durée est indisponible.
4. Ne créer aucun nouveau protocole de progression et aucune vue universelle à flags.

#### D. Alternatives

- **Contrat unique pour tout :** écartée, car EPG non interactive, VOD avec chapitres/buffer et DVR borné n’ont pas les mêmes besoins.
- **Fusion RP-21 maintenant :** écartée, décision A13 déjà non validée et mesures Instruments absentes.
- **Nouvelle abstraction de formatage :** écartée, le formateur pourcentage et les politiques de clamp existent déjà.

#### E. Critères d’acceptation

- Échelles 0…1 / secondes / 0…100 et techniques de remplissage inchangées hors correctif VoiceOver ciblé.
- Barres EPG non interactives toujours masquées à VoiceOver et portées par un parent accessible.
- Timelines VOD/DVR avec label, valeur et action adjustable cohérents ; pourcentages bornés et valeurs non finies gérées.
- Aucun changement de rendu des chapitres, du buffer, du DVR ou des 12 fichiers consommateurs de `RefonteProgressBar`.
- Tests des politiques pures existants exécutés en Phase 6 ; recette VoiceOver et Instruments `NOT_RUN` ici.

#### F. Risques et validations matérielles

Régression des chapitres et bornes DVR, double annonce par parent/enfant, coût de `GeometryReader` dans les listes. Recette de tous les consommateurs partagés et mesures Instruments avant toute optimisation (`VD-10`, `docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md:74`).

### A3 — Masquage automatique, focus et VoiceOver (C4)

#### A. État actuel

`wake`/`hide` et la surface sont dans `PlayerScreen+Gestures.swift:13-38` et `PlayerScreen+Chrome.swift:171-180`. Le focus initial et les changements automatiques sont dans `PlayerScreen+Chrome.swift:338-367` et `:392-445`. La timeline VOD est assemblée dans `PlayerScreen+Controls.swift:200-222`. Les réglages exposent seek step, previews et show-on-pause, mais aucun délai (`SettingsView+Playback.swift:40-56`).

#### B. Problème

- **Technique confirmé :** label « Play » incompatible avec l’action `reveal`, absence d’action adjustable VOD, focus déplacé par des timers/offers.
- **UX confirmé :** action trompeuse pour VoiceOver et double action Select sur la timeline. **UX probable mais non mesuré :** masquage trop agressif et vols de focus.
- **Gravité/fréquence :** **P2** ; le timer concerne chaque lecture avec chrome affiché, le déficit adjustable concerne les utilisateurs VoiceOver VOD.

#### C. Proposition senior

1. **Surface fidèle :** lorsque les contrôles sont visibles ou qu’un panneau est ouvert, masquer la surface claire à l’arbre d’accessibilité. Quand elle est active, conserver son action `reveal(.play)` mais annoncer **« Show controls »** via `L()` et le trait bouton. Ne plus annoncer « Play ».
2. **VoiceOver :** lire l’environnement natif `@Environment(\.accessibilityVoiceOverEnabled)` — disponibilité à confirmer au type-check tvOS 26.6 — et :
   - ne pas masquer automatiquement les contrôles ;
   - ne pas déplacer le focus vers des offres non modales skip/SponsorBlock/Up next ;
   - conserver Menu comme action explicite de masquage/fermeture et conserver les focus requis par une erreur ou « Are you still watching? », à recetter.
   N’ajouter aucune réassertion différée de focus.
3. **Hors VoiceOver :** conserver 5 s et le comportement actuel dans un premier correctif, le temps d’obtenir une recette comparative. Ne pas ajouter de réglage dans Settings maintenant.
4. **Timeline VOD :** ajouter `.accessibilityAdjustableAction` avec le `prefs.seekStep` courant, en réutilisant le même chemin `input()` / `performSkip()` / `wake()` que les commandes directionnelles (`PlayerScreen+Controls.swift:209-218`). Le seek reste borné par `PlayerModel.seek` (`PlayerView+Scrub.swift:109-114`).
5. **Select sur la timeline :** supprimer le `.onTapGesture` qui toggle la pause (`PlayerScreen+Controls.swift:219`), car le transport dédié existe déjà (`:235-242`) et une timeline doit ajuster la position, pas constituer un second bouton Play/Pause caché. Ce changement de comportement requiert une validation humaine explicite.
6. **Testabilité :** extraire seulement les gardes de `wake()` dans une petite politique pure `EnglobeDCore` (pause, panneau, erreur, scrub, browser, VoiceOver), sans créer de store ni de scheduler complexe. La `Task` reste dans la vue et le délai 5 s devient une constante nommée/injectable pour les tests.

#### D. Alternatives

- **Réglage 5/8/10 s ou « jamais » :** écarté pour l’instant ; il ajoute une préférence sans preuve que le problème hors VoiceOver vient de la valeur plutôt que du focus.
- **Augmenter arbitrairement à 8 ou 10 s :** écartée sans recette ; cela ne corrige ni le label ni VoiceOver.
- **`Slider` natif :** écarté pour remplacer toute la timeline, car chapitres, buffer, preview et scrub personnalisé seraient perdus ou nécessiteraient autant de surcouche.
- **Conserver Select-to-pause avec un hint :** possible mais inférieur ; l’action reste surprenante et entre en conflit avec le rôle adjustable.

#### E. Critères d’acceptation

- VoiceOver n’annonce jamais « Play » pour une action qui ouvre seulement les contrôles ; « Show controls » active bien leur affichage.
- Avec VoiceOver, les contrôles restent visibles jusqu’à une action explicite et le focus ne saute pas vers Up next/skip pendant la lecture.
- Sans VoiceOver, le délai de 5 s et les gardes pause/panneau/erreur/scrub/browser sont inchangés tant qu’un autre arbitrage n’est pas rendu.
- VOD : increment/decrement VoiceOver applique exactement `seekStep`, respecte 0/durée et met à jour le pourcentage ; DVR conserve son comportement borné.
- Select sur la timeline ne toggle plus la pause après validation de ce changement ; le bouton transport reste l’unique commande Play/Pause visuelle.
- Menu ferme panneau → masque chrome → ferme lecteur selon le parcours actuel (`PlayerScreen+Gestures.swift:173-195`), sans piège de focus.
- Tests de la politique pure et recette Siri Remote + VoiceOver sur Apple TV ; tous deux `NOT_RUN` ici.

#### F. Risques et validations matérielles

Focus engine et VoiceOver divergeant du simulateur, nouvelles clés de localisation, annulation des tâches liée à C6, régression des offres automatiques et changement Select. Recette obligatoire sur Apple TV physique avec VoiceOver on/off, Reduce Motion, Up next, skip, panneaux, browser IPTV et reprise après erreur.

### A4 — Propriétaire du compteur « Are you still watching? » (C5)

#### A. État actuel

`UnattendedPlays.count` est global (`PlayerScreen+Overlays.swift:8-10`), lu/modifié dans `PlayerScreen+Skip.swift:13-14` et `:201-219`. `PlayerScreen` recrée le chrome VOD avec `.id(model.request.id.uuidString)` (`PlayerScreen.swift:52-69`) et crée un nouveau `PlayerModel` à chaque titre (`PlayerScreen+Lifecycle.swift:115-141`, avec nouvel appel à `start` après auto-next `:283-285`).

#### B. Problème

- **Technique confirmé :** état global persistant et entrées utilisateur non centralisées.
- **UX :** héritage inter-session et non-réinitialisation sur certaines pressions ; comportement device non reproduit.
- **Gravité/fréquence :** **P2 pour les utilisateurs affectés**, mais exposition limitée par l’autoplay non YouTube désactivé par défaut (`Preferences.swift:264-265`) et par le chemin non YouTube (`PlayerScreen+Skip.swift:207-216`).

#### C. Proposition senior

1. Déplacer le compteur dans **`PlayerScreen`** sous forme d’état de session, passé à `PlayerChrome` par binding ou par des closures dédiées à sa lecture, son incrément et sa réinitialisation. Supprimer `enum UnattendedPlays`.
2. Conserver ce compteur à travers les changements de `PlayerChrome.id` et de `PlayerModel` provoqués par l’auto-next ; c’est précisément le niveau qui survive à ces deux reconstructions.
3. Centraliser `registerInput()` et l’appeler depuis tous les chemins utilisateur : surface, transport, ouverture/fermeture de panneaux, skip, sélection Up next et commandes remote. Ne pas continuer à disperser des appels `input()` incomplets.
4. Réinitialiser à une nouvelle session `PlayerScreen` et à la fermeture. Pour la restauration PiP, **recommandation : repartir à zéro et documenter ce choix**, car il s’agit d’une nouvelle instance de session ; toute conservation nécessiterait un état supplémentaire explicite.
5. Conserver la règle de seuil actuelle (`count + 1 >= limit`) afin de ne pas changer le nombre d’épisodes avant prompt sans arbitrage produit.

#### D. Alternatives

- **Réinitialiser le statique dans `onAppear`/`onDisappear` :** plus simple, mais conserve le partage global entre instances et la testabilité limitée ; écartée.
- **`@State` dans `PlayerChrome` :** écartée, le `.id` VOD de `PlayerScreen.swift:69` réinitialiserait le compteur à chaque épisode.
- **Dans `PlayerModel` :** écartée, un nouveau modèle est créé à chaque titre.
- **Nouveau singleton/store :** écarté, abstraction inutile pour un entier de session.

#### E. Critères d’acceptation

- Deux sessions `PlayerScreen` indépendantes ne partagent aucun compteur ; zéro variable statique mutable restante.
- Dans une même session, les auto-next successifs incrémentent bien le compteur malgré les changements `.id` et de modèle.
- Chaque pression Siri Remote pertinente réarme le compteur, y compris Play/Pause, Stats et ouverture de panneau.
- Le seuil et le libellé « Are you still watching? » restent identiques ; Stop / Keep watching conservent leurs actions (`PlayerScreen+Skip.swift:336-362`).
- Fermer puis rouvrir repart à zéro ; la restauration PiP suit la règle documentée et recettée.
- Tests de seuil/reset/isolation et recette binge watching : `NOT_RUN` ici.

#### F. Risques et validations matérielles

Risque principal : réinitialiser accidentellement le compteur à chaque épisode ou manquer un chemin d’entrée. Recette avec autoplay activé, limite 2/3, input manuel entre épisodes, fermeture/réouverture, Up next manuel et PiP.

---

## 6. Recommandation retenue pour chaque arbitrage

| ID | Décision recommandée | Mise en œuvre |
|---|---|---|
| **A1** | **Oui, partiel.** Tokeniser les rôles récurrents à l’identique ; layout mesuré séparément ; aucune cible visuelle nouvelle sans recette. | Deux sous-lots : tokens puis layout. Dépend de la décision A5 pour toute évolution d’opacité. |
| **A2** | **Statu quo documenté.** Pas de fusion des contrats. | Pas de refactoring de progression ; correctif VoiceOver VOD porté par A3 et réutilisation des helpers purs. |
| **A3** | **Correction ciblée prioritaire.** Libellé, VoiceOver, adjustable VOD et Select timeline ; pas de réglage de délai maintenant. | Un sous-lot accessibilité avec localisation et politique pure, puis recette device obligatoire. |
| **A4** | **Corriger le propriétaire et les entrées.** Compteur dans `PlayerScreen`, plus de statique global. | Un sous-lot état/session avec tests de seuil et recette autoplay/PiP. |

Les corrections C6–C9 sont prioritaires sur la tokenisation cosmétique ; C10 attend un choix produit explicite.

---

## 7. Tableau des fichiers Swift concernés

Aucun de ces fichiers n’a été modifié pendant la mission.

| Fichier(s) | Symboles / références actuelles | Rôle et arbitrage |
|---|---|---|
| `TV/Sources/PlayerScreen+Controls.swift` | `topBar` `:7-30`, `bottomBar` `:52-83`, `progressBlock` `:171-223`, `transportControls` `:233-301`, `failureCard` `:386-417` | A1, A2, A3, C8/C9 |
| `TV/Sources/PlayerScreen+Chrome.swift` | tâches `:38-82`, `moved` `:94-111`, surface `:172-179`, layers `:205-275`, offset `:311`, focus `:316-369`, offres `:392-445` | A1, A3, A4, C6, C9 |
| `TV/Sources/PlayerScreen+Gestures.swift` | `reveal`/`hide`/`wake` `:13-38`, panneaux `:54-68`, surface/Menu `:137-195` | A3, A4 |
| `TV/Sources/PlayerScreen+Skip.swift` | `input` `:13-14`, `playOn` `:201-219`, `stillWatchingCard` `:336-362` | A4 |
| `TV/Sources/PlayerScreen+Overlays.swift` | `UnattendedPlays` `:8-10`, `ChannelLiveOverlay` `:104-161` | A1, A4 |
| `TV/Sources/PlayerScreen.swift` | création/identité chrome `:52-69`, cycle de vie `:155-204` | A4, C6 |
| `TV/Sources/PlayerScreen+SkipBadge.swift` | `performSkip` `:5-25`, offset badge `:27-36` | A1, A3 |
| `TV/Sources/PlayerProgressViews.swift` | `ProgressTrack` `:30-128`, `ScrubPreviewOverlay` `:131-198` | A1, A2, A3 |
| `TV/Sources/YouTubeDVRTrack.swift` | track DVR et adjustable `:24-54` | A1, A2, A3 |
| `TV/Sources/LivePlaybackBar.swift` | layout live/EPG `:63-127` | A1, A2 |
| `TV/Sources/PlayerControlButtons.swift` | capsule `:3-40`, texte cercle `:43-63`, `PlayerFailureCard` `:65-120` | A1, C9 |
| `TV/Sources/PlayerScreen+Panels.swift` | audio `:78-110`, episodes `:131-147`, focus `:187-246`, `loadEpisodes` `:356-370` | C7, C8 |
| `TV/Sources/PlayerView.swift` | tâches modèle `:175-195`, scrub/lift `:398-417` | C6 |
| `TV/Sources/PlayerView+Lifecycle.swift` | `stop()` `:193-231` | C6 |
| `TV/Sources/PlayerView+Scrub.swift` | scrub/seek `:54-114`, lift `:131-146` | A3, C6 |
| `TV/Sources/PlayerView+YouTubeDVR.swift` | bornes et gardes de génération `:24-54` | A2, A3, modèle pour C6 |
| `TV/Sources/PlayerExtras.swift` | `StatsOverlay` `:11-56` | C10 |
| `TV/Sources/ZapBanner+Layout.swift` | scrims `:12-17`, `ZapTrack` `:225-233` | A1, A2 |
| `TV/Sources/DesignSystem/Tokens/EnglobedDesign+Materials.swift` | `progressTrack` `:9`, surfaces `:4-13` | A1 |
| `TV/Sources/DesignSystem/Tokens/EnglobedDesign+Layout.swift` | échelle `:4-43` | A1 |
| `TV/Sources/DesignSystem/RefonteProgressBar.swift` | contrat 0…1 `:3-25` | A2 |
| `TV/Sources/Theme+Styles.swift` | `PlaybackProgressBar` `:42-74` | A2 / RP-21, hors migration |
| `TV/Sources/Preferences.swift` | `stillWatching` `:229-230`, controles `:241-256`, autoplay `:264-265` | A3, A4 |
| `TV/Sources/SettingsView+Playback.swift` | seuil `:36-38`, Player controls `:40-56` | A3, A4 |
| `TV/Sources/DesignSystem/OptionsPanel.swift` | focus/Menu `:35-41` | A3, recette panneaux |
| `TV/Sources/DesignSystem/MediaErrorView.swift` | erreur inline et focus Retry `:3-43` | C7, composant réutilisable |
| `TV/Sources/DesignSystem/EnglobedMessageStateView.swift` | états et actions `:3-110` | C7 |
| `TV/Sources/DesignSystem/ListRow.swift` | lignes des panneaux/browser `:3-105` | C7/C8, recette partagée |
| `TV/Sources/DesignSystem/RefonteCommandButtonBody.swift` | focus/verre/états `:10-126` | Recette A1/A3, pas de refonte proposée |
| `TV/Sources/PlayerChannelBrowser.swift` et `PlayerChannelBrowser+Row.swift` | focus browser `:55-105`, `:190-260`, lignes EPG | Recette focus/EPG, pas de changement arbitré |
| `TV/Sources/YouTubePlayerUpNextRail.swift` et `YouTubePlayerQueueMenu.swift` | rail `:3-101`, menu/fullScreenCover `:43-114` | Recette A3, pas de changement par défaut |
| `TV/Sources/PlayerSupport.swift`, `PlayerLiveState.swift`, `PlayerWaitingOverlay.swift`, `PlayerDelayedContent.swift` | horloge isolée, état live, attente différée | Architecture/états, pas de changement arbitré |
| `Packages/EnglobeDCore/Sources/EnglobeDCore/PlayButtonInfo.swift` | formateur `%` `:123-127` | A2/A3, réutilisation |
| `Packages/EnglobeDCore/Sources/EnglobeDCore/ProgrammeProgress.swift`, `ChapterAtPosition.swift`, `SkipAccumulator.swift` | politiques pures | A2/A3, réutilisation |
| `Packages/YouTubeKit/Sources/YouTubeKit/YouTubeDVRPolicy.swift` | bornes DVR `:3-32` | A2/A3, réutilisation |

Les autres fichiers `PlayerScreen*` / `PlayerView*` listés en section 3 ont été lus pour les dépendances et la recette ; aucun changement n’y est proposé sans preuve supplémentaire.

---

## 8. Critères d’acceptation consolidés

| Sous-lot | Critères observables minimaux |
|---|---|
| **A1 tokens** | Valeurs strictement identiques prouvées par table ; aucun changement de contrat ; aucun littéral dupliqué sur les call sites migrés ; compilation des deux variants. |
| **A1 layout** | Skip badge et trailing offers ne chevauchent jamais le bottom bar ; pas de saut à la première image ; VOD/DVR/IPTV, titres longs et Dynamic Type recettés à trois mètres. |
| **A2 statu quo** | Aucun changement d’échelle, de remplissage ou de rendu ; EPG reste non interactive et accessible par son parent ; pas de fusion RP-21. |
| **A3 surface/timer** | Label fidèle à l’action ; pas de ghost « Play » ; VoiceOver sans masquage automatique ni vol de focus non modal ; parcours Menu inchangé. |
| **A3 timeline** | Adjustable VOD/DVR avec `seekStep`, bornes et valeur à jour ; Select ne pause plus sur la timeline si ce changement est validé ; transport dédié intact. |
| **A4 compteur** | Isolation entre sessions, conservation pendant auto-next, reset sur chaque input et à la réouverture ; seuil inchangé ; règle PiP documentée et recettée. |
| **C6 tâches** | Aucun `engine.seek` après `stop()` ou disparition ; fermeture pendant hold/swipe sans effet sur le titre suivant ; flush bibliothèque toujours effectué. |
| **C7 Épisodes** | Chargement, succès, vide et erreur sont distincts ; erreur avec Retry focusable ; plus aucun spinner permanent après échec ; Menu rend le focus à l’origine. |
| **C8 Audio** | Zéro, une et plusieurs pistes produisent des messages exacts ; aucune affirmation « one track » quand la liste est vide ; focus initial existant dans l’arbre. |
| **C9 Erreur** | Seules les actions de la carte d’erreur sont focusables ; Retry reçoit le focus initial ; chrome sous-jacent invisible/inactif ; Up/Down live et Menu préservés. |
| **C10 Stats** | Selon le choix humain : lignes absentes filtrées ou placeholders explicitement assumés ; aucune valeur inventée ; lisibilité à distance validée. |

---

## 9. Plan d’implémentation découpé en sous-lots

**Aucun sous-lot n’est lancé.** L’ordre privilégie la correction fonctionnelle avant la dette visuelle. Chaque sous-lot doit être relu séparément, réversible et suivi de son propre résultat de validation.

| Ordre | Sous-lot | Contenu et fichiers principaux | Validation de sortie |
|---:|---|---|---|
| 0 | **Baseline et captures** | SHA exact, builds default/Heights, captures VOD/DVR/IPTV/erreur/Up next et recette focus actuelle. | Preuves consignées dans `docs/validation.md` ; sinon toute implémentation reste `NOT_RUN` et à très petit diff. |
| 1 | **4.5-C6 — cycle de vie** | `PlayerScreen+Chrome`, `PlayerView+Lifecycle`, `PlayerView+Scrub` : annulation sans seek et gardes de génération. | Fermeture pendant scrub/swipe, titre suivant intact, flush bibliothèque, build et recette. |
| 2 | **4.5-A4 — compteur de session** | `PlayerScreen`, `PlayerScreen+Chrome`, `PlayerScreen+Skip`, suppression de `UnattendedPlays` dans `PlayerScreen+Overlays`. | Tests seuil/reset/isolation et recette autoplay/PiP. |
| 3 | **4.5-A3 — accessibilité du chrome** | Surface, politique de masquage, offres non modales, `ProgressTrack`, `PlayerScreen+Controls`, politique pure et catalogues `L()` explicitement autorisés. | Tests purs + recette VoiceOver/Siri Remote complète. |
| 4 | **4.5-C7/C8 — états des panneaux** | `PlayerScreen+Panels` : phases Épisodes et distinction des comptes audio ; réutilisation `MediaErrorView`/état vide. | Cas loading/succès/vide/erreur, focus initial/retour et localisation. |
| 5 | **4.5-C9 — erreur exclusive** | `PlayerScreen+Chrome`, `PlayerControlButtons` : état d’erreur, focus Retry et inhibition du chrome. | Recette erreur VOD/IPTV, Retry, Back, Up/Down et VoiceOver. |
| 6 | **4.5-A1a — tokens à l’identique** | `EnglobedDesign+Materials`, `EnglobedDesign+Layout`, call sites C1/C2 et `ZapBanner+Layout`. | Table de valeurs, diff limité, builds et captures avant/après. |
| 7 | **4.5-A1b — layout mesuré** | `PlayerScreen+Chrome`, `PlayerScreen+SkipBadge`, éventuellement `PlayerControlButtons` après arbitrage 32/40. | Recette layout/focus/sous-titres/Dynamic Type ; séparé des tokens pour isoler les régressions. |
| 8 | **4.5-C10 — Stats, seulement si arbitré** | `PlayerExtras` selon le choix filtrer/assumer les placeholders. | Recette des valeurs présentes/absentes et lisibilité. |

**A2 ne produit pas de sous-lot de fusion.** Sa documentation est présente dans ce rapport ; seule la correction VoiceOver VOD est portée par A3.

---

## 10. Tests nécessaires

### 10.1 Contrôles réellement effectués pour ce rapport

- Lecture intégrale des documents et des 44 fichiers `Player*.swift`, puis inspection des composants directement montés.
- Recherches lexicales repo-wide des symboles, valeurs, contrats, tâches et consommateurs.
- Revérification des lignes citées avec `nl -ba` et comparaison `f81a61e..HEAD`.
- Précontrôles Git locaux et distant décrits en section 2.
- Recomptage : 44 fichiers Player / 7 938 lignes ; périmètre historique 37 / 7 248 ; 12 fichiers consommateurs / 13 appels de `RefonteProgressBar` hors sa preview.
- Validation finale du rapport : sections 1 à 12 présentes, références `fichier:ligne` résolues dans les bornes des fichiers, `git diff --check` et contrôle whitespace du nouveau rapport sans erreur.
- Contrôle final du périmètre Git : aucun fichier Swift modifié ; seul `docs/audits/lot-4-5-arbitrages.md` apparaît comme nouveau fichier non suivi.

Ces contrôles sont statiques et ne constituent ni compilation ni test fonctionnel.

### 10.2 Tests automatisés à ajouter ou réutiliser

| Cible | Tests requis | État |
|---|---|---|
| Politique de visibilité du chrome | Pause, panneau, browser, erreur, scrub, VoiceOver on/off, annulation d’une ancienne tâche. | À créer si A3 validé — `NOT_RUN` |
| Compteur unattended | Seuil exact, reset sur chaque input, deux sessions isolées, conservation auto-next, réouverture/PiP. | À créer sous la forme pure la plus simple ou via target applicative future — `NOT_RUN` |
| Progression/accessibilité | Réutiliser `PlayButtonInfoBuilder.accessibilityPercentText` et ses tests de clamp/NaN/infinity (`PlayButtonInfoTests.swift:207-218`) ; ajouter les cas durée nulle et seekStep aux bornes pour VOD. | Existant partiel + ajouts requis — `NOT_RUN` |
| DVR/chapitres/EPG | Réexécuter `YouTubeDVRPolicyTests`, `ChapterAtPositionTests`, `ProgrammeProgressTests` et `SkipAccumulatorTests`. | Suites existantes — `NOT_RUN` sur ce SHA |
| Cycle de vie | Garde `stopped`/génération avant seek, absence de seek tardif, conservation du flush `progressSyncTask`. | Nécessite host applicatif ou injection mesurée ; ne pas créer une target dans ce lot — `NOT_RUN` |
| Panneaux | Phases Épisodes et messages zéro/une/plusieurs pistes audio, focus initial valide. | À ajouter avec le sous-lot C7/C8 — `NOT_RUN` |

La stratégie existante privilégie les politiques pures et documente l’absence de target applicative (`docs/audits/lot-2-5-etude-tests-lecteur.md:35-69`). Il ne faut pas modifier `project.yml` dans ces sous-lots ; RP-09 reste ouverte.

### 10.3 Commandes de validation reportées

Toutes sont **`NOT_RUN`** dans cette mission :

```bash
swift test --package-path Packages/EnglobeDCore
swift test --package-path Packages/YouTubeKit
swift test --package-path Packages/YouTubeMusicKit
swift test --package-path Packages/StremioKit
swift test --package-path Packages/IPTVKit
swift test --package-path Packages/TwitchKit
python3 scripts/localization/build.py --check-youtube
python3 -m json.tool scripts/localization/tv-strings.json >/dev/null
xcodegen generate
bash scripts/make-ipa.sh
```

Les deux variants `AetherEngineFeatures` et `HEIGHT_CHANNELS=on`, le type-check des symboles moteur et la CI sur le SHA exact restent requis. Toute nouvelle clé `L()` impose la mise à jour contrôlée des 15 catalogues dans un lot explicitement autorisé.

### 10.4 Recette Apple TV minimale

- VOD sans chapitre, avec chapitres, buffer, scrub hold, swipe en pause, bornes début/fin et previews.
- YouTube DVR : range valide/invalide, skip ±step, retour au direct et valeur « behind live ».
- IPTV : zapping, browser/catégories, EPG présent/absent/erreur, HUD 3,5 s et bandeau 5 s.
- Audio/sous-titres : zéro/une/plusieurs pistes, sélection, fallback, sync et sous-titres live.
- Focus : entrée, transport, timeline, panneaux, Menu, browser, Up next, skip, erreur et restauration PiP.
- VoiceOver on/off : surface, masquage, offres non modales, timeline adjustable, annonces EPG et absence de doublons.
- Dynamic Type extrême, Reduce Motion, Reduce Transparency, Increase Contrast et lisibilité à trois mètres.
- Fermeture pendant hold/swipe puis démarrage immédiat d’un autre titre pour C6.
- Autoplay non YouTube avec limite 2/3, input manuel, fermeture/réouverture et PiP pour A4.

---

## 11. Risques et validations différées

Dans cette mission, toute validation non exécutée est `NOT_RUN`. Les mentions `BLOCKED` ci-dessous rapportent uniquement le statut historique consigné dans le registre ; elles ne constituent pas un résultat obtenu sur ce SHA.

| Référence | État sur ce SHA / conséquence |
|---|---|
| **RS-02 / VD-01 / VD-02** | Aucun type-check ou build sur `40f2afe`. Le PASSED historique de VD-01 sur `7690411` ne couvre pas ce SHA ; variant Heights `BLOCKED` (`docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md:65-66`). |
| **RS-03 / VD-04** | Signatures AetherEngine non revalidées ; `BLOCKED` (`docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md:68`). |
| **VD-03** | Six suites non exécutées ici ; le PASSED historique sur `7690411` ne couvre pas ce SHA (`docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md:67`). |
| **RS-06 / VD-07 / VD-08** | Rendu, focus, VoiceOver, Dynamic Type et contrastes `BLOCKED` / `NOT_RUN` (`docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md:71-72`). |
| **VD-05** | Recette lecteur HLS/IPTV/seek/audio/sous-titres/HDR/PiP/erreur `BLOCKED` (`docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md:69`). |
| **VD-10** | Aucune mesure Instruments ; nécessaire avant optimisation de progression (`docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md:74`). |
| **RP-09** | Pas de tests de `makeLoadOptions()` ni de target applicative ; ne pas aggraver par une refactor d’injection dans ces sous-lots. |
| **RP-21 / A5 / RP-27** | Fusion des progressions non validée et opacités ouvertes ; A1 doit rester à valeurs identiques tant que ces arbitrages ne sont pas rendus (`docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md:45-49`, `:56`). |
| **C6–C10** | Nouveaux constats de ce rapport, non reproduits sur device et non encore inscrits au registre. Le registre n’a pas été modifié, conformément à la mission ; toute suite documentaire autorisée devra les y ajouter sans effacer RP-27. |

**Validations non exécutées : toutes restent `NOT_RUN`.** Aucun point du lecteur n’est déclaré `PASSED` par ce rapport.

---

## 12. Décisions nécessitant explicitement une validation humaine

1. **A1/A5 :** approuver la tokenisation partielle à l’identique, les rôles track/buffer, puis séparément toute cible d’opacité ; arbitrer le padding 36 (32/40/conservation) après captures.
2. **A1 layout :** approuver le remplacement des offsets 300/240 par la géométrie mesurée et les captures de référence nécessaires.
3. **A2/RP-21 :** confirmer le statu quo des contrats spécialisés et l’absence de fusion dans ce lot.
4. **A3 :** approuver le libellé « Show controls », la neutralisation VoiceOver du masquage/vols de focus non modaux, l’action adjustable VOD et surtout la suppression du Select-to-pause sur la timeline.
5. **A3 délai :** confirmer qu’aucun réglage de délai n’est ajouté maintenant ; une préférence ne pourra être rouverte qu’avec des preuves de recette hors VoiceOver.
6. **A4 :** approuver le compteur possédé par `PlayerScreen`, la centralisation de toutes les entrées et la réinitialisation à la restauration PiP proposée.
7. **C6 :** approuver les annulations et gardes anti-seek tardif, en préservant explicitement le flush `progressSyncTask`.
8. **C7/C8 :** approuver les nouveaux états Épisodes, les messages audio exacts et les clés de localisation associés.
9. **C9 :** approuver l’état d’erreur exclusif et le focus initial Retry, avec recette du retour après Retry.
10. **C10 :** choisir entre filtrage des informations Stats absentes et conservation assumée de placeholders de diagnostic.
11. **Implémentation :** autoriser chaque sous-lot séparément. Ce rapport ne constitue pas un « GO » global.

### Verdict final

**PRÊT POUR DÉCISION.**

L’analyse statique est complète sur le périmètre demandé et les désaccords avec l’ancien audit sont documentés. Les corrections A3/A4 et C6–C9 ont une justification utilisateur ou architecturale identifiable ; A1 reste volontairement limité et A2 reste un statu quo. La décision humaine peut être prise maintenant, mais **aucune implémentation, compilation réussie ou validation Apple TV n’est acquise**.
