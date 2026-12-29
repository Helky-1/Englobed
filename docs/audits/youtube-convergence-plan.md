# YouTube — Plan de convergence Legacy vers Roadmap et résultat statique

- **Date** : 29 décembre 2026
- **HEAD de référence** : `7eca4f47477fd511936c1fd3f9d961812e5413b2`
- **Méthode** : analyse et implémentation statiques uniquement. Aucun build, aucune compilation, aucun test automatisé, aucune CI et aucune recette Apple TV.
- **Statut courant** : « GO » interprété comme approbation de D1–D6 et du plan. Lots 1 à 5 **implémentés statiquement** : 34 fichiers Swift modifiés, deux supprimés. Les gates de compilation et de recette ne sont pas levées.
- **Analyse détaillée et état courant** : [YouTube Dual-Path Analysis](../youtube-dual-path-analysis.md), surtout sa section 9.
- **Journal de validation** : [Validation et critères de livraison](../validation.md).

> **Lecture du document** : les sections 1 à 8 conservent le plan initial et ses critères. La section 9 indique ce qui a réellement été modifié et les écarts de validation restants.

---

## 1. État initial sur `7eca4f4` et décision d’architecture

### 1.1 Constats bloquants pour une suppression immédiate

- Le navigateur principal est Roadmap, y compris Accueil, Abonnements, Explorer, Bibliothèque, Recherche, Detail, Collection et menus.
- Le défaut d’environnement reste `.legacy` (`YouTubeItemMenuModifier.swift:10`). Une collection ouverte après lecture depuis une racine `PlayFlow` sans surcharge utilise donc Legacy (`PlayFlow.swift:213-217`).
- Les paramètres `presentation:` et l’environnement sont deux canaux indépendants. Changer les 21 défauts typés `.legacy` ne migrerait pas cette collection.
- `YouTubeLocalHomeView` et `YouTubeRoadmapHomeView` ont des responsabilités différentes. Leur fusion supprimerait des rails, des états ou des actions.
- Le badge Card `kindLabel` et le bouton Card `onRemove` n’ont aucun chemin actif trouvé, mais le type de contenu et le retrait Watch Later restent des fonctions utilisateur ailleurs.
- Le réglage Legacy documenté dans le README n’existe plus. Il ne faut donc pas conserver une fausse branche de réglage pour satisfaire une documentation obsolète.

### 1.2 Évaluation de la cible `.roadmap` unique

**La cible est techniquement envisageable pour toute la présentation YouTube**, à condition de la limiter à l’UI. Elle ne doit pas modifier :

- les services InnerTube et les modèles réseau ;
- `StremioStream`, `StremioStreamBridge`, `YouTubeItemBridge` ou la résolution des URLs ;
- les règles de recherche, de lecture, d’autoplay et d’Up next ;
- `YouTubePlaybackPolicy` et son paramètre `legacyPlayer` ;
- les snapshots, migrations et `YouTubeLegacySettingsReader` ;
- les deep links fonctionnels et les callbacks de lecture.

**Décision immédiate recommandée** : ne pas supprimer `YouTubePresentationMode` et ne pas inverser les défauts dans un lot isolé. Commencer par les racines réellement Legacy, puis retirer les branches après preuve d’absence d’usage et recette.

---

## 2. Analyse fonctionnelle à préserver

### 2.1 Comparaison par parcours

| Parcours / composant | Données et actions Roadmap | Différences Legacy | Exigence de convergence |
| --- | --- | --- | --- |
| **Accueil** | ResumeHero avec Play, Watch Later et Info ; View history ; abonnements sans cartes chaîne ; Related to your history ; For You distant ; Watch Later ; actions Explorer/Search si vide | LocalHome fournit Resume en rail, abonnements avec cartes chaîne, Watch Later et `additionalContent` ; BrowserContent peut ajouter un hero distant séparé | Conserver l’ordre Roadmap, Related, les actions vides et l’absence de double hero. Arbitrer l’accès History lorsque l’historique existe sans entrée resumable. |
| **Bibliothèque** | LocalHome reçoit déjà Roadmap ; `hidesEmptySections == false` expose les sections vides | Mêmes responsabilités avec anciens skeletons/rails/boutons | Conserver les états vides, cartes chaîne, Resume, History et Watch Later. Ne pas installer RoadmapHome à la place. |
| **Cartes Discovery** | `MediaCard` 410 × 230,625 ; durée/Live/Short ; chaîne + vues + date ; progression locale dérivée ; focus et menu | Carte custom avec référence `size` 384 × 216 et `containerRelativeFrame` ; badge Video/Channel/Playlist ; subtitle Discovery ; progression seulement explicite | Conserver métadonnées, progression, labels VoiceOver, clic direct, appui long sans lecture et pagination. Arbitrer tout badge de type attendu. |
| **Cartes locales** | Durée en badge ; progression fournie ou dérivée ; channel name | Badge YouTube/YouTube Music selon `metadata.origin` ; bouton Remove direct | Ne pas perdre l’origine si elle est jugée utile ; choisir un flux de retrait équivalent avant suppression. |
| **Rows / Up next** | `ListRow` avec eyebrow de type, artwork, subtitle, durée, progression, chevron | Row custom avec les mêmes données et `MediaRowStyle` | Conserver le type, les métadonnées, la progression et l’action. Le `kindLabel` de Row n’est pas le badge Card à supprimer. |
| **Hero Discovery** | `HeroHeader`, PrimaryPlayButton ou CircleGlassButton, durée/vues/date | Hero custom avec dégradé et libellé d’action | Conserver Play/Open, métadonnées, focus initial et `focusedValue` pour le menu. |
| **Detail vidéo** | HeroHeader ; Play/Resume avec progression et temps restant ; Restart, Channel, Watch Later ; description ; recommendations en ListRow | Backdrop washé ; boutons Media ; bouton Back ; Up next custom ; métadonnées dans un ordre différent | Conserver toutes les actions, le rechargement des details, les filtres Up next, la reprise et le focus. Arbitrer Back explicite vs Menu. |
| **Description** | Texte entièrement masqué quand replié ; Show more/less en SectionPills | Quatre lignes visibles quand replié ; bouton Media | Le comportement replié est visiblement différent : arbitrage et recette requis, pas une simplification silencieuse. |
| **Collection** | HeroHeader avec Play all et Follow ; offline banner ; états Design System ; rows et pagination | Header custom ; Back et Play all séparés ; Follow ; états Media | Conserver Play all avec file, Follow, pagination, filtrage, offline, menus, Detail et collections récursives. |
| **History** | Titre, rows Roadmap, empty state Design System, focus cache | Bouton Back, empty state et padding Legacy | Conserver les entrées YouTube + Music, la lecture, les menus et la restauration du focus. |
| **Abonnements** | SectionHeader, cartes chaîne circulaires optionnelles, feed en Shelf, états Roadmap | Titres/boutons/cartes Media | Conserver `showsChannelCards` distinct entre Home et Library, les filtres, les états vide/erreur et le retry. |
| **Watch Later** | Shelf ; retrait par menu, Detail ou ResumeHero ; focus cache + notification | Bouton Remove direct sur Card ; alerte et reset de la section | Conserver ajout/retrait, confirmation Cancel-first, erreur d’écriture, focus voisin/racine et persistance. Arbitrer si un bouton direct doit exister en Roadmap. |
| **Menus** | OptionsPanel/ListRow ; Watch Later, Not interested, Hide channel, Hide/Show Shorts, Open channel, From start, View information, Cancel | Mêmes actions avec boutons Media ; pas de callback externe de removal | Conserver toutes les actions, le `fullScreenCover`, l’exécution différée à la fermeture et le focus. |
| **Recherche / Explorer** | SectionPills, suggestions/historique en ListRow, Clear history en pilule, grille 4 colonnes, Load more en pilule | Boutons Media, grille dynamique, Load more Media | Ne changer ni store, ni requêtes, ni filtres, ni suggestions, ni historique, ni pagination. |
| **États / offline** | Banner offline avec contenu cache, Englobed states/skeletons, erreurs en ListRow | Media states/skeletons ; pas de banner offline équivalent dans PageContent | Conserver contenu cache, retry, pagination partielle et messages. Recetter les transitions de phase. |
| **Layout / accessibilité** | Espacements 40/40/40/64, bottom 24, composants Design System | 48/32/24/24, bottom 96, anciens styles de focus | Recette Siri Remote, VoiceOver, Dynamic Type, Reduce Transparency/Contrast/Motion et Mode Allégé. |

### 2.2 Fonctions uniques ou fragiles à ne pas perdre

1. **Related to your history** n’existe que dans RoadmapHome.
2. **ResumeHero** expose Info et Watch Later, ainsi que progression et temps restant ; ResumeSection Legacy est un simple rail de lecture.
3. **Les actions Explorer/Search de l’accueil vide** n’existent que dans RoadmapHome.
4. **LocalHome `additionalContent` et `hidesEmptySections`** portent des comportements de bibliothèque absents de RoadmapHome.
5. **L’accès History sans entrée resumable** diffère entre les deux vues et doit faire l’objet d’un cas de recette explicite.
6. **La progression automatique des Discovery cards** est calculée dans Roadmap à partir des données locales lorsque `progress` est nil (`YouTubeCard.swift:120-143`).
7. **Le retrait Watch Later Roadmap** porte une logique de focus dans BrowserView et une notification vers la section ; le supprimer avec l’ancien bouton casserait la restauration du focus.
8. **Les badges d’origine YouTube/YouTube Music et de type** sont propres aux anciennes cartes. Leur équivalence ou leur abandon visuel doit être arbitré, sans supprimer les autres `kindLabel`.
9. **Les boutons Back Legacy** de Collection/Detail/History ne doivent pas disparaître sans valider le comportement Menu et la contenance du focus Roadmap.

---

## 3. Décisions initiales et arbitrage « GO »

Ces arbitrages conditionnaient les lots indiqués. « GO » a été interprété comme l’approbation des recommandations D1–D6 pour l’implémentation statique. Cela ne transforme pas les recettes device D2/D3/D5 en preuves acquises.

| ID | Décision à prendre | Recommandation | Bloque |
| --- | --- | --- | --- |
| **D1** | Les collections/détails ouverts depuis Stremio, un deep link ou le lecteur doivent-ils adopter le rendu Roadmap ? | **Oui**, avec les mêmes actions et une recette des routes externes. | Lot 1 |
| **D2** | Faut-il conserver sur les cartes un badge de type Video/Channel/Playlist et/ou d’origine YouTube/YouTube Music ? | Conserver le rendu Roadmap actif actuel, sans réintroduire de badge, **si** la recette ne révèle aucun parcours Legacy Card attendu. Sinon, porter le badge dans `MediaCard` avant retrait. | Lots 3A et 5 |
| **D3** | Watch Later doit-il garder un bouton Remove direct sur chaque carte, ou le menu long + Detail + ResumeHero suffisent-ils ? Quel propriétaire gère le focus ? | Un flux Roadmap unique avec confirmation et focus équivalent ; ajouter le bouton direct Roadmap si le produit l’exige. | Lots 2, 3A, 4 et 5 |
| **D4** | Faut-il fusionner les deux accueils ou conserver leurs responsabilités ? Que faire de History sans reprise et des cartes chaîne ? | **Conserver deux responsabilités** : RoadmapHome pour Home, une vue locale Roadmap-only pour Library. Ne pas fusionner. Trancher explicitement le cas History sans reprise. | Lot 2 |
| **D5** | Les boutons Back explicites Legacy sont-ils requis, ou Menu/onExitCommand suffit-il sur Collection, Detail et History ? | Conserver une sortie Menu fiable et le focus ; n’ajouter un bouton que si la recette produit l’exige. | Lots 4 et 5 |
| **D6** | Quelle correction documentaire accompagne la convergence ? | Corriger README, guide YouTube, inventaire Y3/Y7/Y10/Y15/R8 et backlog UX-01/TVOS-01 ; consigner les preuves réelles dans validation.md. | Lot 0 et lot final |

**Règle d’arrêt** : si les arbitrages associés à un lot ne sont pas tranchés, ce lot reste bloqué. Aucune suppression ne doit être justifiée uniquement par une simplification de l’architecture.

---

## 4. Plan de migration par lots

### Lot 0 — Référence produit, recette initiale et correction documentaire

**Fichiers concernés**

- `README.md`, `docs/youtube-link-player.md`
- `docs/audits/englobed-screen-inventory.md`, `docs/audits/englobed-issue-backlog.md`
- `docs/validation.md`, présents documents de convergence
- Aucun fichier Swift.

**Modifications**

- Résoudre D1–D6 et capturer les parcours Roadmap actuels ainsi que la collection Legacy externe comme référence « avant ».
- Supprimer les affirmations obsolètes sur le réglage Legacy, l’ancien navigateur et le `.sheet`.
- Consigner séparément constat statique, décision produit et preuve device. Ne pas marquer « recetté » sans résultats datés sur le SHA exact.

**Fonctionnalités à préserver** : toutes ; ce lot ne change pas le produit.

**Risques** : prendre une ancienne archive pour l’état courant ; valider un rendu qui n’est pas celui du SHA livré.

**Recette nécessaire** : établir la matrice de la section 6 sur Apple TV et faire valider D1–D5 par le décideur produit.

---

### Lot 1 — Migrer les racines `PlayFlow` réellement Legacy

**Fichiers concernés**

- Principal : `TV/Sources/PlayFlow.swift`, cover `youtubeCollection` `:213-217`.
- Consommateurs à inspecter sans modification systématique : `MainViewContent.swift:142`, `GuestMainView.swift:34`, `Home.swift:151`, `SearchView.swift:38`, `DetailView.swift:171`, `Places.swift:161`, `LiveTV.swift:124` et les flux YouTube locaux.

**Modifications proposées**

- Appliquer Roadmap à la **collection YouTube du PlayFlow**, ou à sa racine de présentation si la revue montre que tous ses descendants doivent partager ce mode.
- Ne pas appliquer aveuglément l’environnement à tout le player : la présentation du lecteur et ses règles de lecture sont hors scope.
- Conserver `.environment(musicPlayback)`, `musicMiniPlayerOverlay`, les callbacks `openYouTubeChannel`, la fermeture du player et l’ordre des covers.
- Vérifier chaque racine listée ; ne modifier MainViewContent/GuestMainView/etc. que si une route réelle échappe encore à la correction centrale.

**Fonctionnalités à préserver** : lecture directe, retour après player, ouverture de chaîne, mini-lecteur Music, navigation récursive et environnement des covers.

**Risques** : héritage d’environnement à travers `fullScreenCover`, double présentation, focus rendu au mauvais écran, modification involontaire du player partagé.

**Recette nécessaire** : deep link froid/chaud dans Main et Guest ; stream Stremio `ytId` et `externalUrl` ; Open channel après fermeture du player ; collection → Detail → autre collection ; Menu/Back ; mini-lecteur et focus.

**Critère de sortie** : aucun chemin externe inventorié n’aboutit plus à la collection avec le défaut Legacy, sans changement des requêtes ou de la lecture.

---

### Lot 2 — Converger Home et Library sans fusion fonctionnelle

**Fichiers concernés**

- `YouTubeBrowserView.swift`, `YouTubeBrowserContentView.swift`
- `YouTubeRoadmapHomeView.swift`, `YouTubeLocalHomeView.swift`
- `YouTubeResumeSectionView.swift`, `YouTubeResumeHeroView.swift`, `YouTubeRelatedHistorySectionView.swift`
- `YouTubeHistoryView.swift`, `YouTubeWatchLaterSectionView.swift`
- `YouTubeSubscriptionsSectionView.swift` pour `showsChannelCards`

**Modifications proposées**

- Conserver RoadmapHome pour `.home` et une composition locale Roadmap-only pour `.library` ; renommer LocalHome seulement si cela clarifie son rôle sans changer les appels métier.
- Retirer la branche `.home` de BrowserContent uniquement après confirmation qu’aucun autre appelant/cible ne l’utilise.
- Déplacer dans les composants cibles toute fonction Legacy utile validée par D3/D4, notamment le retrait direct si requis.
- Conserver `additionalContent` ou son équivalent tant qu’un appelant en a besoin ; ne pas le supprimer avec la branche morte apparente.
- Trancher et tester History sans reprise, les sections vides de Library, les cartes chaîne et l’ordre des rails.

**Fonctionnalités à préserver** : Resume/ResumeHero, History, Related, abonnements, Watch Later, For You, actions vides, chargements locaux/distants, prefetch et focus.

**Risques** : double hero, rail dupliqué ou disparu, perte de History, changement d’ordre, tâches `.task(id:)` montées deux fois, focus initial incorrect.

**Recette nécessaire** : matrice Home/Library avec historique vide, historique sans reprise, reprise, abonnements vides/remplis/en erreur, Related vide/chargé/en erreur, Watch Later vide/rempli et remote vide/erreur/offline.

---

### Lot 3A — Cartes, pages, grilles et rails partagés

**Fichiers concernés**

- `YouTubeCard.swift`, `YouTubeHeroView.swift`, `YouTubePageContentView.swift`
- `YouTubeDiscoveryGrid.swift`, `YouTubeShelfRow.swift`, `YouTubeResumeSectionView.swift`
- `YouTubeLocalSubscriptionCardView.swift`, `YouTubeBrowserContentView.swift`
- `YouTubeWatchLaterSectionView.swift` pour D3

**Modifications proposées**

- Migrer d’abord tout appelant restant vers le composant Roadmap cible ; ne pas se contenter de changer les défauts.
- Porter dans `MediaCard`/les composants cibles les badges ou actions validés par D2/D3.
- Conserver progression explicite et dérivée, métadonnées, labels, `focusedValue`, `YouTubeCardFocus`, prefetch et pagination.
- Ce n’est qu’ensuite que les `legacyContent` devenus sans appelant peuvent être retirés.
- Retirer `kindLabel`/`onRemove` **uniquement de YouTubeCard** si D2/D3 et les recherches statiques le permettent. Ne pas toucher aux symboles homonymes de Row, Collection, Music ou Settings.

**Fonctionnalités à préserver** : clic direct, appui long, progression, badges validés, sous-titres, accessibilité, focus et chargement incrémental.

**Risques** : perte silencieuse d’une action ou d’une donnée ; changement de taille d’image et de prefetch ; focus perdu après suppression ; suppression d’un homonyme encore utilisé.

**Recette nécessaire** : tous les types de cartes, titres longs, images absentes, Live/Short/durée, progression, Dynamic Type, VoiceOver, appui long, suppression Watch Later et focus voisin.

---

### Lot 3B — Abonnements, Explorer, Recherche et états partagés

**Fichiers concernés**

- `YouTubeSubscriptionsPageView.swift`, `YouTubeSubscriptionsSectionView.swift`, `YouTubeSubscriptionsRemoteView.swift`
- `YouTubeExplorePicker.swift`, `YouTubeSearchFiltersView.swift`, `YouTubeSearchAuxiliaryView.swift`
- `YouTubeEmptyState.swift`, `YouTubeInlineErrorView.swift`
- `MusicLibraryView.swift` comme consommateur Roadmap à ne pas régresser

**Modifications proposées**

- Conserver les paramètres fonctionnels `showsChannelCards` et `hasHiddenSubscriptions` même après disparition du mode.
- Migrer les états vers les composants cibles sans changer les messages, retry ou actions Clear history.
- Supprimer les branches Legacy seulement après revue de tous les appels, y compris ceux qui omettaient `presentation:`.
- Retirer les conditionnels structurellement morts comme le test Roadmap dans `legacyContent` des abonnements.
- Ne pas migrer `YouTubeSearchBar`, `YouTubeSectionPicker` ou `YouTubeTab` dans ce lot : aucun chemin actif n’a été trouvé ; `YouTubeTab` n’est consommé que par `YouTubeSectionPicker`, lui-même sans instanciation trouvée. Leur suppression éventuelle relève d’un audit de code mort séparé, avec arbitrage produit notamment pour l’aide Dictation et le bouton Clear de SearchBar.

**Fonctionnalités à préserver** : filtres de contenu, abonnements locaux, feed distant, suggestions, historique de recherche, filtres de recherche, états offline/erreur et retry.

**Risques** : changement du fonctionnement de la recherche, disparition d’un état vide utile, régression Music partageant InlineError.

**Recette nécessaire** : recherche vide/avec suggestions/sans suggestions, historique et Clear, chaque filtre, Explorer chaque catégorie, pagination, abonnements masqués, erreurs partielles et bibliothèque Music hors ligne.

---

### Lot 4 — Collection, Detail, History et menus

**Fichiers concernés**

- `YouTubeCollectionView.swift`, `YouTubeDetailView.swift`, `YouTubeRoadmapDetailContent.swift`
- `YouTubeRow.swift`, `YouTubeDescriptionView.swift`, `YouTubeFollowButtonView.swift`, `YouTubeHistoryView.swift`
- `YouTubeItemMenuModifier.swift`, `YouTubeRoadmapItemMenuModifier.swift`, `YouTubeItemMenuView.swift`

**Modifications proposées**

- Après le lot 1 et D5, migrer les derniers lecteurs d’environnement vers le contenu Roadmap cible.
- Conserver Play all, Follow, pagination, offline, Up next, description, Watch Later, filtres, Restart, Info, Open channel et navigation récursive.
- Unifier les modifiers de menu sur le parcours Roadmap tout en conservant `fullScreenCover`, `pendingAction` et `onDismiss`.
- Conserver le callback externe de removal nécessaire au focus ; ne pas le remplacer par une écriture locale qui contournerait BrowserView.
- Supprimer les anciens headers/rows/panneaux seulement après équivalence validée, y compris pour Back/Menu et description repliée.

**Fonctionnalités à préserver** : toutes les actions des menus et détails, la file Play all, le focus cache et les actions différées.

**Risques** : perte d’une action de menu, double fermeture, action exécutée avant-dismiss, focus piégé, régression des collections ouvertes depuis Stremio.

**Recette nécessaire** : chaque action du menu, Cancel, appui long sans lecture, Play all, Follow/Unfollow, description Show more/less, Up next, pagination, collections récursives, Menu/Back et restauration du focus.

---

### Lot 5 — Retirer le mode et les branches mortes

**Conditions préalables cumulatives**

- D1–D5 résolus et lots 1–4 recettés sur le SHA concerné.
- Aucun appelant Legacy trouvé dans toutes les cibles, y compris previews/DEBUG.
- Compilation et CI future sur le SHA exact ; les recherches lexicales seules ne suffisent pas.

**Fichiers concernés**

- `YouTubePresentationMode.swift` ;
- `YouTubeLayout.swift` ;
- `YouTubeItemMenuModifier.swift` pour l’entrée d’environnement ;
- tous les fichiers des lots 1–4 pour retirer `presentation:`, les lecteurs `@Environment`, les surcharges `.roadmap` devenues inutiles et les adaptateurs ;
- `PlayerScreen+YouTubeInfo.swift`, `YouTubeBrowserView.swift`, `YouTubeRoadmapHomeView.swift`, `YouTubeRoadmapDetailContent.swift`, `YouTubeRelatedHistorySectionView.swift`, `MusicLibraryView.swift` pour nettoyer les arguments devenus sans objet.

**Modifications proposées**

- Simplifier `YouTubeLayout` sur les métriques Roadmap validées et supprimer le helper Legacy de padding.
- Supprimer l’enum seulement lorsque son nom et ses deux valeurs ne sont plus nécessaires.
- Supprimer les vues réellement mortes après nouvelle recherche de références ; conserver les responsabilités Home/Library validées.
- Mettre à jour la documentation et les critères de recette avec les résultats réels.

**À ne pas supprimer dans ce lot**

- `YouTubeLegacySettingsReader.swift` et les lectures `legacy` de `YouTubeLocalDataLiveStorage.swift` : migration de données, pas présentation.
- `YouTubePlaybackPolicy.legacyPlayer` : règle de lecture hors scope.
- Les fichiers `legacy` IPTV, SponsorBlock ou stockage sans rapport.
- `YouTubeSearchBar.swift`, `YouTubeSectionPicker.swift` et `YouTubeTab.swift` : malgré l’absence de chemin actif trouvé, ils ne sont pas inclus dans les suppressions autorisées par ce plan et exigent un audit produit/compilateur séparé.

**Risques** : défaut silencieux dans une cible non analysée, inclusion Xcode différente, suppression d’un homonyme, fausse détection de code mort.

**Recette nécessaire** : recette complète de non-régression de la section 6 après compilation de toutes les cibles.

---

### Lot final — Documentation et preuves

**Fichiers concernés** : README, guides YouTube, inventaire, backlog, roadmap si nécessaire, `docs/validation.md`, index documentation et présents documents.

- Décrire l’architecture réellement livrée, pas la cible souhaitée.
- Consigner SHA, compilation, CI et recette séparément.
- Marquer les arbitrages D1–D6 et leurs résultats.
- Conserver les archives historiques datées sans les présenter comme l’état courant.

---

## 5. Matrice des fichiers et du sort proposé

| Fichier | Lot principal | Sort proposé |
| --- | --- | --- |
| `PlayFlow.swift` | 1 | Migrer la présentation de collection ; préserver player et mini-player |
| `MainViewContent.swift`, `GuestMainView.swift`, `Home.swift`, `SearchView.swift`, `DetailView.swift`, `Places.swift`, `LiveTV.swift` | 1 | Consommateurs à recetter ; modifier seulement si une route échappe au correctif central |
| `TVApp.swift`, `DeepLinkParse.swift`, `MainViewContent+Navigation.swift` | 1 | Routes de deep link à recetter ; aucun changement de parsing ou de lecture proposé |
| `YouTubeBrowserView.swift` | 2 puis 5 | Conserver composition Roadmap ; nettoyer les paramètres à la fin |
| `YouTubeBrowserContentView.swift` | 2 / 3A | Retirer la branche Home morte après preuve ; converger les autres sections |
| `YouTubeRoadmapHomeView.swift` | 2 / 5 | Conserver comme responsable Home ; préserver Related, ResumeHero et actions vides |
| `YouTubeLocalHomeView.swift` | 2 / 3A | Conserver les fonctions Library sous une forme Roadmap-only ; ne pas supprimer sans équivalent |
| `YouTubeResumeHeroView.swift` | 2 | Conserver Info, Watch Later, progression et focus |
| `YouTubeResumeSectionView.swift` | 2 / 3A | Conserver le rail Library et History ; retirer seulement la variante inutilisée |
| `YouTubeRelatedHistorySectionView.swift` | 2 / 5 | Conserver le rail ; nettoyer les arguments à la fin |
| `YouTubeHistoryView.swift` | 2 / 4 | Conserver History et focus ; arbitrer Back |
| `YouTubeWatchLaterSectionView.swift` | 2 / 3A | Conserver retrait, alerte et focus selon D3 |
| `YouTubeCard.swift` | 3A | Porter les fonctions validées puis retirer les branches Legacy ; arbitrage badges/removal |
| `YouTubeHeroView.swift` | 3A | Conserver action/métadonnées/focus dans la cible |
| `YouTubePageContentView.swift` | 3A | Conserver états, offline, hero, grid/shelves et pagination |
| `YouTubeDiscoveryGrid.swift` | 3A | Conserver grille, focus et load-more |
| `YouTubeShelfRow.swift` | 3A | Conserver rail, focus et load-more |
| `YouTubeLocalSubscriptionCardView.swift` | 3A / 3B | Conserver ouverture de chaîne et carte circulaire cible |
| `YouTubeSubscriptionsPageView.swift` | 3B | Conserver chargement local et feed |
| `YouTubeSubscriptionsSectionView.swift` | 2 / 3B | Conserver `showsChannelCards` et `hasHiddenSubscriptions` |
| `YouTubeSubscriptionsRemoteView.swift` | 3B | Conserver feed, erreurs partielles et retry |
| `YouTubeExplorePicker.swift` | 3B | Conserver catégories et sélection |
| `YouTubeSearchFiltersView.swift` | 3B | Conserver filtres sans changer le store |
| `YouTubeSearchAuxiliaryView.swift` | 3B | Conserver suggestions, historique et Clear |
| `YouTubeStore.swift`, `YouTubeBrowserSection.swift`, `YouTubeHomeNavigationView.swift` | 3B | Aucun changement de store ou de navigation proposé ; recetter filtres, générations, suggestions et pagination |
| `YouTubeSearchBar.swift`, `YouTubeSectionPicker.swift`, `YouTubeTab.swift` | audit séparé | Aucun chemin actif trouvé ; Tab seulement utilisé par le picker orphelin. Ne pas migrer ni supprimer dans ce plan, arbitrage produit requis notamment pour Dictation/Clear |
| `YouTubeEmptyState.swift` | 3B | Conserver messages/actions dans le composant cible |
| `YouTubeInlineErrorView.swift` | 3B | Conserver retry/offline, y compris consommateur Music |
| `MusicLibraryView.swift` | 3B / 5 | Recetter le partage InlineError ; nettoyer l’argument final sans changer Music |
| `YouTubeCollectionView.swift` | 1 / 4 | Migrer les racines puis conserver Play all/Follow/pages/menus |
| `YouTubeDetailView.swift` | 4 | Conserver toutes les actions et la reprise |
| `YouTubeRoadmapDetailContent.swift` | 4 / 5 | Conserver le contenu cible et nettoyer les arguments finaux |
| `YouTubeRow.swift` | 4 | Conserver type, métadonnées, progression et action |
| `YouTubeDescriptionView.swift` | 4 | Arbitrer puis recetter le comportement replié |
| `YouTubeFollowButtonView.swift` | 4 | Conserver Follow/Unfollow, limite et erreur |
| `YouTubeItemMenuModifier.swift` | 4 / 5 | Conserver l’entrée d’environnement jusqu’au lot 5 ; unifier le menu |
| `YouTubeRoadmapItemMenuModifier.swift` | 4 / 5 | Conserver actions différées et callback removal/focus |
| `YouTubeItemMenuView.swift` | 4 | Conserver toutes les actions dans le panneau cible |
| `YouTubeLayout.swift` | 5 | Simplifier sur les métriques recettées |
| `YouTubePresentationMode.swift` | 5 | Supprimer seulement après zéro consommateur et validation |
| `PlayerScreen+YouTubeInfo.swift` | 1 / 5 | Conserver le panneau Roadmap ; nettoyer l’environnement final |
| `PlayerScreen+YouTubePreferences.swift`, `PlayerScreen.swift` | 1 | Consommateurs Open channel à recetter ; aucune règle de lecture à changer |
| `StremioStream.swift`, `StremioStreamBridge.swift`, `YouTubeItemBridge.swift` | hors scope | Aucun changement ; preuve de non-régression des routes |
| `YouTubePlaybackPolicy.swift`, `PlayerScreen+Skip.swift` | hors scope | Ne pas confondre `legacyPlayer` avec le mode de présentation |
| `YouTubeLegacySettingsReader.swift`, `YouTubeLocalDataLiveStorage.swift` | hors scope | Ne pas supprimer les migrations locales |

---

## 6. Recette Apple TV requise

**Aucune recette n’a été effectuée pour ce plan.** Les scénarios suivants sont des critères futurs, à exécuter après compilation sur le SHA exact et à consigner dans `docs/validation.md`.

### 6.1 Navigateur principal

- Accueil : historique vide ; historique sans reprise ; une et plusieurs reprises ; abonnements vide/rempli/feed vide/erreur ; Related vide/chargé/erreur ; Watch Later vide/rempli ; For You vide/chargé/erreur/offline avec cache ; pagination.
- Vérifier l’ordre des rails, l’unicité du hero, Related, les actions Explorer/Search, les images et le focus initial.
- Bibliothèque : sections vides visibles, cartes chaîne, Resume, History, Watch Later vide et filtres de contenu.
- Abonnements : Follow/Unfollow, limite, chaînes masquées, feed partiel et Retry.
- Explorer/Recherche : chaque catégorie/filtre, suggestions disponibles/indisponibles, historique, Clear history, état vide, pagination et offline.

### 6.2 Cartes, menus et Watch Later

- Video/Channel/Playlist, Live, Short, durée absente, métadonnées chaîne/vues/date et progression locale ; vérifier que la disparition des anciens badges de type/origine est acceptée selon D2.
- Titres/sous-titres longs, image absente, Dynamic Type extrême et VoiceOver : badge conservé, progression et action doivent être annoncés correctement.
- Clic direct sans fiche intermédiaire ; appui long sans lecture ; focus initial et retour sur la même carte.
- Ajouter/retirer Watch Later depuis menu, Detail et ResumeHero ; Cancel-first ; échec d’écriture ; suppression du dernier élément ; focus sur le voisin ou la racine ; persistance après redémarrage.
- Selon D3, vérifier que l’absence de bouton direct est acceptable et que le retrait par menu, Detail et ResumeHero reste visible, focalisable et équivalent.

### 6.3 Detail, Collection et History

- Play, Resume, From start, Open channel, Watch Later, limite Watch Later, details loading/erreur/retry et description Show more/less.
- Up next filtré, lecture d’une recommandation et retour du focus.
- Collection : Play all et file, Follow, rows, pagination automatique/bouton, offline avec cache, états vide/erreur et collections récursives.
- History : entrées YouTube et Music, état vide, lecture, menus et focus cache.
- Menu/`onExitCommand` et contenance du focus dans chaque `fullScreenCover` ; confirmer selon D5 que la disparition des boutons Back Legacy est acceptable.

### 6.4 Deep links, Stremio et lecteur

- `englobed://youtube/...` à froid et à chaud dans Main et Guest ; ID et URL valides/invalides.
- Stream Stremio `ytId`, `externalUrl` et URL YouTube ; résolution, erreur et Retry sans changement de requête.
- Lecture → Open channel → fermeture du player → collection ; vérifier le mode visuel attendu D1, le mini-lecteur et le focus.
- Collection → menu → Detail → autre collection ; Menu/`onExitCommand` à chaque niveau.
- Panneau Info du lecteur, description, Up next et actions de lecture ; trailers et directs en smoke test.
- Smoke tests Stremio, IPTV, Twitch, YouTube Music et AetherEngine pour détecter tout effet de bord des racines partagées.

### 6.5 Accessibilité et environnement tvOS

- Siri Remote : focus initial, déplacements, contenance, restauration après cover/suppression et absence de double focus.
- VoiceOver : cartes, badges durée/Live/Short conservés, absence des anciens badges de type/origine selon D2, progression, menus, actions destructives et états.
- Dynamic Type extrême, Reduce Transparency, Increase Contrast, Reduce Motion, Mode Allégé et les 15 catalogues.
- Vérifier les espacements Roadmap et le clipping des rails/grilles ; ne pas déclarer le rendu identique sur la seule base du code.

---

## 7. Contrôles statiques — aides à la revue de convergence

Les recherches suivantes ont été exécutées après le lot 5 ; elles ne constituent ni des tests ni une preuve de compilation dans toutes les cibles :

```bash
rg -n 'YouTubePresentationMode|youTubePresentationMode' TV Packages --glob '*.swift'
rg -n 'presentation:\s*\.legacy|presentation\s*==\s*\.legacy|presentation\s*!=\s*\.roadmap|legacyContent|legacyHeaderContent' TV/Sources --glob '*YouTube*.swift'
rg -n 'kindLabel|onRemove' TV/Sources/YouTubeCard.swift
rg -n 'YouTubeLocalHomeView|YouTubeRoadmapHomeView' TV/Sources --glob '*.swift'
```

Résultats statiques obtenus :

- aucune référence Swift au mode, à ses helpers ou à ses branches Legacy ;
- aucun `kindLabel`/`onRemove` dans Card ; les symboles des autres types restent ;
- les deux vues d’accueil restent avec leurs responsabilités Home/Library distinctes ;
- les délimiteurs des 34 fichiers Swift modifiés sont équilibrés et `git diff --check` est propre. Le détail et les limites sont dans l’analyse, section 9.

Revue de diff obligatoire : aucun changement dans les services InnerTube, modèles réseau, règles de recherche/lecture ou snapshots. Les commandes ci-dessus sont des aides à la revue, pas des tests et pas une preuve de compilation.

---

## 8. Position de sortie

- Une convergence statique vers un parcours unique dérivé de Roadmap est **présente dans la révision de convergence**.
- **NO-GO pour la déclarer validée** tant que la compilation de toutes les cibles, les suites et la recette Apple TV ne sont pas exécutées sur son SHA exact.
- Le lot 5 a été écrit sans lever les gates initiales de compilation/recette, conformément à la contrainte « aucun build/test » de la mission. Cet écart doit rester visible dans toute revue ou livraison.
- **Non vérifié** : compilation, type-checking Swift, inclusion Xcode, CI, rendu, focus, VoiceOver, performances et comportement Apple TV.

---

## 9. Implémentation statique réellement appliquée

### 9.1 Lots et fichiers

| Lot | Résultat dans la révision de convergence | Fichiers Swift principaux |
| --- | --- | --- |
| 1 — routes externes | `PlayFlow.swift` est inchangé au final ; la collection externe n’hérite plus d’un mode car Collection n’a plus de variante Legacy | `YouTubeCollectionView.swift`, Detail et menus unifiés au lot 4 |
| 2 — Home/Library | Responsabilités conservées ; branche Home inatteignable retirée ; History sans reprise ajouté à RoadmapHome | `YouTubeBrowserView.swift`, `YouTubeBrowserContentView.swift`, `YouTubeRoadmapHomeView.swift`, `YouTubeLocalHomeView.swift`, `YouTubeResumeSectionView.swift`, `YouTubeRelatedHistorySectionView.swift`, `YouTubeWatchLaterSectionView.swift`, `YouTubeSubscriptionsSectionView.swift` |
| 3A — cartes/pages/rails | Implémentation Roadmap unique ; taille/prefetch alignés ; ancien badge Card et bouton direct retirés selon D2/D3 | `YouTubeCard.swift`, `YouTubeHeroView.swift`, `YouTubePageContentView.swift`, `YouTubeDiscoveryGrid.swift`, `YouTubeShelfRow.swift`, `YouTubeLocalSubscriptionCardView.swift` |
| 3B — abonnements/recherche/états | Composants cible uniques ; store et règles de recherche inchangés ; fichiers orphelins non touchés | `YouTubeSubscriptionsPageView.swift`, `YouTubeSubscriptionsSectionView.swift`, `YouTubeSubscriptionsRemoteView.swift`, `YouTubeExplorePicker.swift`, `YouTubeSearchFiltersView.swift`, `YouTubeSearchAuxiliaryView.swift`, `YouTubeEmptyState.swift`, `YouTubeInlineErrorView.swift`, `MusicLibraryView.swift` |
| 4 — Detail/Collection/History/menus | Actions conservées statiquement ; menu Roadmap unifié avec callback Watch Later ; variantes Legacy retirées | `YouTubeCollectionView.swift`, `YouTubeDetailView.swift`, `YouTubeRoadmapDetailContent.swift`, `YouTubeRow.swift`, `YouTubeDescriptionView.swift`, `YouTubeFollowButtonView.swift`, `YouTubeHistoryView.swift`, `YouTubeItemMenuModifier.swift`, `YouTubeItemMenuView.swift` |
| 5 — suppression du mode | Enum/environnement/arguments/conditionnels retirés après migration ; métriques Roadmap fixes | `YouTubeLayout.swift`, `YouTubeFocus.swift`, `PlayerScreen+YouTubeInfo.swift` et nettoyage des fichiers ci-dessus |

**Fichiers supprimés** : `TV/Sources/YouTubePresentationMode.swift` et `TV/Sources/YouTubeRoadmapItemMenuModifier.swift`.

**Inchangés volontairement** : `PlayFlow.swift`, `YouTubeSearchBar.swift`, `YouTubeSectionPicker.swift`, `YouTubeTab.swift`, les packages, les services InnerTube, les modèles réseau, `StremioStreamBridge.swift`, `YouTubeItemBridge.swift`, `YouTubePlaybackPolicy.swift`, `YouTubeLegacySettingsReader.swift`, `YouTubeLocalDataLiveStorage.swift`, les deep links, les snapshots et les migrations.

### 9.2 Arbitrages appliqués et preuves encore requises

| ID | Choix écrit | Preuve encore requise |
| --- | --- | --- |
| D1 | Collections/détails externes sur le composant unifié | Routes deep link, Stremio et Open channel sur Apple TV |
| D2 | Rendu Roadmap des cartes, sans réintroduction des badges Legacy | Acceptation visuelle et VoiceOver des parcours concernés |
| D3 | Retrait Watch Later par menu, Detail et ResumeHero, avec focus existant | Confirmation, échec d’écriture, dernier élément et focus voisin/racine |
| D4 | Home et Library restent distincts ; History sans reprise exposé dans Home | Ordre des rails, états vides et focus des deux parcours |
| D5 | Sortie par Menu/`onExitCommand`, sans bouton Back Legacy | Contenance et restauration du focus dans chaque cover |
| D6 | Documents produit et audits corrigés ; preuve statique datée ajoutée | Mise à jour après les futurs résultats de compilation et device |

### 9.3 Documents et limite de livraison

Sont mis à jour dans cette révision : `README.md`, `docs/README.md`, `docs/youtube-link-player.md`, `docs/youtube-roadmap-status.md`, `docs/validation.md`, `docs/audits/englobed-screen-inventory.md`, `docs/audits/englobed-issue-backlog.md`, `docs/youtube-dual-path-analysis.md` et le présent plan.

Les contrôles statiques ne démontrent pas le type-checking des initialiseurs memberwise, l’inclusion Xcode après suppression, ni l’équivalence du rendu. **Aucun test n’a été ajouté ou exécuté.** Les contrôles statiques et l’intégration sur `main` ne remplacent ni compilation ni recette. La recette de la section 6 reste obligatoire avant toute affirmation de non-régression.
