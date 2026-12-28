# Refonte R2 — fondations du design system

Base : `main` `5fba14d`, 28/12/2026. Branche : `refonte/R2-fondations`.

## Cadre et limites

- R1 a été poussé sur `main` à la demande explicite de l’utilisateur ; la PR #74 est **MERGED**.
- R0 reste **partiel** : CI verte et captures « avant » ne sont toujours pas réunies. La poursuite en R2 suit l’instruction explicite « Push sur main et continue les lots » ; elle ne marque ni R0 ni les acceptations device comme terminés.
- Aucun écran métier n’est migré dans ce lot. Les écrans existants conservent leurs valeurs legacy, hors renommage mécanique des symboles nécessaire à l’alias unique.
- Aucune dépendance, requête, donnée, logique de lecture ou fonction produit n’est ajoutée. La seule nouvelle route est une seconde `WindowGroup` compilée uniquement avec `#if DEBUG` pour la démonstration demandée.
- **Non compilé, non testé et non recetté sur Apple TV** dans le sandbox Linux : `swift`, `swiftc`, `swift-format`, `sourcekit-lsp`, `xcodebuild` et `xcodegen` sont absents.

## Fondations écrites

### Espace de noms et jetons

- `Theme` et `MediaTheme` sont maintenant deux alias temporaires de `EnglobedTheme`.
- Les anciennes propriétés `MediaTheme` sont déplacées dans une extension de `EnglobedTheme`, avec leurs valeurs inchangées. `MediaTheme.background` utilisait déjà `EnglobedTheme.background` et n’est pas dupliqué.
- Les 12 appels `MediaTheme.symbol` deviennent `MediaTheme.mediaSymbol`, car les deux anciennes méthodes avaient la même signature mais des échelles différentes. Aucun autre appel n’est modifié.
- `EnglobedTheme.Design` contient les nouveaux jetons : fond `#0B0D10` par défaut avec conservation du réglage de fond, surface opaque `#1C1F25`, textes primaire/secondaire/tertiaire, accent utilisateur pour la sélection, blanc pour le focus, rouge pour le direct.
- Les fontes nouvelles utilisent les styles système sémantiques et Dynamic Type. Les espaces, rayons, grilles, mouvements 200–300 ms, scales et ombres de focus sont centralisés.
- Les alias et l’ancienne typographie Inter/fixedSize restent temporaires jusqu’aux migrations et à R11 ; ils ne sont pas présentés comme supprimés.

### Verre

- `Color.englobedGlass(shape:variant:borderOpacity:)` est l’unique point d’appel du nouveau verre. Son récepteur est toujours `Color.clear`, jamais une vue contenant image et texte.
- tvOS 26 : `.glassEffect(.regular, in:)` ; variante `.clear` uniquement avec paramètre explicite pour contenu clair et voile blanc 35 %.
- Repli tvOS 18 : `.regularMaterial` avec la même forme.
- Réduire la transparence : remplissage opaque `#1C1F25`, sans matériau translucide.
- Augmenter le contraste : bordure blanche portée à 24 % ; plage standard bornée à 18–24 %, 1 pt.
- Le verre est limité aux commandes et panneaux de commandes/navigation. Cartes, listes, shelves et illustrations n’en utilisent pas. Le transport utilise des boutons secondaires sans fond dans une capsule unique pour éviter le glass-on-glass.

### Composants et previews

Les composants suivants sont écrits dans `TV/Sources/DesignSystem`, avec previews locales `#if DEBUG` pour leurs états repos, sélection, texte long ou indisponibilité selon le cas :

- `HeroHeader` : artwork, dégradés, eyebrow, titre sur deux lignes ou logo accessible, métadonnées, résumé et actions injectées.
- `PrimaryPlayButton` : capsule blanche, icône, progression bornée et temps restant accessible.
- `CircleGlassButton` : verre, sans fond ou blanc, avec libellé VoiceOver obligatoire et sélection par coche.
- `SectionPills` : capsule de verre, sélection accentuée paramétrable et coche ; l’arbitrage blanc/accent de progression reste ouvert.
- `MediaCard` : 16:9, 2:3, 1:1 et cercle, progression dans l’image, badge durée/Direct, titre et sous-titre dessous, sélection par coche.
- `ListRow`, `Shelf`, `TransportBar`, `OptionsPanel` et `ActionMenu` natif.
- `RefonteProgressBar` et `RefonteArtworkView` partagés ; les previews n’utilisent aucune URL réseau.
- États issus de `ContentPhase` : squelettes statiques aux formes exactes, vide, erreur, hors ligne et bandeau hors ligne au-dessus du contenu cache sans le masquer.
- Le style commun couvre repos, focus blanc/texte sombre ou scale/ombre carte, appui, sélection et indisponibilité. Réduire les animations supprime le scale animé ; augmenter le contraste renforce bordures et états désactivés.

### Démonstration debug

`RefonteDemoView` est accessible dans une seconde `WindowGroup` uniquement en DEBUG. Elle contient le hero, les commandes, les quatre formats de cartes, les lignes, le transport, le menu natif, les états et un `OptionsPanel` présenté en `fullScreenCover` avec sortie par Menu.

### Localisation

- 23 clés ajoutées ou complétées dans les 15 catalogues, dont `Discover` en anglais.
- Les titres d’œuvres, noms de studios et valeurs numériques sont universels ; les libellés ont des traductions dans `scripts/localization/tv-strings.json`.
- Les catalogues sont régénérés avec `read_strings` / `write(preserve_existing=True)` du script du dépôt, sans réécriture manuelle.
- Parité YouTube conservée : **368 clés / 15 catalogues**.

## Acceptation : état réel

| Critère | État au 28/12/2026 |
| --- | --- |
| Alias unique et valeurs legacy | Écrit et contrôlé statiquement ; compilation à confirmer |
| Verre sur `Color.clear` et point d’appel unique | Contrôlé statiquement ; effet de focus T22 à recetter |
| Réduire la transparence sans surface translucide | Chemin opaque écrit pour les nouveaux composants ; vérification device requise |
| Repli tvOS 18 avec même géométrie | `.regularMaterial` écrit ; compilation et lisibilité à recetter |
| Augmenter le contraste | `colorSchemeContrast` utilisé ; rendu à recetter |
| Réduire les animations | Scale animé désactivé et animation nulle ; rendu à recetter |
| Previews par état | Présentes ; Canvas non lancé |
| Dynamic Type et VoiceOver | Styles système, libellés et traits écrits ; grands corps et parcours à recetter |
| Mode Allégé, images 256 px | Aucun artwork réseau dans la démo ; intégration aux caches/paliers existants obligatoire avant R4+ |
| CI verte et `main` compilable | **Non établi** ; workflow manuel requis sur le SHA R2 |

## Recette Apple TV requise

1. Installer le build DEBUG du SHA R2 et ouvrir la seconde fenêtre « Design system demo ».
2. Activer **Réduire la transparence** : vérifier que chaque nouveau verre est opaque `#1C1F25`, sans flou ni surface translucide, y compris le panneau et le transport.
3. Activer **Augmenter le contraste** : vérifier bordures 24 %, textes, états désactivés et sélections sans information portée par la couleur seule.
4. Activer **Réduire les animations** : vérifier focus toujours visible, absence de scale animé et de mouvement décoratif.
5. Sur tvOS 26, vérifier verre regular/clear seulement sur commandes/navigation, absence de glass-on-glass et de verre sur cartes/listes/fonds.
6. Sur tvOS 18, vérifier la même géométrie en `.regularMaterial`, la lisibilité et tous les parcours de focus.
7. Pour T22, parcourir les boutons verre au pavé, ouvrir `OptionsPanel`, presser droite au moins cinq fois : le focus doit rester dans le `fullScreenCover`. Menu doit le fermer et restaurer le focus sur le bouton déclencheur.
8. Vérifier le focus initial du transport sur Lecture/Pause, un seul effet par appui, puis les états appui/sélection/indisponibilité.
9. Tester les plus grands corps Dynamic Type et VoiceOver : aucun texte coupé ou superposé, libellé de chaque bouton icône, sélection et progression annoncées.
10. Faire défiler rapidement les cartes : aucun saut de focus, rechargement ou clipping ; vérifier les titres longs et artwork absent.
11. Avant toute utilisation hors démo, brancher les artworks sur les caches et paliers existants : 256 px en Mode Allégé, 512 px maximum sinon, palier supérieur d’en-tête seulement après proposition et mesure.

## Risques restants

- La compilation Swift/tvOS et le rendu des previews ne sont pas prouvés ; le workflow manuel **Build IPA** doit être lancé sur `refonte/R2-fondations`.
- `RefonteArtworkView` utilise `AsyncImage` pour le composant générique, mais les écrans de production devront utiliser les caches et politiques d’images existants afin de respecter T25 et les performances IPTV.
- La progression de `MediaCard` vaut blanc par défaut selon l’écran A et accepte une couleur injectée. L’arbitrage R1 entre blanc et accent reste à trancher avant les migrations d’écrans.
- L’acceptation « aucune surface translucide » est établie uniquement pour les nouveaux composants après recette ; les surfaces legacy restent planifiées dans R3–R10.
- R0 reste ouvert pour CI/captures, et la fin tronquée du prompt R11 reste à fournir avant R11.
