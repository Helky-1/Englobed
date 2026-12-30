# LOT 3.2 — Typographie : frontière SwiftUI/UIKit et inventaire des tailles en dur

> **Date :** 30 décembre 2026 — **Base :** `main` @ `5dff32e` + commits documentaires `badc8ec` / `47ef15c`, branche `vibe/lot-3-2-typographie-82a11d`
> **Statut : `IMPLEMENTED` (documentaire) + `STATICALLY_REVIEWED` + `NOT_RUN`** — inventaire lexical exécuté ; aucune compilation, aucun test, aucun rendu validé. **Aucun code Swift modifié** (aucune anomalie incontestable justifiant une intervention, conformément au périmètre A6).
> **Périmètre (arbitrage A6 validé) :** documenter la frontière `EnglobedDesign.font` (SwiftUI) / `GuideUIKitTheme.font` (UIKit) ; inventorier les `.font(.system(size:))` codés en dur hors tokens avec fichier:ligne ; identifier les exceptions justifiées et les évolutions futures. **Exclusions respectées :** aucune migration UIKit→SwiftUI, aucune modification d'Inter/`UIAppFonts`/ressources typographiques, aucun refactoring cosmétique.

---

## 1. Les trois contextes typographiques (frontière documentée)

| Contexte | API / token | Mécanisme | Usages constatés | Dynamic Type |
|---|---|---|---|---|
| **Vues SwiftUI** (tous les univers hors guide UIKit) | `EnglobedDesign.font(_:_:)` — 8 `FontRole` système ; `mono` ; `icon` | `Font.system(textStyle, design:weight:)` — styles système | **317** `font` · **15** `mono` · **32** `icon` (recomptés 30/12/2026, dépôt entier) | Oui (styles texte système) |
| **Guide EPG UIKit** (`GuideUIKit*`) | `GuideUIKitTheme.font(_:_:)` | `UIFont.systemFont(ofSize:weight:)` + `UIFontMetrics.scaledFont` ; tailles de base 76/57/48/38/31/25/23/29 pt | 18 appels `GuideUIKitTheme.font` + affectations `label.font` dans tous les `GuideUIKit*` | Oui (`UIFontMetrics`, traitCollection) |
| **Rendu des sous-titres** (overlay lecteur) | helper privé `SubtitleOverlayView.font(size:bold:italic:)` | `UIFontDescriptor` ; famille fournie par le flux, taille **dynamique** (paramètre `size`) | 1 construction `UIFont.systemFont(ofSize:)` (`SubtitleOverlayView.swift:207`) | Non applicable (taille imposée par le flux, parité libass web/Android documentée dans le code) |

**Règles de frontière (actées) :**
1. Pas de migration UIKit→SwiftUI ni inversement : les mécanismes (`Font` vs `UIFont`/`UIFontMetrics`) ne se pontent pas sans perte (Dynamic Type, descripteurs, traits).
2. Pas de partage de tokens entre contextes sauf valeur **et** mécanisme identiques — aujourd'hui aucun cas ne remplit les deux conditions.
3. Le contexte Direct SwiftUI (`LiveTV*` hors guide UIKit) utilise `EnglobedDesign` **avec deux exceptions de taille en dur** (§2) — exception produit bornée, comme ses couleurs.
4. Les ressources Inter (`TV/Fonts`, `UIAppFonts`, `OFL.txt`) restent **inchangées** : arbitrage séparé déjà documenté en DS-2, hors LOT 3.2.

## 2. Inventaire des tailles codées en dur hors tokens (exhaustif)

Requêtes exécutées repo-wide (`TV` + `Packages`) : `\.font(\.system(size:)`, `Font\.system(size:`, `\.font(\.custom`/`Font\.custom`, `UIFont\.systemFont(ofSize:`, styles texte directs (`.largeTitle`, `.title`, `.body`, `.caption`…) hors `EnglobedDesign.font`, `.font(.system(` sans `size:`.

| # | Fichier:ligne | Code | Contexte | Classification |
|---|---|---|---|---|
| 1 | `TV/Sources/LiveTV+CategoryMenu.swift:66` | `.font(.system(size: 27, weight: .semibold))` | Nom de catégorie du menu Direct ; nom jamais coupé (`fixedSize(horizontal: false, vertical: true)`), ligne qui grandit | **Exception bornée Direct, à tokeniser** — taille fixe ne suit pas Dynamic Type ; évolution proposée : token nommé dans `LiveTVStyle` (ex. `categoryNameFontSize`), **pas** une migration vers `FontRole` (préserver l'exception Direct) ; comportement Dynamic Type à recetter en Phase 6 |
| 2 | `TV/Sources/LiveTV+Card.swift:209` | `.font(.system(size: 20))` | Badge provider à côté de l'horaire de programme — **la même ligne HStack utilise `EnglobedDesign.font(.caption2)` pour l'horaire** (`LiveTV+Card.swift:205`) | **Incohérence de namespace intra-ligne, signalée sans correction** : deux sources de police sur une même ligne. Correction **non incontestable** sans recette (le choix du rôle cible modifie le rendu et le comportement Dynamic Type) — recommandée dans un sous-lot ultérieur avec validation visuelle Phase 6 ; tracée au registre (RP-15) |
| 3 | `TV/Sources/Shared/SubtitleOverlayView.swift:207` | `UIFont.systemFont(ofSize: size, weight: .semibold).fontDescriptor` | Rendu de sous-titres ; `size` est un **paramètre dynamique** (style du flux), famille éventuellement fournie par le flux ; commentaire de parité libass dans le code | **Exception justifiée, aucune évolution** — taille non « codée en dur » au sens design token ; contexte de rendu UIKit distinct documenté en §1 |

**Résultats nuls (preuves de propreté) :**
- `.font(.custom(...)` / `Font.custom` : **0 occurrence** (conforme DS-2).
- `.font(.system(...))` sans `size:` : **0 occurrence** hors tokens.
- Styles texte directs (`.largeTitle`, `.title`, `.body`, `.caption`…) **sans passer par `EnglobedDesign.font`** en SwiftUI : **0 occurrence** — toutes les occurrences trouvées sont des `GuideUIKitTheme.font` (UIKit, usage légitime du token du guide).
- `UIFont.systemFont(ofSize:)` hors `GuideUIKitTheme.swift` : **1 occurrence** (la #3 ci-dessus, justifiée).

**Pattern complémentaire conforme :** les `.monospacedDigit()` directs (horloge, progression lecteur, timers Music — ex. `PlayerScreen+Controls.swift:19`, `PlayerProgressViews.swift:25`) s'appliquent **au-dessus de tokens** `EnglobedDesign.mono(...)` : modificateur de fonctionnalité de police, pas un contournement de taille. À documenter comme pattern accepté.

## 3. Recommandations

1. **R1 — Documenter la frontière** (fait dans `design-system-foundation.md`, nouvelle sous-section datée LOT 3.2) : trois contextes, règles de non-migration, pattern `.monospacedDigit()` accepté.
2. **R2 — Sous-lot ultérieur (avec recette visuelle Phase 6)** : tokeniser les deux tailles Direct (#1 et #2) dans `LiveTVStyle` sous des rôles nommés, et aligner le badge provider (#2) sur le rôle retenu pour l'horaire — **uniquement après arbitrage du rendu cible**, car le changement affecte le visuel. Signalé, non exécuté dans ce lot (correction non incontestable sans recette).
3. **R3 — Recette Phase 6** : vérifier le comportement Dynamic Type des deux tailles fixes Direct (#1, #2) — une taille fixe ne grandit pas avec le réglage système ; si la lisibilité à distance l'exige, arbitrer entre taille fixe assumée (exception Direct documentée) et rôle Dynamic Type.
4. **R4 — Ne rien migrer** : `GuideUIKitTheme.font` et le helper de sous-titres restent en l'état ; toute uniformisation de noms serait du refactoring cosmétique exclu par A6.
5. **R5 — Arbitrage Inter** : reste ouvert et séparé (DS-2) ; ne pas le traiter dans les lots typographiques courants.

## 4. Vérifications exécutées et limites

- Requêtes lexicales repo-wide listées en §2, contexts lus pour les 3 occurrences (`LiveTV+CategoryMenu.swift:55-75`, `LiveTV+Card.swift:198-218`, `SubtitleOverlayView.swift:195-215`).
- `git diff --check` propre sur les modifications documentaires.
- **Limites :** inventaire lexical (pas d'analyseur Swift) ; aucun rendu, aucune compilation, aucun test — Dynamic Type réel, lisibilité à distance et recette Apple TV restent `NOT_RUN` jusqu'en Phase 6. Aucun code Swift modifié dans ce lot.
