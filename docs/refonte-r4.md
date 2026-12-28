# Refonte R4 — Stremio, recherche et choix de version

Base : `main` `0414f085c8acf287a5f353b1ccfc9f3ec125c40b`, 28/12/2026 à 10:33 UTC. Branche : `refonte/R4-stremio`.

## Cadre et statut

- R3 est poussée sur `main` à `0414f08`. La PR **#76 est désormais MERGED** (28/12/2026 à 10:09:49 UTC), après son ouverture initiale en draft. Cette fusion ne clôt ni la CI ni la recette device de R3.
- R4 est ensuite poussée sur `main` à `c4b98712efb60fcd8c93407726034f0b6812b663`. La PR **#77 est MERGED** le 28/12/2026 à 10:37:02 UTC. Cette fusion ne clôt ni la CI ni la recette device de R4.
- R0 reste ouvert pour la CI verte et les captures « avant » ; R2 reste ouvert pour compilation, tvOS 18, Réduire la transparence et T22 ; R3 reste ouvert pour compilation et recette de la sidebar, des paths, du focus et du mini-lecteur ; R4 reste ouvert pour compilation et recette device. La poursuite suit l’instruction utilisateur, sans changer ces statuts.
- **R4 est écrite et contrôlée statiquement, non compilée, non testée et non recettée sur Apple TV.** `swift`, `swiftc`, `xcodebuild` et `xcodegen` sont absents du sandbox Linux.
- Périmètre : `Home*`, `Discover`, `Catalog`, `Search*`, `Detail*`, `Versions`, `Favourites` et les composants R2 nécessaires. Aucune dépendance, fonction produit, requête, donnée, logique métier ou lecture n’est ajoutée.
- W8 : les écrans R4 et leurs états sont migrés ensemble. Les écrans principaux IPTV et Twitch restent inchangés jusqu’à R8/R9. Seul l’écran Search, qui appartient à R4, migre ses résultats IPTV/Stremio Live/Twitch avec `ChannelCard` et `SearchTwitchCard`.
- Livraison effectuée par la branche `refonte/R4-stremio` et la PR draft #77, puis push sur `main` autorisé par l’utilisateur à `c4b9871`. R5 est livrée séparément sur `refonte/R5-youtube`, sans push sur `main`.

## Fondations adaptées

- `RefonteArtworkView` utilise désormais `CachedImage`, avec taille cible, content mode, placeholder et padding. Les previews restent locales. La politique existante conserve les paliers 256 px en Mode Allégé et 512 px maximum sinon ; aucun `AsyncImage` de production n’est introduit.
- `MediaCard` accepte les badges, la progression 0…1, le texte long, les overlays de preview, les libellés VoiceOver et les changements de focus. `Shelf` utilise un `LazyHStack`, 40 pt entre cartes et une réserve verticale de focus.
- `HeroHeader` accepte un vrai logo, un résumé sur deux ou trois lignes et son squelette. `SectionPills` accepte accessoires, menus et actions VoiceOver. `ListRow` et `CircleGlassButton` ont un état de chargement.
- `RefontePageTitle` et `RefonteSkeletonGrid` centralisent les titres Title2 et les grilles 260/320/410/560 pt, avec 40 pt entre colonnes et 100 pt entre rangées.
- Réduire la transparence rend opaque la sélection des commandes, les badges et pistes des cartes, ainsi que le scrim de Versions. Le verre reste dessiné uniquement par `englobedGlass` sur `Color.clear`.
- Les safe areas R3 ne sont pas compensées une seconde fois : `Shelf` et `HeroHeader` ne rajoutent pas les anciens paddings globaux de rail/top bar.

## Accueil et cartes

- L’accueil Stremio reste **sans en-tête**. `HomeRowsStack` conserve les rangées, leur ordre, `mergeRows`, les placeholders et les chargements. Seules les cartes, la typographie, les couleurs, les espaces et le focus changent.
- Reprendre/Next up/Upcoming utilisent des cartes 16:9 de 410 × 231 pt. Les catalogues conservent le réglage d’affiche : small 260, medium 320, large 410 pt, en 2:3. Les grilles et squelettes utilisent le même nombre de colonnes.
- `PosterLink`, `WideCard`, `ChannelCard`, `SeeAllCatalogCard` et `ItemRow` utilisent `MediaCard`/`Shelf`. Les IDs stables, le prefetch existant, `rowId`, `RailFocusMemory` et `restoredId` sont conservés.
- Les aperçus conservent `CardPreviewTiming`, le gate trailer, l’AVPlayer inline, le son et les réglages. L’aperçu conserve la hauteur de l’affiche et son ratio 16:9 au lieu de provoquer un changement de hauteur. Le flou anti-spoiler animé est désactivé en Mode Allégé.
- `HomeView` et `DetailView` affichent le bandeau hors ligne au-dessus du contenu cache sans le masquer. Les états utilisent les nouveaux composants ; les anciens composants de `ContentState.swift` restent seulement pour les écrans non R4.

## Découvrir, catalogues, recherche et favoris

- `DiscoverView` conserve `bootstrap`, `reload`, `more`, `querySignature`, les filtres requis et la pagination. Types, catalogues, addons, extras et tris utilisent `SectionPills` dans des rails horizontaux lorsque nécessaire.
- `CatalogBrowseView` conserve `more`, la déduplication et `exhausted`. Le retry vide réarme seulement `exhausted`. `FavouritesView` conserve `load`, les tris et le sens de tri ; les directions ont des libellés accessibles Ascending/Descending.
- `SearchView` garde `.searchable`, les trois sources et le debounce. Les anciennes mesures de clavier et les `ignoresSafeArea` personnalisés sont retirés au profit de la safe area système.
- Search explicite l’état initial, le vide, l’erreur et le hors ligne. Les rayons IPTV, Stremio Live et Twitch sont migrés dans cet écran seulement. `SearchTwitchCard` réutilise chaîne, titre, catégorie et spectateurs déjà présents dans `Item`, sans appel Helix supplémentaire.
- Le prefetch IPTV de Search est aligné sur la nouvelle cible 410 × 231. C’est la seule différence dans `search()` par rapport à `HEAD` ; aucun chargement EPG n’est ajouté.

## Fiche et épisodes

- `DetailView+Header` utilise `HeroHeader` : backdrop plein écran, dégradés, logo ou titre, métadonnées, résumé sur trois lignes/largeur 800 et actions existantes. Le double backdrop est supprimé.
- `PrimaryPlayButton` reçoit la progression déjà normalisée 0…1 de `PlayButtonInfo`. Lecture, reprise, rewatch, restart, trailer, watched et favourite conservent leurs actions et gates.
- Les saisons sont des `SectionPills` défilantes avec sélection, menus contextuels et actions VoiceOver watched/unwatched. Les épisodes sont des cartes 16:9 ; le casting est un rayon de cercles. `personImage` retourne toujours `nil` : aucun champ ni requête casting n’est ajouté.
- Les resets différés de `playFocused` et le sleep de 80 ms d’`EpisodeRail` sont supprimés. Le focus initial de Lecture et la demande `pendingEpisodeFocus` sont déclaratifs ; le scroll et l’affectation de l’épisode sont immédiats. Le comportement réel au retour du lecteur reste à recetter.
- `DetailView+Load.swift` ne change que par la suppression de deux affectations `playFocused`. Chargement SWR, TMDB, saisons, épisodes, userData et trailer sont mécaniquement identiques à `HEAD`.

## Versions

`Versions.swift` est découpé en quatre fichiers sous 500 lignes :

| Fichier | Responsabilité |
| --- | --- |
| `Versions.swift` | États, computed properties, `load`, `open`, `clock`, `VersionSearches` |
| `VersionsView+UI.swift` | Contenu du panneau, header, addons, liste et états |
| `VersionRow.swift` | `VersionChip` et `VersionRow.make` inchangés |
| `VersionRowView.swift` | `ListRow`, détails, coche, chargement et previews |

- Le panneau est un `OptionsPanel` aligné à droite, large de 800 pt, présenté par le `fullScreenCover` existant de `PlayFlow`. Les lignes utilisent `ListRow` : qualité dans le titre, puis source, fichier, langues/détails et accessibilité existante.
- `LastVersions.get` est lu dans `.task(id: choice.id)`, jamais dans le `body`. La version reprise est cochée ; le focus par défaut vise cette version si elle est lisible, sinon la première lisible, sinon la première ligne.
- Refresh, Resume/From the start, filtre addon, ouverture, anti-double-ouverture, chemin YouTube défensif, streaming incrémental, déduplication, tri `StreamTriage`, `LastVersions.set` et `play(request)` sont conservés.
- Comparaison mécanique à `HEAD` : `load`, `open`, `clock` et `VersionRow.make` sont **identiques**, hors modificateurs d’accès nécessaires au découpage.

## Localisation

- Trois clés ajoutées dans les **15 catalogues** avec `read_strings` / `write(preserve_existing=True)` : `Start typing to search movies, shows and channels.`, `Ascending`, `Descending`.
- `scripts/localization/tv-strings.json` est valide. Contrôle R4 : **3 clés / 15 catalogues**. Contrôle YouTube conservé : **368 clés / 15 catalogues**.
- La comparaison des clés Swift avec `HEAD` trouve exactement ces trois ajouts et aucun retrait.

## Contrôles statiques effectués

- `python3 -m json.tool scripts/localization/tv-strings.json` et `python3 scripts/localization/build.py --check-youtube` : réussis.
- `git -c core.whitespace=cr-at-eol diff --check` : réussi. Délimiteurs, marqueurs de conflit et limite de 500 lignes contrôlés lexicalement sur les fichiers Swift modifiés/ajoutés.
- Signatures et ordre des arguments des composants modifiés revus ; progressions R4 bornées à 0…1 ; aucun nouveau `UserDefaults` dans un `body`, aucun reset `asyncAfter`, aucun `AsyncImage` de production.
- Fonctions métier comparées mécaniquement à `HEAD` : Home, Discover, Catalog, Favourites, IPTV/Twitch Search, CardPreview, Detail et PosterPrefetch identiques. Seule la taille cible du prefetch image de `SearchView.search` change.
- Périmètre Git revu : aucun package, fichier lecteur, Guide UIKit, écran principal IPTV/Twitch, YouTube ou Music modifié.
- Ces contrôles ne constituent **ni une compilation Swift, ni une exécution des tests, ni une validation du focus ou du rendu**.

## Acceptation et recette Apple TV requises

| Critère | État |
| --- | --- |
| Accueil sans hero, mêmes rangées/ordre/focus | Écrit ; parcours device requis |
| 30 cartes défilées vite sans saut ni rechargement | Non mesuré |
| Titre long/image absente/Dynamic Type sans décalage | Composants écrits ; rendu à recetter |
| Grilles T2 et réglage 260/320/410 | Écrit ; mesure à l’écran requise |
| Search initial/vide/erreur/hors ligne et trois sources | Écrit ; parcours et centrage des états à recetter |
| Fiche, saisons, épisodes, casting et retour lecteur | Écrit ; focus réel à recetter |
| Versions 800 pt, coche, filtres et ouverture | Logique identique ; focus et rendu à recetter |
| Réduire transparence/animations, contraste, VoiceOver | Replis écrits ; device requis |
| tvOS 18 et tvOS 26 | Non compilé ni recetté |
| CI verte et `main` compilable | **Non établi** ; workflow manuel requis sur le SHA R4 |

1. Installer le build du SHA R4 sur tvOS 26 puis tvOS 18. Faire défiler au moins 30 cartes rapidement dans Home, Discover et une grille : aucun saut de focus, clipping ou rechargement ; vérifier les trois tailles d’affiche.
2. Tester titres très longs, artwork absent, plus grands corps Dynamic Type et VoiceOver. Vérifier que le focus reste visible et symétrique, sans texte coupé ni superposition.
3. Sur Home, vérifier l’ordre Continue/Next up/Upcoming/catalogues, la restauration `rowId`/`RailFocusMemory`, les aperçus, les trailers, le son et le Mode Allégé. Confirmer l’absence de hero.
4. Ouvrir une fiche puis le lecteur depuis Lecture et depuis un épisode. Au retour, vérifier la carte ou l’épisode suivant, sans double ouverture. Tester saisons nombreuses, sélection, Menu et actions VoiceOver watched/unwatched.
5. Dans Search, tester état initial, frappe, résultats Stremio/IPTV/Stremio Live/Twitch, vide, erreur, hors ligne avec et sans cache, clavier système et Retour. Ne constater aucun chargement EPG supplémentaire ni changement des flux Twitch.
6. Dans Versions, tester ouverture automatique lorsqu’une seule version est lisible, liste, refresh, Resume/From the start, filtre addon, coche de la version reprise, torrent indisponible, erreur YouTube, Menu/Retour et restauration du focus.
7. Répéter les parcours avec Réduire la transparence, Réduire les animations, Augmenter le contraste et Mode Allégé. Vérifier les surfaces opaques, les images 256/512 px et l’absence de flou animé en Mode Allégé.
8. Contrôler les safe areas 60/80 pt avec la sidebar R3 et le mini-lecteur, ainsi que le centrage vertical des états dans les `ScrollView`. Relever tout double inset restant plutôt que de le corriger sans mesure.
9. Lancer manuellement **Actions → Build IPA → Run workflow** sur `refonte/R4-stremio`, puis exécuter les six suites et consigner le SHA, les journaux et les captures. La session ne réessaie pas le dispatch précédemment refusé HTTP 403.

## Risques restants

- La compilation Swift, les previews, le focus `prefersDefaultFocus`, le retour d’épisode immédiat et le comportement du panneau en `fullScreenCover` ne sont pas prouvés sans Xcode/Apple TV.
- Les titres longs du panneau Versions, les grands corps Dynamic Type et le centrage vertical des états dans les pages défilantes demandent une mesure device particulière.
- Les safe areas directes non migrées dans d’autres écrans et la coexistence sidebar/mini-lecteur restent des gates R3 partagés ; R4 ne prétend pas les avoir validés.
- R0, R2 et R3 ne sont pas clos. La fin tronquée du prompt R11 reste à fournir avant R11.
