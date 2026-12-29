# Design System — fondations tvOS 26.6

- **Phase** : 1A à 1F — migration, composants, surfaces et nettoyage.
- **Date du contrôle statique** : 29 décembre 2026.
- **Statut** : modifications préparées statiquement, **non compilées, non testées et non recettées sur Apple TV**.
- **Cible minimale** : **tvOS 26.6**, sans fallback visuel pour les versions antérieures.

## 1. Migration de plateforme

| Élément | Cible |
| --- | --- |
| Application EnglobeD | tvOS 26.6 via `project.yml` |
| Top Shelf | tvOS 26.6 via le deployment target global |
| Huit packages locaux | `.tvOS("26.6")` |
| Tools SPM | 6.1 conservés |
| Langage de l’app | Swift 5 conservé |
| EnglobeDCore | Mode de langage Swift 5 conservé |
| AetherEngine | 7.85.0 conservé, sans changement de pin |
| Xcode / CI | Configurations actuelles conservées ; le SDK doit permettre de cibler tvOS 26.6 |

L’initialiseur SPM `.tvOS("26.6")` accepte une version personnalisée depuis PackageDescription 5.0. Il évite d’imposer les tools 6.2, nécessaires seulement pour la constante typée `.tvOS(.v26)`. Les cibles iOS et macOS des packages de test ne sont pas modifiées.

Le seul guard de version OS présent avant cette phase, `#available(tvOS 26.0, *)` dans `RefonteGlassModifier.swift`, et son repli `.regularMaterial` ont été supprimés. Les directives `#if DEBUG` et `#if canImport(...)` restent nécessaires et ne sont pas des fallbacks tvOS.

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

`EnglobedDesign` est le namespace courant. Les appels utilisent directement `EnglobedDesign` ; l’alias temporaire `EnglobedTheme.Design` a été supprimé en phase 1F après migration mécanique de ses références.

Les anciens espaces `Theme` et `MediaTheme` ne sont pas supprimés en phase 1F. Leur convergence et les renommages de composants restent subordonnés à un inventaire des usages, à une validation ergonomique et à une compilation. La cartographie des composants et de cette dette est dans [design-system-components.md](design-system-components.md).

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
| Live fill (fond de badge) | `#C93632` | — | — |

Ces ratios sont des calculs sRGB statiques, pas une validation de rendu sur téléviseur. Sur `liveFill`, le texte principal offre 4,78:1 et le blanc 5,18:1 ; le rendu translucide et les fonds personnalisés restent à recetter.

`EnglobedDesign.onAccent` compare le contraste de l’encre `#0B0D10` et du texte principal avec l’accent courant, puis retient le meilleur des deux. Ce mécanisme sert les coches, badges et pastilles, y compris avec un accent personnalisé.

`live` sert aux textes, marqueurs et tracés ; `liveFill` sert aux fonds de badges qui portent du texte clair. Le token `focus` blanc reste utilisé par les styles custom encore actifs ; leur convergence est documentée comme dette dans la cartographie.

### Personnalisation

Les réglages existants d’accent et de fond restent fonctionnels :

- `#9F92FF` et `#0B0D10` sont les nouveaux défauts ;
- une valeur personnalisée remplace le défaut correspondant ;
- le tint global de l’app n’a pas été remplacé par l’accent violet dans les phases 1A à 1F ;
- chaque preset personnalisé doit être recetté, car un fond ou un accent arbitraire peut changer les contrastes réels.

### Typographie, layout et mouvement

- Les rôles typographiques système et Dynamic Type sont conservés.
- Les espacements, dimensions, rayons, réserves de focus et durées existantes sont conservés.
- La phase 1A n’a introduit aucun changement de mise en page, de hiérarchie ou de comportement Siri Remote ; les évolutions ultérieures sont consignées dans [validation.md](validation.md).

## 3. Liquid Glass

### État après les phases 1A à 1F

`RefonteGlassModifier` appelle directement :

- `.glassEffect(.regular, in:)` ;
- `.glassEffect(.clear, in:)` pour le cas explicite au-dessus d’un contenu clair.

La branche Réduire la transparence conserve la surface opaque `#1C1F25`. La branche Augmenter le contraste conserve sa bordure renforcée. Il n’existe plus de branche de compatibilité système dans ce modificateur.

Les deux utilisations directes de `.regularMaterial` dans `MusicMiniPlayerView.swift` et `MusicNowPlayingTransportView.swift` ont été remplacées en phase 1E par `englobedGlass` et `.materialize`. L’ancien `EnglobedGlassSurface`, sans appel restant, a été supprimé en phase 1F, comme les autres déclarations mortes confirmées listées dans la [cartographie](design-system-components.md).

Les transitions `.materialize` sont locales aux surfaces et commandes qui en ont besoin. Le seul `GlassEffectContainer` est celui du transport du lecteur, avec un spacing de 20 pt. Aucun `glassEffectID`, `glassEffectUnion`, `.interactive()` ou usage actif de `.matchedGeometry` n’a été ajouté.

### Règles communes

| API / rôle | Usage prévu |
| --- | --- |
| `.regular` | Panels, commandes et overlays |
| `.clear` | Uniquement au-dessus d’une image ou d’une vidéo, après recette de lisibilité |
| `.tint(...)` | Sélection et accent, pas de décor systématique |
| `.interactive()` | Vue custom réellement interactive, jamais en double avec un style natif |
| `.identity` | Pas une surface ; seulement si un besoin de transition le justifie |
| `GlassEffectContainer` | Groupe local de commandes partageant leur échantillonnage |
| `glassEffectID` | Morphing local compris, par exemple une sélection de pilules |
| `.materialize` | Apparition/disparition locale des commandes |
| `.matchedGeometry` | Proposition ergonomique séparée pour un grand panneau |
| `glassEffectUnion` | Formes devant lire comme une seule surface, sans verre superposé |
| `.glass` / `.glassProminent` | Petit nombre de commandes flottantes persistantes |
| `.card`, `.bordered`, `.borderedProminent`, `.borderless` | Styles privilégiés pour les contenus et commandes dont le verre apparaît au focus |

La sidebar reste le `TabView(.sidebarAdaptable)` système. Aucune sidebar flottante custom n’a été introduite dans les phases 1A à 1F.

### Performance

- Pas de `GlassEffectContainer` global ; celui du transport du lecteur est local et utilise un spacing de 20 pt.
- Pas de verre persistant sur chaque carte d’un rail lazy.
- Pas de badges verre statiques multipliés dans les grilles.
- Pas de bouton verre dans un parent déjà verre.
- Pas d’animation custom concurrente du focus natif.
- Conservation de `CachedImage`, des paliers 512/256, du Mode Allégé et du fenêtrage IPTV.
- Toute affirmation de performance devra venir d’un profilage Instruments sur Apple TV.

## 4. Vérifications statiques effectuées

- Deployment target `26.6` présent dans `project.yml` et les huit manifests.
- Tools SPM 6.1 et pin AetherEngine 7.85.0 inchangés.
- Absence de `#available` et de repli `.regularMaterial` dans `RefonteGlassModifier.swift`.
- Namespace `EnglobedDesign` utilisé directement, sans alias `EnglobedTheme.Design` ni ancien `enum Design` dupliqué.
- Aucun appel restant aux déclarations mortes supprimées en 1F ; les composants encore référencés sont conservés et cartographiés.
- `git -c core.whitespace=cr-at-eol diff --check` exécuté après les modifications de code.

Ces contrôles ne constituent ni une compilation ni des tests.

## 5. Recette de consolidation après la phase 1F

1. Générer le projet et vérifier tvOS 26.6 pour l’app et le Top Shelf.
2. Compiler le variant AetherEngine par défaut et, si utilisé, `HEIGHT_CHANNELS=on`.
3. Exécuter les six suites et la parité de localisation.
4. Vérifier le lancement invité/connecté et un deep link Top Shelf.
5. Parcourir tous les univers et les lectures VOD, direct, DVR, YouTube, Twitch et Music.
6. Recetter focus, Menu, restauration des overlays et mini-lecteur.
7. Vérifier Reduce Transparency, Increase Contrast, Reduce Motion, Dynamic Type et Mode Allégé.
8. Recetter les presets d’accent et de fond, les coches sur accent et les badges Direct.
9. Consigner les résultats dans [validation.md](validation.md).

La phase 1F est livrée avec des contrôles statiques uniquement. Toute phase ultérieure doit attendre votre validation explicite après compilation et recette ; aucune phase 2 n’est engagée par ce document.
