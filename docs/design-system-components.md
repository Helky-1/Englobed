# Design System — cartographie des composants

- **État** : photographie statique après la phase 1F, le 29 décembre 2026.
- **Cible** : tvOS 26.6, SwiftUI et Siri Remote.
- **Limite** : ce document décrit les références présentes dans le code ; il ne constitue ni une compilation, ni des tests, ni une recette sur Apple TV.
- **Règles associées** : [fondations et tokens](design-system-foundation.md), [règles graphiques](design-regles.md) et [validation](validation.md).

## 1. Tokens et namespaces

| Espace | Responsabilité | État après 1F |
| --- | --- | --- |
| `EnglobedDesign` | Couleurs, typographie système, espacements, dimensions, rayons, matériaux et animations | Namespace unique pour les tokens de la refonte ; les appels utilisent directement `EnglobedDesign` |
| `EnglobedTheme` | Personnalisation du fond et de l’accent, anciens metrics et couleurs legacy | Conservé pour ne pas changer les réglages ni migrer tout le legacy en 1F |
| `Theme` / `MediaTheme` | Anciens accès aux metrics, couleurs, fontes Inter et reserves de focus | Encore actifs sur des chemins précis ; convergence non réalisée en 1F |

Les fichiers de tokens sont dans `TV/Sources/DesignSystem/Tokens/` :

- `EnglobedDesign+Colors.swift` : texte, accent, direct/erreur et contraste sur accent ;
- `EnglobedDesign+Typography.swift` : rôles de fontes système et monospace ;
- `EnglobedDesign+Layout.swift` : espacements, grilles, rayons, badges et focus ;
- `EnglobedDesign+Materials.swift` : surfaces opaques, bordures, sélections et badges ;
- `EnglobedDesign+Motion.swift` : durées de fondu et prise en compte de Reduce Motion.

L’alias temporaire `EnglobedTheme.Design` a été supprimé. Les anciennes mentions dans les audits et fiches R0–R13 sont des archives datées, pas des API à réutiliser.

## 2. Composants communs et consommateurs

| Composant | Rôle | Consommateurs ou périmètre constatés |
| --- | --- | --- |
| `MediaCard` | Carte de contenu, image dominante, progression et badges | Catalogues, accueil, Direct, Music, Twitch, YouTube et rails ; focus natif `.buttonStyle(.card)` |
| `Shelf` | Rail avec titre et contenu | Accueil, détail, recherche, Music, YouTube et plusieurs écrans legacy |
| `SectionHeader` | Titre de section, note et accessoire | `Shelf`, recherche, abonnements YouTube, statistiques Music, `SettingsSectionHeader` et squelettes |
| `SourceBadge` | Badge neutre, Direct ou accent | `MediaCard`, `YouTubeCard` et `WatchedBadge` |
| `ListRow` | Ligne de liste, sélecteur ou action avec métadonnées | Files Music, panneaux, réglages, versions, browser de chaînes et menus YouTube |
| `SectionPills` | Filtres et sélecteurs en pilules | Détail, Direct, Music, réglages IPTV, versions et navigation YouTube |
| `HeroHeader` | En-tête de fiche avec illustration et actions | Détail Stremio, collections et plusieurs parcours YouTube ; pas de nouvel accueil transversal |
| `PrimaryPlayButton` | Action de lecture principale | Headers de détail, collections, Music et guides |
| `CircleGlassButton` | Action circulaire secondaire ou contrôle de lecture | Headers, mini-lecteur, Music Now Playing, lecteur et panneaux |
| `OptionsPanel` | Panneau d’options génériques | Music, lecteur, versions et menus YouTube |
| `SettingsPanel` | Panneau de réglages contextuel | Réglages et commandes associées |
| `ActionMenu` | Menu d’actions avec modèle `Item` | `SectionPills`, actions de détail et démo DEBUG |
| `TransportBar` | Barre de transport de démonstration | `RefonteDemoView` et previews ; ne pas le confondre avec les transports de production Music/lecteur |

Les cartes conservent leur image et leur texte comme contenu principal. Liquid Glass n’est pas appliqué systématiquement à toute l’affiche ; les badges et commandes flottantes sont traités séparément.

## 3. Boutons, focus et interactions

### Styles natifs retenus

Cinq composants utilisent `.buttonStyle(.card)` :

- `TV/Sources/DesignSystem/MediaCard.swift` ;
- `TV/Sources/YouTubeCard.swift` ;
- `TV/Sources/YouTubeHeroView.swift` ;
- `TV/Sources/YouTubeLocalSubscriptionCardView.swift` ;
- `TV/Sources/SeasonPosterPicker.swift`.

`RefonteCommandButtonStyle` couvre les commandes avec les apparences `glass`, `prominent`, `destructive`, `plain` et `surface`. L’ancienne apparence `card` et ses branches spécifiques ont été supprimées en 1F après vérification de l’absence d’appel.

### Dette de focus encore active

Le principe « focus natif d’abord » ne signifie pas que tout l’ancien système a déjà été retiré :

- `MediaButtonStyle`, `MediaMenuRowStyle` et `MediaRowStyle` utilisent encore `.mediaFocus` ;
- `SoftPillStyle` et deux entrées de `Shell.swift` utilisent encore `.focusLift` ;
- `MediaTextFieldStyle` reste utilisé par `YouTubeSearchBar` ;
- `EnglobedFocusStyle`, `EnglobedFocusKind` et les alias de `Motion.swift` restent donc nécessaires.

Ces chemins sont documentés comme dette de convergence. Ils ne doivent pas être supprimés sans migration de leurs consommateurs et recette Siri Remote.

Les overlays tvOS utilisent `.fullScreenCover`, pas `.sheet`. Le menu YouTube legacy conserve son panneau centré, son défilement, `.onExitCommand` et la restauration/exécution des actions différées.

## 4. États d’interface

| Famille | Composants | Utilisation |
| --- | --- | --- |
| États pleins communs | `EnglobedMessageStateView`, `EnglobedOfflineBanner` | Vide, erreur, hors ligne et cache hors ligne dans plusieurs univers |
| États média | `MediaEmptyStateView`, `MediaErrorView`, `MediaLoadingView` | YouTube, Music Now Playing et `MediaContentStateView` |
| Conteneurs de phase | `EnglobedContentStateView`, `ContentStateView`, `MediaContentStateView` | Chemins différents encore actifs ; pas de fusion structurelle en 1F |
| Skeletons | `EnglobedSkeletonView`, `RefonteSkeletonGrid`, `ContentSkeletonGrid`, `SkeletonRow` | Chargement des rails, grilles et écrans legacy |

Les fills de squelette utilisent `EnglobedDesign.skeletonSurface`. L’ancien `Shimmer` sans appel a été supprimé ; aucun délai de chargement, callback de retry ou règle métier n’a été changé en 1F.

## 5. Surfaces Liquid Glass

Le point d’entrée commun est `Color.clear.englobedGlass(shape:variant:borderOpacity:)`, implémenté par `RefonteGlassModifier` :

- `.regular` pour les surfaces fonctionnelles ;
- `.clear(overLightContent:)` uniquement pour le cas explicite au-dessus d’un contenu clair ;
- surface opaque `#1C1F25` avec Reduce Transparency ;
- bordure renforcée avec Increase Contrast.

Les transitions `.materialize` sont locales aux contrôles du lecteur, au mini-lecteur, aux transports Music, à `TransportBar`, `SectionPills`, `OptionsPanel`, `SettingsPanel`, au browser de chaînes, à la connexion Stremio, au banner de zapping et à la notice Music. `CircleGlassButton` et `PlayerCapsuleButton` exposent une transition paramétrable, avec `.identity` par défaut pour ne pas changer les autres écrans.

Un seul `GlassEffectContainer` existe : `GlassEffectContainer(spacing: 20)` autour des `transportControls` dans `TV/Sources/PlayerScreen+Controls.swift`. Il est local au lecteur et le `.focusSection()` reste à l’extérieur.

Aucun `glassEffectID`, `glassEffectUnion`, `.interactive()` ou usage actif de `.matchedGeometry` n’a été ajouté. Le seul texte `matchedGeometry` restant dans les sources Swift est un commentaire de `Motion.swift` qui documente son absence. Il n’y a pas de container global ni de verre appliqué à chaque carte.

## 6. Nettoyage effectué en 1F

Les recherches statiques n’ont trouvé aucune référence hors déclaration pour les éléments suivants :

| Élément supprimé | Emplacement |
| --- | --- |
| `MediaCardStyle` | `TV/Sources/DesignSystem/MediaCardStyle.swift` |
| `CardStyle` | `TV/Sources/Theme+Styles.swift` |
| `EnglobedGlassSurface` et `englobedGlassSurface` | `TV/Sources/DesignSystem/EnglobedGlassSurface.swift` |
| `MediaNoticeView` | `TV/Sources/DesignSystem/MediaNoticeView.swift` |
| `EnglobedRailBackground` | `TV/Sources/DesignSystem/EnglobedRailBackground.swift` |
| `IPTVProviderBadge` | `TV/Sources/Home+LiveRow.swift` |
| `Shimmer` et `View.shimmer()` | `TV/Sources/ContentState.swift` |
| `RefonteCommandButtonStyle.Appearance.card` | `RefonteCommandButtonStyle.swift` et `RefonteCommandButtonBody.swift` |

Ces suppressions sont fondées sur des recherches lexicales dans les sources Swift et les packages, pas sur une analyse de compilation. Les composants encore référencés — notamment `MediaContentStateView`, `MediaLoadingView`, `ActionMenu`, `SoftPillStyle`, `EnglobedFocusStyle` et `TransportBar` — ont été conservés.

## 7. Dette et limites restantes

- `Theme`, `MediaTheme` et une partie d’`EnglobedTheme` restent actifs ; la migration complète des anciennes fontes et metrics n’est pas faite.
- Les styles de focus custom et les anciens parcours d’états restent à converger dans un lot séparé, avec validation ergonomique.
- La sidebar reste le `TabView(.sidebarAdaptable)` système ; aucune sidebar flottante custom n’a été introduite.
- Les réglages d’accent et de fond personnalisés sont conservés et doivent être recettés avec les contrastes réels.
- Aucun profilage Instruments n’a été réalisé. Le nombre d’effets, le rendu des transitions et le comportement pendant les changements rapides de focus doivent être mesurés sur Apple TV.
- Les six fichiers Twitch touchés en 1F le sont uniquement pour le renommage mécanique `EnglobedTheme.Design` → `EnglobedDesign`, explicitement autorisé ; aucune logique Twitch n’a été modifiée.
