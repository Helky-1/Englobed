# Registre des risques et validations différées

> **Document central de la stratégie « validation différée » (roadmap v1.1)**<br>
> **Date de création :** 30 décembre 2026<br>
> **Base :** `main` @ `5dff32e` (docs uniquement ; HEAD applicatif inchangé : `0e477c7`)<br>
> **Alimentation :** obligatoire à chaque lot (fichiers modifiés, dépendances impactées, risques de compilation, risques fonctionnels, tests nécessaires, vérifications reportées).<br>
> **Revue :** avant l'entrée en Phase 6 et à chaque correction de la Phase 6.
>
> **Règles :** aucun élément n'est déclaré validé sans preuve d'exécution. `IMPLEMENTED` ne devient jamais `PASSED` automatiquement. Priorités : **P0** bloquant pour la livraison · **P1** critique · **P2** important · **P3** amélioration.

---

## 1. Risques structurels liés à l'absence de compilation

| ID | Pri | Risque | Lots impactés | Condition de résolution | Statut |
|---|---|---|---|---|---|
| RS-01 | **P0** | **Dette de validation cumulative** : chaque lot `IMPLEMENTED` sans compilation augmente la surface d'erreurs découverts tardivement en Phase 6 | Tous les lots de dev | Phase 6, étapes 3 à 7 ; lots petits et réversibles en attendant | Ouvert |
| RS-02 | **P0** | **Erreurs de type/syntaxe non détectées** : type-check Swift, signatures SDK tvOS 26.6, initialiseurs memberwise, diagnostics de concurrence (mode Swift 5 + StrictConcurrency targeted) | Tout changement Swift | Phase 6, étape 3 (compilation de toutes les variantes) | Ouvert |
| RS-03 | **P1** | **Compatibilité AetherEngine vérifiée lexicalement seulement** : 61 symboles `engine.*` et 25 options `LoadOptions` présents dans le tag 7.87.0, mais signatures non re-vérifiées déclaration par déclaration dans cette session | Lecteur, LOT 5.2 | Phase 6, étape 3 ; diff de déclarations documenté dans `docs/validation.md` (30 déc. 2026) | Ouvert |
| RS-04 | **P1** | **Tests écrits mais jamais exécutés** : les nouveaux tests peuvent eux-mêmes contenir des erreurs (fixtures, mocks, assertions) et échouer en Phase 6 | LOT 2.5, 5.4, tout lot ajoutant des tests | Phase 6, étapes 4 et 6 ; revue statique des tests à chaque écriture | Ouvert |
| RS-05 | **P1** | **Refactorings sans filet** : découpages de fichiers (LOT 2.2) et mutualisations (LOT 2.3/3.5) sans compilation peuvent casser des références croisées invisibles à la revue lexicale | LOT 2.2, 2.3, 3.5 | Phase 6, étapes 3 et 7 ; découper en sous-étapes relues | Ouvert |
| RS-06 | **P2** | **Rendu SwiftUI et focus non observables** : Liquid Glass, clipping, focus engine, Dynamic Type, VoiceOver | Phases 3 et 4 | Phase 6, étapes 9 et 10 (recette device) | Ouvert |
| RS-07 | **P2** | **Dépendances transitives flottantes** : absence de `Package.resolved` — versions FFmpegBuild/LibDovi/LibTrueHD résolues au build, non reproductibles à date | Builds, LOT 2.4 | Arbitrage LOT 2.4 puis Phase 6, étape 2 | Ouvert |
| RS-08 | **P2** | **Dérive documentaire** : l'état réel d'avancement est dispersé entre la roadmap, `docs/validation.md` et les archives de refonte | Pilotage | Journal v1.1 (roadmap §7) + revue du présent registre à chaque lot | Partiellement traité (journal v1.1) |

## 2. Problèmes potentiels identifiés (constats vérifiés)

| ID | Pri | Constats (fichier / preuve) | Impact potentiel | Condition de résolution | Statut |
|---|---|---|---|---|---|
| RP-01 | **P1** | `codemagic.yaml` ne lance que 4 des 6 suites (manquent YouTubeMusicKit et TwitchKit) — confirmé LOT 0.1 | Régressions non détectées sur Codemagic | LOT 0.3 — **reporté** (accès CI indisponible, décision utilisateur 30 déc. 2026) ; non bloquant | Reporté — à réévaluer ultérieurement |
| RP-02 | **P1** | HEAD applicatif `0e477c7` (AetherEngine 7.87.0) sans aucune preuve de build/test/recette | Livraison sur base non validée | Phase 6, étapes 3 à 9 | Ouvert — reporté Phase 6 |
| RP-03 | **P2** | `.github/workflows/build-ipa.yml` en `workflow_dispatch` uniquement | Pas de CI automatique sur push/PR ; SHA non compilés silencieusement | LOT 0.3 — **reporté** avec RP-01 (accès CI indisponible) ; non bloquant | Reporté — à réévaluer ultérieurement |
| RP-04 | **P2** | `README.md:9` référence le commit obsolète `c2d2045` (27 déc. 2026) | Documentation d'état trompeuse | Lot documentaire dédié ou LOT 0.3 | Ouvert |
| RP-05 | **P2** | `Package.resolved` absent du dépôt (confirmé LOT 0.1) | Builds non reproductibles ; version FFmpeg liée inconnue à l'avance | LOT 2.4 (décision) + Phase 6 étape 2 | Ouvert |
| RP-06 | **P3** | `enabledOptionalComponents` exposé par les wrappers AetherEngine mais inutilisé (l'app interroge `AetherEngine.OptionalComponent` directement) | API de wrapper morte | LOT 5.2 ou nettoyage dédié | Ouvert |
| RP-07 | **P3** | Comptages focus de la roadmap §2.5 périmés (3 `mediaFocus` / 1 `focusLift` réels vs 5 / 2 annoncés) — recomptés LOT 0.1 | Pilotage sur chiffres faux | Corrigé dans le journal v1.1 ; §2.5 reste une archive d'audit | Traité (journal) |
| RP-08 | **P3** | Six fichiers > 500 lignes (`CatalogServiceLive.swift` 739, `StremioKitTests.swift` 737, `XMLTVParser.swift` 659, `YouTubeResolverTests.swift` 542, `YouTubeResolver.swift` 538, `XtreamClient.swift` 516) | Complexité, revue difficile | LOT 2.2 (après 2.5) | Ouvert |
| RP-09 | **P2** | Tests `makeLoadOptions()` / configuration lecteur absents ou insuffisants (confirmé LOT 0.1) | Régressions lecteur non détectables automatiquement | LOT 2.5 | Ouvert |
| RP-10 | **P2** | Convergence YouTube `IMPLEMENTED` statiquement mais gate de sortie non levé (`docs/validation.md`) | Chemins dupliqués encore présents ; suppression d'anciens chemins non arbitrée | Phase 6 (parité, tests, recette) + arbitrage utilisateur | Ouvert |
| RP-11 | **P2** | `MediaTheme.swift` : 30 tokens dormants sur 35 déclarés ; seuls 5 tokens focus actifs (constat D1 du LOT 3.1, comptage rectifié) | Code mort ; double source de valeurs (échelle de texte différente de `EnglobedDesign`) | **A1 exécuté dans le LOT 3.3** : 30 tokens supprimés après vérification repo-wide (zéro référence restante) ; 5 tokens focus conservés en délégation | `IMPLEMENTED` + `STATICALLY_REVIEWED` — compilation `NOT_RUN` (Phase 6) |
| RP-12 | **P2** | Tokens de focus fragmentés : 4 sources d'ombres, scales 1.05/1.06/1.08/1.03, anneaux 4.5/3 vs 4/4 vs 3 (constats D8–D11 du LOT 3.1) ; réserves 96/16 **requalifiées** : rôles fonctionnels distincts documentés (rail `EpisodeRail.swift:27` vs padding local `YouTubeSectionPicker.swift:34`) — D10 reclassé, plus une incohérence | Rendu de focus non garanti homogène ; régressions visuelles difficiles à détecter sans recette | **A2 exécuté dans le LOT 3.3** : valeurs centralisées dans `EnglobedMetrics` (variantes media/commande/rail/direct), délégations à valeur strictement identique vérifiées par table de comparaison ; aucun consommateur modifié | Statiquement fait — rendu `NOT_RUN` jusqu'en Phase 6 |
| RP-13 | **P1** | Comptage initial erroné : les « 18 `Theme.font` » sont des appels UIKit `GuideUIKitTheme.font` ; zéro `Theme.font` SwiftUI (constat D15 du LOT 3.1) | Cadrage du LOT 3.2 fondé sur une prémisse fausse | **A6 exécuté dans le LOT 3.2** : frontière SwiftUI/UIKit/sous-titres documentée (`design-system-foundation.md`), inventaire livrée (`design-system-typography-lot-3-2.md`) | `IMPLEMENTED` + `STATICALLY_REVIEWED` — rendu `NOT_RUN` (Phase 6) |
| RP-15 | **P3** | Deux tailles de police en dur dans le contexte Direct : `LiveTV+CategoryMenu.swift:66` (27 pt semibold, noms de catégories) et `LiveTV+Card.swift:209` (20 pt, badge provider — **incohérence intra-ligne** avec le token `.caption2` utilisé pour l'horaire voisin) ; taille fixe ne suivant pas Dynamic Type (inventaire LOT 3.2) | Incohérence de namespace visible ; comportement Dynamic Type à vérifier | Sous-lot ultérieur avec recette visuelle Phase 6 : tokeniser dans `LiveTVStyle` sous rôles nommés et arbitrer le rendu cible du badge provider ; **signalé sans correction dans LOT 3.2** (cible non incontestable sans recette) | Ouvert — signalé, correction différée |
| RP-16 | **P2** | Styles boutons dormants : `MediaRowStyle` (zéro consommateur) et `MediaMenuRowStyle` + alias `MusicSongMenuRowStyle` (alias sans consommateur) — vérifié repo-wide tous fichiers (LOT 3.4, B1/B2) ; divergence documentation/code corrigée dans `design-system-components.md` §3 (B3 : `YouTubeItemMenuView` utilise `ListRow`) | Code mort ; documentation qui surestimait la couverture | **A8 exécuté (30/12/2026)** : 3 fichiers supprimés après vérifications concluantes (zéro référence Swift, internal, hors Packages, inclusion Xcode par dossier) ; archives historiques `docs/refonte-*` inchangées par convention. **Résidu :** case `.row` de `MediaFocusStyle.Kind` sans appelant — conservé par précaution, à évaluer en Phase 6 | `IMPLEMENTED` + `STATICALLY_REVIEWED` — compilation `NOT_RUN` (Phase 6) |
| RP-17 | **P3** | États de boutons hétérogènes : pressé 0.72/0.8/0.85/scale 0.98 en dur dans 4 styles ; désactivé grisé par un seul style (`RefonteCommandButtonBody` 0.55/0.38), les autres ne lisent pas l'environnement `isEnabled` (LOT 3.4, B6/B7) | Feedback télécommande non uniforme ; accessibilité du disabled à vérifier | **A10 reporté** (décision utilisateur 30/12/2026) : déféré à A5 + validations visuelles Phase 6 ; aucun état visuel modifié dans LOT 3.4 | Ouvert — reporté (A5 + Phase 6) |
| RP-18 | **P3** | Duplications dans le contexte Direct : focusFill/scale/animation répétés entre `LiveTVChromeButtonStyle` et `LiveTVCardFocusStyle` (B4) ; `enum Shape` déclaré deux fois (B5) (LOT 3.4) | Dette de maintenance dans l'univers le plus sensible | **A9 exécuté (30/12/2026)** : helpers `focusFill`/`focusScaleValue` mutualisés dans `LiveTVStyle.swift`, expressions et valeurs strictement identiques, animations laissées aux call sites, spécificités Direct séparées ; **B5 non mutualisé** (recommandation validée) | `IMPLEMENTED` + `STATICALLY_REVIEWED` — recette Direct `NOT_RUN` (Phase 6) |
| RP-19 | **P2** | `MediaEmptyStateView` duplique partiellement `EnglobedMessageStateView(kind: .empty)` sans actions, avec des différences de rendu réelles (padding, focusScope, a11y) — 1 consommateur externe `MusicNowPlayingStateView.swift:26` (LOT 3.5, C1) | Deux présentations d'état vide aux comportements proches mais non identiques | **Arbitrage A11 proposé** : migrer le consommateur vers `EnglobedMessageStateView` puis supprimer `MediaEmptyStateView`, avec recette visuelle Phase 6 | Ouvert — arbitrage A11 en attente |
| RP-20 | **P2** | 3 vues d'erreur inline : `MediaErrorView` (carte + `MediaButtonStyle`, 1 consommateur `SearchView+Results.swift:56`), `YouTubeInlineErrorView` et `MusicQueueErrorView` (wrappers `ListRow` quasi identiques, offline/focus binding) (LOT 3.5, C2) | Présentations d'erreur inline non unifiées | **Arbitrage A12 proposé** : unifier sur `ListRow` à options ou documenter les variantes ; recette visuelle Phase 6 | Ouvert — arbitrage A12 en attente |
| RP-21 | **P2** | 2 barres de progression aux contrats divergents : `RefonteProgressBar` (0…1, GeometryReader, a11y hidden, 12 consommateurs, tokens) vs `PlaybackProgressBar` (0…100, scaleEffect, a11y value, 1 consommateur `SeasonPosterPicker.swift:45`, opacités de piste en dur liées à A5) (LOT 3.5, C3) | Contrats de progression incompatibles ; double maintenance | **Arbitrage A13 proposé** : contrat unique (0…1 + scaleEffect + a11y value + tokens) avec recette visuelle ; lié à A5 | Ouvert — arbitrage A13 en attente |
| RP-22 | **P3** | Constats mineurs LOT 3.5 : `TwitchLoadingView` réimplémente le pattern shelf de `SkeletonRow` (univers Twitch soumis à restriction — ne pas toucher sans arbitrage explicite) (C4) ; tailles d'icônes d'état en dur avec divergence 32/34 (C5) ; `ContentState.swift` mêle reachability/skeletons/helper de phase → territoire LOT 2.2 (C6) | Dette mineure de cohérence et d'organisation | C4 : documenté, arbitrage futur avec restriction Twitch ; C5 : micro-lot de tokenisation (avec A11/A12 ou séparé) ; C6 : traité en LOT 2.2 | Ouvert — documenté |
| RP-14 | **P2** | Deux échelles de durées d'animation coexistent : `Motion` (0.15/0.25/0.4) vs `EnglobedDesign+Motion` (0.2/0.25/0.3), contradiction avec le commentaire « toute animation UI passe par ici » (constat D12 du LOT 3.1) ; la durée de focus 0.18 en dur dans `MediaFocusStyle` est traitée dans le LOT 3.3 | Animations non unifiées ; dette de cohérence | Lot ultérieur dédié (hors périmètre LOT 3.3) ; arbitrage des valeurs cibles puis recette Phase 6 | Ouvert — à planifier |

## 3. Validations reportées à la Phase 6

Toutes ces validations sont `NOT_RUN` ou `BLOCKED` à date. Aucune ne peut être cochée sans exécution réelle consignée dans `docs/validation.md`.

| ID | Pri | Validation reportée | Lots concernés | Étape Phase 6 | Statut |
|---|---|---|---|---|---|
| VD-01 | **P0** | Compilation app + Top Shelf, variant AetherEngine par défaut | Tous | 3 | `BLOCKED` (pas de Xcode) |
| VD-02 | **P1** | Compilation variant `HEIGHT_CHANNELS=on` (TrueHD Atmos / DTS:X) | Lecteur, 5.2 | 3 | `BLOCKED` |
| VD-03 | **P0** | Exécution des six suites de tests SPM + parité localisation | 5.4, tous | 4 | `BLOCKED` |
| VD-04 | **P0** | Type-check des 61 symboles `engine.*` et 25 options `LoadOptions` | Lecteur | 3 | `BLOCKED` |
| VD-05 | **P1** | Recette lecteur AetherEngine 7.87.0 : HLS/IPTV, zapping, seek, audio, sous-titres (dont absence de CEA-708 inattendus), HDR/Dolby Vision FEL, PiP, reprise sur erreur, Now Playing | 0.4, 1.x, 4.5 | 9 | `BLOCKED` (checklist prête : `LOT-0.1-PREPARATION.md` §9) |
| VD-06 | **P1** | Recettes fonctionnelles Stremio, Direct/IPTV, YouTube, YouTube Music, Twitch | 1.1 à 1.5 | 8 | `BLOCKED` |
| VD-07 | **P1** | Vérifications UX/UI : focus Siri Remote, lisibilité à distance, états chargement/vide/erreur, captures avant/après | 3.x, 4.x | 10 | `BLOCKED` |
| VD-08 | **P1** | Accessibilité réelle : VoiceOver, Dynamic Type, Reduce Motion/Transparency, Increase Contrast | 4.8, 3.x | 9–10 | `BLOCKED` |
| VD-09 | **P2** | Audio Atmos/DTS:X sur matériel compatible (variant Heights) | 0.4, 5.2 | 9 | `BLOCKED` |
| VD-10 | **P2** | Mesures de performance (Instruments) avant toute optimisation | 5.1 | 9–10 | `BLOCKED` |
| VD-11 | **P2** | Résolution effective des dépendances transitives et consignation des versions liées | 2.4 | 2 | `BLOCKED` |
| VD-12 | **P0** | Génération et vérification de l'IPA finale (versioning, secrets hors dépôt, signature) | Livraison | 11 | `BLOCKED` |

## 4. Règles de tenue

1. **À chaque lot** : ajouter ou mettre à jour les lignes concernées (§1 à §3) dans le compte rendu du lot ; un lot sans mise à jour du registre est incomplet.
2. **Changement de statut** : une ligne ne passe à « Résolu » que sur preuve (commande, résultat, date, SHA) consignée dans `docs/validation.md`.
3. **Avant la Phase 6** : revue complète du registre avec l'utilisateur ; arbitrage des P0/P1 ouverts.
4. **Pendant la Phase 6** : chaque correction met à jour le registre et `docs/validation.md` ; aucun déploiement tant qu'un P0/P1 reste ouvert.
5. **Historique** : ne jamais supprimer une ligne ; la clore avec la preuve et la date.
