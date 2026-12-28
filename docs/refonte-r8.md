# Refonte R8 — IPTV, guide et zapping

Base : `main` `90a7a7fb64b6658b94f307176127fe1e77c318b8`, 28/12/2026 à 12:00 UTC. Branche : `refonte/R8-iptv`.

## Cadre et statut

- R7 a été poussée sur `main` à `90a7a7fb64b6658b94f307176127fe1e77c318b8` ; `origin/main` a été revérifié à ce SHA avant de créer R8. Sa PR **#80 est MERGED** le 28/12/2026 à 11:35:02 UTC.
- **R8 est présente dans `main` à `28663e3d87f4364f994abb54662c759df93e6f4f`, écrite et contrôlée statiquement, non compilée, non testée et non recettée sur Apple TV.** Sa PR **#81 est MERGED** le 28/12/2026 à 12:10:41 UTC. `swift`, `swiftc`, `xcodebuild` et `xcodegen` sont absents du sandbox Linux.
- R9 est ensuite présente dans `main` à `f33a3e6881529402649e393ba11e2c29f36d03dc`, avec la PR **#82 MERGED** le 28/12/2026 à 12:23:17 UTC. R10 est livrée séparément sur `refonte/R10-settings-annexes`.
- Périmètre : `LiveTV*`, `Guide*`, `ZapBanner*`, `PlayerChannelBrowser*`, ainsi que les composants partagés directement nécessaires : `ChannelLogo`, `ChannelArtwork`, `ListRow` et le style de commande commun.
- Aucune dépendance, fonction produit, requête, donnée, champ ou logique de lecture n’est ajouté. Aucun fichier `PlayerView*`, store, package, cache SQLite ou contrôleur EPG n’est modifié.

## Présentation roadmap

### Accueil Direct et cartes

- La page utilise `RefontePageTitle`, le fond et les marges centrales 80/60 pt du design system. Les catégories sont des `SectionPills` horizontales ; List/Guide utilisent le même composant et les commandes jour/actualisation des `CircleGlassButton` avec libellé VoiceOver.
- La grille conserve `LazyVGrid`, les IDs namespacés et le fenêtrage existant. Elle utilise quatre cartes de 410 pt à 1920 pt, avec 40 pt entre colonnes et 100 pt entre rangées.
- Chaque `MediaCard` 16:9 présente le logo, le nom, le badge Direct, le badge fournisseur disponible, le programme courant et la progression dans l’image. Le texte EPG et sa progression ont des vues isolées pour ne pas reconstruire toute la carte à chaque tick.
- Les états chargement, vide, erreur et hors ligne utilisent les composants communs. Hors ligne avec cache, un bandeau signale la coupure sans masquer les chaînes. Le squelette reprend l’artwork, le titre et la ligne EPG de la carte.

### Guide et fiche programme

- La structure `UICollectionView` active est conservée. Les métriques centrales sont : rangée 120 pt, colonne chaîne 300 pt, heure privilégiée 330 pt, logo 120 × 68 pt, en-tête 64 pt et gouttière 16 pt.
- `GuideUIKitTheme` utilise `UIFontMetrics` pour les fontes et les hauteurs. Le contraste renforcé utilise `UIAccessibility.isDarkerSystemColorsEnabled` ; Réduire la transparence rend les surfaces opaques et Réduire les animations supprime l’agrandissement manuel du focus.
- Le focus UIKit est blanc avec texte sombre, sans anneau violet. Le programme en cours utilise l’accent ou une surface opaque selon Réduire la transparence, avec le préfixe « Now » pour ne pas dépendre de la couleur seule. Les cellules et la collection ne coupent plus l’agrandissement et l’ombre du focus.
- Le repli SwiftUI, le hero now/next, la timeline et la fiche programme utilisent les mêmes jetons. La fiche est isolée dans `LiveTV+GuideDetail.swift` pour respecter la limite de 500 lignes. `GuideFocusBridge`, le viewport, la présentation et le play-after-dismiss sont conservés.

### Bandeau de zapping

- Le panneau principal est à 80 pt des côtés et 60 pt du bas, avec un rayon de 32 pt. Son verre est dessiné par `Color.clear.englobedGlass(...)` dans le background, jamais directement sur le contenu image/texte.
- Les cartes voisines sont opaques. Les textes utilisent les styles sémantiques, sans `minimumScaleFactor`, et les progressions utilisent des fractions 0…1 avec les pistes communes.
- `ZapBannerFormat`, `ZapBannerSnapshot`, les voisins, les libellés VoiceOver, le prefetch des logos et le cycle de disparition piloté par `ZapPhaseModel` sont inchangés.

### Navigateur de chaînes du lecteur

- Le panneau en verre sur `Color.clear` fait 1200 pt avec le rail catégories et 840 pt sans lui ; le rail fait 400 pt. Les catégories et les chaînes utilisent `ListRow`, avec logo 160 × 90 pt ajusté sans recadrage.
- Le contenu EPG dynamique reste dans le bouton grâce à `subtitleContent`. La variante `surface` du style de commande commun fournit le focus blanc et le fond opaque du guide sans créer un nouveau `ButtonStyle` maison.
- Left/right/Menu, la sélection courante ou en attente, la restauration du focus, les fenêtres UI et le prefetch EPG/logos conservent leurs fonctions et leurs bornes.

## Performance IPTV et données

Les invariants suivants sont inchangés :

- `LiveTVChannelUIWindow` : softCap **400**, page UI maximale **128** ;
- pages SQLite du catalogue : **200**, distinctes de la fenêtre UI ;
- `GuideChannelPageCache` : **64 IDs par page**, **3 pages** maximum ;
- cache EPG : **400 chaînes × 16 programmes** ;
- logos : paliers **64/128/256/512**, plafond **256** en Mode Allégé via `ImageMemoryCache` / `ImageFetchPolicy` ;
- IDs UI namespacés `providerId:local`, jamais les IDs SQLite bruts exposés à l’interface.

Les listes de chaînes restent en `LazyVGrid`, `LazyVStack` ou `UICollectionView`. Aucun EPG complet n’est chargé en mémoire UI, aucun zapping ne parcourt un catalogue non borné et aucune copie géante n’est ajoutée au rendu. Les appels `prefetchEPG`, `refreshEPG`, `epgPrefetch.request`, `pagedChannelIds` et `reload` n’apparaissent ni en ajout ni en suppression dans le diff.

La progression dans l’image et le texte EPG ont chacun une `TimelineView` isolée. Leurs lectures `nowAndNext` en mémoire ne sont pas de nouveaux chargements réseau, mais leur coût sur un très grand catalogue doit être mesuré sur Apple TV. Les catégories utilisent le `SectionPills` existant ; une virtualisation nouvelle des pilules n’a pas été introduite et un très grand nombre de catégories reste un cas de recette explicite.

## Logique métier comparée à R7

La comparaison mécanique à `90a7a7f` porte sur **70 déclarations** — fonctions, propriétés calculées et types — dont les corps normalisés sont **identiques**, notamment :

- fenêtres UI, pages SQLite, viewport, prefetch et zapping de `LiveTV+Zap.swift` ;
- `GuideViewportTracker`, `GuideFocusBridge`, sélection et play-after-dismiss ;
- chargement de pages, configuration des cellules et surveillance EPG du contrôleur UIKit ;
- `ZapBannerFormat`, `ZapBannerSnapshot`, formats et accessibilité du bandeau ;
- `channelAccessibilityLabel`, `LiveTVStatusHeader.statusLine` ;
- résolution de catégorie, fenêtres, prefetch et Menu de `PlayerChannelBrowser`.

Six différences sont limitées à la présentation :

1. `seedEPGPrefetch` : cible de logo ;
2. `handleGuideViewport` : cible de logo ;
3. `GuideChannelStack.hourWidth` : métriques et marges ;
4. `showRail` : jeton d’animation ;
5. `dismissRail` : jeton d’animation ;
6. `logoPixels` : cible d’artwork.

La nouvelle `livePresentationPhase`, les corps de vues, le chrome de focus UIKit, les métriques Dynamic Type et le placement déclaratif du focus sont des changements de présentation revus séparément ; ils ne sont pas présentés comme des preuves de comportement device.

## Localisation et contrôles statiques

- Aucune clé n’est ajoutée ou retirée ; les libellés réutilisent les clés existantes via `L()`.
- `python3 scripts/localization/build.py --check-youtube` : **réussi, 372 clés / 15 catalogues**.
- `git diff --check` : réussi. Délimiteurs, marqueurs de conflit, espaces finaux et lignes `n` isolées contrôlés ; **21 fichiers Swift modifiés/ajoutés, tous sous 500 lignes**. Le maximum est `GuideUIKitRowCell.swift` à **478 lignes**.
- Revue statique des initialiseurs `MediaCard`, `ListRow`, `SectionPills.Item`, `CircleGlassButton`, `RefonteProgressBar` et états communs, y compris l’ordre `leadingText` puis `subtitleContent` et les fractions 0…1.
- Aucun `.task` sans `id`, aucun `UserDefaults` dans les fichiers Swift touchés et aucun `Text("...")` littéral ajouté détecté par le scan. Aucun ancien `Theme.font`, `PlaybackProgressBar`, `CardStyle`, `minimumScaleFactor` ou anneau violet ne reste dans les écrans R8 migrés ; `LiveTVCategoryRowStyle` reste seulement inutilisé pour R11.
- Documentation Apple consultée pour les API UIKit : suppression de `UIButton.Configuration.titleNumberOfLines`, qui n’est pas disponible, conservation du titre de programme tronqué existant, et usage de `UIAccessibility.isDarkerSystemColorsEnabled`. `UIButton.Configuration` est disponible depuis tvOS 15 et les replis verre restent dans le composant commun tvOS 18/26.
- Liens relatifs des documents modifiés résolus et scan des fichiers changés sans motif de secret, token, credential ou URL signée.
- Ces contrôles ne constituent **ni une compilation Swift, ni une exécution des tests, ni une validation du focus ou du rendu**.

## Acceptation et recette Apple TV requises

| Critère | État |
| --- | --- |
| Catalogue massif aussi fluide qu’avant | Virtualisation et bornes conservées ; mesure device requise |
| Aucun chargement EPG supplémentaire | Aucun appel ajouté/supprimé dans le diff ; network log device requis |
| Focus guide, grille et navigateur restauré | IDs et handlers conservés ; contenance réelle à recetter |
| Zapping et disparition du bandeau inchangés | Snapshots et phases conservés ; parcours device requis |
| Dynamic Type, contraste, VoiceOver et Mode Allégé | Styles et libellés écrits ; cas extrêmes à recetter |
| tvOS 18 et tvOS 26 | Non compilé ni recetté |
| CI verte et `main` compilable | **Non établi** ; workflow manuel requis sur le SHA R8 |

1. Lancer manuellement **Actions → Build IPA → Run workflow** sur `refonte/R8-iptv` au SHA exact de la PR, exécuter les six suites, puis installer ce build sur tvOS 26 et tvOS 18.
2. Sur un catalogue de plus de 400 chaînes, faire défiler rapidement la grille et le guide. Comparer la fluidité à R7, vérifier l’absence de saut de focus, de rechargement visible et de croissance mémoire anormale. Tester aussi un très grand nombre de catégories.
3. En guide 6/12/24 h et sur plusieurs jours, focusser chaîne puis programme, ouvrir la fiche, fermer avec Back/Retour et lancer avec Play. Vérifier le hero, le focus rendu à l’élément quitté et l’absence de requête EPG supplémentaire dans les logs.
4. Zapper avec Haut/Bas et précédente/suivante. Vérifier numéro, logo, programme, progression, voisines, disparition automatique, direct/DVR et absence de double zap.
5. Dans le lecteur, ouvrir le navigateur, tester Left pour les catégories, Right pour revenir, Menu pour fermer le rail puis le navigateur, et la sélection courante/en attente. Vérifier la restauration du focus et le prefetch borné.
6. Couper le réseau avec du contenu en cache : le bandeau hors ligne doit apparaître sans masquer les chaînes. Tester également erreur, Réessayer, groupe vide et absence de fournisseur.
7. Tester titres longs, logos absents et les plus grands corps Dynamic Type. Vérifier 23 pt minimum, absence de superposition et contenance du focus, notamment sur une timeline 24 h dense et les titres UIKit tronqués.
8. Répéter avec Réduire la transparence, Réduire les animations, Augmenter le contraste, VoiceOver et Mode Allégé. Vérifier surfaces opaques, absence d’animation décorative, libellés des commandes rondes et images 256/512 px.
9. Sur tvOS 26, recetter le verre et le focus T22. Sur tvOS 18, vérifier le repli `.regularMaterial`, la lisibilité et l’absence de blocage de focus. Consigner SHA, journaux CI, mesures et captures ; tant que ces étapes ne sont pas faites, R8 reste **partielle**.

## Risques restants

- La compilation Swift, les types opaques de `ViewBuilder`, les initialiseurs memberwise, les contraintes UIKit et les previews ne sont pas prouvés sans Xcode.
- Le binding `.focused` sur `MediaCard`/`ListRow`, le `defaultFocus` de la grille, le `zPosition` UIKit et la non-contenance des cellules doivent être exercés à la télécommande. Ils ne sont pas déclarés validés statiquement.
- La densité d’une timeline 24 h aux très grands corps Dynamic Type et la troncature des titres de programme UIKit nécessitent une recette particulière. Aucun plein respect T5 n’est revendiqué sans captures.
- Le coût CPU des deux timelines EPG isolées par carte et le rendu d’un très grand nombre de `SectionPills` doivent être mesurés. L’absence de nouvel appel EPG ne prouve pas à elle seule l’acceptation de fluidité.
- W8 n’est pas déclaré validé pour toute l’expérience IPTV/lecteur : les overlays Twitch sont migrés par R9, le scrim et les écrans de pairing sont dans la branche R10 séparée et les anciens styles inutilisés restent à R11. Leur coexistence doit être recettée.
- R0 à R7 conservent leurs gates CI/device ouverts. La fin tronquée du prompt R11 reste à fournir avant R11.
