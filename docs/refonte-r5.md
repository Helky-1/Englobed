# Refonte R5 — YouTube

Base : `main` `c4b98712efb60fcd8c93407726034f0b6812b663`, 28/12/2026 à 10:55 UTC. Branche : `refonte/R5-youtube`.

## Cadre et statut

- R4 a été poussée sur `main` à `c4b98712efb60fcd8c93407726034f0b6812b663`. La PR **#77 est MERGED** le 28/12/2026 à 10:37:02 UTC. Cette fusion ne clôt ni sa CI ni sa recette Apple TV.
- R5 a ensuite été poussée sur `main` à `f30a4e137c55ef45630b62a7dacb94e3637e5df4` ; `origin/main` a été revérifié à ce SHA. La PR draft **#78 reste ouverte** : le push direct ne l’a ni fusionnée ni fermée.
- R0 reste ouvert pour la CI verte et les captures « avant » ; R2 pour compilation, tvOS 18, Réduire la transparence et T22 ; R3 pour compilation et recette de la sidebar, des paths, du focus et du mini-lecteur ; R4 et R5 pour compilation et recette device.
- **R5 est présente dans `main`, écrite et contrôlée statiquement, non compilée, non testée et non recettée sur Apple TV.** `swift`, `swiftc`, `xcodebuild` et `xcodegen` sont absents du sandbox Linux.
- Périmètre : accueil, Abonnements, Explorer, Bibliothèque, recherche, chaîne/collection et fiche YouTube, ainsi que les composants R2 nécessaires. Le lecteur et ses composants YouTube restent à R7, le diagnostic/transfert à R10, les interfaces legacy à R11 et Music à R6.
- Aucune dépendance, fonction produit, requête, donnée, logique métier ou lecture n’est ajoutée. Livraison initiale par PR draft #78 sur `refonte/R5-youtube`, puis push sur `main` autorisé par l’utilisateur à `f30a4e1`. R6 est livrée séparément sur `refonte/R6-music`.

## Présentation roadmap et préservation du legacy

- `youTubePresentationMode` vaut `.legacy` par défaut. `YouTubeBrowserView` pose `.roadmap` dans son environnement, y compris pour ses couvertures. Les composants partagés conservent leur ancien corps dans une branche legacy : cartes, lignes, états, pickers, fiche, collection, historique et menu.
- Le menu roadmap utilise `OptionsPanel`/`ListRow` dans le `fullScreenCover` existant ; le menu legacy conserve son `.sheet` et ses styles. Cancel reste premier dans les alertes destructives.
- Une collection ouverte par `PlayFlow` sans environnement roadmap explicite reste en présentation legacy. R11 supprimera les anciennes interfaces après validation, pas R5.
- Les marges basses legacy de `youTubePagePadding()` restent à 96 pt ; la variante roadmap utilise 24 pt. Les safe areas R3 ne sont pas compensées une seconde fois.

## Accueil, navigation et recherche

- Les quatre `SectionPills` Accueil, Abonnements, Explorer et Bibliothèque sont centrées. La sélection de navigation utilise du blanc à 28 %, avec repli opaque lorsque Réduire la transparence est actif.
- La première vidéo reprenable devient un `HeroHeader` avec Lecture/reprise, progression, temps restant, Watch later et Informations. Les métadonnées locales se limitent à chaîne et durée : aucune vue, date ou requête supplémentaire n’est inventée.
- Le hero distant n’apparaît que si aucune reprise locale n’existe, afin d’éviter deux heroes. L’ordre des blocs Abonnements, Related to your history, Pour vous et Watch later est conservé. L’accès à **View history** et sa `fullScreenCover` sont conservés depuis l’accueil.
- Les cartes roadmap utilisent une seule présentation `YouTubeCard` → `MediaCard`, en 410 × 230,625 pt, avec durée/Direct, progression dans l’image et métadonnées disponibles. Les grille et rayons utilisent 40 pt entre colonnes et 100 pt entre rangées.
- La recherche roadmap utilise `.searchable`, conserve soumission, effacement, suggestions et historique, et migre filtres/suggestions en `SectionPills`/`ListRow`. La visibilité et le focus initial du champ système avec le toolbar R3 doivent être recettés sur appareil.

## Fiche, collection et états

- La fiche utilise `HeroHeader`, `PrimaryPlayButton` et des boutons ronds pour reprise, retour au début, chaîne et Watch later. Le résumé replié n’est pas dupliqué dans `YouTubeDescriptionView` ; son expansion reste disponible.
- Les recommandations Up next utilisent `YouTubeRow(Item)`/`ListRow`. Le gate anti-double-appui, `rememberRecent: false`, le chargement des détails et la reprise sont conservés.
- Les collections utilisent le même hero, Play all, Follow et des `ListRow`. Pagination, continuations, `playAll`, file, filtres, focus restauré et ouverture des chaînes sont conservés.
- Les états roadmap utilisent les squelettes, messages et erreurs du design system. Un bandeau hors ligne signale la perte réseau au-dessus du contenu déjà chargé sans le masquer.
- `ListRow` accepte artwork, eyebrow, progression et chevron. `HeroHeader` ne réserve plus d’espace pour un résumé ou des métadonnées vides ; `OptionsPanel` limite son titre à deux lignes et le menu YouTube défile si nécessaire.

## Logique métier comparée à `HEAD`

Les corps de fonctions ont été comparés mécaniquement à `c4b9871` et sont **identiques** pour :

- navigation, recherche, ouverture et suppression Watch later de `YouTubeBrowserView` ;
- chargement des détails, Up next, reprise, restart, gate d’ouverture et Watch later de `YouTubeDetailView` ;
- chargement initial, continuations, ouverture, lecture et Play all de `YouTubeCollectionView` ;
- filtres, détails, restart et Watch later de `YouTubeItemMenuView` ;
- Follow, historique, accueil local et abonnements.

Les propriétés calculées de filtrage, métadonnées, pagination et visibilité ont également été comparées sans différence. Seules la présentation, les préfetchs image, les états et le focus déclaratif changent.

## Localisation

- Trois clés entrent dans le périmètre YouTube par rapport à `HEAD` : `%@h %@m`, `%@m` et `Something went wrong.`. Aucune clé n’est retirée.
- Les deux durées existaient déjà dans 14 catalogues mais pas dans le catalogue anglais YouTube. Leurs traductions existantes sont reportées dans `scripts/localization/tv-strings.json` et les deux entrées anglaises sont ajoutées. `Something went wrong.` était déjà présent dans les 15 catalogues et dans `tv-strings.json`.
- `python3 -m json.tool scripts/localization/tv-strings.json` : réussi.
- `python3 scripts/localization/build.py --check-youtube` : **réussi, 371 clés / 15 catalogues**.

## Contrôles statiques effectués

- `git diff --check` : réussi. Délimiteurs et marqueurs de conflit contrôlés lexicalement ; **41 fichiers Swift modifiés/ajoutés, tous sous 500 lignes**.
- Signatures, initialiseurs personnalisés et ordre des arguments revus, notamment `YouTubeExplorePicker`, `YouTubeCard`, `YouTubeRow`, `ListRow`, `SectionPills`, `HeroHeader` et `YouTubeRoadmapDetailContent`.
- Progressions bornées à 0…1 ; aucun nouveau `UserDefaults` dans un `body`, aucun `asyncAfter`, aucun `AsyncImage` de production et aucun nouvel appel réseau.
- Scan des lignes ajoutées sans motif de secret, token, credential ou URL signée ; **49 liens relatifs** résolus dans les quatre documents modifiés.
- Ces contrôles ne constituent **ni une compilation Swift, ni une exécution des tests, ni une validation du focus ou du rendu**.

## Acceptation et recette Apple TV requises

| Critère | État |
| --- | --- |
| Ordre des rayons, filtres et appui long inchangés | Structure conservée ; parcours device requis |
| Clic direct et retour sur la même carte | Actions conservées ; focus réel à recetter |
| Hero Reprendre et hero distant sans doublon | Écrit ; géométrie et focus à mesurer |
| Recherche système, soumission, effacement et suggestions | Écrit ; visibilité toolbar/focus à recetter |
| Fiche, collection, Play all, Follow et pagination | Logique identique ; rendu et focus à recetter |
| Menu long, filtres et Watch later Cancel-first | Logique identique ; contenance du focus à recetter |
| Réduire transparence/animations, contraste, VoiceOver | Replis écrits ; device requis |
| tvOS 18 et tvOS 26 | Non compilé ni recetté |
| CI verte et `main` compilable | **Non établi sur `f30a4e1`** ; workflow manuel requis sur ce SHA |

1. Installer le build du SHA R5 sur tvOS 26 puis tvOS 18. Vérifier Accueil, Abonnements, Explorer, Bibliothèque et Recherche, dans cet ordre, avec les mêmes filtres et rayons qu’avant.
2. Sur l’accueil, vérifier le hero Reprendre, Lecture/reprise, Watch later, Informations et View history. Avec et sans reprise locale, confirmer l’absence de double hero et l’ordre Abonnements → Related → Pour vous → Watch later.
3. Faire défiler rapidement au moins 30 cartes et ouvrir puis fermer une fiche : aucun saut de focus, rechargement ou retour sur une autre carte. Tester appui long sans lecture parasite, Menu/Retour et actions VoiceOver.
4. Dans Recherche, vérifier que le champ système est visible et focalisable avec la sidebar et le toolbar R3, puis soumission, effacement, suggestions, historique, filtres, état initial/vide/erreur/hors ligne.
5. Ouvrir une fiche et une chaîne/collection : détails, description expandable, Up next, Play all, Follow, continuations et retour au lecteur. Vérifier le gate anti-double-appui et la file Play all.
6. Dans le menu long, tester Not interested, Hide channel, Hide/Show Shorts, Open channel, From the start, View information, Watch later et Cancel. Après suppression, vérifier le focus voisin puis le repli racine si la liste devient vide.
7. Couper le réseau avec du contenu déjà chargé : le bandeau hors ligne doit apparaître sans masquer ce contenu. Réessayer au retour réseau sans requête ou pagination supplémentaire involontaire.
8. Tester titres très longs, artwork absent, grands corps Dynamic Type et VoiceOver. Mesurer les safe areas 60/80 pt, les cartes 410 × 231, les espacements 40/100 et l’absence de clipping du focus.
9. Répéter avec Réduire la transparence, Réduire les animations, Augmenter le contraste et Mode Allégé. Vérifier les surfaces opaques, les images 256/512 px et l’absence d’animation décorative.
10. Lancer manuellement **Actions → Build IPA → Run workflow** sur `refonte/R5-youtube` ou `main` au SHA `f30a4e137c55ef45630b62a7dacb94e3637e5df4`, exécuter les six suites et consigner SHA, journaux et captures. La session ne réessaie pas le dispatch précédemment refusé HTTP 403.

## Risques restants

- La compilation Swift et les initialiseurs memberwise ne sont pas prouvés sans Xcode. Les previews et les six suites n’ont pas été exécutées.
- Le champ `.searchable`, les `prefersDefaultFocus` sur `Shelf`/`HeroHeader`, le retour de couvertures et la contenance du focus dans `OptionsPanel` demandent une recette device particulière.
- La géométrie exacte de la maquette (hero, pilules et premier rayon), les titres longs, les grands corps Dynamic Type et les safe areas avec sidebar/mini-lecteur ne sont pas mesurés.
- R0, R2, R3, R4 et R5 ne sont pas clos malgré leur présence dans `main`. La fin tronquée du prompt R11 reste à fournir avant R11.
