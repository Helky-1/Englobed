# LOT 0.1 — Matrice de validation

> **Date :** 30 décembre 2026 — **Base :** `main` @ `0e477c7`, branche `vibe/lot-0-1-preparation-82a11d`
> **Règle :** aucun statut `PASSED` sans exécution réelle. Dans cette session (sandbox Linux sans Swift/Xcode), seuls des **contrôles statiques** ont été exécutés. Tout le reste est `READY` (prêt à exécuter sur Mac), `BLOCKED` (dépend d'un build ou d'un appareil) ou `NOT_RUN`.
>
> Statuts : `NOT_RUN` · `READY` · `BLOCKED` · `PASSED` · `FAILED` · `NOT_APPLICABLE`

## Légende des priorités

- **P0** : bloquant pour toute livraison
- **P1** : critique pour la validation de la migration 7.87.0
- **P2** : important pour la non-régression
- **P3** : amélioration / confort de pilotage

---

## A. Contrôles statiques — exécutés dans cette session (preuves réelles)

| ID | Objectif | Périmètre | Prérequis | Méthode | Résultat attendu | Statut | Pri |
|---|---|---|---|---|---|---|---|
| ST-01 | Parité de localisation YouTube | `scripts/localization` | Python 3 | `python3 scripts/localization/build.py --check-youtube` | 364 clés / 15 catalogues | **PASSED** (exit 0, 30/12/2026) | P2 |
| ST-02 | Validité JSON des catalogues | `scripts/localization/tv-strings.json` | Python 3 | `python3 -m json.tool … > /dev/null` | JSON valide | **PASSED** (exit 0) | P2 |
| ST-03 | Propreté du diff | Arbre de travail | git | `git -c core.whitespace=cr-at-eol diff --check` | Aucune erreur | **PASSED** (exit 0) | P3 |
| ST-04 | Symboles `engine.*` utilisés présents en 7.87.0 | 61 symboles, `TV/Sources` | Clone lecture seule du tag upstream | grep lexical dans `Sources/` upstream | 61/61 présents | **PASSED** (présence lexicale — pas un type-check) | P1 |
| ST-05 | Options `LoadOptions` utilisées présentes en 7.87.0 | 25 options | Idem | grep lexical dans `PlayerState.swift` upstream | 25/25 présentes | **PASSED** (présence lexicale) | P1 |
| ST-06 | Traits et nouvelles API 7.87.0 existants | `Package.swift` + `Sources/` upstream | Idem | grep lexical | Traits `DolbyVisionFelCurves`/`TrueHDObjectAudio`/`DTSXObjectAudio` et API `PictureInPictureSession`, `setLineArt`, `switchesAudioInPlace`, `upscaleYieldsToAtmos` présents | **PASSED** (présence lexicale) | P2 |
| ST-07 | Pins AetherEngine dans les wrappers | `Packages/AetherEngine*/Package.swift` | Lecture | Inspection des manifests | `exact: "7.87.0"` dans les deux | **PASSED** (inspection documentée, LOT-0.1-PREPARATION §3.1) | P1 |

## B. Tests unitaires de packages (six suites SPM)

Prérequis commun : Mac avec Xcode 27+ (toolchain Swift 6.1), réseau vers github.com pour la résolution des packages distants. Commande type : `swift test --package-path Packages/<Package>`. **Aucun de ces tests n'a été exécuté dans cette session.**

| ID | Objectif | Périmètre | Méthode | Résultat attendu | Statut | Pri |
|---|---|---|---|---|---|---|
| UT-01 | Suite EnglobeDCore | 45 fichiers de test (politiques live, pairing, EPG, cache, progression…) | `swift test --package-path Packages/EnglobeDCore` | Tous les tests passent | **READY** (commande préparée, non exécutée) | P1 |
| UT-02 | Suite StremioKit | 10 fichiers + 12 fixtures (catalogues, streams, TMDB, triage) | `swift test --package-path Packages/StremioKit` | Tous les tests passent | **READY** | P1 |
| UT-03 | Suite IPTVKit | 16 fichiers (M3U/XMLTV, index SQLite, anti-ban) | `swift test --package-path Packages/IPTVKit` | Tous les tests passent | **READY** | P1 |
| UT-04 | Suite TwitchKit | 8 fichiers (playlists HLS/Usher/proxy, recherche) | `swift test --package-path Packages/TwitchKit` | Tous les tests passent | **READY** | P1 |
| UT-05 | Suite YouTubeKit | 31 fichiers (résolution, politiques de lecture, DVR, captions) | `swift test --package-path Packages/YouTubeKit` | Tous les tests passent | **READY** | P1 |
| UT-06 | Suite YouTubeMusicKit | 31 fichiers dont 3 helpers + 6 fixtures (InnerTube simulé, files, parseurs) | `swift test --package-path Packages/YouTubeMusicKit` | Tous les tests passent | **READY** | P1 |
| UT-07 | Couverture Codemagic complète | `codemagic.yaml` | Ajout des suites YouTubeMusicKit et TwitchKit (LOT 0.3) | Six suites exécutées sur Codemagic | **BLOCKED** (LOT 0.3 non fait — 4/6 actuellement) | P1 |

## C. Tests d'intégration

| ID | Objectif | Périmètre | Prérequis | Méthode | Résultat attendu | Statut | Pri |
|---|---|---|---|---|---|---|---|
| IT-01 | Résolution des dépendances locales croisées | StremioKit→YouTubeKit, YouTubeMusicKit→YouTubeKit | Mac + réseau | `swift test` des deux suites dépendantes | Résolution sans erreur | **READY** (couvert par UT-02/UT-06) | P2 |
| IT-02 | Résolution des dépendances distantes AetherEngine | Wrappers → AetherEngine 7.87.0 + transitives (FFmpegBuild, LibDovi, LibTrueHD, SMBClient) | Mac + réseau | `swift package resolve` dans un wrapper, inspection de `.build/` et du `Package.resolved` généré | Pin 7.87.0 respecté ; versions transitives consignées | **READY** (commande à ajouter au run LOT 0.2) | P1 |
| IT-03 | Intégration app ↔ packages via XcodeGen | `project.yml` → `EnglobeD.xcodeproj` | Mac + XcodeGen | `xcodegen generate --spec project.yml` puis `xcodebuild -list` | Projet généré, scheme `EnglobeD` et cible Top Shelf présents | **READY** | P1 |
| IT-04 | Pairing HTTP local de bout en bout | EnglobeDCore + app | Build app + deux appareils | Recette manuelle (QR/pairing LAN) | Appairage fonctionnel | **BLOCKED** (nécessite build + appareils) | P2 |

## D. Tests de compilation

| ID | Objectif | Périmètre | Prérequis | Méthode | Résultat attendu | Statut | Pri |
|---|---|---|---|---|---|---|---|
| BC-01 | Build app tvOS — variant AetherEngine par défaut | Cibles `EnglobeD` + `EnglobeDTopShelf`, wrapper Features | Mac, Xcode 27+, SDK tvOS 26.6 | `bash scripts/make-ipa.sh` | IPA produit, zéro erreur | **READY** (commande préparée, non exécutée) | P0 |
| BC-02 | Build app tvOS — variant Heights | Wrapper Heights (`TrueHDObjectAudio`/`DTSXObjectAudio`) | Idem | `HEIGHT_CHANNELS=on bash scripts/make-ipa.sh` | IPA produit, zéro erreur | **READY** | P1 |
| BC-03 | Type-check des 61 symboles et 25 options utilisés | `TV/Sources` contre AetherEngine 7.87.0 | Build BC-01 | Compilation elle-même | Aucune erreur de symbole/signature | **BLOCKED** (dépend de BC-01) | P0 |
| BC-04 | Compilation des six packages en contexte tvOS | Targets SPM résolues par le projet généré | Build BC-01 | Compilation elle-même | Aucune erreur | **BLOCKED** (dépend de BC-01) | P0 |
| BC-05 | Build CI sur le SHA exact | `.github/workflows/build-ipa.yml` | Run manuel `workflow_dispatch` sur `0e477c7` (ou SHA de la branche livrée) | Actions GitHub | Six suites + IPA verts sur le SHA exact | **READY** (workflow manuel documenté) | P0 |

## E. Tests du lecteur (AetherEngine 7.87.0)

Tous **BLOCKED** tant que BC-01/BC-02 ne sont pas réalisés ; la recette device est nécessaire en plus du build. Détail des scénarios en LOT-0.1-PREPARATION §9.

| ID | Objectif | Périmètre | Méthode | Résultat attendu | Statut | Pri |
|---|---|---|---|---|---|---|
| PL-01 | Démarrage/pause/reprise/stop VOD et HLS | Lecteur | Recette Apple TV | Lecture fluide sans erreur | **BLOCKED** (build + device) | P0 |
| PL-02 | Seek, live edge, DVR YouTube | Lecteur live/VOD | Recette Apple TV | Positionnements exacts | **BLOCKED** | P1 |
| PL-03 | Zapping IPTV et stabilité live | Profils `LiveStabilityProfile`, `liveJoinProfile`, `liveEdgeCushionSeconds` | Recette Apple TV | Zaps rapides sans eclipse prolongée | **BLOCKED** | P1 |
| PL-04 | Changement de piste audio (dont live) | `selectAudioTrack` | Recette Apple TV | Switch sans recreation visible | **BLOCKED** | P1 |
| PL-05 | Sous-titres externes + YouTube live captions ; absence de CEA-708 inattendus | `externalSubtitles`, changement de défaut CEA-708 amont | Recette Apple TV | Sélection correcte, pas de 708 parasites | **BLOCKED** | P1 |
| PL-06 | Audio Atmos/DTS:X (variant Heights) | `objectAudioRendering`, traits Heights | Build BC-02 + matériel compatible | Rendu objet sur receiver compatible | **BLOCKED** | P2 |
| PL-07 | HDR / Dolby Vision dont Profile 7 FEL | `DolbyVisionFelCurves`, `forceDolbyVisionOnNonDVDisplay` | Device + flux DV | Mapping correct, pas de scintillement | **BLOCKED** | P1 |
| PL-08 | Picture-in-Picture | `TVPictureInPicture`, `pictureInPictureActive` | Recette Apple TV | Entrée/sortie PiP et reprise correctes | **BLOCKED** | P2 |
| PL-09 | Reprise sur erreur réseau / reconnexion live | `PlayerView+Recovery.swift` | Recette Apple TV (réseau coupé) | Message + Retry + reprise automatiques | **BLOCKED** | P1 |
| PL-10 | Now Playing (commandes et métadonnées) | `setAudioNowPlayingInfo`, `setNowPlayingTrackCommands` | Recette Apple TV | Commandes Distance fonctionnelles | **BLOCKED** | P2 |

## F. Tests fonctionnels (par univers)

Tous **BLOCKED** (nécessitent un build installable). Périmètres issus de la roadmap PHASE 1.

| ID | Objectif | Périmètre | Statut | Pri |
|---|---|---|---|---|
| FN-01 | Recette Stremio : accueil, découverte, recherche, fiches, versions, sources, lecture, états vides/erreur | Univers Stremio | **BLOCKED** | P1 |
| FN-02 | Recette IPTV/Direct : import M3U/Xtream, guide XMLTV, favoris, zapping, listes volumineuses | Univers Direct | **BLOCKED** | P1 |
| FN-03 | Recette YouTube : recherche, navigation, pagination, lecture, erreurs d'auth | Univers YouTube | **BLOCKED** | P1 |
| FN-04 | Recette YouTube Music : navigation, recherche, albums/artistes/playlists, file d'attente, reprise | Univers Music | **BLOCKED** | P1 |
| FN-05 | Recette Twitch : navigation, démarrage de flux, erreurs/reconnexion, compte | Univers Twitch | **BLOCKED** | P2 |
| FN-06 | Fiabilité transversale : chargements, annulations, courses de requêtes, erreurs réseau, redaction des logs | Tous univers | **BLOCKED** | P2 |

## G. Tests UX/UI

Tous **BLOCKED** (rendu réel requis). Points de départ re-vérifiés statiquement dans LOT-0.1-PREPARATION §5.2.

| ID | Objectif | Périmètre | Statut | Pri |
|---|---|---|---|---|
| UX-01 | Focus Siri Remote : initial, déplacements, retour, restauration après modal | Tous écrans | **BLOCKED** | P1 |
| UX-02 | Lisibilité à distance et hiérarchie visuelle | Tous écrans | **BLOCKED** | P1 |
| UX-03 | Cohérence typographique (`EnglobedDesign.font` 317 appels vs `Theme.font` 18 exceptions) | Design System | **BLOCKED** (revue visuelle ; inventaire statique fait) | P2 |
| UX-04 | Styles de focus (`mediaFocus` 3 appels, `focusLift` 1 appel, exception violette Live TV) | Design System | **BLOCKED** (inventaire statique fait) | P2 |
| UX-05 | États chargement/vide/erreur et skeletons dupliqués | Tous univers | **BLOCKED** | P2 |
| UX-06 | Recherche Music : `TextField` custom vs composant système | YouTube Music | **BLOCKED** | P3 |
| UX-07 | Accessibilité : VoiceOver, Dynamic Type, Reduce Motion/Transparency, Increase Contrast | Tous écrans | **BLOCKED** | P1 |

## H. Tests sur Apple TV réel

Tous **BLOCKED** — aucun appareil ni build dans cette session. Checklist complète : LOT-0-1-PREPARATION §9 (navigation, interface, lecteur, accessibilité).

| ID | Objectif | Statut | Pri |
|---|---|---|---|
| DV-01 | Recette complète de la checklist §9 sur Apple TV physique avec l'IPA du SHA validé | **BLOCKED** | P0 |
| DV-02 | Recette du variant Heights (Atmos/DTS:X) sur matériel compatible | **BLOCKED** | P2 |
| DV-03 | Profilage Instruments (mémoire, fluidité, focus) avant toute affirmation de performance | **BLOCKED** | P3 |

## I. Tests de non-régression

| ID | Objectif | Périmètre | Méthode | Statut | Pri |
|---|---|---|---|---|---|
| NR-01 | Non-régression des six suites sur le SHA de migration | UT-01…UT-06 rejoués sur `0e477c7` | CI ou Mac | **READY** (dès qu'un Mac est disponible) | P0 |
| NR-02 | Non-régression lecteur 7.85.0 → 7.87.0 | PL-01…PL-10 comparés aux comportements attendus documentés dans `docs/validation.md` | Recette comparée | **BLOCKED** | P1 |
| NR-03 | Tests `makeLoadOptions()` / politiques lecteur | `PlayerView+Load.swift`, `PlayerView+VOD.swift`, `LiveStability.swift` | Tests unitaires dédiés à écrire (LOT 2.5) — aujourd'hui couverts indirectement par UT-01 (politiques pures) | **NOT_RUN** (tests dédiés absents, lot 2.5 à faire) | P2 |
| NR-04 | Parité de localisation à chaque changement de chaînes | ST-01 rejoué en CI | Déjà en CI (GHA/Bitrise) | **READY** | P2 |
| NR-05 | Absence de régression Codemagic | UT-07 | Après LOT 0.3 | **BLOCKED** | P1 |

---

## Synthèse des statuts

| Statut | Nombre | Commentaire |
|---|---|---|
| **PASSED** | 7 | Uniquement des contrôles statiques réellement exécutés (section A) — **aucun test Swift, aucun build** |
| **READY** | 15 | Commandes préparées et vérifiées contre les fichiers réels, à exécuter sur Mac |
| **BLOCKED** | 24 | Dépendent d'un build, d'un appareil Apple TV ou d'un lot antérieur (0.2, 0.3, 2.5) |
| **NOT_RUN** | 1 | Tests lecteur dédiés absents (LOT 2.5) |
| **FAILED** | 0 | — |
| **NOT_APPLICABLE** | 0 | — |

**Conclusion de la matrice :** la migration 7.87.0 reste **non validée**. Le chemin critique est : BC-01/BC-02 + UT-01…UT-06 sur Mac (LOT 0.2) → DV-01 (LOT 0.4). Aucune case `PASSED` ne doit être cochée sans exécution réelle consignée dans `docs/validation.md`.
