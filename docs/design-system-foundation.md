# Design System — fondations tvOS 26.6

- **Phase** : DS-2 — convergence partielle de la dette résiduelle.
- **Date du contrôle statique** : 29 décembre 2026.
- **Statut** : modifications préparées statiquement, **non compilées, non testées et non recettées sur Apple TV**.
- **Cible minimale** : **tvOS 26.6**, sans fallback visuel pour les versions antérieures.
- **Détails et recette** : [audit de convergence DS-2](audits/design-system-convergence.md) et [validation](validation.md).

## 1. Migration de plateforme

| Élément | Cible |
| --- | --- |
| Application EnglobeD | tvOS 26.6 via `project.yml` |
| Top Shelf et sources partagées | tvOS 26.6 via le deployment target global |
| Huit packages locaux | `.tvOS("26.6")` |
| Tools SPM | 6.1 conservés |
| Langage de l’app | Swift 5 conservé |
| EnglobeDCore | Mode de langage Swift 5 conservé |
| AetherEngine | 7.85.0 conservé, sans changement de pin |
| Xcode / CI | Configurations actuelles conservées ; le SDK doit permettre de cibler tvOS 26.6 |

DS-2 ne change ni la cible, ni les packages, ni les modèles, les stores, les services, les appels réseau ou les règles de lecture.

## 2. Architecture des tokens

```text
TV/Sources/DesignSystem/Tokens/
├── EnglobedDesign.swift
├── EnglobedDesign+Colors.swift
├── EnglobedDesign+Materials.swift
├── EnglobedDesign+Layout.swift
├── EnglobedDesign+Typography.swift
└── EnglobedDesign+Motion.swift
```

`EnglobedDesign` est le namespace courant. Les anciens espaces ne sont pas supprimés tant que des appels actifs ou une identité de source le justifient.

| Espace | Responsabilité courante | État après DS-2 |
| --- | --- | --- |
| `EnglobedDesign` | Rôles typographiques, couleurs, layout, matériaux et mouvement | Namespace privilégié ; 334 appels `font`, 15 `mono`, 31 `icon` |
| `EnglobedTheme` | Personnalisation du fond/accent, métriques et couleurs legacy | Conservé ; anciennes API Inter et accesseurs de focus inutilisés retirés |
| `Theme` | Alias legacy | Conservé pour 32 appels `px`, 7 gris, `apply` et `refreshNavigationInsets` |
| `MediaTheme` | Alias de métriques média et de focus | Conservé pour 16 appels de focus ; tokens média dormants non fusionnés |

### Typographie

- Les rôles `EnglobedDesign.font` restent système et Dynamic Type. Les tailles custom et les SF Symbols n’ont pas été remplacés mécaniquement.
- `EnglobedDesign.mono` reste réservé aux temps, codes QR et diagnostics ; `EnglobedDesign.icon` aux SF Symbols.
- Les déclarations `EnglobedTypography`, `EnglobedTheme.Weight`, `fontName`, `font`, `symbol`, `mono` et `MediaTheme.FontRole`/`font`/`mediaSymbol` ont été retirées après recherche de références.
- Aucun `.custom(...)` ni référence `Inter-` ne reste dans les fichiers Swift. Les ressources `TV/Fonts`, les entrées `UIAppFonts` et la licence Inter sont conservés pour un arbitrage séparé.
- `TrailingIconLabel` a été supprimé comme style orphelin : son ancien appel `Theme.symbol` n’était pas un usage d’écran actif.

### Frontière typographique SwiftUI / UIKit / sous-titres (LOT 3.2 — 30 décembre 2026)

Trois contextes typographiques coexistent, documentés et **non migrant** (arbitrage A6) :

| Contexte | API | Mécanisme | Usages (30/12/2026) |
| --- | --- | --- | --- |
| Vues SwiftUI | `EnglobedDesign.font` (8 `FontRole`), `mono`, `icon` | styles texte système `Font.system` | 317 `font` · 15 `mono` · 32 `icon` |
| Guide EPG UIKit | `GuideUIKitTheme.font` | `UIFont.systemFont` + `UIFontMetrics.scaledFont` (tailles de base 76/57/48/38/31/25/23/29 pt) | 18 appels + affectations `label.font` dans les `GuideUIKit*` |
| Rendu des sous-titres | helper privé `SubtitleOverlayView.font(size:bold:italic:)` | `UIFontDescriptor`, taille dynamique fournie par le flux, parité libass | 1 construction (`SubtitleOverlayView.swift:207`) |

Règles actées : pas de migration UIKit↔SwiftUI (mécanismes non pontables sans perte) ; pas de partage de tokens entre contextes sans valeur **et** mécanisme identiques ; le contexte Direct SwiftUI conserve deux tailles en dur bornées (`LiveTV+CategoryMenu.swift:66`, `LiveTV+Card.swift:209`) tracées au registre (RP-15) pour un sous-lot ultérieur avec recette visuelle ; le pattern `.monospacedDigit()` au-dessus de `EnglobedDesign.mono` est accepté. Inventaire complet : [audit typographie LOT 3.2](audits/design-system-typography-lot-3-2.md). Les ressources Inter restent inchangées (arbitrage séparé DS-2). Validations de rendu : `NOT_RUN` jusqu'en Phase 6.

### Couleurs par défaut

| Rôle | Valeur | Contraste sur `#0B0D10` | Contraste sur `#1C1F25` |
| --- | --- | ---: | ---: |
| Background | `#0B0D10` | — | — |
| Surface opaque | `#1C1F25` | — | — |
| Texte principal | `#F4F6F8` | 17,96:1 | 15,24:1 |
| Texte secondaire | `#E3E6EA` | 15,54:1 | 13,19:1 |
| Texte tertiaire | `#AEB4BD` | 9,32:1 | 7,91:1 |
| Accent | `#9F92FF` | 7,44:1 | 6,31:1 |
| Live / erreur texte | `#FF7373` | 7,37:1 | 6,25:1 |
| Live fill | `#C93632` | — | — |

Ces ratios sont des calculs sRGB statiques, pas une validation de rendu sur téléviseur. `EnglobedDesign.onAccent` choisit l’encre ou le texte principal selon le contraste avec l’accent courant. `live` sert aux textes et tracés ; `liveFill` aux fonds de badges. Le focus reste blanc et indépendant de l’accent.

Les réglages personnalisés de fond et d’accent sont conservés. Les migrations `Theme.background` → `EnglobedDesign.background` et `Theme.brand500` → `EnglobedDesign.accent` sont des renommages vers le même calcul, pas un changement de palette.

La [table de correspondance DS-2](audits/design-system-convergence.md#4-correspondance-des-tokens-et-couleurs) détaille valeurs, usages, équivalence et risques. Les gris `#D1D1D1`, `#8F8F8F`, `#1C1C1C` et `#101010` ne sont notamment pas fusionnés avec des tokens proches mais différents.

### Layout, dimensions et mouvement

- Les espacements 8, 16, 24, 40 et 64 sont conservés ; `space32 = 32`, `space48 = 48` et `space80 = 80` complètent l’échelle pour le rythme des fiches. `sectionSpacing` est un alias de `space48`. `qualityBadgeHeight = 40` et `badgeRadius = 8` fixent les dimensions des badges techniques de source.
- Deux espacements `Theme.px(16)` sont migrés vers `space24` et un espacement de sections `Theme.px(32)` vers `sectionSpacing`, à valeur identique.
- Les 32 appels `Theme.px` restants correspondent à des dimensions custom sans équivalence de rôle démontrée.
- Les métriques `MediaTheme.focusReserve = 16`, `focusRingWidth = 4`, `focusRingOffset = 4` et ombres 21/12 ne sont pas remplacées par les valeurs différentes de `EnglobedDesign`.
- Les durées, ressorts, Reduce Motion et le Mode Allégé sont inchangés. Le délai de skeleton de 180 ms a été supprimé avec le conteneur legacy qui était son seul consommateur.

## 3. Composants, focus et états

Les composants communs et leurs consommateurs sont cartographiés dans [design-system-components.md](design-system-components.md).

- Cinq composants conservent `.buttonStyle(.card)` ; les styles custom actifs ne sont pas remplacés par similarité.
- `MediaFocusStyle` appelle directement `EnglobedDesign.focus` pour son anneau blanc. Largeurs, offsets, scales, ombres et animations sont inchangés. `MediaTextFieldStyle` et `YouTubeSearchBar`, sans consommateur, ont été supprimés dans le LOT 4.6 A1 ; les trois recherches utilisent `.searchable`.
- Les wrappers `Focused` sans effet de `MediaButtonStyle` et `MediaRowStyle` ont été retirés. Le type `Focused` reste utilisé ailleurs et n’a pas été supprimé.
- `EnglobedContentStateView` et `MediaContentStateView` conservent des responsabilités différentes. Les états inline média, les skeletons flexibles et les rails `SkeletonRow` restent spécialisés.
- `ContentStateView`, `ContentSkeletonGrid`, `ContentSkeletonStyle` et `Motion.skeletonDelayMs` ont été supprimés après absence de consommateur lexical.

## 4. Liquid Glass

### État courant

`RefonteGlassModifier` reste le point d’entrée commun :

- `.glassEffect(.regular, in:)` pour les surfaces fonctionnelles ;
- `.glassEffect(.clear, in:)` pour le cas explicite au-dessus d’un contenu clair, actuellement utilisé seulement en preview DEBUG ;
- surface opaque `#1C1F25` avec Reduce Transparency ;
- bordure renforcée avec Increase Contrast.

Douze appels directs de production à `Color.clear.englobedGlass` sont inventoriés : commandes, transports Music/lecteur, mini-lecteur, notices, panneaux, sélecteurs, browser de chaînes, connexion Stremio et lien Twitch. Aucun n’est appliqué directement à `MediaCard`.

Le seul `GlassEffectContainer` reste celui du transport du lecteur, avec un espacement de 20 pt identique au HStack. Dix modificateurs `.materialize` directs et les transitions paramétrables des contrôles restent locaux. Aucun `glassEffectID`, `glassEffectUnion`, `.interactive()`, `.buttonStyle(.glass)`, `.buttonStyle(.glassProminent)`, `.regularMaterial`, `.sheet` ou usage actif de `.matchedGeometry` n’a été ajouté.

### Règles communes

| API / rôle | Usage prévu |
| --- | --- |
| `.regular` | Panels, commandes et overlays fonctionnels |
| `.clear` | Uniquement au-dessus d’une image ou d’une vidéo, après recette de lisibilité |
| `.interactive()` | Vue custom réellement interactive, jamais en double avec un style natif |
| `GlassEffectContainer` | Groupe local de commandes partageant leur échantillonnage |
| `glassEffectID` / `glassEffectUnion` | Morphing ou union locale justifiée par la compréhension de l’interface |
| `.materialize` | Apparition/disparition locale des commandes |
| `.glass` / `.glassProminent` | Seulement après comparaison avec le style custom et recette du focus |
| `.card`, `.bordered`, `.borderedProminent` | Styles natifs privilégiés lorsque leur comportement tvOS est validé |

La sidebar reste le `TabView(.sidebarAdaptable)` système. DS-2 n’ajoute aucun effet verre : les opportunités de morphing des sélecteurs ou d’union de commandes sont documentées comme arbitrages, pas comme travaux acquis.

### Performance et SDK

- Pas de container global, pas de verre persistant sur chaque carte et pas de badges verre multipliés dans les grilles.
- Pas de bouton verre ajouté dans un parent déjà verre.
- Toute affirmation de performance devra venir d’un profilage Instruments sur Apple TV.
- La disponibilité et les signatures exactes des API dans le SDK Xcode 27.2/tvOS 26.6 ne sont pas validées dans l’environnement Linux de DS-2.

## 5. Vérifications statiques effectuées

- Recherche des symboles supprimés dans les 760 fichiers Swift de l’arbre, y compris `TV/Shared` et les packages.
- Aucune référence restante aux anciennes API typographiques, à `.custom(...)`, à `Inter-`, à `TrailingIconLabel`, `ContentStateView`, `ContentSkeletonGrid`, `ContentSkeletonStyle` ou `skeletonDelayMs`.
- Vérification des consommateurs des composants migrés et des états conservés, pas seulement de leurs déclarations.
- Vérification arithmétique des équivalences `px(16) = 24`, `px(32) = 48` et de la couleur de focus blanc.
- Inventaire lexical des styles de boutons, états, surfaces verre et API Liquid Glass.
- `git -c core.whitespace=cr-at-eol diff --check` après chaque lot.

Ces contrôles ne constituent ni une compilation, ni des tests, ni une validation du SDK ou du rendu.

## 6. Recette requise avant toute finalisation

1. Compiler l’app, le Top Shelf, les sources partagées et les packages avec le SDK tvOS 26.6 ; exécuter les six suites et les variants requis.
2. Recetter Dynamic Type, SF Symbols, accents/fonds personnalisés, progressions et dégradés.
3. Parcourir les styles de focus YouTube/Music, les menus, le retry et la notice deep-link à la Siri Remote.
4. Provoquer les états chargement/vide/erreur/offline avec et sans cache sur Detail, Home, Direct et YouTube.
5. Recetter les surfaces verre, Reduce Transparency, Increase Contrast, Reduce Motion, VoiceOver et la contenance des overlays.
6. Profiler les changements rapides de focus et les overlays sur une vraie Apple TV.

La recette détaillée et les risques sont dans [l’audit DS-2](audits/design-system-convergence.md#10-recette-manuelle-différée). Tant qu’ils ne sont pas consignés dans [validation.md](validation.md), le Design System n’est pas déclaré finalisé.

---

## 9. État courant après les LOT 3.1–3.6 (30 décembre 2026)

> Cette section **complète** les instantanés DS-2 ci-dessus (sections 1–8, conservés comme historique daté). Elle reflète le code réel vérifié repo-wide lors des LOT 3.1 à 3.6. Statuts : `STATICALLY_REVIEWED` ; compilation et rendu `NOT_RUN` jusqu'en Phase 6.

### Namespaces et comptages actuels

| Espace | État vérifié le 30/12/2026 |
| --- | --- |
| `EnglobedDesign` | Namespace unique SwiftUI : **317** appels `font`, **15** `mono`, **32** `icon` ; couleurs, espacements (8→80), rayons, matériaux, durées de fondu |
| `EnglobedTheme` | Personnalisation accent/fond (`apply`), insets de navigation, gris actifs (`gray200/400/800/900`, 7 appels), `metrics` et `colors` |
| `Theme` (alias) | 32 appels `px`, 7 appels gris, `apply`, `refreshNavigationInsets` |
| `MediaTheme` (alias) | **5 jetons de focus actifs (9 appels), déléguant à `EnglobedMetrics`** (LOT 3.3) ; les 30 jetons dormants ont été supprimés (A1) |
| `EnglobedMetrics` | **Source unique des littéraux de focus** : champs carte/bouton existants + variantes `media*`/`command*`/`railFocusReserve`/`direct*` (LOT 3.3, A2) |
| `Motion` | Durées/ressorts et helpers d'animation ; `FocusRing`, `focusLift` |
| `LiveTVStyle` | Exception Direct bornée (couleurs violet + layout) ; socle de focus partagé `focusFill`/`focusScaleValue` (LOT 3.4, A9) |
| `GuideUIKitTheme` | Contexte UIKit du guide EPG (`UIFontMetrics`) — frontière typographique documentée (LOT 3.2, A6) |

### Suppressions effectuées (traçabilité)

- LOT 3.3 (A1) : 30 jetons dormants de `MediaTheme.swift`.
- LOT 3.4 (A8) : `MediaRowStyle.swift`, `MediaMenuRowStyle.swift`, `MusicSongMenuRowStyle.swift` (alias) — zéro consommateur vérifié repo-wide.
- DS-2 (historique) : `ContentStateView`, `ContentSkeletonGrid`, `ContentSkeletonStyle`, `Motion.skeletonDelayMs`, anciennes API typographiques.
- Résidu tracé : case `.row` de `MediaFocusStyle.Kind` sans appelant (RP-16), conservé pour évaluation Phase 6.

### Composants : mutualisés vs volontairement distincts

- **Mutualisés** : cartes via `MediaCard` (les cartes univers le composent), rows via `ListRow`, états plein écran via `EnglobedMessageStateView`, badges via `SourceBadge`, skeletons via `EnglobedSkeletonView`, boutons de commande via `RefonteCommandButtonStyle`, en-têtes via `SectionHeader`/`HeroHeader`.
- **Volontairement distincts** (décisions utilisateur 30/12/2026) : `MediaEmptyStateView` vs `EnglobedMessageStateView(.empty)` (A11), les 3 vues d'erreur inline (A12), les 2 barres de progression aux contrats divergents (A13) — différences, consommateurs, critères de décision et validations Phase 6 : [audit LOT 3.5 §7](audits/design-system-components-lot-3-5.md#7-addendum--décisions-a11a12a13-30-décembre-2026). Variantes métier (cartes univers, kinds de `MediaLoadingView`, rows Direct/UIKit, messages d'erreur métier) documentées dans [l'audit LOT 3.5](audits/design-system-components-lot-3-5.md).

### Sujets différés (synthèse)

| Sujet | État au 30/12/2026 |
| --- | --- |
| A3 (jetons `live`/`error` même valeur) | Ouvert |
| A4 (autres tokens dormants : gris, `EnglobedDesign+Layout`, champs `colors`, `EnglobedMetrics`) | Ouvert |
| A5 (tokenisation des opacités) | Ouvert — conditionne A10/RP-17 et le volet couleurs de A13/RP-21 |
| A10 (états pressé/désactivé des boutons) | **Reporté** (A5 + Phase 6) |
| A11/A12/A13 (états vide, erreurs inline, progressions) | **Documentés, implémentations conservées** ; critères + validations Phase 6 (audit LOT 3.5 §7) |
| RP-14 (échelles de durées `Motion` vs `EnglobedDesign+Motion`) | Ouvert — lot dédié à planifier |
| RP-15 (tailles de police en dur Direct) | Ouvert — sous-lot avec recette visuelle |
| RP-22 (constats mineurs LOT 3.5 : Twitch, icônes, `ContentState.swift`) | Documenté — C6 territoire LOT 2.2 |
| Inter / `UIAppFonts` | Arbitrage séparé DS-2, hors LOT 3.2 |

Audits de référence : [LOT 3.1 tokens](audits/design-system-tokens-lot-3-1.md), [LOT 3.2 typographie](audits/design-system-typography-lot-3-2.md), [LOT 3.4 boutons](audits/design-system-buttons-lot-3-4.md), [LOT 3.5 composants](audits/design-system-components-lot-3-5.md), [LOT 3.6 documentation](audits/design-system-documentation-lot-3-6.md). Registre central : [REGISTRE_RISQUES_VALIDATION_DIFFEREE.md](audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md).
