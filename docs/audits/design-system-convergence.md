# Design System — convergence DS-2

- **Date du contrôle statique** : 29 décembre 2026.
- **Base** : `main` à `053606a` ; branche `vibe/ds2-convergence-85915c`.
- **Commits de code** : `b51e7ff`, `86ebb96`, `5c17f94`, `864c510`, `9ef3394`.
- **Méthode** : lectures croisées, recherches de références dans les 760 fichiers Swift de l’arbre, comparaison des signatures et des valeurs, inventaire des consommateurs. Aucune compilation, aucun test automatisé, aucun build, aucune CI et aucune recette Apple TV.
- **Statut** : convergence **partielle**. Les suppressions reposent sur une preuve lexicale, pas sur un type-checking Swift. Le SDK tvOS et le rendu sur appareil restent à valider.

## 1. Résultat synthétique

### Systèmes conservés

- `EnglobedDesign` reste le namespace des rôles typographiques, couleurs courantes, espacements, dimensions, matériaux et animations.
- `EnglobedTheme` conserve la personnalisation du fond et de l’accent, les métriques legacy encore appelées et les couleurs legacy actives.
- `Theme` reste un alias actif : 32 appels `Theme.px`, 7 appels `Theme.gray*`, ainsi que l’application du thème et le rafraîchissement des inserts de navigation.
- `MediaTheme` reste un alias actif pour 16 appels de métriques de focus. Ses couleurs et dimensions média sans appel lexical sont conservées pour ne pas effacer une identité de source sur la seule base de son ancienneté.
- Les styles natifs `.card` et `.bordered`, les styles custom encore consommés, les états média spécialisés et les surfaces Liquid Glass existantes sont conservés.

### Systèmes ou déclarations supprimés

- La chaîne typographique Inter inactive : `EnglobedTypography`, `EnglobedTheme.Weight`, `fontName`, `font`, `symbol`, `mono`, les constantes de tailles associées et `MediaTheme.FontRole`/`font`/`mediaSymbol`.
- `TrailingIconLabel`, dont la seule référence lexicale était sa propre déclaration.
- `ContentStateView`, `ContentSkeletonGrid`, `ContentSkeletonStyle` et `Motion.skeletonDelayMs`, sans consommateur hors de leurs propres déclarations.
- `MediaTheme.focusRing` après migration de ses deux consommateurs vers `EnglobedDesign.focus`.
- `EnglobedTheme.ringWidth` et `ringOffset`, sans appel lexical.
- Les wrappers `Focused` de `MediaButtonStyle` et `MediaRowStyle` dont la valeur lue ne changeait aucun rendu.

### Migrations effectuées

- Cinq appels de fond `Theme.background` vers `EnglobedDesign.background`.
- Deux appels d’accent `Theme.brand500` vers `EnglobedDesign.accent`.
- Deux espacements `Theme.px(16)` vers `EnglobedDesign.space24` et un espacement de sections `Theme.px(32)` vers `EnglobedDesign.sectionSpacing`.
- Deux anneaux `MediaTheme.focusRing` vers `EnglobedDesign.focus`, à couleur strictement identique.

### Aucun changement de code Liquid Glass en DS-2

Les surfaces existantes ont été inventoriées, mais aucune API n’a été ajoutée. Les opportunités de morphing ou d’interaction supplémentaire restent subordonnées à un besoin UX démontré, à la disponibilité effective dans le SDK Xcode et à une recette sur Apple TV.

## 2. Lots réalisés

| Lot | Commit | Changement net | Limite |
| --- | --- | --- | --- |
| Typographie | `b51e7ff` | Suppression des anciennes API typographiques sans consommateur | Preuve lexicale seulement |
| Tokens | `86ebb96` | Migration de fond, accent et trois espacements strictement équivalents | Aucune fusion de gris ou de dimensions custom |
| Focus | `5c17f94` | Couleur de focus convergée et branches redondantes retirées | Scales, ombres, largeurs et animations conservés |
| États de contenu | `864c510` | Suppression de 223 lignes de conteneur/grid legacy orphelins et de leur délai de 180 ms | Aucun conteneur actif fusionné |
| Label orphelin | `9ef3394` | Suppression de `TrailingIconLabel` après revue des consommateurs | L’appel `Theme.symbol` qu’il contenait n’était donc pas actif |
| Liquid Glass | Aucun commit de code | Inventaire et arbitrages documentés | SDK et rendu device non vérifiés |

## 3. Typographie

### 3.1 État courant

| API | Appels lexicaux courants | Décision |
| --- | ---: | --- |
| `EnglobedDesign.font` | 334 dans 114 fichiers | Conservé : rôles système et Dynamic Type |
| `EnglobedDesign.mono` | 15 dans 13 fichiers | Conservé pour temps, QR et diagnostics |
| `EnglobedDesign.icon` | 31 dans 25 fichiers | Conservé pour les SF Symbols |
| `Theme.font` / `MediaTheme.font` / `EnglobedTheme.font` | 0 | Anciennes déclarations supprimées |
| `Theme.typography` / `EnglobedTheme.typography` | 0 | Propriété et type associé supprimés |
| `Theme.symbol` / `MediaTheme.mediaSymbol` | 0 | Anciennes déclarations supprimées |
| `Theme.mono` / `MediaTheme.mono` | 0 | Anciennes déclarations supprimées |
| `.custom(...)` et références `Inter-` dans Swift | 0 | Aucune police custom active détectée |

Les tailles personnalisées encore présentes dans des appels système ou des icônes n’ont pas été remplacées mécaniquement par des rôles. Les graisses, les rôles monospace et les SF Symbols sont inchangés.

### 3.2 Distinction entre usage actif et code mort

- Les appels `Theme.font` et `MediaTheme.font` avaient déjà disparu des écrans avant DS-2. Les déclarations restantes formaient une chaîne interne sans consommateur externe.
- `TrailingIconLabel` contenait bien un appel `Theme.symbol(12)`, initialement migré à valeur égale vers 18 pt. La revue des consommateurs a ensuite trouvé uniquement la déclaration du style, sans application `.labelStyle(TrailingIconLabel())`. Le fichier a donc été supprimé dans `9ef3394` ; il n’y a pas d’écran à recetter pour ce style.
- Les fichiers `TV/Fonts`, les entrées `UIAppFonts` de `project.yml` et la mention de licence Inter dans le README sont **conservés**. Leur retrait est un arbitrage de ressources distinct, pas une conséquence automatique de l’absence d’appel Swift.

### 3.3 Risques restants

- Une référence dynamique ou générée ne peut pas être exclue par une recherche lexicale ; la compilation de toutes les cibles reste obligatoire.
- Dynamic Type extrême, les graisses et les SF Symbols doivent être recettés sur les écrans réels, même si aucun appel Inter actif ne subsiste.
- La suppression des ressources Inter ne doit pas être déduite de ce seul audit.

## 4. Correspondance des tokens et couleurs

### 4.1 Migrations et conservations démontrées

| Ancien token | Nouveau token | Valeur | Usages constatés | Équivalence réelle | Risque de changement |
| --- | --- | --- | --- | --- | --- |
| `Theme.background` | `EnglobedDesign.background` | Fond custom ou `#0B0D10` | 5 appels : `ItemBackdrop` ×4, `ArtWash` ×1 | Exacte : le nouveau token renvoie vers la même propriété | Dégradés et fonds personnalisés à recetter ; migré |
| `Theme.brand500` | `EnglobedDesign.accent` | Accent custom ou `#9F92FF` | 2 appels dans `PlaybackProgressBar` | Exacte : même accent personnalisé | Contraste de progression sur images ; migré |
| `Theme.px(16)` pour un espacement | `EnglobedDesign.space24` | `16 × 1,5 = 24 pt` | `MainViewContent` deep-link, `Places/DayRow` | Exacte en valeur et en rôle d’espacement | Faible ; migré |
| `Theme.px(32)` pour les sections Activity | `EnglobedDesign.sectionSpacing` | `32 × 1,5 = 48 pt` | `Places/ActivityView` | Exacte en valeur et en rôle de section | Faible ; migré |
| `MediaTheme.focusRing` | `EnglobedDesign.focus` | Blanc | `MediaFocusStyle`, `MediaTextFieldStyle` | Exacte : les deux chemins aboutissaient au blanc | Rendu du focus à recetter ; migré |
| `Theme.gray200` | Aucun | `#D1D1D1` | 2 appels : `SoftPillLabel`, `SeasonPosterPicker` | `secondaryText` `#E3E6EA` n’est pas équivalent | Contraste et hiérarchie ; conservé |
| `Theme.gray400` | Aucun | `#8F8F8F` | 2 appels dans `Places` | `tertiaryText` `#AEB4BD` n’est pas équivalent | Méta plus claire si fusionnée ; conservé |
| `Theme.gray800` | Aucun | `#1C1C1C` | 1 appel dans `SoftPillLabel` | `opaqueSurface` `#1C1F25` n’est pas équivalent | Teinte de surface ; conservé |
| `Theme.gray900` | Aucun | `#101010` | `RemoteImage`, `ArtWash` | Ni `#0B0D10` ni `MediaTheme.surface` `#111110` ne sont identiques | Placeholder et wash ; conservé |
| `Theme.gray300` | Aucun | `#CACACA` | 0 appel lexical | Pas de migration active | Déclaration dormante conservée pour arbitrage |
| `Theme.gray500` | Aucun | `#6E6E6E` | 0 appel lexical | Réservé historique aux séparateurs | Déclaration dormante conservée |
| `Theme.gray700` | Aucun | `#363636` | 0 appel lexical | Aucune équivalence démontrée | Déclaration dormante conservée |
| `Theme.star` | Aucun | `#FACC15` | 0 appel lexical | Couleur de notation spécialisée | Déclaration dormante conservée |
| `MediaTheme.focusReserve` | Aucun | 16 pt | 9 appels | `EnglobedDesign.focusReserve` vaut 96 pt | Forte modification de layout ; conservé |
| `MediaTheme.focusRingWidth` | Aucun | 4 pt | 3 appels | Pas de token courant identique | Anneau plus fin/épais si fusionné ; conservé |
| `MediaTheme.focusRingOffset` | Aucun | 4 pt | 2 appels | Les métriques `focusLift` utilisent 3 pt | Dépassement et clipping ; conservé |
| `MediaTheme.focusShadowRadius` / `focusShadowOffset` | Aucun | 21 / 12 pt | 1 appel chacun | `EnglobedDesign` utilise 50 / 24 pt | Élévation très différente ; conservé |

Les couleurs et dimensions de `MediaTheme` sans appel lexical n’ont pas été supprimées. Elles ne sont pas comptées comme usages actifs et ne doivent pas être fusionnées avec les tokens courants sur la seule proximité de leurs valeurs.

### 4.2 Dette `Theme.px` restante

Il reste **32 appels sur 31 lignes dans 9 fichiers**. Ce sont des dimensions custom, des rayons, des marges ou des tailles d’image sans équivalent de rôle démontré.

| Fichier | Appels | Raison de conservation |
| --- | ---: | --- |
| `Theme+Styles.swift` | 5 | Pilule, progression et logo aux dimensions legacy |
| `PageTitle.swift` | 1 | Marge haute custom |
| `NavigationRoutes.swift` | 2 | Anciens inserts de navigation encore calculés |
| `Motion.swift` | 2 | Décalages d’apparition de 15 et 21 pt |
| `MainViewContent.swift` | 7 | Notice, sortie et panneau aux dimensions custom |
| `SeasonPosterPicker.swift` | 6 | Espacements, progression, rayon et bordure de sélection |
| `Places.swift` | 4 | Espacements et marge basse Activity |
| `ArtWash.swift` | 3 | Taille cible et flou de l’artwork |
| `ItemBackdrop.swift` | 2 | Hauteur du backdrop et stop de dégradé |

`Theme.px(16)` restante dans `MainViewContent` est un **rayon de 24 pt**, pas un espacement : elle n’a pas été remplacée par `space24`. Les deux `Theme.px(32)` restantes sont une hauteur de logo et un padding de 48 pt, pas des espacements de section.

## 5. Boutons et focus tvOS

### 5.1 Inventaire courant

| Système | Usages | Décision DS-2 |
| --- | --- | --- |
| `.buttonStyle(.card)` | 5 composants : `MediaCard`, `YouTubeCard`, `YouTubeHeroView`, `YouTubeLocalSubscriptionCardView`, `SeasonPosterPicker` | Conservé ; focus natif |
| `.buttonStyle(.bordered)` | `ActionMenu`, `EnglobedOfflineBanner`, démo DEBUG | Conservé |
| `RefonteCommandButtonStyle` | Commandes glass, prominent, destructive, plain et surface | Conservé ; métriques de commande distinctes |
| `MediaButtonStyle` | Nombreuses actions YouTube et retry de `MediaErrorView` | Conservé ; wrapper sans effet retiré |
| `MediaRowStyle` | Rows YouTube, recherche et détail | Conservé ; wrapper sans effet retiré |
| `MediaMenuRowStyle` | Menu YouTube et alias `MusicSongMenuRowStyle` | Conservé ; sélection et focus restent distincts |
| `SoftPillStyle` / `.focusLift` | Notice deep-link de `MainViewContent` | Conservé ; migration native non démontrée |
| `.mediaFocus` | `MediaButtonStyle`, `MediaRowStyle`, `MediaMenuRowStyle` | Conservé ; anneau désormais appelé directement via `EnglobedDesign.focus` |
| `MediaTextFieldStyle` | `YouTubeSearchBar` | Conservé ; anneau blanc direct, largeur de 4 pt inchangée |
| `.buttonStyle(.plain)` natif | 0 | Aucun nouveau cas ajouté |
| `.buttonStyle(.glass)` / `.glassProminent` | 0 | Aucun remplacement natif improvisé |

### 5.2 Métriques volontairement non fusionnées

- `MediaFocusStyle` conserve scales 1,06/1,05/1, anneau de 4 pt, offset de 4 pt, ombre 0,32 avec rayon 21 pt et offset 12 pt, animation 0,18 s ou 0,01 s avec Reduce Motion.
- `EnglobedFocusStyle`/`focusLift` conserve ses propres métriques : anneau de 4,5 pt, offset de 3 pt, rayon de carte de 12 pt et ressort `Motion.focus`.
- `RefonteCommandButtonBody` conserve le scale de commande 1,08 et son indication de focus blanche propre.

Ces systèmes se ressemblent, mais leurs valeurs et leurs rôles ne sont pas identiques. Les fusionner auraient changé la géométrie du focus.

### 5.3 Points à recetter

- Visibilité immédiate de l’anneau blanc, absence de clipping dans les rails et menus, et absence d’élément invisible focusable.
- Focus initial et restauration après `fullScreenCover`, fermeture par Menu et traversal droite au moins cinq fois dans les modales.
- Distinction entre sélection accentuée et focus blanc dans `MediaMenuRowStyle`, `SectionPills` et les filtres YouTube.
- Les `@FocusState` de `MediaErrorView` et `EnglobedMessageStateView` sont déclarés avec des scopes par défaut ; leur comportement réel ne peut pas être prouvé statiquement.
- Reduce Motion, Reduce Transparency, Increase Contrast et VoiceOver sur chaque famille de style.

## 6. États de contenu

| Composant | Responsabilité réelle | Consommateurs constatés | Décision |
| --- | --- | --- | --- |
| `EnglobedContentStateView` | Phase générique, skeleton injecté, action empty, offline avec ou sans cache | `DetailView`, `Home`, `LiveTV+Grid`, `YouTubePageContentView`, démo DEBUG | Conservé |
| `MediaContentStateView` | Chargement média typé, empty avec icône, erreur/offline inline et retry non optionnel | `YouTubeCollectionView`, `YouTubePageContentView` | Conservé |
| `EnglobedMessageStateView` | État plein empty/error/offline, actions primaire/secondaire et scope de focus | Plusieurs univers et panneaux | Conservé |
| `MediaEmptyStateView` | Empty média avec icône, titre et message optionnel, sans action | `MediaContentStateView`, Music Now Playing, YouTube | Conservé |
| `MediaErrorView` | Erreur inline avec icône et retry | `MediaContentStateView`, `YouTubeInlineErrorView` | Conservé |
| `MediaLoadingView` | Skeletons flexibles hero, carte, row, collection et song | Six fichiers YouTube/Music et conteneur média | Conservé |
| `EnglobedSkeletonView` / `RefonteSkeletonGrid` | Formes unitaires et grilles de rails/catalogues | Accueil, recherche, catalogues, Music, YouTube | Conservés |
| `SkeletonRow` / `HomeCatalogSkeletonList` | Rails legacy avec titre, nombre de cartes et dimensions de shelf | Accueil, abonnements, historique lié, page YouTube | Conservés |

`ContentStateView` apportait historiquement un skeleton différé de 180 ms, une attention à `placeActive` et un focus de retry. Ces comportements n’ont **pas** été portés dans une autre vue, car aucun consommateur du conteneur n’existait dans les sources. `SkeletonRow`, qui reste actif, a été préservé dans le même fichier.

Le chargement, l’erreur, le vide, l’indisponibilité et le rafraîchissement partagent les tokens visuels, mais les conteneurs actifs ne sont pas fonctionnellement identiques : aucune fusion structurelle n’est justifiée.

## 7. Liquid Glass

### 7.1 Inventaire des API

| API | État statique | Arbitrage |
| --- | --- | --- |
| `.glassEffect(.regular, in:)` | Centralisé dans `RefonteGlassModifier` | Conservé pour panels et commandes |
| `.glassEffect(.clear, in:)` | Présent dans le modificateur, utilisé seulement par une preview DEBUG | Aucun usage production ajouté ; contraste à prouver avant usage vidéo/image |
| `Glass.regular` / `Glass.clear` | Utilisés via les deux branches du modificateur | Conservés |
| `GlassEffectContainer` | 1, dans `PlayerScreen+Controls`, espacement 20 identique au HStack | Conservé localement ; aucun container global |
| `.glassEffectTransition(.materialize)` | 10 modificateurs directs, plus 4 appels paramétrés et 2 modificateurs génériques | Conservé pour apparitions locales |
| `.identity` | Défaut de `CircleGlassButton` et `PlayerControlButtons` | Conservé pour ne pas animer les autres écrans |
| `glassEffectID` | 0 | Morphing de sélection éventuel de `SectionPills` différé |
| `glassEffectUnion` | 0 | Aucune forme nécessitant une union démontrée |
| `.interactive()` | 0 | Les `Button` et styles ont déjà l’interaction ; pas de double mécanisme |
| `.buttonStyle(.glass)` / `.glassProminent` | 0 | Le style custom existant est conservé en attendant une comparaison device |
| `.regularMaterial` | 0 | Aucun retour en arrière |
| `.sheet` | 0 | Les overlays tvOS restent en `fullScreenCover` |
| `.matchedGeometry` | Aucun usage actif | Aucune animation morphologique globale |

### 7.2 Surfaces directes de production

Les 12 appels `Color.clear.englobedGlass` se répartissent ainsi :

- commandes : `RefonteCommandButtonBody`, `TransportBar` ;
- lecteur et Music : `MusicNowPlayingTransportView`, `MusicMiniPlayerView`, notice de `MusicView+Shelves`, `ZapBanner+Layout` ;
- panneaux et sélecteurs : `OptionsPanel`, `SettingsPanel`, `SectionPills`, `PlayerChannelBrowser`, `StremioSignInView`, `TwitchLinkView`.

S’y ajoutent les previews DEBUG de `RefonteGlassModifier`. `SectionPills` utilise des pilules `.plain` dans un contenant verre, pas des boutons verre empilés. `SettingsPanel` conserve un chemin opaque lorsque `usesGlass` est faux. Aucun `englobedGlass` n’est appliqué directement à `MediaCard`.

### 7.3 Opportunités évaluées

- **Navigation/sidebar** : le `TabView(.sidebarAdaptable)` système reste la réponse native ; pas de sidebar verre custom.
- **Menus contextuels** : les menus natifs sont conservés ; pas de second panneau verre.
- **Overlays et panneaux** : le verre existant est limité aux surfaces fonctionnelles ; les erreurs et actions destructives peuvent rester opaques.
- **Lecteur et mini-lecteur** : les contrôles sont déjà verre et regroupés localement lorsque nécessaire.
- **Sélecteurs** : `SectionPills` est déjà verre. Un `glassEffectID` pourrait morpher la sélection, mais ce n’est pas nécessaire à la compréhension actuelle et ajouterait une animation à recetter.
- **Actions flottantes** : `CircleGlassButton` couvre le besoin existant ; `.interactive()` et les styles natifs glass ne sont pas ajoutés en double.

Le projet cible tvOS 26.6 et la CI documentée utilise Xcode 27.2, mais le SDK n’est pas disponible dans cet environnement Linux. La disponibilité et les signatures exactes de toutes les API citées ne sont donc **pas validées par compilation** dans DS-2.

## 8. Arbitrages nécessaires

1. **Ressources Inter** : conserver ou retirer `TV/Fonts`, `UIAppFonts` et la licence associée après confirmation qu’aucun usage futur n’est souhaité.
2. **Alias `Theme` / `MediaTheme`** : leur suppression complète exige de traiter les 32 appels `px`, 7 gris, 16 métriques de focus et la personnalisation ; ce n’est pas réalisé.
3. **Tokens média dormants** : décider quelles couleurs et dimensions `MediaTheme` portent encore une identité de source avant tout nettoyage.
4. **Focus custom vers natif** : migrer écran par écran seulement après captures avant/après et recette Siri Remote ; ne pas remplacer les métriques sur la seule similarité.
5. **Morphing Liquid Glass** : n’envisager `glassEffectID`/`glassEffectUnion` que pour une transition qui améliore la compréhension de la sélection ou d’un panneau.
6. **SDK et accessibilité** : valider les signatures tvOS 26.6, Dynamic Type, VoiceOver, Reduce Motion/Transparency et Increase Contrast sur la chaîne d’outils réelle.

## 9. Risques de régression

| Risque | Niveau | Mitigation |
| --- | --- | --- |
| Faux négatif d’une recherche lexicale sur une suppression | Impact élevé, probabilité inconnue | Compiler app, Top Shelf, Shared et packages ; rechercher les diagnostics de symboles |
| Changement d’identité de vue après retrait des wrappers `Focused` | Moyen | Recetter focus et retour des boutons/rows YouTube et du retry média |
| Contraste avec accent ou fond personnalisé | Moyen | Tester les presets et des couleurs custom claires/sombres sur progression et dégradés |
| Suppression du conteneur d’état legacy | Faible si l’inventaire est complet | Tests de fumée Detail, Home, Direct et YouTube après compilation |
| Régression Dynamic Type ou SF Symbols | Moyen | Recette des tailles extrêmes, graisses, temps monospace et icônes |
| Verre superposé, clipping ou coût GPU | Inconnu sans device | Recette des surfaces existantes et profilage Instruments ; DS-2 n’ajoute aucun effet |

## 10. Recette manuelle différée

1. **Compiler plus tard** avec Xcode 27.2/SDK tvOS 26.6 l’app, le Top Shelf et les sources partagées ; exécuter les six suites et les variants AetherEngine requis. Consigner SHA, chaîne d’outils et résultats dans `docs/validation.md`.
2. **Typographie** : parcourir tous les univers avec Dynamic Type extrême ; vérifier titres, corps, légendes, graisses, temps monospace, QR et SF Symbols. Ne pas recetter `TrailingIconLabel`, supprimé comme orphelin.
3. **Tokens** : vérifier les progressions de `YouTubeCard`, `YouTubeRow` et `SeasonPosterPicker` avec accent par défaut/personnalisé ; les dégradés de `YouTubeDetailView` et `WashBackground` avec fond par défaut/personnalisé ; l’espacement Activity et la notice deep-link.
4. **Focus** : parcourir recherche YouTube, filtres, pickers, détail, collections, historique, rows, menu d’un titre et menu Music. Vérifier anneau blanc, sélection distincte, absence de clipping, focus initial, Menu et restauration.
5. **États** : provoquer chargement, vide, erreur, offline avec cache et offline sans cache sur Detail, Home, Direct et YouTube. Vérifier skeletons, retry, accessibilité et absence d’écran cassé après suppression du conteneur orphelin.
6. **Liquid Glass** : recetter transport du lecteur, mini-lecteur, Now Playing, `SectionPills`, panneaux Options/Settings, browser de chaînes, connexion Stremio, zapping et notice Music. Vérifier lisibilité, verre superposé, Reduce Transparency (`#1C1F25`), Increase Contrast et Reduce Motion.
7. **Navigation** : vérifier sidebar, deep links, Top Shelf, contenance des `fullScreenCover` et retour du focus à l’origine.
8. **Performance** : profiler sur une vraie Apple TV les changements rapides de focus, rails, mini-lecteur et overlays avant toute affirmation de fluidité.

Tant que ces contrôles ne sont pas consignés, DS-2 ne doit pas être présenté comme la finalisation du Design System.
