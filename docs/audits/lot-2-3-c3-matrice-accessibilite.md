# LOT 2.3 — C3 · Matrice d'accessibilité des états UI mutualisés

> **Livrable documentaire du sous-lot C3 (LOT 2.3 « Mutualisation des états UI »)**<br>
> **Date :** 30 décembre 2026<br>
> **Base :** `main` @ `d7eabe5` (branche `vibe/lot-2-3-c3-ee7a97`)<br>
> **Statut :** `IMPLEMENTED` (documentaire) + `STATICALLY_REVIEWED` + `NOT_RUN` (recette Apple TV)<br>
> **Méthode :** revue statique du code uniquement. Aucune compilation, aucun test exécuté, aucune recette device. Chaque ligne est marquée `CONFIRMÉ_code` (vérifié dans le source), `ÉCART` (divergence confirmée dans le source) ou `À_RECETTER_device` (observable uniquement sur Apple TV). Aucun statut device n'est déclaré sans exécution.

---

## 1. Objet

Inventorier les composants d'**états UI mutualisés** (chargement, vide, erreur, hors-ligne, progression) et consigner, pour chacun, ses caractéristiques d'accessibilité **vérifiables statiquement**, en distinguant ce qui est confirmé dans le code de ce qui relève de la recette Apple TV (Phase 6). Ce document alimente les étapes 9–10 de la Phase 6 (VD-07 / VD-08) et ne le remplace pas.

## 2. Périmètre

Sont couvertes les vues d'état **partagées / mutualisées** du Design System et les wrappers qui les composent. Sont **hors périmètre** : les vues d'état propres à un univers non mutualisé, le territoire Twitch (restriction d'accès), et toute modification de code Swift (C3 est documentaire).

| # | Composant | Fichier | Rôle |
|---|---|---|---|
| 1 | `EnglobedMessageStateView` | `TV/Sources/DesignSystem/EnglobedMessageStateView.swift` | États pleine page `.empty` / `.error` / `.offline` |
| 2 | `EnglobedContentStateView` | `TV/Sources/DesignSystem/EnglobedContentStateView.swift` | Switch de phase générique (`ContentPhase`) |
| 3 | `MediaContentStateView` | `TV/Sources/DesignSystem/MediaContentStateView.swift` | Switch de phase media |
| 4 | `MediaEmptyStateView` | `TV/Sources/DesignSystem/MediaEmptyStateView.swift` | État vide (doublon partiel de 1 — RP-19) |
| 5 | `MediaErrorView` | `TV/Sources/DesignSystem/MediaErrorView.swift` | Erreur inline + action « Réessayer » |
| 6 | `MediaLoadingView` | `TV/Sources/DesignSystem/MediaLoadingView.swift` | Skeletons media (5 `Kind`) |
| 7 | `EnglobedSkeletonView` | `TV/Sources/DesignSystem/EnglobedSkeletonView.swift` | Skeletons génériques (5 `Style`) |
| 8 | `SkeletonRow` / `HomeCatalogSkeletonList` | `TV/Sources/ContentState.swift` | Skeletons d'accueil |
| 9 | `EnglobedOfflineBanner` | `TV/Sources/DesignSystem/EnglobedOfflineBanner.swift` | Bandeau hors-ligne |
| 10 | `YouTubeEmptyState` | `TV/Sources/YouTubeEmptyState.swift` | Wrapper de 1 (`.empty`) |
| 11 | `RefonteProgressBar` / `PlaybackProgressBar` | `TV/Sources/DesignSystem/RefonteProgressBar.swift` / `TV/Sources/Theme+Styles.swift` | Barres de progression (contrats divergents — RP-21) |

Rappel des phases (`Packages/EnglobeDCore/Sources/EnglobeDCore/ContentPhase.swift:2`) : `loading`, `content`, `empty`, `error`, `offline`.

## 3. Matrice

Légende : **C** = `CONFIRMÉ_code` · **É** = `ÉCART` (divergence confirmée) · **R** = `À_RECETTER_device`.

| # | Composant | Icône décorative masquée | Conteneur VoiceOver | Focus Siri Remote | Dynamic Type | Reduce Motion | Contraste | Statut global |
|---|---|---|---|---|---|---|---|---|
| 1 | `EnglobedMessageStateView` | C (:67) | C `.contain` (:120) | C `focusScope`/`focusSection` (:118–119), `prefersDefaultFocus` (:98), `@FocusState` (:97, :111) | C rôles système (`.title3`/`.body`) | R | R | C + R |
| 2 | `EnglobedContentStateView` | — (délègue) | — (délègue) | — (délègue) | — (délègue) | C `accessibilityReduceMotion` (:17, :48) | R | C + R |
| 3 | `MediaContentStateView` | — (délègue) | — (délègue) | — (délègue) | — (délègue) | C `accessibilityReduceMotion` (:15) | R | C + R |
| 4 | `MediaEmptyStateView` | C (:13) | ✗ pas de `.accessibilityElement` | ✗ pas de `focusScope` (pas d'action) | C rôles système | R | R | C + R |
| 5 | `MediaErrorView` | C (:17) | ✗ pas de `.accessibilityElement` | C `prefersDefaultFocus` (:26), `focusScope`/`focusSection` (:38–39), `@FocusState` (:25) | C rôles système (`.body`) | R | R | C + R |
| 6 | `MediaLoadingView` | **É** aucun modificateur `accessibility` (helpers :66–84) | ✗ | ✗ (non focusable) | — | R | R | É + R |
| 7 | `EnglobedSkeletonView` | C `.accessibilityHidden(true)` (:25) | ✗ (masqué) | ✗ (non focusable) | — | R | R | C + R |
| 8 | `SkeletonRow` / `HomeCatalogSkeletonList` | C `.accessibilityHidden(true)` (:66) | ✗ (masqué) | ✗ (« Les cartes ne prennent pas le focus ») | C (`SectionHeader`) | R | R | C + R |
| 9 | `EnglobedOfflineBanner` | C (:19) | C `.contain` (:37) | C (bouton `.bordered` natif) | C (`.caption1`) | R | R | C + R |
| 10 | `YouTubeEmptyState` | C (hérite de 1) | C (hérite de 1) | C (hérite de 1) | C (hérite de 1) | R | R | C + R |
| 11 | `RefonteProgressBar` / `PlaybackProgressBar` | — | **É** contrats divergents (voir §5) | — | — | R | R | **É** + R |

« — (délègue) » : le composant switch ne rend pas lui-même l'état, il délègue à 1/4/5/6 ; les propriétés a11y sont donc celles du composant délégué.

## 4. Constats confirmés dans le code

- **Icônes décoratives masquées** de façon cohérente : `EnglobedMessageStateView.swift:67`, `MediaEmptyStateView.swift:13`, `MediaErrorView.swift:17`, `EnglobedOfflineBanner.swift:19`, `EnglobedSkeletonView.swift:25`, `ContentState.swift:66` (`SkeletonRow`).
- **Conteneurs VoiceOver** : `.accessibilityElement(children: .contain)` sur `EnglobedMessageStateView.swift:120` et `EnglobedOfflineBanner.swift:37`. Ailleurs dans le DS, `ListRow.swift:107` et `MediaCard.swift:155` utilisent `.combine` + `.accessibilityValue`.
- **Focus Siri Remote** : action principale de `EnglobedMessageStateView` en `prefersDefaultFocus` conditionnel (:98, vrai si pas d'action secondaire) avec `@FocusState` (:97, :111) ; bouton « Réessayer » de `MediaErrorView` en `prefersDefaultFocus(true)` (:26) + `focusScope`/`focusSection` (:38–39). Les deux conteneurs sont des `focusSection()`.
- **Reduce Motion** : lu via `@Environment(\ .accessibilityReduceMotion)` dans `EnglobedContentStateView.swift:17` (animé :48) et `MediaContentStateView.swift:15`.
- **Dynamic Type** : les textes d'état utilisent les rôles système `EnglobedDesign.font(.title3/.body/.caption1)` (source unique documentée LOT 3.2). Exceptions hors Dynamic Type tracées en RP-15 (2 tailles en dur dans Direct, hors présent périmètre mutualisé).

## 5. Écarts confirmés (divergences dans le source)

- **É-1 · Barres de progression (RP-21).** `RefonteProgressBar.swift:20` est `.accessibilityHidden(true)` (progression **inaudible** pour VoiceOver, 12 consommateurs) alors que `PlaybackProgressBar` (`Theme+Styles.swift:72–73`) est `.accessibilityElement()` + `.accessibilityValue("… %")` (progression **annoncée**, 1 consommateur `SeasonPosterPicker.swift:45`). Un utilisateur VoiceOver reçoit l'information de progression à un endroit et pas dans les douze autres. Contrats 0…1 vs 0…100 également divergents. **Whole mutualisation non validée (A13, 30/12/2026)** — constat consigné, aucune modification faite dans C3.
- **É-2 · `MediaLoadingView` sans mask a11y.** Les helpers `skeleton`/`flexibleArtwork`/`flexibleSkeleton` (`MediaLoadingView.swift:66–84`) sont des `RoundedRectangle.fill` **sans** `.accessibilityHidden(true)`, contrairement à `EnglobedSkeletonView` et `SkeletonRow`. Les formes seules ne sont pas des éléments VoiceOver focusables par défaut : il s'agit d'une **incohérence de convention à confirmer en recette**, pas d'un défaut avéré. Aucun changement fait dans C3.
- **É-3 · États vide dupliqués (RP-19).** `MediaEmptyStateView` (4) et `EnglobedMessageStateView(.empty)` (1) présentent le même état avec des comportements différents (4 n'a ni `.accessibilityElement` ni `focusScope` ; 2 consommateurs réels : `MusicNowPlayingStateView.swift:20` et `MediaContentStateView.swift:47`). Mutualisation **non validée (A11)** — constat consigné.

## 6. Points à recetter sur Apple TV (Phase 6, étapes 9–10)

Ces points ne sont **pas** observables statiquement et restent `NOT_RUN` :

- [ ] VoiceOver réel : ordre de lecture et annonces sur 1 (vide/erreur/hors-ligne avec et sans action), 5 (erreur inline), 9 (bandeau), 10.
- [ ] Focus Siri Remote : focus initial sur l'action principale de 1 et de 5, navigation entre action primaire/secondaire, retour du focus à la fermeture.
- [ ] `PlaybackProgressBar` : annonce du pourcentage VoiceOver sur `SeasonPosterPicker` ; vérifier l Opportunité d'harmoniser avec `RefonteProgressBar` (lié É-1/RP-21, arbitrage A13).
- [ ] `MediaLoadingView` (É-2) : confirmer que VoiceOver n'annonce rien sur les skeletons media.
- [ ] Dynamic Type réel (tailles majorées) sur 1/4/5/9 : absence de troncature ou de chevauchement.
- [ ] Reduce Motion / Reduce Transparency / Increase Contrast sur les transitions de phase (2/3) et les surfaces d'état.
- [ ] Contraste à distance (3 m) des textes secondaires (`secondaryText`/`tertiaryText`) sur les fonds d'état.
- [ ] État désactivé de l'action de 1 (`.disabled(!isActionEnabled)`, :96) : lisibilité et annonce VoiceOver (lié RP-17).

## 7. Hors périmètre et liens

- **RP-19 / A11**, **RP-21 / A13**, **RP-17 / A10** : mutualisations et états visuels **non validés** (décisions du 30/12/2026) ; C3 les documente sans les modifier.
- **RP-15** : 2 tailles de police en dur dans Direct, hors périmètre « états mutualisés » ; tracée séparément.
- **C4** (découpage `ContentState.swift`) : `DEFERRED`, inchangé.
- Territoire **Twitch** : non touché (restriction d'accès).

## 8. Fin de lot

1. **Fichiers modifiés/créés :** `docs/audits/lot-2-3-c3-matrice-accessibilite.md` (créé) ; `docs/EnglobeD_ROADMAP_TECHNIQUE_UX_UI.md` (statut C3 + journal) ; `docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md` (ligne RP-25). **Aucun code Swift modifié.**
2. **Tests :** aucun test ajouté (livrable documentaire). `swift test` **non exécuté** (toolchain absente du sandbox).
3. **Non vérifié faute de compilation tvOS / device :** l'intégralité des points du §6 (VoiceOver, focus, Dynamic Type, Reduce Motion/Transparency/Contraste, contrastes) — `NOT_RUN`, reportés Phase 6.
4. **Risques restants :** RS-06 (rendu/focus non observables) inchangé ; É-1/É-2/É-3 documentés sans correction (arbitrages A11/A13/A10 en attente) ; dette de validation RS-01/RS-02 inchangée (aucun code produit).
