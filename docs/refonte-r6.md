# Refonte R6 — YouTube Music

Base : `main` `f30a4e137c55ef45630b62a7dacb94e3637e5df4`, 28/12/2026 à 11:10 UTC. Branche : `refonte/R6-music`.

## Cadre et statut

- R5 a été poussée sur `main` à `f30a4e137c55ef45630b62a7dacb94e3637e5df4` ; `origin/main` a été revérifié à ce SHA. Sa PR **#78 est MERGED** le 28/12/2026 à 10:57:50 UTC. Les gates CI et Apple TV de R0 à R5 restent ouverts.
- R6 a ensuite été poussée sur `main` à `c4dc03c328ee771208a0b459bd1c562fc7e1bb42` ; `origin/main` a été revérifié à ce SHA. Sa PR **#79 est MERGED** le 28/12/2026 à 11:14:03 UTC.
- **R6 est présente dans `main`, écrite et contrôlée statiquement, non compilée, non testée et non recettée sur Apple TV.** `swift`, `swiftc`, `xcodebuild` et `xcodegen` sont absents du sandbox Linux.
- Périmètre : accueil, Explorer, recherche, bibliothèque, albums/playlists/artistes, « En lecture », paroles, file, options, menus de titres, playlists locales et mini-lecteur.
- Aucune dépendance, fonction produit, requête, donnée, logique métier ou comportement de lecture n’est ajouté. Livraison initiale par PR draft #79 sur `refonte/R6-music`, puis push sur `main` autorisé par l’utilisateur à `c4dc03c`. R7, R8 et R9 sont ensuite présentes dans `main`, respectivement à `90a7a7fb64b6658b94f307176127fe1e77c318b8`, `28663e3d87f4364f994abb54662c759df93e6f4f` et `f33a3e6881529402649e393ba11e2c29f36d03dc` ; R10 est livrée séparément sur `refonte/R10-settings-annexes`.

## Accueil, recherche et bibliothèque

- Les titres et filtres utilisent les jetons `EnglobedTheme.Design`, `SectionPills` et les états du design system. Les cartes de titres et collections sont des `MediaCard` carrés de 260 pt ; les artistes sont des cercles. Les titres utilisent des `ListRow` avec artwork, numéro de piste et durée disponibles.
- L’ordre des sections, les policies Home, la construction des files et les closures de lecture sont conservés. Le prefetch reste borné et utilise la nouvelle cible 260 pt sans ajouter d’URL.
- La recherche conserve le champ, la soumission au fil de la saisie et les filtres. Son état initial est désormais explicite avec `Start typing to search YouTube Music.` ; les états chargement, vide et erreur utilisent les composants roadmap.
- La bibliothèque conserve favoris, collections enregistrées, statistiques, mixes, playlists locales, suppressions et restaurations de focus. Les confirmations destructives gardent **Cancel** en premier.

## Collections

- `MusicCollectionHeaderView` compose la colonne gauche : pochette 480 pt, cercle pour un artiste, type, titre, auteur, métadonnées, sauvegarde, Lecture et Aléatoire.
- La colonne droite présente les pistes numérotées en `ListRow` ; les rayons associés restent sous la liste. `playAll()` et `shuffle()` reprennent les closures R5 sur `collectionPage.playbackTracks`, sans changer les files transmises à `playMusic`.
- Les états de chargement, vide et erreur sont migrés avec le reste de l’écran. Les tâches `.task(id:)` et le gate `isShellPlaceActive` sont conservés.

## En lecture et paroles

- `prefs.youtubeMusicLegacyNowPlaying` sélectionne maintenant deux contenus complets. La branche legacy conserve son fond, son en-tête, son artwork, ses paroles, son `ChooserPanel` et `MusicNowPlayingControlsView` ; les fichiers legacy de ces composants sont inchangés.
- Le parcours roadmap utilise `MusicRoadmapBackground`, une pochette 560 pt avec repli compact 320 pt, les paroles à droite et une pochette centrée lorsqu’aucune parole n’est disponible. Les deux halos réutilisent l’artwork existant en 256 px ; ils sont absents en Mode Allégé, avec Réduire les animations ou Réduire la transparence.
- `MusicRoadmapLyricsPanelView` conserve le calcul de la ligne active et le défilement centré. La ligne active et les autres lignes utilisent les styles Dynamic Type du design system ; le décalage garde les actions moins/plus existantes.
- `MusicPlaybackProgressView` est spécifique à Music : piste blanche de 10 pt, segments proportionnels si des chapitres sont déjà connus, temps monospacés et valeur VoiceOver bornée. Il n’ajoute **aucun scrubbing** et ne modifie pas `PlayerScreen+Controls.swift`.
- La capsule de transport contient Aléatoire, Previous, Lecture, Next, File et Options avec les actions existantes. Lecture reste le focus par défaut ; la disparition de Previous/Next conserve le repli vers Lecture. Options utilise `OptionsPanel`/`ListRow` et `MusicChooserPanel` pour vitesse et minuterie.

## File, menus et mini-lecteur

- La file est un `OptionsPanel` droit. Les IDs `MusicQueueFocus`, le scroll, les mutations, le replay, l’historique et les restaurations après suppression/déplacement sont conservés. Le titre courant est sélectionné et les commandes de déplacement/suppression restent des boutons accessibles.
- Les menus de titres migrent en `OptionsPanel`/`ListRow` et leurs présentations en `fullScreenCover`. Play next, Add to queue, favoris, Watch later, radio, paroles, artiste, album et playlists conservent leurs contrôleurs et tâches. Les notices utilisent une surface opaque, sans verre sur verre.
- Le sélecteur de playlist et la recherche de paroles conservent création, ajout, recherche, sélection et décalage. La confirmation d’effacement des statistiques conserve sa tâche et son focus initial sur Cancel.
- Le mini-lecteur est une capsule de 120 pt avec marges 80/60, artwork, titre, artiste, Previous/Lecture/Next/File et les mêmes restaurations de focus. `MusicMiniPlayerOverlay.swift` et son `safeAreaInset(edge: .bottom)` sont inchangés afin de ne pas masquer le contenu focalisable.

## Legacy et W8

- Le parcours roadmap utilise le design system dans chacun de ses écrans. Les branches legacy ne sont pas migrées à moitié : « En lecture » legacy conserve son contenu complet et ses contrôles d’origine.
- `prefs.youtubeMusicLegacyHeader` reste dans `MusicHomeHeaderView`, avec son ancien titre, ses anciens filtres et boutons. Ce réglage historique est limité à l’en-tête ; sa coexistence avec le reste de la page migrée doit être recettée et n’est pas présentée comme une validation W8 du mode legacy.
- `MusicSongMenuRowStyle.swift` et les anciens styles partagés ne sont pas supprimés en R6 ; leur retrait reste à R11.

## Logique métier comparée à R5

Les corps de fonctions ont été comparés mécaniquement à `f30a4e1` et sont **identiques** pour :

- démarrage, retry, Play/Pause, choisisseurs et restauration du focus de `MusicNowPlayingView` ;
- Previous/Next/replay de `MusicNowPlayingTransportView`, `MusicNowPlayingOptionsView` et `MusicMiniPlayerView` ;
- déplacement, suppression, clear, retry et replay de `MusicQueueContentView`, ainsi que scroll/focus de `MusicQueueView` ;
- Watch later de `MusicSongMenu`, radio/lyrics de `MusicSongMenuModifier`, effacement des statistiques et sauvegarde de collection ;
- lecture des rayons, menus et ouverture de `MusicView+Shelves` et `MusicLibraryView`.

`playAll()` et `shuffle()` sont deux nouveaux helpers de présentation dont les instructions reprennent les closures R5. Aucun fichier `Player*` ou package n’est modifié.

## Localisation

- Une clé est ajoutée : `Start typing to search YouTube Music.` Elle est traduite dans les 14 catalogues non anglais et synchronisée dans les 15 catalogues avec `python3 scripts/localization/build.py --sync-youtube`.
- Le format positionnel anglais existant de `%@h %@m` est conservé après synchronisation. Aucune clé n’est retirée.
- `python3 scripts/localization/build.py --check-youtube` : **réussi, 372 clés / 15 catalogues**. Les 32 fichiers JSON du dépôt sont valides.

## Contrôles statiques effectués

- `git diff --check` : réussi. Délimiteurs et marqueurs de conflit contrôlés lexicalement ; **34 fichiers Swift modifiés/ajoutés, tous sous 500 lignes**.
- Ordre des arguments vérifié mécaniquement sur **36 appels `ListRow`** ; signatures des autres composants revues. Aucun `.task` sans `id`, aucun `UserDefaults` ajouté, aucun `asyncAfter`, aucun `.focusable()` ajouté et aucun `.sheet` restant dans `Music*.swift`.
- Aucun `Text("...")` littéral ajouté dans les fichiers Music touchés. Les icônes seules ont un libellé via `CircleGlassButton` ou `ListRow`.
- Comparaison mécanique des fonctions métier détaillée ci-dessus ; **51 liens relatifs** résolus dans les quatre documents modifiés ; scan des 54 fichiers changés sans motif de secret, token, credential ou URL signée.
- Ces contrôles ne constituent **ni une compilation Swift, ni une exécution des tests, ni une validation du focus ou du rendu**.

## Acceptation et recette Apple TV requises

| Critère | État |
| --- | --- |
| Cartes 260 pt, collection 480 pt et parcours Home/Library | Écrits ; rendu et focus à recetter |
| Lecture/Pause agit une seule fois | Chemins conservés ; device requis |
| Mini-lecteur ne masque aucun élément focalisable | `safeAreaInset` conservé ; géométrie à mesurer |
| Paroles, progression et transport sans nouvelle action | Écrits ; focus et synchronisation à recetter |
| File, menus, favoris, radio et playlists inchangés | Fonctions comparées ; parcours device requis |
| Réduire transparence/animations, contraste, VoiceOver | Replis écrits ; device requis |
| tvOS 18 et tvOS 26 | Non compilé ni recetté |
| CI verte et `main` compilable | **Non établi sur `c4dc03c`** ; workflow manuel requis sur ce SHA |

1. Installer le build R6 sur tvOS 26 puis tvOS 18. Parcourir Accueil, Explorer, Recherche, Bibliothèque, album, playlist et artiste avec les mêmes données qu’avant.
2. Vérifier les cartes 260 pt, les cercles artiste, la pochette 480 pt, les titres longs, artwork absent, Dynamic Type et VoiceOver. Faire défiler rapidement les rayons et revenir sur la même carte.
3. Dans Recherche, vérifier l’état initial, la frappe, les filtres, le vide et l’erreur. Dans une playlist locale, tester création, ajout, suppression d’un titre, suppression de playlist et focus voisin.
4. Lancer un album avec Play all puis Shuffle et un titre N : vérifier exactement les files précédentes. Tester sauvegarde/retrait de collection et les limites/erreurs locales.
5. Dans « En lecture », tester avec et sans paroles, décalage, ligne active, chapitres déjà connus, Previous/Next, Shuffle, Repeat, vitesse, minuterie, Options et Retour. Vérifier que Lecture/Pause n’agit qu’une fois, y compris en arrière-plan.
6. Ouvrir la file depuis l’en-tête, le mini-lecteur et « En lecture ». Tester déplacement, suppression, replay, clear queue/history, erreur puis retry et restauration du focus à chaque origine.
7. Tester le menu long de chaque type de carte : Play next, Add to queue, favoris, Watch later, radio, paroles, artiste, album, playlist et Cancel. Confirmer l’absence de lecture parasite et les notices.
8. Réduire la fenêtre système si possible et tester les grands corps Dynamic Type : le repli compact de « En lecture » ne doit ni couper la pochette ni superposer paroles, progression et transport.
9. Répéter avec Réduire la transparence, Réduire les animations, Augmenter le contraste et Mode Allégé. Vérifier surfaces opaques, absence de halos animés, images 256/512 px et mini-lecteur dans la safe area avec la sidebar R3.
10. Tester séparément Legacy Now Playing et Legacy header. Lancer manuellement **Actions → Build IPA → Run workflow** sur `refonte/R6-music` ou `main` au SHA `c4dc03c328ee771208a0b459bd1c562fc7e1bb42`, exécuter les six suites et consigner SHA, journaux et captures.

## Risques restants

- La compilation Swift, les initialiseurs memberwise, les types opaques de `ViewBuilder`, `ViewThatFits` et les previews ne sont pas prouvés sans Xcode.
- La géométrie verticale de « En lecture », le focus dans `OptionsPanel`, le retour des `fullScreenCover`, le scroll de la file et la coexistence sidebar/mini-lecteur demandent une recette device particulière.
- Le modificateur `onDisappear` qui signale la fin du plein écran doit être recetté lors de l’ouverture d’Options ou d’un choisisseur, afin de confirmer que le mini-lecteur ne réapparaît pas indélicatement.
- Le mode Legacy header conserve volontairement son ancien composant dans une page par ailleurs migrée ; toute exigence W8 supplémentaire pour ce mode nécessitera une page legacy complète, sans changement silencieux ici.
- R0 à R6 ne sont pas clos. La fin tronquée du prompt R11 reste à fournir avant R11.
