# Refonte R9 — Twitch

Base : `main` `28663e3d87f4364f994abb54662c759df93e6f4f`, 28/12/2026 à 12:16 UTC. Branche : `refonte/R9-twitch`.

## Cadre et statut

- R8 est présente dans `main` à `28663e3d87f4364f994abb54662c759df93e6f4f` ; sa PR **#81 est MERGED**. `origin/main` a été revérifié à ce SHA avant de créer R9.
- **R9 est présente dans `main` à `f33a3e6881529402649e393ba11e2c29f36d03dc`, écrite et contrôlée statiquement, non compilée, non testée et non recettée sur Apple TV.** Sa PR **#82 est MERGED** le 28/12/2026 à 12:23:17 UTC. `swift`, `swiftc`, `xcodebuild`, `xcodegen` et `sourcekit-lsp` sont absents du sandbox Linux.
- R10 est livrée séparément sur `refonte/R10-settings-annexes`, sans push sur `main` dans ce lot.
- Périmètre : `TwitchLiveView`, carte Twitch partagée avec la recherche, chargement, liaison du compte, chat et habillage publicitaire du lecteur, ainsi que les marges du chat dans `PlayerScreen+Chrome.swift` et le titre optionnel des états communs.
- Aucune dépendance, fonction produit, requête Helix, donnée, champ, logique IRC, sélection de qualité, blocage de publicité ou comportement VOD-delay n’est ajouté.

## Présentation roadmap

### Parcours et recherche

- La page utilise `RefontePageTitle`, le fond et les marges centrales 80/60 pt. Following, Recommended, Trending, Categories et les streams d’une catégorie utilisent `Shelf` ; les rails vides restent compacts au lieu de partager un état vide pleine hauteur.
- `TwitchCard` est la seule présentation des streams Twitch dans le parcours et dans la recherche. Les streams utilisent une `MediaCard` 16:9 de 410 pt avec badge Direct, spectateurs, chaîne, titre et catégorie disponibles. Les catégories conservent le format 2:3 de 260 pt correspondant à leur box art, sans inventer de still.
- Le focus et le clic sont possédés par le `Button` natif de `MediaCard`. Les closures `playItem(item, .straight)`, `onPlay(item)` et `openCategory(game)` sont conservées. Les images passent par `CachedImage`, avec décodage plafonné à 512 px et à 256 px en Mode Allégé.
- Les états squelette, vide, erreur et hors ligne utilisent les composants communs. Hors ligne avec contenu déjà chargé, un bandeau signale la coupure sans masquer les rails en cache.

### Liaison du compte

- Le panneau est dessiné par `Color.clear.englobedGlass(...)` dans un background séparé du contenu, avec rayon 32 pt, largeur maximale 1100 pt et padding interne 64 pt. Le scrim plein écran devient opaque avec Réduire la transparence.
- Le QR fait 360 × 360 pt avec son fond blanc et son padding. Le code utilise le style monospacé Title2, soit 57 pt dans les jetons actuels ; l’URL utilise Caption1, 25 pt. Les étapes portent des badges numériques décoratifs masqués à VoiceOver, tandis que l’instruction complète existante reste le libellé accessible.
- Cancel est déclaré en premier et reçoit le focus initial. Retry utilise la commande blanche ; Cancel utilise une capsule bordée pour éviter du verre sur du verre. `onExitCommand`, l’annulation du polling et la disparition du panneau sont conservés.

### Chat et publicité dans le lecteur

- Le chat occupe une colonne opaque de 540 pt à droite, avec marges externes 80/60 pt et rayon 32 pt. Les noms utilisent Caption1, 25 pt, et les messages Body, 29 pt. Les couleurs de noms trop sombres sont éclaircies ; Augmenter le contraste impose le blanc primaire.
- La construction des segments texte/emote et le défilement automatique sur le dernier message sont conservés. Réduire les animations supprime l’animation de scroll. Aucun message n’est rendu focusable et aucun geste de chat n’est inventé.
- L’overlay publicitaire utilise les fontes et couleurs sémantiques, des textes multilignes et le jeton de fondu commun respectant Réduire les animations. `TwitchAdBlockState`, les titres et le mode VOD-delay ne changent pas.

## Logique métier comparée à R8

La comparaison mécanique à `28663e3d87f4364f994abb54662c759df93e6f4f` porte sur **10 fonctions ou propriétés**, toutes **identiques** :

- `refreshIfStale()`, `reload()` et `openCategory()` de `TwitchLiveView` ;
- `start()`, `cancel()` et `qrPayload(for:)` de `TwitchLinkView` ;
- `apply(_:)`, `setDelayMode(enabled:seconds:)`, `clear()` et `adTitle` de `TwitchAdBlockOverlay`.

Les fichiers suivants sont **sans diff** : `TwitchItemBridge.swift`, `PlayerView+Twitch.swift`, `PlayerScreen+Controls.swift`, `PlayerScreen+Panels.swift` et `PlayerScreen+Overlays.swift`. Les filtres de recherche et les closures `onPlay` sont identiques ; seul le type de carte change. Dans le chat, seule la couleur de premier plan des emotes change dans la construction attribuée.

Le diff des appels réseau/lecture ne montre que le passage de `.task` à `.task(id: "bootstrap")` autour du même `TwitchService.shared.bootstrap()` et l’indentation du même `playItem(item, .straight)`. Aucun appel `resolvePlayback`, `TwitchAdMonitor`, `twitchChat.connect`, `twitchChat.disconnect`, `beginDeviceCode` ou `finishDeviceCode` n’est ajouté ou supprimé.

## Localisation et contrôles statiques

- Aucune clé `L()` ajoutée par rapport aux **916 littéraux** de `TV/Sources` dans la base ; les textes réutilisent les clés existantes. Les badges numériques ne sont pas du texte traduit et sont masqués à VoiceOver.
- `python3 scripts/localization/build.py --check-youtube` : **réussi, 372 clés / 15 catalogues**.
- `git diff --check` : réussi. Délimiteurs, marqueurs de conflit, espaces finaux et lignes `n` isolées contrôlés ; **9 fichiers Swift modifiés/ajoutés, tous sous 500 lignes**. Le maximum est `PlayerScreen+Chrome.swift` à **490 lignes**.
- Revue statique des initialiseurs `MediaCard`, `Shelf`, `EnglobedSkeletonView`, `EnglobedMessageStateView`, `EnglobedOfflineBanner` et `RefonteCommandButtonStyle`. Le nouveau paramètre `title` est placé après `isActionEnabled` pour préserver l’ordre des 34 appels existants.
- Aucun `.task` sans `id`, aucun `UserDefaults` dans les vues touchées, aucun ancien `Theme.font`, `Theme.px`, `CardStyle`, `SoftPillStyle`, `PageTitle` ou `RemoteImage` dans les écrans R9 migrés. Aucun texte fixe sous 23 pt n’est introduit ; les rôles sémantiques vont de Caption2, 23 pt, à Title2, 57 pt.
- Liens relatifs des documents modifiés résolus et scan des fichiers changés sans motif de secret, token, credential ou URL signée.
- Ces contrôles ne constituent **ni une compilation Swift, ni une exécution des tests, ni une validation du focus ou du rendu**.

## Acceptation et recette Apple TV requises

| Critère | État |
| --- | --- |
| Parcours Following/Recommended/Trending/Categories et recherche inchangés | Closures et filtres conservés ; parcours device requis |
| Device Flow link/cancel/retry/reauthentication inchangé | Fonctions identiques ; QR et polling à recetter |
| Chat connexion/déconnexion et scroll automatique inchangés | IRC et segments conservés ; comportement device requis |
| Qualité, blocage publicitaire et VOD-delay inchangés | Fichiers métier sans diff ; lectures et logs à recetter |
| Focus contenu et restauré après retour | Focus natif écrit ; contenance réelle à recetter |
| Dynamic Type, contraste, VoiceOver et Mode Allégé | Styles, libellés et paliers écrits ; cas extrêmes à recetter |
| tvOS 18 et tvOS 26 | Non compilé ni recetté |
| CI verte et branche compilable | **Non établi** ; workflow manuel requis sur le SHA exact de la PR |

1. Lancer manuellement **Actions → Build IPA → Run workflow** sur `refonte/R9-twitch` au SHA exact de la PR, exécuter les six suites, puis installer ce build sur tvOS 26 et tvOS 18.
2. Parcourir Following, Recommended, Trending et Categories, ouvrir une catégorie puis lancer un stream en un clic. Faire de même depuis la recherche et vérifier le Retour sur la même carte, sans rechargement ni double lecture.
3. Tester la liaison Twitch complète au QR/code, Cancel, Menu/Retour, erreur puis Retry, expiration et réauthentification. Vérifier le focus initial sur Cancel et l’absence de double polling.
4. Pendant un live, basculer le chat avec la commande existante. Vérifier connexion/déconnexion IRC, arrivée des messages, scroll automatique, emotes, noms colorés et lecture VoiceOver. Ne pas attendre de geste manuel nouveau : le panneau reste sans hit testing dans le lecteur.
5. Comparer qualité Auto/manuelle, publicité preroll/midroll, mode anti-pub et VOD-delay à R8. Contrôler dans les logs qu’aucune requête Helix, HLS ou IRC supplémentaire n’accompagne la refonte.
6. Tester chargement, rails vides, erreur, Réessayer, hors ligne sans cache et hors ligne avec cache. Vérifier titres longs, images absentes, catégories sans box art et défilement rapide sans saut de focus.
7. Répéter avec les plus grands corps Dynamic Type, Réduire la transparence, Réduire les animations, Augmenter le contraste, VoiceOver et Mode Allégé. Vérifier notamment le panneau QR, les badges de cartes, la colonne de chat et les images 256/512 px.
8. Sur tvOS 26, recetter le verre du panneau de liaison et le focus T22. Sur tvOS 18, vérifier le repli `.regularMaterial`, la lisibilité et l’absence de blocage du focus. Consigner SHA, journaux CI, mesures et captures ; tant que ces étapes ne sont pas faites, R9 reste **partielle**.

## Risques restants

- La compilation Swift, les types opaques de `ViewBuilder`, les initialiseurs et les previews ne sont pas prouvés sans Xcode.
- Le focus initial de `TwitchLinkView`, la restauration après disparition de Retry et la contenance du focus dans les `Shelf` doivent être exercés à la télécommande. Ils ne sont pas déclarés validés statiquement.
- Les très grands corps Dynamic Type peuvent dépasser la hauteur du panneau de liaison et des rails denses. Aucun `ScrollView` n’a été ajouté avec Cancel en bas, car il pourrait masquer le QR/code ; ce cas extrême reste une recette explicite.
- Le scroll automatique du chat et sa traversal VoiceOver doivent être mesurés avec un flux IRC réel. L’éclaircissement des couleurs utilisateur améliore le contraste mais ne prouve pas un ratio pour chaque couleur.
- Le rendu du verre tvOS 26, le repli tvOS 18 et le comportement avec Réduire la transparence restent à recetter sur appareil.
- R0 à R9 conservent leurs gates CI/device ouverts. La fin tronquée du prompt R11 reste à fournir avant R11.
