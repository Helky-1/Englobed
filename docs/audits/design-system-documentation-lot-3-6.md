# LOT 3.6 — Documentation du Design System : cohérence et clôtures

> **Date :** 30 décembre 2026 — **Base :** `main` @ `5dff32e` + `badc8ec` / `47ef15c` / `47aeb1a` / `7b5e200` / `83e8eb8` / `57c2e3d`, branche `vibe/lot-3-6-documentation-ds-82a11d`
> **Statut : `IMPLEMENTED` (documentaire) + `STATICALLY_REVIEWED` + `NOT_RUN`** — vérifications lexicales exécutées ; **aucun code Swift modifié** ; aucune compilation, aucun test, aucun rendu validé.
> **Périmètre :** cohérence tokens/métriques/styles/composants documentés vs code réel ; références obsolètes ; variantes et exceptions justifiées ; composants mutualisés vs volontairement distincts ; sujets différés A3/A4/A5/A10/A11/A12/A13 ; règles de focus et spécificités tvOS. Aucune deuxième roadmap créée.

---

## 1. Vérifications effectuées

| Contrôle | Méthode | Résultat |
|---|---|---|
| Références aux styles supprimés (A8) dans les docs **courants** | grep `MediaRowStyle`/`MediaMenuRowStyle`/`MusicSongMenuRowStyle` sur `foundation.md`, `components.md`, `design-regles.md`, `recette-phase2.md`, `validation.md` | 2 références obsolètes détectées dans `recette-phase2.md` (cases actives) → **corrigées** (§2) ; les autres occurrences sont des mentions historiques datées ou des notes de suppression à jour |
| Affirmations `MediaTheme` périmées | lecture `foundation.md` §2 et `components.md` §7 | « 16 appels de focus / tokens dormants non fusionnés » et « 16 appels de métriques MediaTheme restent actifs » → **supplantées** par l'état courant (5 jetons, 9 appels, délégués LOT 3.3 ; 30 dormants supprimés A1) |
| Symboles supprimés DS-2 cités comme actuels | grep `ContentStateView`/`ContentSkeletonGrid`/`ContentSkeletonStyle` | Uniquement des mentions **historiques de suppression** (foundation §3/§5, components §4/§6) — conformes, conservées |
| Comptages typographiques | recomptage repo-wide | 317 `font` / 15 `mono` / 32 `icon` (l'instantané DS-2 « 334/15/31 » est daté, supplanté par `foundation.md` §9) |
| Règles de focus vs code | lecture `design-regles.md` + styles | Règle « pas de second système de focus » toujours vraie ; **ajout** de la règle de centralisation `EnglobedMetrics`/`LiveTVStyle` (LOT 3.3/3.4) |
| Recette Phase 2 vs code | lecture `recette-phase2.md` §2 | Cases actives corrigées : styles supprimés → `ListRow` ; `.card` → `.borderless`+`.hoverEffect` ; note de datation ajoutée, descriptif historique préservé |
| Sujets différés | roadmap §7 + registre | Synthèse centralisée dans `foundation.md` §9 et `components.md` §7 |

## 2. Corrections documentaires appliquées

1. **`docs/recette-phase2.md`** : case YouTube « lignes de menu/liste » → `ListRow` (ex-`MediaMenuRowStyle`/`MediaRowStyle`, supprimés LOT 3.4 A8) ; case « Cartes » → `.borderless`+`.hoverEffect` (`.card` n'est plus utilisé) ; note de datation LOT 3.6 en tête de section, descriptif historique inchangé.
2. **`docs/design-system-components.md` §7** : « 16 appels de métriques MediaTheme » → 5 jetons/9 appels délégués à `EnglobedMetrics` ; « tokens média dormants nécessitent un arbitrage » → suppressions A1/A8 tracées ; ajout de la **synthèse des sujets différés** et des références aux audits LOT 3.1–3.5.
3. **`docs/design-system-foundation.md`** : nouvelle **section 9 « État courant après les LOT 3.1–3.6 »** — namespaces et comptages vérifiés, suppressions tracées, composants mutualisés vs volontairement distincts, synthèse des sujets différés. Les sections 1–8 (instantanés DS-2) sont **conservées comme historique daté**.
4. **`docs/design-regles.md`** : ajout de la règle de centralisation des valeurs de focus (`EnglobedMetrics` + socle `LiveTVStyle`) — interdiction de redéclarer des littéraux de focus dans les vues.

## 3. Variantes et exceptions — état documenté

- **Exceptions produit préservées et documentées** : violet Direct (`LiveTVStyle`, borné à 10 fichiers), cartes nues natives, sélection blanche translucide hors Direct.
- **Variantes métier justifiées** (audit LOT 3.5 §3) : cartes univers adapters de `MediaCard`, kinds de `MediaLoadingView`, rows métier, messages d'erreur métier, `SectionPills`/`YouTubeRoadmapActionPill`.
- **Distinctions conservées par décision utilisateur (30/12/2026)** : A11 (`MediaEmptyStateView`), A12 (3 vues d'erreur inline), A13 (2 barres de progression) — différences, consommateurs, critères de décision et validations visuelles Phase 6 dans [l'audit LOT 3.5 §7](audits/design-system-components-lot-3-5.md).
- **Composants mutualisés** confirmés par consommateurs repo-wide : `MediaCard` (16), `ListRow` (30), `EnglobedMessageStateView` (19), `EnglobedSkeletonView` (17), `SectionHeader` (9), `RefonteCommandButtonStyle` (36 fichiers), `SectionPills` (17), `RefonteProgressBar` (12).

## 4. Bilan de la Phase 3

| Lot | État au 30/12/2026 |
|---|---|
| 3.1 Audit des tokens | Livré, commité `badc8ec` |
| 3.2 Typographie (A6) | Livré, commité `47aeb1a` |
| 3.3 Focus tvOS (A2) | Livré, commité `47ef15c` |
| 3.4 Boutons (A8/A9 exécutés, A10 reporté, B5 non mutualisé) | Livré, commité `7b5e200` + `83e8eb8` |
| 3.5 Composants partagés (A11/A12/A13 conservées documentées) | Livré, commité `57c2e3d` |
| 3.6 Documentation DS | Livré (présent document + corrections §2) — **non commité à date** |

**Phase 3 fonctionnellement couverte statiquement** : tokens inventoriés, focus centralisé, typographie frontalière documentée, boutons audités, composants cartographiés, documentation synchronisée avec le code. **Restent à arbitrer** : A3, A4, A5 (conditionne A10 et le volet couleurs de A13), RP-14 (durées), RP-15 (tailles Direct), RP-22 (constats mineurs dont C6 → LOT 2.2), Inter (arbitrage séparé), résidu case `.row` (RP-16). **Toutes les validations de rendu restent `NOT_RUN` jusqu'en Phase 6** : la Phase 3 n'est pas déclarée validée visuellement.

## 5. Limites

Vérifications lexicales et documentaires uniquement ; aucun type-check, aucune compilation, aucun rendu. Les comptages de consommateurs sont des comptages de fichiers lexicalement référents, à confirmer par compilation en Phase 6.
