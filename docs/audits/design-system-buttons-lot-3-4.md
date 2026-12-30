# LOT 3.4 — Boutons : audit des styles et architecture cible

> **Date :** 30 décembre 2026 — **Base :** `main` @ `5dff32e` + `badc8ec` / `47ef15c` / `47aeb1a`, branche `vibe/lot-3-4-boutons-82a11d`
> **Statut : `IMPLEMENTED` (audit documentaire) + `STATICALLY_REVIEWED` + `NOT_RUN`** — audit lexical exhaustif exécuté ; **aucun code Swift modifié** (voir §5 : aucun changement justifié sous les arbitrages déjà validés) ; aucune compilation, aucun test, aucun rendu validé.
> **Périmètre :** inventaire des ButtonStyle personnalisés et natifs, différences navigation/actions/commandes/listes, focus et compatibilité avec les métriques centralisées du LOT 3.3, animations et états pressé/désactivé/sélectionné, cohérence avec `design-regles.md`. Pas de refonte globale, pas de fusion artificielle.

---

## 1. Inventaire exhaustif

### 1.1 ButtonStyle personnalisés (7 déclarations)

| Style | Fichier | Consommateurs vérifiés (repo-wide) | Focus | Pressé | Désactivé | Sélection |
|---|---|---|---|---|---|---|
| `RefonteCommandButtonStyle` | `DesignSystem/RefonteCommandButtonStyle.swift:3` (+`RefonteCommandButtonBody.swift`) | **36 fichiers** : commandes lecteur, versions, réglages, files Music, Direct, `PrimaryPlayButton`, `CircleGlassButton`, `MainViewContent`… | `RefonteCommandButtonBody` → tokens `EnglobedDesign.command*` → **`EnglobedMetrics.command*`** (LOT 3.3) ; scale 1.08, ombre 0.6/50/24 | opacité **0.72** | **0.55** (contraste augmenté) / **0.38** via `@Environment(\.isEnabled)` — seul style qui le gère | `isSelected` + `selectionColor` (blanc par défaut) |
| `MediaButtonStyle` | `DesignSystem/MediaButtonStyle.swift:3` | 4 appels : `YouTubeSectionPicker.swift:29`, `YouTubeSearchBar.swift:23,27`, `MediaErrorView.swift:24` | `.mediaFocus(.button)` → `MediaFocusStyle` → **`EnglobedMetrics.media*`** | opacité **0.8** | non géré par le style | `Kind.selection(isCurrent:)` |
| `MediaRowStyle` | `DesignSystem/MediaRowStyle.swift:3` | **0 — dormant** (vérification tous fichiers, §4 B1) | `.mediaFocus(.row)` (dans le fichier dormant) | opacité **0.85** | non géré | — |
| `MediaMenuRowStyle` | `DesignSystem/MediaMenuRowStyle.swift:3` | **0 — dormant** ; alias `MusicSongMenuRowStyle` (`MusicSongMenuRowStyle.swift:3`) **lui-même sans consommateur** (§4 B2) | `.mediaFocus(.row)` (dans le fichier dormant) | opacité **0.8** | non géré | `isSelected` |
| `SoftPillStyle` | `Theme+Styles.swift:5` | 1 appel : `MainViewContent.swift:173` (notice deep-link) | `.focusLift(.button)` → `EnglobedFocusStyle` → champs **carte/bouton existants** d'`EnglobedMetrics` (1.05, 0.32/21/12, anneau 4.5/3) | opacité **0.8** | non géré | `selected: Bool` (blanc translucide 0.18 en dur) |
| `LiveTVChromeButtonStyle` | `LiveTV+Rows.swift:8` | 7 appels Direct : `LiveTV+Rows.swift:74,120,195`, `LiveTV+CategoryMenu.swift:57,86,107`, `LiveTV+GuideChannels.swift:266` | exception Direct : `LiveTVStyle.focus*` → **`EnglobedMetrics.direct*`** (LOT 3.3) ; scale 1.03, bordure 3 | scale **0.98** | non géré | teinte `selected \|\| focused` |
| `LiveTVCardFocusStyle` | `LiveTV+Card.swift:11` | 1 appel : `LiveTV+Card.swift:133` (carte de chaîne) | exception Direct : mêmes valeurs `direct*` ; ombre violette 0.40/30/18 | scale **0.98** | non géré | — |

### 1.2 Styles natifs

| Style | Usages vérifiés | Commentaire |
|---|---|---|
| `.borderless` + `.hoverEffect(.highlight)` | `MediaCard.swift:147-153`, `SeasonPosterPicker.swift:59-61`, `PersonCard.swift:23` | pattern « cartes nues » de `design-regles.md` — focus natif sur l'artwork seul |
| `.bordered` | `ActionMenu.swift:35`, `EnglobedOfflineBanner.swift:27`, `RefonteDemoView.swift:54` (démo DEBUG) | actions secondaires |
| `.card` | **0 occurrence** | conforme à `design-regles.md` (plateau gris refusé) ; la doc DS-2 qui mentionnait 5 composants `.card` est histórica — migration déjà faite vers `.borderless` + `hoverEffect` |
| `.plain` / `.glass` / `.glassProminent` (natifs) | **0 occurrence** | le verre passe par `RefonteCommandButtonStyle` + `englobedGlass` |

### 1.3 Composants View « bouton » (composent les styles ci-dessus)

`PrimaryPlayButton` et `CircleGlassButton` (wrappers de `RefonteCommandButtonStyle` glass/p prominent/plain, avec `.disabled(!isEnabled)` et labels VoiceOver), `LiveTVIconButton` (Direct), `SectionPills` (pilules avec `Item.isEnabled` + `.disabled`), `ActionMenu` (`.bordered`), `ListRow` (utilisé par `YouTubeItemMenuView` — **pas** `MediaMenuRowStyle`, voir B3). La mutualisation au niveau « commande » existe déjà : la plupart des boutons de l'app sont des vues composant `RefonteCommandButtonStyle`.

## 2. Tableau comparatif — familles par rôle

| Famille | Styles | Focus (source de valeurs) | Justification fonctionnelle |
|---|---|---|---|
| **Commandes** (lecture, actions principales, verre) | `RefonteCommandButtonStyle` + wrappers `PrimaryPlayButton`/`CircleGlassButton` | `EnglobedMetrics.command*` (scale 1.08, ombre portée 0.6/50/24) | commandes fréquentes à la télécommande : cible et élévation renforcées, verre Liquid Glass |
| **Média** (actions YouTube/Music, retry, sélecteurs) | `MediaButtonStyle` (+ styles dormants) | `EnglobedMetrics.media*` via `MediaFocusStyle` (anneau 4/4, ombre 0.32/21/12) | cohérent avec les cartes média |
| **Pilules soft** (notices, filtres secondaires) | `SoftPillStyle` | champs carte/bouton d'`EnglobedMetrics` via `focusLift` | action discrète, sélection blanche translucide |
| **Cartes nues** (catalogues, affiches) | natif `.borderless` + `.hoverEffect(.highlight)` | focus **système** | règle graphique « pas de second effet de focus » |
| **Exception Direct** (violet) | `LiveTVChromeButtonStyle`, `LiveTVCardFocusStyle` | `EnglobedMetrics.direct*` + couleurs `LiveTVStyle` | décision produit documentée (`design-regles.md`), bornée à l'écran Direct |

**Compatibilité LOT 3.3 : vérifiée.** Tous les styles custom résolvent leurs valeurs de focus via `EnglobedMetrics` (variantes `media`/`commande`/`rail`/`direct` et champs carte/bouton existants) ; les styles natifs utilisent le focus système. Aucune action requise.

## 3.Animations et états — constats transverses

- **Animations :** `RefonteCommandButtonBody` utilise le helper `EnglobedDesign.animation` (fade 0.2 par défaut) ; `MediaFocusStyle` utilise `metrics.media*` (0.18/0.01, centralisé LOT 3.3) ; `SoftPillStyle` utilise `Motion.selection` ; les styles Direct utilisent `.easeOut(Motion.fast)` (0.15). Cohérent avec D12/RP-14 (deux échelles de durées encore ouvertes, hors périmètre).
- **Pressé :** 4 traitements distincts — opacité 0.72 (commandes), 0.8 (MediaButton/MediaMenuRow/SoftPill), 0.85 (MediaRow), scale 0.98 (Direct). → **B6**, lié à l'arbitrage A5 (opacités) toujours en attente.
- **Désactivé :** seul `RefonteCommandButtonBody` lit `@Environment(\.isEnabled)` (0.55 contraste augmenté / 0.38) ; `SectionPills`, `CircleGlassButton`, `PrimaryPlayButton`, `ActionMenu` posent `.disabled(!isEnabled)` au niveau vue (qui ne produit un grisé que pour les styles lisant l'environnement). Les autres styles custom ne grisent pas visuellement un bouton désactivé. → **B7**, à vérifier en recette Phase 6.
- **Sélectionné :** mécanismes multiples mais contextuels (`RefonteCommandButtonStyle.isSelected` + `selectionColor`, `MediaButtonStyle.Kind.selection`, `SoftPillStyle.selected`, `MediaMenuRowStyle.isSelected`, teinte Direct) — blanche translucide hors Direct, conforme `design-regles.md`.

## 4. Constats (preuves à l'appui)

| ID | Pri | Constat | Preuve |
|---|---|---|---|
| B1 | **P2** | `MediaRowStyle` **dormant** : zéro consommateur | grep repo-wide tous fichiers : seule sa déclaration (`MediaRowStyle.swift:3`) |
| B2 | **P2** | `MediaMenuRowStyle` **dormant**, et son alias `MusicSongMenuRowStyle` **sans consommateur** | grep repo-wide : déclaration + alias uniquement |
| B3 | **P2** | **Divergence documentation/code** : `design-system-components.md` §3 déclarait `MediaRowStyle` (« Rows YouTube, recherche auxiliaire et détail ») et `MediaMenuRowStyle` (« `YouTubeItemMenuView` ») actifs | le code les contredit : `YouTubeItemMenuView.swift` utilise `ListRow` (lignes 54–107), aucun appel à ces styles. **Corrigé dans ce lot** (documentaire, principle « le code prime ») |
| B4 | P3 | Duplication dans le contexte Direct : `LiveTVChromeButtonStyle` et `LiveTVCardFocusStyle` répètent `focusFill` (reduceTransparency → `focusSolid` sinon dégradé), la closure de scale (pressé/focus) et l'animation `.easeOut(Motion.fast)` | `LiveTV+Rows.swift:25-47`, `LiveTV+Card.swift:16-55` |
| B5 | P3 | `enum Shape` (capsule/circle/rounded) déclaré **deux fois** : `RefonteCommandButtonStyle.Shape` et `LiveTVChromeButtonStyle.Shape` | `RefonteCommandButtonStyle.swift:4-10`, `LiveTV+Rows.swift:10-15` |
| B6 | **P2** | États pressés hétérogènes (0.72 / 0.8 / 0.85 / scale 0.98) en dur dans 4 styles | §3 — lié à **A5** (tokenisation des opacités, en attente) |
| B7 | P3 | État désactivé géré visuellement par un seul style (`RefonteCommandButtonBody`) ; les autres ne grisent pas | §3 — recette Phase 6 |
| B8 | info | `.card` natif absent, `.borderless`+`hoverEffect` en 3 fichiers, focus custom 100 % résolu via `EnglobedMetrics` | §1.2, §2 — conforme aux règles et au LOT 3.3 |

## 5. Étape B — résultat et justification

**Aucun changement de code Swift n'a été appliqué dans ce lot**, pour une raison de gouvernance et non d'abstention :

- Les suppressions B1/B2 retireraient des **API publiques de styles** : l'arbitrage A1 validé était scopé aux *tokens* de `MediaTheme.swift` ; étendre aux fichiers de styles requiert un arbitrage explicite → **proposition A8**.
- L'harmonisation des états pressés/désactivés (B6/B7) relève de **A5** (tokenisation des opacités), toujours en attente → **proposition A10**, différée.
- La mutualisation Direct (B4) touche l'univers le plus sensible sans recette possible ici → **proposition A9**.
- La mutualisation de `Shape` (B5) est quasi cosmétique : **recommandée de ne pas la faire** (principe « pas de refactoring cosmétique »), sauf si A9 la justifie.

**Action réalisée (documentaire, zéro risque) :** correction de la divergence B3 dans `design-system-components.md` §3 (table « Styles custom encore actifs » et paragraphe `.mediaFocus`), ajout des styles Direct et de la note de centralisation LOT 3.3, avec renvoi au présent audit.

## 6. Arbitrages proposés (prêts à exécuter sur GO)

- **A8 — Supprimer les styles dormants** : `MediaRowStyle.swift`, `MediaMenuRowStyle.swift`, `MusicSongMenuRowStyle.swift` (alias). Vérifications déjà faites : zéro consommateur repo-wide tous fichiers ; méthode A1 (confirmation par compilation Phase 6). **Réversible** par revert. Impact rendu : **nul** (code mort). Note : après suppression, `.mediaFocus` ne sera plus appelé que par `MediaButtonStyle`.
- **A9 — Mutualiser le socle de focus Direct** (B4) : extraire `focusFill`/scale/animation partagés entre `LiveTVChromeButtonStyle` et `LiveTVCardFocusStyle` dans un helper privé Direct, **valeurs inchangées** ; ou conserver la duplication documentée. **Réversible**. Impact rendu : nul par construction, à confirmer en recette Direct Phase 6.
- **A10 — Harmoniser pressé/désactivé** (B6/B7) : **différé à A5** (tokenisation des opacités) ; ne pas traiter isolément.
- **B5 (Shape dupliquée)** : recommandation de **ne pas mutualiser** (cosmétique), sauf si A9 l'inclut.

## 7. Critères d'acceptation du lot et risques

- **Critères (audit) :** inventaire exhaustif avec consommateurs vérifiés repo-wide ✓ ; tableau comparatif ✓ ; duplications réelles distinguées des variantes justifiées ✓ ; architecture cible par familles ✓ ; divergences documentation/code corrigées ✓.
- **Risques de régression :** nuls pour le livrable documentaire ; les changements de code proposés (A8/A9) sont mécaniques et réversibles, avec confirmation compilation + recette en Phase 6.
- **Validations `NOT_RUN` jusqu'en Phase 6 :** compilation (confirme notamment l'absence de consommateurs dynamiques des styles dormants), rendu des états pressé/désactivé/sélectionné à la Siri Remote, animations, recette Direct, VoiceOver des boutons.

---

## 8. Addendum — exécution des sous-lots A8/A9 (30 décembre 2026)

**A8 (validé sous conditions) — exécuté.** Suppression de `TV/Sources/DesignSystem/MediaRowStyle.swift`, `TV/Sources/DesignSystem/MediaMenuRowStyle.swift`, `TV/Sources/MusicSongMenuRowStyle.swift`. Vérifications préalables concluantes : (1) zéro consommateur Swift repo-wide tous fichiers ; (2) aucun alias/extension/référence métatype (seul l'alias `MusicSongMenuRowStyle`, lui-même sans consommateur) ; (3) déclarations `internal` — aucune API publique inter-modules, zéro référence dans `Packages` ; (4) inclusion Xcode par dossier dans `project.yml` (`path: TV/Sources`) — aucun edit de projet nécessaire ; (5) impact comportement/rendu nul par construction (code mort). Post-vérification : zéro référence Swift restante ; `.mediaFocus` appelé uniquement par `MediaButtonStyle.swift:33`. Les archives historiques (`docs/refonte-*.md`, anciens audits) mentionnent ces styles et sont **volontairement inchangées** (convention du dépôt) ; elles documentent d'ailleurs que leur dormance résulte des migrations R5–R12 déjà réalisées. **Résidu tracé (RP-16)** : le case `.row` de `MediaFocusStyle.Kind` n'a plus d'appelant — conservé par précaution, à évaluer en Phase 6. Confirmation par compilation en Phase 6.

**A9 (validé sous conditions) — exécuté.** Helpers partagés ajoutés dans `LiveTVStyle.swift` : `focusFill(reduceTransparency:)` et `focusScaleValue(isPressed:focused:reduceMotion:)`. `LiveTVChromeButtonStyle` (`LiveTV+Rows.swift`) et `LiveTVCardFocusStyle` (`LiveTV+Card.swift`) les consomment désormais. Conditions respectées : expressions strictement identiques aux implémentations privées retirées (vérifié par diff) ; valeurs numériques inchangées et toujours déléguées à `EnglobedMetrics.direct*` (LOT 3.3) ; couleurs, shapes et layout Direct restent dans chaque style ; animations (`.easeOut(Motion.fast)` / nil en Reduce Motion) laissées aux call sites — aucune nouvelle dépendance `LiveTVStyle`→`Motion` pour une ligne triviale. Justification : source unique de la *logique* de réponse au focus, pas une réduction de lignes. **B5** (enum `Shape` dupliquée) : non mutualisé, recommandation validée. **A10** : reporté (A5 + Phase 6), aucun état visuel modifié. Vérifications : diff intégral relu, délimiteurs équilibrés sur les 3 fichiers, `git diff --check` propre. Recette Direct : `NOT_RUN` Phase 6.
