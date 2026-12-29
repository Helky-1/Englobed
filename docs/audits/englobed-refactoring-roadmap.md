# EnglobeD — Roadmap de refactorisation

- **Date** : 29 décembre 2026
- **Commit de référence** : `e8a64b482f2e2568569c0e9799d6c465befcf3ff` (branche `main`)
- **Principe directeur** : faire converger l'existant, ne pas réécrire. Chaque lot est autonome, livrable et recettable. Aucune nouvelle fonctionnalité. Les décisions produit non négociables (pas de hero accueil Stremio, pas de profils locaux, pas d'accueil consolidé, conservation des spécificités par univers) sont respectées.
- **Rappel des gates** : d'après `docs/validation.md`, la quasi-totalité des lots R2–R13 est documentée « non compilée, non testée, non recettée ». La Phase 0 est donc un prérequis absolu, pas une formalité.

---

## Phase 0 — Fiabilisation de l'environnement

**Objectif** : établir une base de vérité validée avant toute modification.

| Lot | Contenu | Fichiers concernés | Complexité | Critères d'acceptation |
| --- | --- | --- | --- | --- |
| 0.1 | Exécuter le workflow « Build IPA » (six suites de tests + parité localisation + build IPA) sur le SHA `e8a64b4` | CI GitHub Actions | Faible | Run vert consigné dans `docs/validation.md` |
| 0.2 | Corriger uniquement les erreurs de build/test éventuelles | Selon erreurs | Faible à élevée | Six suites vertes sur le SHA corrigé |
| 0.3 | Recette Apple TV de la checklist existante (`docs/validation.md`) : focus, navigation, lecture, états | Device | Moyenne | Résultats datés consignés ; bloqueurs identifiés |
| 0.4 | Prendre les captures « après refonte partielle » de chaque écran principal | Device + `docs/screenshots/` | Faible | Référentiel visuel à jour |
| 0.5 | Mettre à jour `README.md` (commit de référence `c2d2045` dépassé) et `docs/validation.md` | Documentation | Faible | Documentation alignée sur `main` réel |

**Dépendances** : aucune. **Bloque tout lot ultérieur.**

## Phase 1 — Fondations UX/UI (convergence du Design System)

**Objectif** : un seul socle de tokens, de focus et d'états. Ces lots ne changent pas la structure des écrans, seulement leur socle visuel.

| Lot | Contenu | Fichiers concernés | Dépendances | Risques | Complexité | Critères d'acceptation |
| --- | --- | --- | --- | --- | --- | --- |
| 1.1 | Supprimer le code mort de navigation (`RailEntry`, `TopTab`, `ComingSoonView` si inutilisé) et arbitrer le réglage Rail/Top bar | `Shell.swift`, `SettingsView+Interface.swift` | 0.1–0.3 | Faible (code mort présumé) | Faible | Compilation verte ; `-rn "RailEntry\|TopTab"` → 0 hors documentation |
| 1.2 | Migrer `ContentState.swift` intégralement vers `Design` (corrige DS-05, violation W8) | `ContentState.swift` | 0.1 | Faible | Faible | `grep "Theme\." ContentState.swift` → 0 ; recette états Stremio/IPTV/Twitch |
| 1.3 | Migrer les 35 appels `Theme.font` restants vers `Design.font` | Fichiers identifiés par `grep -rln "Theme\.font"` | 1.2 | Moyen (rendu typographique) | Moyenne | `grep -rn "Theme\.font"` → 0 ; recette Dynamic Type |
| 1.4 | Unifier le focus : migrer `MediaFocusStyle`, `EnglobedFocusStyle`/`focusLift`, `FocusRing`, `MediaTextFieldStyle` vers le rendu blanc `RefONTECommandButtonStyle` ; supprimer les anciens (corrige DS-02) | `DesignSystem/MediaFocusStyle.swift`, `EnglobedFocusStyle.swift`, `MediaTextFieldStyle.swift`, `MediaCardStyle.swift`, `Motion.swift`, `Theme+Styles.swift` + usages | 1.3 | Élevé (focus = cœur de l'expérience tvOS) | Élevée | Un seul rendu de focus ; recette Siri Remote complète (T7/T9) |
| 1.5 | Unifier le verre : migrer les `.regularMaterial` directs (`MusicNowPlayingTransportView.swift:78`, `MusicMiniPlayerView.swift:108`) vers `englobedGlass` ; inventorier et supprimer `EnglobedGlassSurface` (corrige DS-04) | Fichiers listés + usages d'`EnglobedGlassSurface` | 0.1 | Moyen | Moyenne | `grep -rn "regularMaterial\|ultraThinMaterial"` → uniquement `RefonteGlassModifier.swift` ; recette Reduce Transparency |
| 1.6 | Unifier les états de contenu : désigner la vue cible, porter le skeleton différé (180 ms) et le focus retry automatique, migrer les usages, supprimer `ContentStateView`/`MediaContentStateView` et les skeletons/états dupliqués (corrige DS-03) | `ContentState.swift`, `DesignSystem/EnglobedContentStateView.swift`, `MediaContentStateView.swift`, `EnglobedSkeletonView.swift`, `MediaLoadingView.swift`, `RefonteSkeletonGrid.swift`, `EnglobedMessageStateView.swift`, `MediaEmptyStateView.swift`, `MediaErrorView.swift`, `MediaNoticeView.swift` + usages | 1.2, 1.3 | Moyen | Élevée | Une seule vue d'état par besoin ; recette des 5 phases sur chaque univers |
| 1.7 | Migrer le `.sheet` YouTube restant vers `fullScreenCover` avec restauration du focus (corrige TVOS-01) | `YouTubeItemMenuModifier.swift` | 0.3 | Faible | Faible | `grep -rn "\.sheet"` → 0 ; recette menu long press |
| 1.8 | Corriger `.task` sans `id` (`Places.swift:149`) et trier les closures `Task { }` liées au cycle de vie (corrige TECH-03) | `Places.swift` + tri des 220 closures | 0.1 | Faible | Moyenne | `grep` `.task` sans id → 0 |
| 1.9 | Découper `PlayerView+Lifecycle.swift` (690 l.) et `ImageCache.swift` (507 l.) en extensions, sans changement de logique (corrige TECH-01) | Fichiers concernés | 0.1, 0.2 | Moyen (fichiers critiques lecteur) | Moyenne | Max < 500 lignes ; tests lecteur inchangés |

**Tests nécessaires en Phase 1** : six suites Swift après chaque lot ; recette device du focus et des états après 1.4 et 1.6 ; recette Reduce Transparency/Reduce Motion/Dynamic Type après 1.3–1.5.

## Phase 2 — Stabilisation des pages par univers

**Objectif** : corriger les bugs confirmés et les incohérences propres à chaque univers, dans l'ordre de risque décroissant. Un univers est migré en entier (W8).

| Lot | Univers | Contenu | Fichiers concernés | Dépendances | Risques | Complexité | Critères d'acceptation |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 2.1 | Shell | Finaliser la convergence du shell (overlays de sortie/deep link encore en `SoftPillStyle`/`Theme.font`), arbitrer `preventAccidentalExit` (UX-02) | `MainViewContent.swift`, `Shell.swift`, `Preferences.swift` | 1.1–1.4 | Faible | Faible | Shell 100 % Design ; arbitrage exit documenté |
| 2.2 | Lecteur | Aligner les panneaux et le chrome sur les tokens unifiés ; traiter les fichiers proches de 500 l. ; recetter T16 (seuil 2 s) et T13 (gestes) | `PlayerScreen+*.swift`, `PlayerView+*.swift`, `PlayerWaitingOverlay.swift`, `PressHold.swift`, `SwipeScrub.swift` | Phase 1, 0.3 | **Élevé** (lecture = cœur produit) | Élevée | Recette lecture VOD/live/DVR/YouTube/Twitch complète ; aucun changement de logique de lecture |
| 2.3 | Stremio | Vérification post-migration R4 : accueil sans hero, fiche, versions, recherche ; correction des écarts restants | `Home*.swift`, `DetailView*.swift`, `Versions*.swift`, `SearchView*.swift`, `DiscoverView*.swift`, `CatalogBrowseView.swift`, `FavouritesView.swift` | Phase 1 | Moyen | Moyenne | Recette Stremio complète (30 cartes rapides, focus, titres longs) |
| 2.4 | IPTV | Vérification post-migration R8 : grille, guide UIKit, zapping ; recetter catalogue massif ; ne pas toucher à la logique perf | `LiveTV*.swift`, `GuideUIKit*.swift`, `ZapBanner*.swift`, `PlayerChannelBrowser*.swift` | Phase 1 | Moyen | Moyenne | Recette IPTV : fluidité catalogue massif, aucun EPG supplémentaire, focus guide |
| 2.5 | Twitch | Vérification post-migration R9 : lisibilité chat (T4, 23 pt min), états, liaison ; respecter la contrainte « ne pas toucher Twitch » (compilation/crash uniquement) | `TwitchLiveView.swift`, `TwitchChatOverlay.swift`, `TwitchLinkView.swift` | Phase 1 | Moyen | Faible à moyenne | Recette Twitch : chat lisible au pavé, Device Flow, lecture en un clic |
| 2.6 | YouTube | Résorber le double chemin legacy/roadmap (UX-01) après recette ; unifier les layouts | `YouTube*.swift` (~60 fichiers) | Phase 1, 0.3, arbitrage produit | Élevé (46 occurrences) | Élevée | `YouTubePresentationMode` supprimé ; recette YouTube complète |
| 2.7 | YouTube Music | Aligner la recherche sur le pattern système ou documenter l'exception (TVOS-02) ; résorber les doublons paroles (`MusicLyricsView`/`MusicRoadmapLyricsView`) ; legacy Now Playing/header | `Music*.swift` (~50 fichiers) | Phase 1, 2.6 (pattern commun) | Moyen | Moyenne | Recette Music complète : transport, file, mini-lecteur, paroles, arrière-plan |
| 2.8 | Réglages | Vérification post-R10 : 11 pages, listes système, QR, diagnostic ; retirer ou réactiver les réglages sans effet | `Settings*.swift` | Phase 1 | Faible | Faible | Chaque réglage existant présent et fonctionnel ; recette des 11 pages |

**Tests nécessaires en Phase 2** : six suites après chaque lot ; recette device complète de l'univers traité avant de passer au suivant ; tests de non-régression transverse (le lecteur et le shell sont partagés par tous les univers).

## Phase 3 — Finitions

**Objectif** : cohérence globale, accessibilité, performance, suppression des derniers vestiges.

| Lot | Contenu | Fichiers concernés | Dépendances | Risques | Complexité | Critères d'acceptation |
| --- | --- | --- | --- | --- | --- | --- |
| 3.1 | Suppression des alias `Theme`/`MediaTheme` et des fichiers de tokens absorbés | `Theme.swift`, `DesignSystem/MediaTheme.swift`, `EnglobedTheme.swift` (résiduel), `EnglobedMetrics.swift`, `EnglobedColorTokens.swift`, `EnglobedTypography.swift` | Phase 2 complète | Moyen | Moyenne | Compilation verte sans alias ; un seul espace de noms |
| 3.2 | Retrait d'Inter et d'`OFL.txt` | `TV/Fonts/`, `EnglobedTheme.swift` (résiduel), projet Xcode | 3.1 + **accord explicite du décideur** (condition R11/R13 documentée) | Moyen (rendu global) | Faible | Plus aucune référence Inter ; recette typographique validée |
| 3.3 | Accessibilité : recette Dynamic Type extrême, VoiceOver, Increase Contrast, Reduce Motion/Transparency, Mode Allégé sur tous les univers | Transverse | Phase 2 | Faible | Moyenne | Checklist T4/T5/T23/T24/T25 validée sur device |
| 3.4 | Performance : mesures catalogue IPTV massif, mémoire, prefetch images, thermal state | `LiveTV*.swift`, `ImageCache.swift`, `PerformanceProfile` | 0.3 | Faible | Moyenne | Mesures consignées ; paliers image respectés (512/256) |
| 3.5 | Harmonisation des animations (durées/courbes via `Motion` et `Design.animation`) | `Motion.swift`, composants | Phase 1 | Faible | Faible | Durées 200–300 ms, aucune animation décorative en Reduce Motion |
| 3.6 | Revue documentaire finale : `README.md`, `docs/validation.md`, `docs/README.md`, suppression des archives devenues fausses | `docs/` | Tous | Faible | Faible | Documentation = état réel validé |

## Phase 4 — Préparation d'une future réflexion sur l'accueil consolidé

**Uniquement après validation complète des Phases 0–3 et sur instruction explicite du décideur.**

Aucun développement dans le cadre de cette roadmap. Le livrable de cette phase est au maximum un **document d'analyse** (pas de code) : état des lieux de l'existant, options d'organisation, impacts sur les univers. Rappel des contraintes produit : pas de hero principal, « Continuer à regarder » conservé sans duplication, spécificité de chaque univers préservée.

---

## Ordre d'exécution et dépendances (synthèse)

```
Phase 0 (fiabilisation)
   │
   ├── 0.1 CI sur SHA courant ── 0.2 corrections build ── 0.3 recette device ── 0.4 captures ── 0.5 doc
   │
   ▼
Phase 1 (fondations DS) — ordre impose par les dépendances techniques
   │
   ├── 1.1 code mort shell ── 1.2 ContentState ── 1.3 Theme.font ── 1.4 focus ── 1.5 verre
   │                                                    │
   ├── 1.6 états (après 1.2+1.3) ── 1.7 sheet ── 1.8 task ── 1.9 découpage 500 l.
   │
   ▼
Phase 2 (pages par univers) — 2.1 shell d'abord (partagé), puis 2.2 lecteur (partagé, à haut risque),
   │   puis univers en ordre de risque : 2.3 Stremio, 2.4 IPTV, 2.5 Twitch, 2.6 YouTube, 2.7 Music, 2.8 Réglages
   │
   ▼
Phase 3 (finitions) — 3.1 alias ── 3.2 Inter (accord décideur) ── 3.3 a11y ── 3.4 perf ── 3.5 animations ── 3.6 doc
   │
   ▼
Phase 4 (document d'analyse accueil consolidé, sur instruction explicite uniquement)
```

**Dépendances critiques** :
- Rien ne commence sans Phase 0 (aucune preuve de build sur le SHA courant).
- 1.4 (focus) dépend de 1.3 (typographie) car les deux changent le rendu des mêmes composants.
- 2.2 (lecteur) et 2.1 (shell) précèdent les univers car ils sont transverses.
- 2.6 (YouTube legacy) nécessite une recette device préalable (0.3) et un arbitrage produit.
- 3.2 (Inter) nécessite l'accord explicite du décideur — condition documentée existante.

## Points nécessitant impérativement une validation sur Apple TV

1. **Phase 0.3** : recette initiale complète — sans elle, aucun « confirmé » device n'existe.
2. **Lot 1.4** : unification du focus — le focus est le cœur de l'expérience Siri Remote ; chaque écran doit être recetté.
3. **Lot 1.5** : verre tvOS 26 vs repli tvOS 18 vs Reduce Transparency.
4. **Lot 2.2** : lecteur — VOD, live, DVR, YouTube, Twitch, zapping, reprise, sous-titres, skip.
5. **Lot 2.4** : IPTV — fluidité d'un catalogue de milliers de chaînes, guide UIKit, zapping.
6. **Lot 2.6/2.7** : suppression des parcours legacy YouTube/Music.
7. **Lot 3.3** : accessibilité complète (Dynamic Type extrême, VoiceOver, contrastes).
8. **Lot 3.4** : mesures de performance réelles (mémoire, thermal, prefetch).

## Informations non vérifiées dans cet audit

- Compilation et tests du commit `e8a64b4` (outils absents du sandbox).
- Comportement réel du focus, du rendu et des animations sur Apple TV.
- Usages exacts de certains composants (`EnglobedGlassSurface`, `MediaButtonStyle`, `MetaLine`, `PlaybackProgressBar`) — comptages non exhaustifs.
- Présence effective des statistiques Music (LOT 11) sur `main` — la documentation les décrit sur une branche séparée.
- État post-R9 du chat Twitch (lisibilité 23 pt) et post-R7 du seuil de spinner 2 s — constats R1 non revérifiés ligne par ligne.
- Contenu exact des fichiers non lus (inventaire complet en annexe `englobed-screen-inventory.md`).
