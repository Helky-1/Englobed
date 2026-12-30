# LOT 0.1 — Préparation de la validation AetherEngine 7.87.0

> **Date d'exécution :** 30 décembre 2026
> **Base :** `main` @ `0e477c7595f7707dab0fda4eefd1d7fbfa101c05`, branche de travail `vibe/lot-0-1-preparation-82a11d` (créée depuis `main`, aucun commit)
> **Nature du lot :** investigation et documentation en lecture seule. **Aucune compilation, aucun test Swift, aucun build, aucune recette appareil n'ont été lancés.** Aucun code applicatif, aucune dépendance, aucun pin, aucune configuration modifiés.
> **Environnement d'exécution :** sandbox Linux — `swift`, `xcodebuild` et `xcodegen` absents. Seuls des contrôles statiques et documentaires ont été exécutés.

---

## 1. Objectif du lot

Préparer la validation de la migration AetherEngine 7.85.0 → 7.87.0 sans prétendre à un build : établir l'état réel du dépôt, auditer les wrappers et les usages AetherEngine, inventorier les six suites de tests, exécuter les contrôles statiques possibles sans compilation, et fournir les commandes exactes à jouer sur Mac (LOT 0.2) ainsi que la checklist de recette Apple TV (LOT 0.4).

## 2. État réel du dépôt

| Élément | Valeur vérifiée |
|---|---|
| Dépôt | `github.com/Helky-1/Englobed` (clone local, distant `origin`) |
| Branche de travail | `vibe/lot-0-1-preparation-82a11d` (nouvelle, depuis `main`) |
| HEAD | `0e477c7595f7707dab0fda4eefd1d7fbfa101c05` — identique à `main` et `origin/main` |
| Dernier commit | `0e477c7` — `build(deps): met a jour AetherEngine 7.85.0 -> 7.87.0` |
| Working tree au démarrage | Propre, synchronisé avec `origin/main` |
| Changements de cette session | Ajout de `docs/EnglobeD_ROADMAP_TECHNIQUE_UX_UI.md` (restauré à l'identique depuis le commit `2449505`, voir §2.1) + les deux livrables `docs/validation/LOT-0.1-*.md`. Rien d'autre. Aucun commit, aucun push. |

Correspondance avec la roadmap : le HEAD audité par la roadmap (`0e477c7`) **est bien le HEAD actuel de `main`** — les informations de la roadmap sur l'état Git sont à jour.

### 2.1 Contradiction signalée : la roadmap officielle n'est pas sur `main`

`docs/EnglobeD_ROADMAP_TECHNIQUE_UX_UI.md` n'existe pas dans `main`. Il n'existe que sur la branche distante `origin/vibe/add-roadmap-ux-ui-a8faa7`, introduit par le commit `244950508f7029e9b97865d99c8512916b03b06a` (`docs(roadmap): ajoute la roadmap technique UX/UI`). Conformément au choix validé en début de session (nouvelle branche depuis `main`), le fichier a été **restauré à l'identique** depuis ce commit dans l'arbre de travail (`git checkout 2449505 -- …`), sans en modifier le contenu initial. Ce point doit être arbitré : fusion de la branche roadmap ou report du fichier sur `main`, hors périmètre du LOT 0.1.

### 2.2 Structure du projet (vérifiée)

- **XcodeGen** : pas de `.xcodeproj` versionné (ignoré par `.gitignore`) ; le projet est généré depuis `project.yml` (`xcodegen generate`). Cible tvOS **26.6**, Swift 5 (langage), packages en swift-tools 6.1.
- `TV/Sources`, `TV/Shared`, `TV/TopShelf` : **395 fichiers Swift** (audit roadmap : ~393 — cohérent).
- `Packages/` : **253 fichiers Swift hors tests + 141 fichiers de test = 394** (audit roadmap : ~396 — cohérent).
- Cibles Xcode déclarées dans `project.yml` : `EnglobeD` (app) et `EnglobeDTopShelf` (extension). **Aucune cible de test dans le projet Xcode** : les tests sont exclusivement des targets SPM.
- Packages locaux : `EnglobeDCore`, `StremioKit`, `IPTVKit`, `TwitchKit`, `YouTubeKit`, `YouTubeMusicKit`, `AetherEngineFeatures`, `AetherEngineHeights`.

## 3. État des packages AetherEngine

### 3.1 Les deux wrappers (inspectés intégralement)

| Propriété | `Packages/AetherEngineFeatures` | `Packages/AetherEngineHeights` |
|---|---|---|
| Nom du package | `AetherEngineFeatures` | `AetherEngineFeatures` (identique, volontaire) |
| Module ré-exporté | `@_exported import AetherEngine` | identique |
| Dépôt distant | `https://github.com/superuser404notfound/AetherEngine` | identique |
| Pin | `exact: "7.87.0"` | `exact: "7.87.0"` |
| Traits | `DolbyVisionFelCurves` | `TrueHDObjectAudio`, `DTSXObjectAudio`, `DolbyVisionFelCurves` |
| Plateformes | iOS 18, tvOS 26.6 | identiques |
| Tools version | 6.1 | 6.1 |
| Produit exposé | library `AetherEngineFeatures` | identique |

Les deux wrappers exposes aussi `public let enabledOptionalComponents` (composants optionnels compilés, lus au runtime).

**Sélection du wrapper :** `project.yml` ne référence que `Packages/AetherEngineFeatures`. Le variant Heights est substitué au build par `scripts/make-ipa.sh` ( `sed` sur `project.yml` → `project.gen.yml`) lorsque `HEIGHT_CHANNELS=on`. C'est un mécanisme volontaire documenté dans les manifests, **pas une anomalie**. Conséquence : un build Heights ne se fait que via `make-ipa.sh` (ou en éditant `project.yml`), pas via un `xcodegen generate` simple.

**Dépendances transitives (déclarées amont, résolues au build) :** FFmpegBuild `upToNextMinor(from: 4.4.0)`, LibDovi `upToNextMinor(from: 2.3.0)`, LibTrueHD `upToNextMinor(from: 3.3.0)`, SMBClient `upToNextMinor(from: 0.3.1)` — vérifiées dans le `Package.swift` du tag upstream 7.87.0. **Aucun `Package.resolved` dans le dépôt** (confirmé) : la résolution effective de ces dépendances flottera à chaque build.

### 3.2 Usages applicatifs d'AetherEngine (recensés)

- **36 fichiers** de `TV/Sources` importent `AetherEngineFeatures` (lecteur `PlayerView*`/`PlayerScreen*`, `PlayerExtras.swift`, `Tracks.swift`, `Preferences.swift`, `SettingsView+Audio.swift`, `SettingsView+Subtitles.swift`, `MusicPlaybackSession*.swift`, `MusicNowPlaying.swift`, `Shared/Support.swift`, `Shared/SubtitleOverlayView.swift`).
- **61 symboles `engine.*` distincts** utilisés (lecture, seek, pistes audio/sous-titres, live, PiP, Now Playing, métadonnées de flux, scrub…).
- **25 options `LoadOptions`** renseignées dans `makeLoadOptions()` (`TV/Sources/PlayerView+Load.swift:14`) et `applyVODOptions()` (`TV/Sources/PlayerView+VOD.swift:6`) : `httpHeaders`, `matchContentEnabled`, `forceDolbyVisionOnNonDVDisplay`, `externalSubtitles`, `preferredAudioLanguages`, `preferredSubtitleLanguages`, `initialSubtitleTrackID`, `audioShaping`, `audioDelaySeconds`, `objectAudioRendering`, `deinterlaceDecomb`, `isLive`, `audioOnly`, `dvrWindowSeconds`, `liveRebufferResumeSeconds`, `displayCriteriaOwner`, `liveJoinProfile`, `liveEdgeCushionSeconds`, `nativeRemoteHLS`, `sharesSourceBytes`, `sourceByteStoreMemoryBytes`, `boundsResumedHeadFetch`, `vodStartsPromptly`, `sourceTailPrefetchBytes`, `vodSegmentDuration`.
- `Packages/EnglobeDCore` **ne dépend pas d'AetherEngine** : `LiveStability.swift` documente les bornes moteur (`EngineBounds` : coupe 0,5 s / 4 s, holdback ≥ 18 s, coussin max 45 s) dans des types purs, sans import.

### 3.3 Vérification statique contre le tag upstream 7.87.0 (exécutée)

Clone en lecture seule du tag `7.87.0` de `superuser404notfound/AetherEngine` dans le sandbox :

- **61/61 symboles `engine.*`** présents lexicalement dans `Sources/` upstream.
- **25/25 options `LoadOptions`** présentes (`Sources/AetherEngine/PlayerState.swift`).
- Traits `DolbyVisionFelCurves`, `TrueHDObjectAudio`, `DTSXObjectAudio` **existents** dans le `Package.swift` upstream (ainsi que `BitstreamMediaClock`, sans objet pour EnglobeD — pas de bitstream).
- `OptionalComponent.trueHDObjectAudio` / `.dtsxObjectAudio` / `.isBuiltIn` **existent** — utilisés par `TV/Sources/SettingsView+Audio.swift:42`.

**Limites explicites :** il s'agit de **présence lexicale**, pas d'un type-check. Les signatures n'ont pas été comparées déclaration par déclaration dans cette session ; un diff de déclarations 7.85.0…7.87.0 avait été documenté le 30/12/2026 dans `docs/validation.md` (61 symboles et 26 options y sont déclarés identiques). Seule la compilation tranchera.

### 3.4 Nouveautés 7.87.0 : usage et pertinence (aucune intégration proposée dans ce lot)

| Nouveauté | Présente upstream 7.87.0 | Utilisée par EnglobeD | Pertinence / risque |
|---|---|---|---|
| Dolby Vision chemin logiciel / FEL (`DolbyVisionFelCurves`) | Oui | **Déjà activé** (trait dans les deux wrappers) ; `forceDolbyVisionOnNonDVDisplay = true` ; `engine.sourceDVProfile` lu | Déjà exploité. Risque licences de brevets documenté dans les manifests — responsabilité du distributeur. À recetter sur flux Profile 7 FEL réel. |
| Améliorations live / zapping / HLS | Oui | **Déjà exploitées** : `liveJoinProfile`, `liveEdgeCushionSeconds`, `nativeRemoteHLS`, `dvrWindowSeconds`, profil `LiveStabilityProfile` | À recetter : zapping IPTV, reprise live, fallback HLS natif Twitch/YouTube. |
| Changement de piste audio en direct | Oui | `selectAudioTrack`, `activeAudioTrackIndex` utilisés ; `switchesAudioInPlace` **non utilisé** | `switchesAudioInPlace` est un candidat d'évaluation pour le LOT 5.2 (switch audio sans recreation). Aucun changement proposé ici. |
| Corrections FFmpeg | Oui (FFmpegBuild ≥ 4.4.0) | Indirectes, résolues au build | Plancher `upToNextMinor` : la version réellement liée n'est pas garantie sans `Package.resolved` (voir LOT 2.4). |
| `PictureInPictureSession` | Oui (`Sources/AetherEngine/Native/PictureInPictureSession.swift:19`) | **Non utilisée** | L'app possède son propre `TVPictureInPicture` (`TV/Sources/PlayerExtras.swift:64`, delegate `AVPictureInPictureController`) qui pose `engine.pictureInPictureActive`. Candidat LOT 5.2 ; risque de doublon de mécanisme PiP. |
| `upscaleYieldsToAtmos` | Oui (`AetherEngine+ReloadWithOptions.swift`) | **Non utilisée** | Candidat LOT 5.2 (arbitrage upscale/atmos). |
| `setLineArt(_:)` | Oui (`AetherEngine+Upscale.swift:166`) | **Non utilisée** | Candidat LOT 5.2 (réglage à chaud). |
| `switchesAudioInPlace` | Oui (`AetherEngine.swift:10897`) | **Non utilisée** | Voir « changement de piste audio » ci-dessus. |
| Préférence CEA-708 (`embeddedClosedCaptionPreference`) | Oui (`AetherEngine+ClosedCaptions.swift`) | **Non utilisée** | Changement de défaut amont documenté dans `docs/validation.md` : surveiller en recette qu'aucun flux IPTV n'affiche des CEA-708 inattendus. |

## 4. État des tests

**141 fichiers Swift** sous `Packages/*/Tests` (-roadmap : ~138, indicatif — écart minime, incluent des helpers). Aucun test n'importe AetherEngine. Aucune variable d'environnement lue par les tests. Mocks présents : `URLProtocol` custom (`StremioKitTests.swift`), `MockHTTP.swift` / `MockLocalDataFailure.swift` / `YouTubeLocalDataTestSupport.swift` (YouTubeMusicKit — helpers, pas des cas de test).

| Package | Fichiers de test | Commande envisagée (ne pas exécuter ici) | Prérequis | Risques / particularités |
|---|---|---|---|---|
| EnglobeDCore | 45 | `swift test --package-path Packages/EnglobeDCore` | Toolchain Swift 6.1 (Xcode 27+ sur Mac) | Package pur (tvOS 26.6 / macOS 14 / iOS 18), mode langage Swift 5 + StrictConcurrency targeted. Pairing HTTP local testé en loopback. |
| StremioKit | 10 (+12 fixtures) | `swift test --package-path Packages/StremioKit` | Idem + résolution du package local `../YouTubeKit` | Ressources `.copy("Fixtures")` ; mock `URLProtocol`. `StremioKitTests.swift` fait 737 lignes (LOT 2.2). |
| IPTVKit | 16 | `swift test --package-path Packages/IPTVKit` | Idem + `libsqlite3` | Lie `sqlite3` (`linkedLibrary`) ; tests de parsing M3U/XMLTV et index SQLite sur fichiers temporaires. |
| TwitchKit | 8 | `swift test --package-path Packages/TwitchKit` | Idem | Parseurs de playlists HLS/Usher/proxy ; pas de compte requis. |
| YouTubeKit | 31 | `swift test --package-path Packages/YouTubeKit` | Idem | Résolution de flux et politiques de lecture ; pas de dépendance player. |
| YouTubeMusicKit | 31 (dont 3 helpers) (+6 fixtures) | `swift test --package-path Packages/YouTubeMusicKit` | Idem + résolution du package local `../YouTubeKit` | Ressources `.copy("Fixtures")` ; InnerTube `WEB_REMIX` simulé par `MockHTTP`. |

Commands de référence déjà utilisées en CI : `.github/workflows/build-ipa.yml` et `bitrise.yml` bouclent sur les six packages ; `codemagic.yaml` n'en lance que quatre (voir §6, anomalie P1).

**Isolation :** les suites sont des packages SPM indépendants, exécutables séparément. StremioKit et YouTubeMusicKit résolvent `YouTubeKit` en dépendance locale — un échec de résolution YouTubeKit les bloque donc aussi. Aucun test ne nécessite de secret ni de réseau externe documenté.

## 5. Contrôles statiques

### 5.1 Contrôles effectivement exécutés dans cette session (preuves)

| Contrôle | Commande | Résultat |
|---|---|---|
| Parité de localisation YouTube | `python3 scripts/localization/build.py --check-youtube` | **OK — 364 clés / 15 catalogues** (exit 0) |
| Validité JSON des catalogues | `python3 -m json.tool scripts/localization/tv-strings.json` | **OK** |
| Whitespace / marqueurs de conflit | `git -c core.whitespace=cr-at-eol diff --check` | **Propre** (exit 0) |
| Présence des symboles engine utilisés | grep des 61 symboles dans le tag upstream 7.87.0 | **61/61 présents** (lexical) |
| Présence des options LoadOptions | grep des 25 options dans `PlayerState.swift` upstream | **25/25 présentes** (lexical) |
| Présence des traits et nouvelles API | grep dans `Package.swift` et `Sources/` upstream | **Traits et API présents** (voir §3.4) |

### 5.2 Comptages re-vérifiés (état réel vs roadmap)

| Élément | Roadmap (audit) | Re-compté le 30/12/2026 | Écart |
|---|---|---|---|
| Fichiers Swift `TV/Sources` (+Shared+TopShelf) | ~393 | 395 | cohérent |
| Fichiers Swift `Packages` | ~396 | 394 (253 + 141 tests) | cohérent |
| Fichiers de test | ~138 | 141 | cohérent (indicatif) |
| Appels `Theme.font` | 18 | 18 | identique |
| Appels `Design.font` | 317 | 317 (`EnglobedDesign.font`) | identique |
| Usages `mediaFocus` | 5 | 3 appels + 1 déclaration | **écart à recaler** |
| Usages `focusLift` | 2 | 1 appel + 1 déclaration | **écart à recaler** |
| Fichiers > 500 lignes | 6 listés | 6 identiques, mêmes compteurs (739, 737, 659, 542, 538, 516) | identique |
| `Package.resolved` commité | non | absent (confirmé) | identique |
| Codemagic : 4/6 suites | signalé | **confirmé** (manquent YouTubeMusicKit et TwitchKit) | identique |

Les six fichiers > 500 lignes (périmètre du LOT 2.2) : `CatalogServiceLive.swift` (739), `StremioKitTests.swift` (737), `XMLTVParser.swift` (659), `YouTubeResolverTests.swift` (542), `YouTubeResolver.swift` (538), `XtreamClient.swift` (516).

### 5.3 Contrôles NON exécutables sans compilation (rappel)

Type-check Swift, signatures SDK tvOS 26.6, diagnostics de concurrence, inclusion Xcode réelle des fichiers, memberwise initializers, rendu SwiftUI, focus engine. Ils restent entièrement ouverts.

## 6. Risques identifiés et anomalies

| Pri | Fichier / emplacement | Problème | Impact potentiel | Correction recommandée |
|---|---|---|---|---|
| P1 | `codemagic.yaml` (script « Unit tests ») | Ne lance que EnglobeDCore, YouTubeKit, StremioKit, IPTVKit | Régressions YouTubeMusicKit/TwitchKit non détectées sur Codemagic | Ajouter les deux `swift test` manquants (LOT 0.3) |
| P1 | HEAD `0e477c7` | Migration 7.87.0 **sans aucune preuve** de build, test ou recette (confirmé par `docs/validation.md`) | Livraison sur une base non validée | Exécuter le LOT 0.2 ce soir, puis 0.4 |
| P2 | `.github/workflows/build-ipa.yml` (`on: workflow_dispatch`) | Pas de CI automatique sur push/PR | Un SHA peut rester non compilé sans action manuelle | Documenter le run manuel sur SHA exact ; envisager un trigger (LOT 0.3) |
| P2 | `README.md:9` | Référence « main au commit `c2d2045` » du 27/12/2026 | Documentation d'état obsolète vs HEAD `0e477c7` | Rafraîchir la référence (hors LOT 0.1) |
| P2 | Dépôt (absence de `Package.resolved`) | Dépendances transitives flottantes (`upToNextMinor`) | Builds non reproductibles à date ; version FFmpeg réellement liée inconnue à l'avance | Arbitrer la stratégie de pin (LOT 2.4) |
| P3 | `Packages/AetherEngineFeatures/Sources/AetherEngineFeatures/AetherEngineFeatures.swift:3` | `enabledOptionalComponents` exposé mais **inutilisé** (l'app interroge `AetherEngine.OptionalComponent` directement) | API de wrapper morte | À trancher avec le LOT 5.2 ou un nettoyage |
| P3 | Roadmap §2.5 | Comptages focus (5 `mediaFocus` / 2 `focusLift`) ne correspondent plus au code (3 / 1 appels) | Pilotage basé sur des chiffres périmés | Recalé dans le suivi du présent lot (§ roadmap) |
| P3 | Roadmap §7 (journal) | Tous les lots marqués « À faire » alors que `docs/validation.md` documente des travaux **mergés** (convergence YouTube Legacy/Roadmap, DS-2, phases 1A–1F, R9/R10/R13…) | La roadmap ne reflète pas l'avancement réel documenté ailleurs | Arbitrage utilisateur hors LOT 0.1 ; signalé sans réécriture |

## 7. Préparation de la compilation (LOT 0.2 — commandes pour ce soir, **à ne pas lancer ici**)

### 7.1 Informations environnementales

```bash
sw_vers                                   # version macOS
xcodebuild -version                       # version Xcode (27+ requis par scripts/make-ipa.sh)
xcrun --sdk appletvos --show-sdk-version  # SDK tvOS (26.6 requis par project.yml)
swift --version                           # toolchain Swift (packages en tools 6.1)
xcrun simctl list devices available       # simulateurs Apple TV disponibles
brew list xcodegen || brew install xcodegen
```

### 7.2 Résolution et compilation

```bash
cd <clone complet du dépôt>          # clone complet requis : make-ipa.sh refuse un clone shallow
                                      # pour calculer BUILD_NUMBER (ou fixer BUILD_NUMBER)
xcodegen generate --spec project.yml # génère EnglobeD.xcodeproj (schème « EnglobeD », vérifié dans project.yml)
xcodebuild -list -project EnglobeD.xcodeproj   # vérifier schemes et destinations réelles
# Build de référence (unsigned, comme la CI) :
bash scripts/make-ipa.sh             # variant AetherEngineFeatures (défaut)
HEIGHT_CHANNELS=on bash scripts/make-ipa.sh   # variant AetherEngineHeights (TrueHD Atmos / DTS:X)
```

Secrets optionnels du build : `TWITCH_CLIENT_ID`, `TMDB_BEARER_TOKEN` (variables d'environnement, jamais commités ; le script vérifie leur présence dans l'Info.plist). `BUNDLE_ID` surchargeable.

### 7.3 Tests (six suites + localisation)

```bash
python3 scripts/localization/build.py --check-youtube
for p in EnglobeDCore YouTubeKit YouTubeMusicKit StremioKit IPTVKit TwitchKit; do
  swift test --package-path "Packages/$p"
done
```

### 7.4 Rapport / logs

```bash
# Conserver les sorties :
bash scripts/make-ipa.sh 2>&1 | tee build/make-ipa.log
swift test --package-path Packages/EnglobeDCore 2>&1 | tee build/test-EnglobeDCore.log
# (répéter par package) — archiver build/version.txt, build/EnglobeD.ipa et les logs
# avec le SHA exact : git rev-parse HEAD
```

**Points à vérifier sur Mac avant de conclure :** version Xcode réelle ≥ 27, SDK tvOS 26.6 présent, scheme `EnglobeD` bien généré, destination `generic/platform=tvOS` acceptée, résolution des packages distants (réseau vers github.com), présence des secrets si un build « configuré » est attendu.

## 8. Préparation des tests

Voir §4 (commandes par package) et le livrable [`LOT-0.1-TEST-MATRIX.md`](LOT-0.1-TEST-MATRIX.md) pour la matrice complète : tests unitaires de packages (READINESS préparation faite, exécution sur Mac), tests de compilation des deux variants AetherEngine, tests lecteur et recette Apple TV (bloqués tant qu'un build n'existe pas).

## 9. Checklist Apple TV (LOT 0.4 — à exécuter sur appareil réel, rien n'est validé)

### Navigation
- [ ] Déplacements horizontaux/verticaux fluides dans chaque univers (Accueil, Stremio, Direct, YouTube, Music, Twitch, Réglages)
- [ ] Focus initial cohérent sur chaque écran ; aucun écran sans focus
- [ ] Retour arrière (Menu/Back) : restauration du focus et du contexte (position de rail, scroll)
- [ ] Transitions entre écrans sans perte de focus ni double-back intempestif
- [ ] Fermeture des overlays/modales : focus rendu au bouton d'origine
- [ ] Deep links (Top Shelf, lien `englobed://`) : ouverture et retour

### Interface
- [ ] Lisibilité à trois mètres : titres, métadonnées, EPG, sous-titres
- [ ] Cohérence typographique (sources `EnglobedDesign.font` vs exceptions `Theme.font`)
- [ ] Contraste : focus blanc, exception violette Live TV (documentée, à ne pas supprimer sans décision)
- [ ] États de chargement (skeletons), vides, d'erreur et hors-ligne sur chaque univers
- [ ] Dynamic Type extrêmes, Reduce Transparency, Increase Contrast, Reduce Motion

### Lecteur (spécifique AetherEngine 7.87.0)
- [ ] Démarrage VOD et direct HLS ; pause, reprise, stop
- [ ] Seek avant/arrière, seek to live edge, DVR YouTube
- [ ] Zapping IPTV rapide et prolongé ; stabilité live (profils `LiveStabilityProfile`)
- [ ] Changement de piste audio en cours de lecture (y compris live)
- [ ] Sous-titres : externes, sélection, YouTube live captions ; **absence de CEA-708 inattendus** sur flux IPTV
- [ ] Audio : stéréo/multicanal, delay, shaping ; **Atmos/DTS:X sur le variant Heights** (`HEIGHT_CHANNELS=on`)
- [ ] HDR / Dolby Vision dont **Profile 7 FEL** (trait `DolbyVisionFelCurves`) si matériel/flux disponibles
- [ ] Picture-in-Picture : entrée/sortie, reprise de lecture, flag `pictureInPictureActive`
- [ ] Gestion des erreurs réseau : message, Retry, reprise après reconnexion live
- [ ] Now Playing : play/pause/next/previous, métadonnées
- [ ] Lecture prolongée : stabilité mémoire, absence de dérive audio/vidéo

### Accessibilité
- [ ] VoiceOver : traversal, labels des cartes et boutons, annonces des états
- [ ] Reduce Motion : transitions et focus
- [ ] Contraste et lisibilité en conditions réelles (éloignement, pièce lumineuse)
- [ ] Actions destructives : focus initial sur Annuler, confirmation explicite

## 10. Points bloquants

1. **Aucun build ni test n'a pu être exécuté** (sandbox Linux sans Swift/Xcode) — par conception du lot, mais cela-conditionne tout le reste.
2. **Recette Apple TV impossible** sans IPA construit et appareil physique.
3. **Roadmap officielle absente de `main`** (§2.1) : arbitrage Git requis pour pérenniser le suivi.
4. **Codemagic incomplet** (4/6 suites) : ne pas utiliser Codemagic comme preuve de non-régression tant que le LOT 0.3 n'est pas fait.

## 11. Recommandations pour les lots suivants

1. **LOT 0.2 (ce soir, sur Mac)** : exécuter §7 dans l'ordre — environnement, `xcodegen generate`, six suites, build des **deux** variants AetherEngine, consigner SHA + versions + logs dans `docs/validation.md`.
2. **LOT 0.3** : ajouter YouTubeMusicKit et TwitchKit à Codemagic ; documenter les différences GHA/Bitrise/Codemagic ; décider d'un trigger CI automatique.
3. **LOT 0.4** : recette Apple TV selon §9, en commençant par les points spécifiques 7.87.0 (FEL, CEA-708, zapping, Atmos Heights).
4. **LOT 2.4** : arbitrer `Package.resolved` avant toute comparaison de builds dans le temps.
5. **LOT 5.2** : évaluer individuellement `PictureInPictureSession`, `switchesAudioInPlace`, `upscaleYieldsToAtmos`, `setLineArt` — toutes présentes en 7.87.0, aucune utilisée à ce jour.
6. **Pilotage** : arbitrer la divergence entre le journal de la roadmap et `docs/validation.md` (§6, P3) pour que la roadmap redevienne un reflet fidèle de l'avancement.
