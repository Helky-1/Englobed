# EnglobeD — Roadmap Stremio Phase 2C

- **Base inspectée :** `70618dd403ce6947a7ac14fd09e6257df4b71aa1`
- **Date :** 29 décembre 2026
- **Nature :** proposition de correction, aucune implémentation autorisée par ce document
- **Analyse détaillée :** [Audit Stremio Phase 2C](stremio-phase-2c-audit.md)

> Cette roadmap ne vaut ni compilation, ni test, ni validation sur Apple TV. Aucun fichier Swift n’a été modifié pendant la Phase 2C. Les builds, tests automatisés et recettes seront exécutés ultérieurement par l’utilisateur. Aucun lot ne doit être présenté comme validé avant ces contrôles.

## 1. Principes directeurs

1. Corriger les défauts démontrés avant d’embellir l’interface.
2. Conserver les univers propres à chaque source et la sidebar native.
3. Ne pas ajouter de profil local, de Hero Home, d’accueil transversal consolidé ou de second Continue watching.
4. Ne supprimer aucune fonctionnalité existante pour simplifier l’UI.
5. Réutiliser les stores, crosswalks, composants, gates et modificateurs existants avant d’en créer.
6. Ne pas extraire une sous-vue uniquement pour réduire son nombre de lignes.
7. Ne pas modifier AetherEngine, les règles de lecture, les snapshots ou les appels réseau dans les lots UI locaux.
8. Toute évolution ergonomique structurante fait l’objet d’une proposition séparée et d’un « GO » produit explicite.
9. Les modifications de composants partagés doivent être recettées sur les autres univers qui les consomment.
10. Ne pas utiliser de `DispatchQueue.main.asyncAfter` pour masquer un problème d’identité ou de cycle de vie du focus.

### Gates préalables

| Gate | Décision requise | Lots bloqués |
|---|---|---|
| **G0 — Sémantique bibliothèque** | Confirmer sur Stremio Web/API le sens de `removed` et `temp`, et la différence attendue entre retrait du Continue, favori et inclusion bibliothèque. | ST-001, ST-012 et toute modification de `LibrarySyncLive`. |
| **G1 — Contrats d’erreur** | Valider l’évolution des protocoles StremioKit et la politique d’erreurs partielles par addon. | Volet ST-010 de Lot 2 ; pas les corrections UI locales indépendantes. |
| **G2 — Favoris/Activity** | Décider si ces écrans doivent être exposés, par quel point d’entrée, ou s’ils restent intentionnellement dormants. | Lot 3. |
| **G3 — Structuration focus/lecteur** | Valider séparément toute route de focus globale, nouvelle présentation d’erreur ou modification du cycle de vie VOD. | ST-013, ST-017, ST-022 et les volets structurants du Lot 4. |
| **G4 — Layout** | Arbitrer le compact Home intentionnel contre les tokens de grille communs. | ST-021 et le volet visuel du Lot 5. |
| **G5 — Verre** | Valider la hiérarchie de surfaces proposée sur Versions avant modification de styles partagés. | ST-018 et le volet verre du Lot 6. |

### Ordre synthétisé

| Lot | Objectif | Constats | Dépendance principale |
|---|---|---|---|
| 1 | Supprimer les blocages et risques de données actifs | ST-001, ST-003, ST-006, ST-007, ST-008 | G0 uniquement pour ST-001 |
| 2 | Fiabiliser requêtes, identités et erreurs | ST-004, ST-005, ST-009 à ST-012, ST-014, ST-025, ST-026, ST-031, ST-035 | G0/G1 et validation technique IntroDB selon le volet |
| 3 | Rendre Favoris/Activity cohérents si leur exposition est validée | ST-002, ST-027 à ST-029 | G2 |
| 4 | Restaurer des parcours Remote prévisibles | ST-013, ST-015 à ST-017, ST-020, ST-022 | G3 pour les volets structurants |
| 5 | Harmoniser la hiérarchie et les composants sans refonte | ST-021, ST-023, ST-024, ST-030 | G4 pour les largeurs |
| 6 | Appliquer le verre avec parcimonie et finir l’accessibilité | ST-018, ST-019, ST-032 à ST-034 + recette transverse | G5 pour le verre ; recette pour ST-033/ST-034 |

## 2. Lot 1 — Sécurité des données et blocages actifs

### Objectif utilisateur

Empêcher une action de reprise de modifier involontairement la bibliothèque, rendre la recherche à nouveau immédiatement lisible, conserver les épisodes de la saison choisie, effacer une progression obsolète et signaler tout échec d’ouverture de flux.

### Écrans concernés

Detail/Home pour les actions bibliothèque ; Search ; Detail série ; Versions.

### Constats

- **ST-001 — P0 conditionnel, D+P :** retrait du Continue potentiellement associé à `removed`/favori.
- **ST-003 — P1, D :** `searching` peut rester vrai après retour à moins de deux caractères.
- **ST-006 — P1, D :** une réponse TMDB d’une ancienne saison peut écraser la saison courante.
- **ST-007 — P1, D :** les optionnels de progression film ne sont pas remis à `nil`.
- **ST-008 — P1, D :** certains échecs de `PlayRequest` ne produisent aucun message.

### Fichiers proposés

- `TV/Sources/ItemMenu.swift`
- `TV/Sources/DetailView+Library.swift`
- `TV/Sources/StremioLibraryBridge.swift`
- `TV/Sources/StremioLibraryBridge+Episodes.swift`
- `Packages/StremioKit/Sources/StremioKit/LibraryItem.swift`
- `Packages/StremioKit/Sources/StremioKit/LibrarySyncLive.swift`
- `TV/Sources/SearchView.swift`
- `TV/Sources/SearchView+Results.swift`
- `TV/Sources/DetailView+Sections.swift`
- `TV/Sources/DetailView+Load.swift`
- `TV/Sources/Versions.swift`
- `TV/Sources/VersionsView+UI.swift`

### Modifications proposées

**1A — ST-001, uniquement après G0**

- Établir une matrice attendue : favori oui/non × progression zéro/positive × film/épisode × local/cloud.
- Séparer conceptuellement la réinitialisation de la progression de l’appartenance bibliothèque/favori.
- Réutiliser les champs et le crosswalk existants ; ne pas inventer une seconde bibliothèque parallèle.
- Conserver `markWatched`, `markUnwatched`, `setInLibrary` et le comportement cloud dans leur périmètre respectif.
- Si G0 montre que le comportement actuel est intentionnel, documenter ce résultat et renommer/expliciter l’action plutôt que modifier les données.

**1B — ST-003**

- Faire de chaque terme une génération de recherche.
- Dans le guard `< 2`, effacer résultats/erreur et réinitialiser explicitement `searching`.
- Empêcher une tâche annulée ou ancienne de modifier l’état de la requête courante.

**1C — ST-006**

- Lier le chargement des épisodes à l’identité de la saison (`.task(id:)` ou génération équivalente).
- Après chaque await, vérifier saison et génération avant d’affecter `episodes` ou de fusionner TMDB.
- Appliquer la même garde à `mergeTMDBEpisodesIfNeeded`.

**1D — ST-007**

- Affecter `playbackPositionTicks` et `playedPercentage` dans toutes les branches, y compris zéro et `lib == nil`.
- Aligner le film sur le comportement explicite déjà présent pour la série sans changer les règles de reprise.

**1E — ST-008**

- Dans le `guard let request else`, produire une erreur générique pour les cas non YouTube.
- Réutiliser `EnglobedMessageStateView` et une action Retry existante ; ne pas modifier `StremioStreamBridge` dans ce volet.

### Dépendances

- G0 pour 1A uniquement.
- 1B à 1E sont indépendantes entre elles et peuvent être livrées en petits commits futurs séparés.
- Toute modification StremioKit de 1A nécessite des fixtures bibliothèque et une recette cloud, pas seulement une revue SwiftUI.

### Risque

**Très élevé pour 1A** : données locales et cloud. **Moyen pour 1B/1C**, car le focus et les états asynchrones changent. **Faible à moyen pour 1D/1E**, sous réserve de couvrir les états zéro et les erreurs existantes.

### Critères d’acceptation statiques futurs

- La matrice G0 est documentée et chaque mutation de `removed`/`temp` a une sémantique explicite.
- Aucun chemin « Remove from Continue » ne modifie le favori si le comportement attendu les sépare.
- Toute requête Search courte laisse `searching == false` et affiche l’état initial.
- Une réponse de saison obsolète ne peut plus publier dans la saison courante.
- Un état film à zéro efface position et pourcentage dans tous les chemins.
- Tous les échecs de construction de `PlayRequest` ont un message et une issue Retry/fermeture.
- Revue des appelants et des identifiants `ForEach` ; aucun nouveau `Task` non structuré dans ces correctifs.

### Recette manuelle ultérieure

1. Favori avec progression : retirer uniquement du Continue, puis vérifier Apple TV et Stremio Web.
2. Répéter sans favori, sur film et épisode, avec progression zéro et positive.
3. Search « ab » puis « a », y compris hors ligne et avec réseau lent.
4. Alterner rapidement deux saisons avec TMDB ralenti ; vérifier épisodes, sélection et focus.
5. Film partiellement vu puis unwatched/reset ; vérifier Detail, Home et Top Shelf.
6. Flux sans `PlayRequest` valide : message visible, Retry puis fermeture sans focus perdu.

### Validation requise

**G0 obligatoire avant 1A.** Les autres volets peuvent être proposés indépendamment. Build, tests et recette restent à la charge de l’utilisateur.

## 3. Lot 2 — Identité asynchrone, pagination et erreurs

### Objectif utilisateur

Obtenir des résultats correspondant toujours aux filtres choisis, éviter les doublons et doubles ouvertures, comprendre la différence entre « vide » et « en erreur », et conserver une bibliothèque cohérente entre identifiants et synchronisation.

### Écrans concernés

Discover, CatalogBrowse, Home, Search, Versions, Detail, Player et Settings Data/Playback.

### Constats et work packages indépendants

| Volet | Constats | Modification proposée | Gate |
|---|---|---|---|
| **2A — Requêtes Discover/Catalog** | ST-004, ST-005 | Identité catalogue+extras, annulation/génération de `reload`/`more`, offset brut et déduplication par ID stable avant publication. | Aucun, hors changement de contrat réseau |
| **2B — Ouvertures et fallback** | ST-009, ST-026 | Garde synchrone `opening == nil`, génération de refresh, réutilisation du gate existant ; fallback Detail en échec meta série. | Recette G3 seulement si la présentation change |
| **2C — Erreurs typées** | ST-010 | Distinguer succès, vide et erreur ; conserver les erreurs partielles par addon pour catalogs/streams/subtitles. | **G1 obligatoire pour StremioKit** |
| **2D — Identité bibliothèque** | ST-011 | Réutiliser `item(matching:)`/le crosswalk tt/tmdb/ancres dans les lookups exacts concernés. | G0 si une mutation persistée change |
| **2E — Synchronisation** | ST-012 | Retour d’erreur push/disque, retry explicite et notification UI conditionnée au résultat. | **G0 obligatoire** |
| **2F — Preload** | ST-014 | Soit implémenter `VersionSearches.start` avec cache borné et annulation, soit proposer le retrait du Toggle. | Arbitrage produit pour les deux options |
| **2G — Notifications watched** | ST-025 | Remplacer les Tasks de notification hors cycle de vie par un modifier annulé/.task(id:), avec génération si nécessaire. | Aucun |
| **2H — Previews de scrub** | ST-031 | Après `picture(at:)`, ne publier que si la demande et la cible correspondent encore ; sinon traiter directement la dernière demande et préserver la libération des decoders. | Recette player, pas de changement AetherEngine |
| **2I — Cache négatif IntroDB** | ST-035 | Distinguer un 2xx malformé d’un vide réel et ne pas mettre le décodage en échec en cache négatif ; conserver retry, validation et règles de skip. | **Validation technique EnglobeDCore séparée** |

### Fichiers proposés

- `TV/Sources/DiscoverView.swift`, `DiscoverView+Filters.swift`
- `TV/Sources/CatalogBrowseView.swift`
- `TV/Sources/Home+Load.swift`, `HomeRow.swift`, `ItemRow.swift`
- `TV/Sources/Versions.swift`, `VersionsView+UI.swift`, `VersionRowView.swift`
- `TV/Sources/PlayFlow.swift`, `PlayFlow+Types.swift`
- `TV/Sources/DetailView+Header.swift`, `DetailView+Sections.swift`, `DetailView+Load.swift`
- `TV/Sources/PlayerScreen+Lifecycle.swift`, `PlayerScreen+Panels.swift`
- `TV/Sources/StremioLibraryBridge.swift`
- `TV/Sources/ItemMenu.swift`, `RemoteImage.swift`
- `TV/Sources/SettingsView+Playback.swift`
- `Packages/StremioKit/Sources/StremioKit/CatalogServiceLive.swift`
- `Packages/StremioKit/Sources/StremioKit/StreamServiceLive.swift`
- `Packages/StremioKit/Sources/StremioKit/SubtitleServiceLive.swift`
- `Packages/StremioKit/Sources/StremioKit/LibrarySyncLive.swift`
- `Packages/StremioKit/Sources/StremioKit/StremioServices.swift`
- `TV/Sources/PlayerView+Scrub.swift`, `PlayerProgressViews.swift` pour 2H
- `Packages/EnglobeDCore/Sources/EnglobeDCore/IntroDBClient.swift`, `IntroDBDecode.swift`, `IntroDBCache.swift` pour 2I

### Dépendances

- 2A précède toute optimisation de pagination ou de rendu Discover/Catalog.
- 2C est un changement de contrat transverse : il ne doit pas être mélangé à 2A dans le même correctif.
- 2D/2E dépendent de G0 et de fixtures d’ID ; ils ne doivent pas être déduits du seul nom des champs.
- 2B réutilise les gates existants ; toute nouvelle presentation d’erreur rejoint le Lot 4/G3.
- 2F ne doit pas activer un preload cosmétique sans annulation ni cache.
- 2H est un correctif d’identité UI local ; il ne modifie ni la politique de seek ni AetherEngine.
- 2I est indépendant de G1, qui concerne StremioKit, mais demande une validation technique EnglobeDCore et des fixtures de cache/TTL.

### Risque

**Élevé** : concurrence, pagination, identité persistée et contrats de services. Les changements StremioKit peuvent affecter Home, Search, Detail, Versions et Player simultanément. Le risque de régression est plus élevé que le bénéfice d’un regroupement de tous ces volets : les livrer séparément.

### Critères d’acceptation statiques futurs

- Chaque réponse asynchrone porte l’identité complète de la requête qui l’a produite.
- `skip` représente le brut récupéré, pas le nombre d’items uniques affichés.
- Les IDs publiés dans les `ForEach` sont uniques par requête et stables entre rechargements.
- Une double action ne peut pas créer deux ouvertures avant la mise à jour réactive de `disabled`.
- Un échec meta série suit le fallback Detail attendu.
- Après G1, chaque service expose assez d’information pour distinguer vide, échec total et échec partiel.
- Après G0, les alias tt/tmdb aboutissent à la même entité logique et les erreurs de sync ne sont plus notifiées comme des succès.
- Le Toggle preload est soit réellement câblé et annulé au cycle de vie, soit retiré après validation ; il ne reste pas dans son état factice actuel.
- Les reloads watched sont annulés avec leur vue et ne publient pas après une génération plus récente.
- Une preview de scrub obsolète ne peut plus être publiée pour une nouvelle cible.
- Après validation 2I, un JSON 2xx malformé n’est plus enregistré comme une absence réelle de segments IntroDB.

### Recette manuelle ultérieure

1. Changer addon/extras/catalogue pendant le scroll et le chargement ; vérifier l’absence de mélange.
2. Utiliser un addon avec doublons internes et entre pages ; contrôler offset, ordre et absence d’IDs dupliqués.
3. Double-cliquer Play/Resume, rafraîchir pendant l’ouverture et fermer rapidement Versions.
4. Simuler addon hors ligne, timeout, JSON invalide, addon partiel et catalogue réellement vide.
5. Lire un contenu tt puis tmdb, un épisode puis sa série ; vérifier une seule progression et un seul watched.
6. Couper le réseau pendant favori/watched ; vérifier message, retry et état local/cloud après retour réseau.
7. Activer/désactiver le preload retenu, ouvrir plusieurs fiches rapidement et quitter Detail.
8. Modifier watched sur Detail pendant un retour Home/Favourites/Activity ; vérifier le dernier état gagné.
9. Scrubber rapidement, changer de direction et quitter le scrub pendant la génération des vignettes ; vérifier image courante et libération des decoders avec Instruments si disponible.
10. Pour 2I, injecter un JSON 2xx malformé puis une réponse valide avant expiration du TTL ; vérifier stats, cache et apparition des marqueurs sans changer les règles de skip.

### Validation requise

**G1 pour 2C, G0 pour 2D/2E si le persisté change, arbitrage produit pour 2F et validation technique séparée pour 2I.** Les autres volets peuvent faire l’objet de propositions séparées sans refactor global du backend.

## 4. Lot 3 — Favoris et Activity, uniquement après arbitrage

### Objectif utilisateur

Si ces parcours sont attendus, offrir un accès Remote coherent à des écrans déjà implémentés, avec tri réel, états explicites et retour de navigation prévisible. Sinon, documenter leur statut dormant sans les supprimer.

### Gate G2 — décision préalable

Choisir explicitement l’une des options :

- **Option A — exposer l’existant :** définir le point d’entrée et la place dans le Shell, sans nouvel accueil consolidé et sans dupliquer Continue.
- **Option B — conserver dormant :** documenter ce choix ; ne modifier ni navigation ni UI et reporter ST-027 à ST-029.
- **Option C — retirer fonctionnellement :** hors périmètre de cette roadmap et nécessite une décision produit spécifique ; ne pas le faire pour « simplifier ».

### Écrans concernés

FavouritesView, ActivityView, Shell/Sidebar, routes et éventuellement Home uniquement si G2 choisit un accès à cet endroit.

### Fichiers proposés après G2

- `TV/Sources/FavouritesView.swift`
- `TV/Sources/Places.swift`
- `TV/Sources/MainViewContent+Navigation.swift`
- `TV/Sources/MainViewContent+Sidebar.swift` seulement si G2 retient une entrée sidebar
- `TV/Sources/NavigationRoutes.swift`
- `TV/Sources/Home+Stack.swift` seulement si G2 retient un accès Home
- `TV/Sources/SortFilterBar.swift`
- `TV/Sources/StremioLibraryBridge+Board.swift`
- `TV/Sources/ItemMenu.swift` pour le reload annulé du Lot 2G

### Modifications proposées

- **ST-002 :** raccorder uniquement le point d’entrée validé à l’écran existant ; conserver un `NavigationStack` et un path cohérents avec les autres places.
- **ST-027 :** trier `.added`, `.released`, `.rating` et `.runtime` sur leurs valeurs réelles ; conserver `.name` et la direction ascending/descending.
- **ST-028 :** distinguer initial/loading, empty, error et success ; ne pas transformer un pull échoué en liste vide.
- **ST-029 :** retirer `.focusable()` du texte vide Activity.
- Conserver les regroupements Activity par jour/série et les actions de lecture/detail existants.
- Ne pas créer de nouveau store ou de nouveau système d’historique si les données actuelles suffisent.

### Dépendances

- G2 avant tout changement de navigation.
- Lot 2G pour des reloads watched annulés.
- Lot 2C/G1 si les erreurs library doivent être distinguées correctement.
- Recette transverse si une entrée sidebar partagée est modifiée.

### Risque

**Élevé sur la navigation** car un nouveau Place affecte le Shell transverse ; **moyen sur Favoris/Activity** tant qu’ils restent dormants. Le tri et les états peuvent être corrigés isolément avant exposition pour réduire ce risque.

### Critères d’acceptation statiques futurs

- Le point d’entrée correspond exactement à la décision G2.
- Aucun second Continue watching et aucun nouvel accueil transversal n’ont été introduits.
- Chaque tri compare le champ annoncé et la direction est réversible.
- Loading, empty, error et success sont distincts ; Retry est actionnable.
- Aucun texte statique n’est focusable sans action.
- Back conserve le path et restaure une cible de focus existante.

### Recette manuelle ultérieure

1. Ouvrir Favoris/Activity par le point d’entrée validé, naviguer vers Detail/lecteur puis revenir.
2. Vérifier chaque tri dans les deux sens avec des dates, notes, noms et durées différents.
3. Couper le réseau au chargement et au refresh ; distinguer erreur et vrai état vide.
4. Parcourir Activity avec plusieurs épisodes d’une même série et plusieurs jours.
5. Vérifier sidebar, Back, Menu, focus initial et restauration après overlay.
6. Recetter les autres places si la sidebar ou le Shell a changé.

### Validation requise

**G2 obligatoire.** L’option B ne demande aucun changement de code et ne doit pas devenir une suppression déguisée.

## 5. Lot 4 — Focus et navigation Siri Remote

### Objectif utilisateur

Conserver une cible visible et actionnable après filtre, chargement asynchrone, fermeture d’overlay, épisode suivant ou erreur de lecture, sans ajouter de réassertion artificielle du focus.

### Écrans concernés

Discover, Versions, Detail/EpisodeRail, PlayFlow et Player.

### Work packages

| Volet | Constats | Approche proposée | Caractère |
|---|---|---|---|
| **4A — Filtres Discover** | ST-015 | Invalider `focusedFilter` si sa vue disparaît et choisir une cible encore présente après changement de type/addon/catalogue/extras. | Correctif local, recette requise |
| **4B — Rows Versions** | ST-016 | Calculer le default sur la première ligne playable et le réconcilier après rows/filtre ; ne pas focus une ligne disabled. | Correctif local, recette requise |
| **4C — Casting** | ST-020 | Retirer le focus et le style interactif des `PersonCard` sans action ; conserver leur contenu accessible. | Correctif local |
| **4D — Prochain épisode** | ST-017 | D’abord recetter le Bool global et le rail lazy. Si un défaut est reproduit, proposer une demande identifiée portée par `DetailArrival`, avec cible saison/épisode et annulation. | **Structurant — G3 séparé** |
| **4E — Erreur PlayFlow** | ST-022 | Définir focus initial, Retry, Menu/Back et restauration après auto-dismiss. Toute nouvelle sheet/cover ou nouveau gestionnaire global est soumise à G3. | **Structurant si présentation changée — G3** |
| **4F — Cycle de vie VOD** | ST-013 | Recetter d’abord les fermetures externes. Si un engine actif est reproduit, proposer un arrêt idempotent qui préserve flush, PiP/Music/live et finish explicite. | **Structurant — G3** |

### Fichiers proposés

- `TV/Sources/DiscoverView.swift`, `DiscoverView+Filters.swift`
- `TV/Sources/Versions.swift`, `VersionsView+UI.swift`, `VersionRowView.swift`
- `TV/Sources/PersonCard.swift`, `DetailView+Sections.swift`
- `TV/Sources/NavigationRoutes.swift`
- `TV/Sources/PlayerScreen+Skip.swift`, `PlayerScreen.swift`, `PlayerScreen+Lifecycle.swift`
- `TV/Sources/DetailView+Load.swift`, `EpisodeRail.swift`, `EpisodeCard.swift`
- `TV/Sources/PlayFlow.swift`
- `TV/Sources/PlayerView+Lifecycle.swift` seulement après G3 pour ST-013

### Dépendances

- Lot 2B pour les doubles ouvertures ST-009.
- G3 et proposition séparée pour 4D/4E si structurants et pour tout 4F.
- Aucune modification de `PlayerModel.stop()` sans analyse des appelants `finish`, PiP/Music et live.

### Risque

**Élevé** : le focus engine tvOS et le cycle de vie des covers ne sont pas déductibles entièrement du code. Les correctifs locaux peuvent déplacer le focus dans tout un rail ; les changements Player peuvent affecter la progression et les autres univers.

### Critères d’acceptation statiques futurs

- Toute valeur `@FocusState` faisait référence à une vue encore montée est invalidée ou réattribuée.
- Le default focus Versions est playable et existe dans les rows filtrées.
- Aucune carte sans action n’est focusable.
- Toute proposition 4D identifie la saison et l’épisode au lieu d’un Bool global ambigu.
- Toute erreur PlayFlow a une politique explicite de focus initial, sortie et restauration.
- Tout arrêt VOD proposé est idempotent et préserve le flush de progression ainsi que les exceptions validées.
- Aucun `asyncAfter` ajouté pour forcer le focus.

### Recette manuelle ultérieure

1. Discover : focus sur addon/extras puis changer type/catalogue jusqu’à faire disparaître le menu.
2. Versions : arrivée lente des rows, filtre torrent-only, lignes non playables, refresh et fermeture.
3. Casting : parcourir tout le rail ; aucun arrêt sans action.
4. Épisode suivant : arrival normal, interruption par sidebar/deep link, changement de saison pendant le retour.
5. Erreur PlayFlow : Retry, Menu/Back, auto-dismiss et ouverture concurrente.
6. Player : Back, fermeture externe, deep link concurrent, interruption système ; vérifier engine, progression, PiP/Music/live.
7. Répéter avec VoiceOver pour valider l’ordre et l’annonce du focus.

### Validation requise

**G3 pour 4D/4E structurants et 4F.** 4A à 4C peuvent être proposés comme correctifs locaux, mais leur rendu reste à recetter.

## 6. Lot 5 — Hiérarchie visuelle et composants communs

### Objectif utilisateur

Rendre les tailles d’affiches compréhensibles, réduire les annulations de prefetch sans dégrader les images, sortir les lectures persistées des bodies et clarifier les cartes casting sans refonte visuelle globale.

### Écrans concernés

Home, Search, Discover, CatalogBrowse, Detail casting et composants partagés.

### Constats et modifications proposées

- **ST-021 — G4 :** documenter les paliers Small/Medium/Large actuels et choisir soit de conserver le compact Home avec des libellés explicites, soit d’aligner les écrans sur les tokens communs. Ne pas modifier `HomeCompactLayout` avant ce choix.
- **ST-023 :** remplacer la tâche static globale de `PosterGrid` par un scope par rail/grille ou par requête, avec annulation à la disparition. Conserver `CachedImage`, les tailles cibles et `ImageFetchPolicy` ; ne pas changer de palier d’image sans mesure.
- **ST-024 :** injecter les valeurs `LastVersions`, `PlayFlow+Types` et `AddonLocalPrefs` depuis l’état observable/initialisation plutôt que les lire dans les getters de `body`. Ne pas réécrire `Preferences` globalement.
- **ST-030 :** soit utiliser une source de photo casting déjà disponible et validée, soit retirer la promesse visuelle non remplie. Ne pas ajouter un nouveau service TMDB dans un lot UI.

### Fichiers proposés

- `TV/Sources/HomeRow.swift`, `SearchView+Results.swift`, `PosterLink.swift`
- `TV/Sources/DesignSystem/Tokens/EnglobedDesign+Layout.swift` seulement après G4
- `TV/Sources/PosterGrid.swift`, `ItemRow.swift`, `Home+WideRow.swift`
- `TV/Sources/RemoteImage.swift`, `ImageCache.swift`, `ImageCache+Support.swift`, `ArtURL.swift` seulement si le scope l’exige
- `TV/Sources/ItemMenu.swift`, `PlayFlow.swift`, `PlayFlow+Types.swift`, `SettingsView+Addons.swift`
- `TV/Sources/Preferences.swift`, `PrefKey.swift`, `AddonLocalPrefs.swift` seulement pour injection nécessaire
- `TV/Sources/DetailView+Sections.swift`, `PersonCard.swift`

### Dépendances

- G4 pour ST-021.
- Lot 4C pour le focus casting ; ce lot ne doit pas le contredire.
- Mesures Instruments ultérieures pour ST-023 ; aucun gain affirmé avant.
- Recette des autres univers pour tout composant ou token partagé modifié.

### Risque

**Moyen à élevé** : les largeurs et le cache image sont transverses. Les changements de préférences peuvent affecter la réactivité de plusieurs écrans. Le compact Home étant intentionnel dans l’historique, une « correction » unilatérale créerait une régression produit.

### Critères d’acceptation statiques futurs

- Les paliers de taille sont définis une seule fois ou leur différence est explicitement justifiée et documentée.
- Small et Medium ne partagent pas une valeur si le réglage prétend les distinguer.
- Chaque prefetch est annulé par son propre cycle de vie, pas par une grille étrangère.
- Aucun accès UserDefaults direct ne reste dans les bodies ciblés.
- Les identifiers et largeurs d’image restent stables entre rechargements.
- Les cartes casting ne promettent ni focus ni image non fonctionnelle.

### Recette manuelle ultérieure

1. Comparer chaque palier de taille sur Home, Search, Discover et Catalog avec titres longs et metadata.
2. Faire défiler plusieurs rails puis quitter l’un d’eux ; vérifier visuellement les images et mesurer le prefetch avec Instruments.
3. Tester Mode Allégé, cache froid/chaud, offline et retour online.
4. Changer les préférences de lecture/addons et vérifier la mise à jour immédiate des vues.
5. Recetter IPTV/Twitch/YouTube/YouTube Music si `PosterGrid`, tokens ou préférences partagées changent.
6. Vérifier le casting avec Reduce Motion, VoiceOver et images absentes.

### Validation requise

**G4 pour ST-021.** Les autres volets peuvent être proposés séparément ; toute optimisation chiffrée exige une mesure ultérieure.

## 7. Lot 6 — Liquid Glass, accessibilité et finitions

### Objectif utilisateur

Clarifier la hiérarchie des surfaces Versions, respecter Reduce Motion pour les trailers et le lift des sous-titres, et vérifier que les cues comme les fondations sombres restent lisibles et accessibles avec les réglages tvOS.

### Écrans concernés

Versions en priorité ; cartes/Detail pour les trailers ; contrôle transverse des états, badges, panneaux et player.

### Modifications proposées

**6A — ST-018, après G5**

- Problème : `OptionsPanel`, `CircleGlassButton` et `SectionPills` appliquent chacun un matériau dans le même panneau.
- Bénéfice attendu : contenu plus lisible, focus blanc plus net, moins de glass-on-glass.
- Approche : conserver le verre du panneau et utiliser les apparences plain/opaques déjà prévues pour les enfants ; préférer un paramètre local aux composants plutôt que modifier leur défaut global.
- Composants : `OptionsPanel`, `CircleGlassButton`, `SectionPills`, `RefonteCommandButtonBody` et `Color.clear.englobedGlass` existant.
- Risque : changement transverse si les défauts partagés sont modifiés ; rendu à recetter.
- **Ne pas :** créer un nouveau glass modifier, ajouter un container verre global, verre sur les posters/rails/sidebar.

**6B — ST-019**

- Dans `CardPreview.startTrailer()`, ne pas démarrer la lecture automatique lorsque `accessibilityReduceMotion` est actif.
- Conserver le réglage de son et la possibilité d’une action explicite si le produit la valide.
- Réutiliser `Motion` et l’environnement existant ; ne pas supprimer le trailer pour tous les utilisateurs.

**6C — Accessibilité et finitions, sans correctif spéculatif**

- Recetter VoiceOver, Dynamic Type, Reduce Motion, Reduce Transparency, Increase Contrast et contrastes sur artwork.
- Réutiliser les fallback déjà présents dans `RefonteGlassModifier`, `MediaCard`, `ListRow`, `SourceBadge` et `RefonteCommandButtonBody`.
- Ne corriger une taille, un contraste ou un ordre VoiceOver qu’après constats reproductibles ; les transformer alors en constats datés avec référence.
- Reporter toute mesure de performance à une session Instruments séparée.

**6D — ST-032**

- Transmettre le choix Reduce Motion des `PlayerChrome` à `liftSubtitles` ou appliquer directement `applyLift(target)` dans ce mode.
- Conserver la position fonctionnelle des sous-titres au-dessus du chrome ; seule l’animation de 300 ms est supprimée sous Reduce Motion.

**6E — ST-033/ST-034, recette avant correctif**

- VoiceOver : vérifier si les cues dessinés par `SubtitleOverlayView` sont déjà exposés par une autre couche AetherEngine/native. Ne pas conclure de la seule absence de label dans ce fichier.
- Si le défaut est reproduit, exposer les cues texte courants via une représentation accessible mise à jour au changement de cue, pas à chaque tick horloge ; prévoir le cas des cues image sans inventer de texte.
- Dynamic Type : mesurer le rendu avec Larger Text. Si un facteur est nécessaire, le borner et le composer avec `look.scale`, puis revérifier les placements et le lift.

### Fichiers proposés

- `TV/Sources/Versions.swift`, `VersionsView+UI.swift`
- `TV/Sources/DesignSystem/OptionsPanel.swift`
- `TV/Sources/DesignSystem/CircleGlassButton.swift`
- `TV/Sources/DesignSystem/SectionPills.swift`
- `TV/Sources/DesignSystem/RefonteCommandButtonBody.swift` seulement si une apparence existante ne suffit pas
- `TV/Sources/DesignSystem/RefonteGlassModifier.swift` **à éviter sauf défaut démontré dans l’abstraction actuelle**
- `TV/Sources/CardPreview.swift`, `Motion.swift`
- `TV/Sources/PlayerView+Scrub.swift`, `PlayerScreen+Chrome.swift`, `PlayerScreen+Controls.swift` pour ST-032
- `TV/Sources/Shared/SubtitleOverlayView.swift`, `PlayerView+Lifecycle.swift` pour recette ST-033/ST-034 et correctif seulement si confirmé
- `TV/Sources/DesignSystem/MediaCard.swift`, `ListRow.swift`, `SourceBadge.swift` pour recette, pas modification automatique

### Dépendances

- G5 pour 6A.
- Lot 4 pour le focus Versions afin de ne pas masquer un problème de cible par un changement de matériau.
- Recette transverse pour tout style partagé.
- Pour 6E, vérifier d’abord une éventuelle exposition native/AetherEngine et le comportement VoiceOver/Dynamic Type réel.

### Risque

**Moyen pour 6B/6D, élevé pour 6A si les composants globaux changent, et conditionné à la recette pour 6E.** Le rendu Liquid Glass, VoiceOver, Dynamic Type et les contrastes ne peuvent pas être validés statiquement.

### Critères d’acceptation statiques futurs

- Une seule surface verre porte le panneau Versions ; les enfants n’empilent pas un second matériau.
- Aucune nouvelle abstraction de verre n’a été introduite.
- Les affiches et cartes média ne sont pas glassées.
- Reduce Transparency conserve une surface opaque et Increase Contrast conserve une bordure lisible.
- Aucun trailer automatique ne démarre sous Reduce Motion.
- Les labels, traits, valeurs de progression et actions Retry existantes sont préservés.
- Sous Reduce Motion, le lift des sous-titres applique sa position finale sans boucle d’animation de 300 ms.
- Toute exposition VoiceOver des cues est limitée aux changements de cue et ne spamme pas les ticks horloge.
- Toute prise en compte de Dynamic Type est bornée et validée avec le placement des cues et l’échelle manuelle existante.

### Recette manuelle ultérieure

1. Versions avec filtre addon/resume, refresh, lignes disabled et focus blanc.
2. Répéter avec Reduce Transparency et Increase Contrast, sur fond clair et sombre.
3. Parcourir les trailers avec Reduce Motion actif/inactif et son activé/désactivé.
4. VoiceOver sur Home, Search, Detail, Versions et Player ; vérifier labels, ordre, Retry et fermeture.
5. Dynamic Type avec titres/metadata longs et cartes à largeur fixe.
6. Contrastes des badges et textes tertiaires sur affiches claires/sombres ; consigner tout défaut reproductible.
7. Afficher/masquer le chrome avec Reduce Motion et vérifier que les sous-titres sautent directement à leur position finale.
8. Avec VoiceOver, lire des cues texte/rich text/image et vérifier qu’aucune annonce n’est émise à chaque tick ; avec Larger Text/Dynamic Type, vérifier taille, wrapping et position.

### Validation requise

**G5 pour 6A.** 6B et 6D peuvent être proposés isolément. 6C/6E commencent par une recette ; ST-033/ST-034 ne deviennent des correctifs qu’après reproduction. Aucune recette ne vaut autorisation de restyler globalement.

## 8. Séquencement de livraison recommandé

1. **Décision G0** et recette de référence de la bibliothèque Stremio.
2. **Lot 1B à 1E**, en correctifs indépendants ; puis **Lot 1A** après G0.
3. **Lot 2A/2B/2G/2H**, puis 2D après validation des IDs ; 2C et 2E seulement après G1/G0 ; arbitrage 2F ; 2I après validation technique EnglobeDCore.
4. **Décision G2** ; si exposition, corriger d’abord les états/tris du Lot 3 avant de raccorder la navigation.
5. **Lot 4A à 4C** ; recettes ciblées puis propositions G3 séparées pour 4D à 4F.
6. **Décision G4**, puis Lot 5 par petits changements réversibles.
7. **Décision G5**, Lot 6A, puis 6B/6D et recette 6C/6E d’accessibilité.

Cet ordre n’autorise pas à sauter les gates. Un lot visuel ne doit pas être utilisé pour contourner un problème fonctionnel encore ouvert.

## 9. Périmètre à ne pas modifier

- Pas de Hero principal sur Home et pas de duplication de Continue watching.
- Pas de nouvel accueil transversal consolidé ni de sélecteur de profil local.
- Pas de fusion des univers Stremio/IPTV/Twitch/YouTube/YouTube Music.
- Pas de suppression de Favoris, Activity, addons, sous-titres, historique, Top Shelf ou fonctions de lecture pour simplifier l’UI.
- Pas de suppression des fichiers dormants sans décision produit.
- Pas de refactor de stores, modèles, services, snapshots, règles métier ou appels réseau dans les lots UI locaux.
- Pas de modification d’AetherEngine, de son package `exact: 7.85.0`, du partage engine ou des règles de skip/reprise sans proposition spécifique validée.
- Pas de nouvelle abstraction Liquid Glass et pas de verre sur les affiches, toute la sidebar ou tous les rails.
- Pas de remplacement de la sidebar native, de `MediaCard`, de `CachedImage` ou des gates existants sans preuve de nécessité.
- Aucun commit, push, build ou test n’est inclus dans cette mission documentaire.

## 10. Définition de « terminé » pour les lots futurs

Un lot futur ne sera terminé que lorsque :

1. son gate produit éventuel est documenté ;
2. le diff est limité aux fichiers du volet validé ;
3. la revue statique des appelants, identités, tâches et focus est consignée ;
4. l’utilisateur a compilé toutes les cibles concernées et exécuté les tests qu’il choisit ;
5. les scénarios Apple TV du lot sont recettés avec résultats datés ;
6. les régressions transverses sur les autres univers ont été vérifiées lorsque des composants partagés changent ;
7. `docs/validation.md` est mis à jour sans effacer son historique.

Tant que ces conditions ne sont pas remplies, le statut reste **proposé**, **implémenté statiquement** ou **bloqué**, jamais **validé sur Apple TV**.
