# EnglobeD — Phase 2C / Lot 2A — Corrections ST-004, ST-005 (Discover/Catalog)

- **Date :** 29 décembre 2026
- **Base :** `main` à `70eba93` (« fix stremio : phase 2c lot 1 »), arbre de travail initial propre, aucune modification locale à préserver.
- **Méthode :** analyse et correction statiques uniquement. Aucune compilation, aucun type-checking, aucun test automatisé, aucune CI, aucune recette Apple TV n'ont été exécutés, conformément à la mission. Rien n'est déclaré compilé, testé ou validé sur appareil.
- **Git :** travail direct sur la branche courante `main` ; aucune branche créée, aucun commit, aucun push, aucun merge.
- **Documents parents :** [audit Stremio Phase 2C](stremio-phase-2c-audit.md), [roadmap Phase 2C](stremio-phase-2c-roadmap.md) (volet 2A), [lot 1](stremio-phase-2c-lot-1.md).

## 1. Fichiers modifiés

| Fichier | Modification | Justification |
|---|---|---|
| `TV/Sources/DiscoverView.swift` | État `rawOffset` + `loadGeneration` ; type privé `QueryContext` + `activeQueryContext` ; `bootstrap()` rendu atomique face à l'annulation ; `reload()` et `more()` réécrits (garde de génération + de contexte après chaque `await`, offset brut, déduplication par `Set`, fin de pagination sans taille de page supposée) ; invalidation sur désactivation via `.onChange(of: isActive)` | ST-004, ST-005 |
| `TV/Sources/CatalogBrowseView.swift` | État `rawOffset` + `loadGeneration` ; `more()` réécrit (mêmes gardes, offset brut, déduplication par `Set`) ; helpers `startNextPage()` / `retry()` ; `onDisappear` invalide la génération et réinitialise `loading` | ST-004, ST-005 |
| `docs/validation.md` | Entrée datée additive pour ce lot | Documentation |
| `docs/audits/stremio-phase-2c-lot-2a.md` | Présent document | Documentation |

Aucun autre fichier touché. Aucun changement de contrat StremioKit (`CatalogServiceLive`, `AddonURLBuilder`, protocoles inchangés), aucun modèle partagé modifié, aucun changement de navigation, de sidebar, de Design System ou d'un autre univers. `DiscoverView+Filters.swift` n'a pas eu besoin d'être modifié.

## 2. Rappel des constats ST-004 et ST-005

- **ST-004 (P1, défaut démontré)** — `more()` non structuré et `reload()` refusé pendant `loading` : un changement de filtre pendant une pagination pouvait (a) empêcher le rechargement du nouveau contexte (garde `!loading` partageant le même booléen), puis (b) laisser l'ancien `more()` publier avec les anciens extras (garde après `await` limitée au seul identifiant de catalogue).
- **ST-005 (P1, défaut algorithme démontré)** — `skip = items.count` calculé après déduplication alors que l'offset serveur doit compter le brut récupéré ; doublons internes à une page non filtrés ; déduplication croisée en O(n×m) ; IDs dupliqués possibles dans les `ForEach`.

Les numéros de lignes de l'audit sont historiques ; le diagnostic ci-dessous a été revérifié sur le HEAD `70eba93`.

## 3. Diagnostic avant correction

### 3.1 Cartographie du parcours (HEAD analysé)

1. **Vue** : `DiscoverView` (place `.discover`) et `CatalogBrowseView` (route `.catalog` depuis « Voir tout »). Les deux affichent une `PosterGrid` dont le callback `onLast` (apparition de la dernière carte) déclenche la pagination.
2. **Chargement initial** : Discover → `bootstrap()` (`.task(id: isActive)`) puis `reload()` (`.task(id: querySignature|isActive)`) ; CatalogBrowse → `more()` directement (`.task(id: catalog.id)`, `skip = 0` car `items` vide).
3. **Requête réseau** : `session.services.catalogs.catalogPage(baseURL:type:catalogID:skip:extras:)` → `LiveCatalogService.catalogPage` → `AddonURLBuilder.catalog` qui place `skip` dans le segment d'extras de l'URL (`skip` omis quand 0). Cache SWR par URL (`CatalogPageCache`).
4. **Contrat de pagination réel** : le protocole Stremio n'a **pas de taille de page demandée par le client** — seul `skip` est passé ; le serveur choisit sa taille de page (variable selon les addons). `supportsSkip` vient du manifeste (`extra`/`extraSupported` contenant `skip`).
5. **Responsabilités** : la View possède résultats, offset, états de chargement et identité de requête ; StremioKit possède transport, cache et décodage. Aucun store dédié n'existe pour ces parcours.

### 3.2 Bugs certains (démontrés statiquement)

- **B1 — Rechargement bloqué par une pagination en vol (Discover).** `reload()` commençait par `guard !loading`. Si `more()` était en vol (`loading = true`) et que l'utilisateur changeait de filtre, le `.task(id: querySignature)` déclenchant `reload()` était refusé : le nouveau contexte n'était **jamais chargé**.
- **B2 — Publication d'une réponse obsolète (Discover).** La garde après `await` de `more()`/`reload()` ne comparait que `selectedCatalog?.id`. Un changement d'**extras** (genre, filtre) ne change pas l'id du catalogue : l'ancienne page, requise avec les anciens extras, était publiée dans le nouveau contexte. Combiné à B1, la grille affichait un mélange des deux contextes sans jamais charger le nouveau.
- **B3 — Offset dérivé des items uniques affichés (Discover + CatalogBrowse).** `skip = items.count` : après déduplication, l'offset ne comptait pas le brut reçu. Conséquences : re-téléchargement de fenêtres déjà vues, et boucle potentielle quand une page pleine de doublons n'ajoutait rien (offset inchangé, `page.count < 20` faux pour une page pleine).
- **B4 — Doublons dans une même page (Discover + CatalogBrowse).** `reload()` affectait `items = mapped` sans déduplication ; `more()` filtrait les nouveaux items contre l'existant mais **pas entre eux** : deux items de même id dans une page entrante étaient tous deux ajoutés → IDs dupliqués dans `ForEach` (comportement SwiftUI indéfini).
- **B5 — Fin de pagination sur taille de page supposée (Discover + CatalogBrowse).** `page.count < 20` supposait une page de 20 éléments. Pour un addon dont la page fait moins de 20 éléments, la pagination s'arrêtait après la première page alors que des résultats restaient. Le client ne demande aucune taille : cette heuristique n'a pas de justification dans le contrat.
- **B6 — `exhausted` réinitialisé par un reload refusé (Discover).** `exhausted = false` était exécuté **avant** le `guard !loading` : un reload refusé laissait la pagination ré-ouverte sur l'ancien contexte.
- **B7 — État de chargement bloqué après annulation (Discover).** `bootstrap()` annulée pendant `await session.refreshAddons()` retournait sans remettre `loading = false` ni `started = false` : au retour sur la place, `started == true` empêchait tout relancement et `loading == true` bloquait `reload()` (ancien garde) — skeleton potentiellement permanent.
- **B8 — Annulation d'une page en vol par le déclencheur suivant (CatalogBrowse).** Le callback `onLast` faisait `pageTask?.cancel()` puis recréait la tâche : des apparitions rapprochées de la dernière carte pouvaient annuler la page en cours sans en relancer une autre (le nouveau `more()` butait sur `loading`), et la tâche de retry n'était pas suivie du tout.

### 3.3 Risques architecturaux et hypothèses

- **R1 — Erreur confondue avec vide (bloquant G1).** `catalogPage` avale les erreurs réseau/HTTP/JSON en `[]` (ST-010). Localement, une page vide est indistinguable d'un échec : impossible de satisfaire « ne pas marquer terminé sur une simple erreur réseau » sans faire évoluer le contrat, réservé au gate G1. Voir §8.
- **R2 — SWR inter-contextes.** Pendant le rechargement, les anciens items restent visibles (choix SWR existant, conservé). Ce n'est pas une publication obsolète : le remplacement est atomique et gardé par contexte. Comportement produit inchangé, signalé pour la recette.
- **H1 — Comportement des addons réels** (tailles de page, doublons inter-pages, addons déclarant `skip` sans l'honorer) : à recetter sur appareil, non observable statiquement.

## 4. Corrections apportées

### 4.1 Identité de requête (ST-005)

- **`QueryContext`** (type privé dans `DiscoverView`) : `catalog: DiscoverCatalogChoice` + `extras: [String: String]` — exactement les paramètres utilisés par l'appel réseau (`baseURL`, `type`, `catalogID` portés par le catalogue ; extras passés tels quels). `activeQueryContext` le recalcule depuis la sélection courante.
- **Génération `loadGeneration`** (compteur monotone `@State`) : identifie le cycle de rechargement courant. Sémantique retenue, simple et alignée sur le pattern existant de `DetailView+Load` :
  - **identité du catalogue/contexte** = `QueryContext` (comparaison après `await`) ;
  - **identité du cycle de rechargement** = `loadGeneration`, incrémentée par chaque `reload()` (et par chaque `more()` de CatalogBrowse, sérialisé) ;
  - **identité d'une page** = `rawOffset` capturé avant l'appel ;
  - **identité d'une tentative réseau** = la `Task` elle-même (`Task.isCancelled`).
  Pas de système de génération complexe ajouté : un compteur + une comparaison de contexte suffisent.
- **Règle de publication** : après chaque `await`, `guard !Task.isCancelled, generation == loadGeneration, activeQueryContext == context`. Une réponse ne modifie l'interface (items, offset, `exhausted`, `loading`) que si elle appartient encore au contexte actif et au cycle courant.

### 4.2 Reload supplante, pagination sérialisée (ST-004/ST-005)

- `reload()` **n'a plus de garde `!loading`** : il incrémente `loadGeneration`, ce qui invalide toute opération en vol (ses gardes échoueront). Le bug B1 (nouveau contexte jamais chargé) est supprimé structurellement. Un double reload concurrent est sans danger : seul le plus récent publie.
- `more()` garde `guard !loading, !exhausted` : une seule pagination active à la fois pour le contexte courant (sérialisation sur `MainActor`, le garde et l'affectation `loading = true` étant synchrones avant le premier `await`). `more()` **n'incrémente pas** la génération : il appartient au cycle courant ; c'est un `reload()` concurrent qui l'invalide.
- `defer { if generation == loadGeneration { loading = false } }` partout : une opération supplantée ne touche plus à `loading` (c'est l'opération courante qui le possède) — fini les états de chargement bloqués ou effacés par une ancienne tâche.
- `rawOffset`/`exhausted` ne sont réinitialisés qu'**après** les gardes d'entrée (bug B6 supprimé).

### 4.3 Offset brut (ST-004)

- `rawOffset` = prochain `skip`, initialisé à 0 par `reload()`, puis **avancé du brut reçu** : `rawOffset = page.count` (1ʳᵉ page) puis `rawOffset += page.count` (pages suivantes), uniquement sur publication valide. Une page annulée, obsolète ou échouée n'avance pas l'offset : elle sera simplement re-demandée au prochain déclencheur (bugs B3 et exigence « page échouée/annulée ne fait pas avancer la pagination »).
- Distinction respectée : éléments demandés (aucun — pas de taille dans le contrat), offset demandé (`rawOffset`), éléments reçus (`page.count`), éléments ajoutés après déduplication (`added`).

### 4.4 Déduplication (ST-005)

- Clé d'identité : **`item.id`**, c'est-à-dire `StremioMeta.id` (repris tel quel par `asMediaItem`, préservé par `StremioLibraryBridge.decorate` qui n'applique que l'état bibliothèque). C'est l'identité stable déjà utilisée par les `ForEach` et les routes de détail. Pas de déduplication par titre.
- Portée : chaque requête ne cible **qu'un seul addon** (`context.catalog.baseURL`) ; l'id n'a à être unique que dans ce contexte, ce qui est garanti par le contrat addon. La fusion multi-addons (recherche) est hors périmètre.
- Mécanisme : `Set<String>` reconstruit à chaque page depuis les ids existants, puis insertion des items de la page en préservant la **première occurrence** — déduplication dans la page **et** contre l'existant, en O(n) au lieu du O(n×m) précédent (bug B4 + exigence performance). Le `Set` est local à l'opération : pas de problème de synchronisation de durée de vie.
- `reload()` déduplique désormais aussi la première page (avant : aucune déduplication).

### 4.5 Fin de pagination (ST-004)

Règles finales, alignées sur le contrat réel (pas de taille de page demandée) :

- `!catalog.supportsSkip` (manifeste sans `skip` déclaré) → une seule page (`exhausted` après la 1ʳᵉ page dans Discover ; dans CatalogBrowse, `StremioCatalogRef` ne porte pas `supportsSkip` — voir §8).
- **Page vide** → `exhausted = true` (fin réelle des résultats).
- **Page non vide sans aucun nouvel item** (`added == 0`) → `exhausted = true` : garde-fou anti-boucle pour un addon qui ignorerait `skip` ou renverrait des doublons complets.
- Suppression de l'heuristique `page.count < 20` (bug B5). Contrepartie assumée : pour un addon dont la dernière page est courte, une requête supplémentaire (qui renvoie vide) est émise avant l'arrêt.
- Une erreur n'efface jamais les items déjà affichés : `more()` n'a aucun chemin qui vide `items`.

### 4.6 Annulation et cycle de vie (ST-005)

- **Discover** : les `.task(id:)` (bootstrap, reload) sont structurés — annulés par SwiftUI au changement d'id ou à la disparition. Les tâches non structurées (`Task { await more() }` du `onLast`, retries des boutons) ne sont pas annulables directement : elles sont **invalidées à la publication** par les gardes génération + contexte. Un `.onChange(of: isActive)` incrémente `loadGeneration` et remet `loading = false` à la désactivation de la place (les vues d'un `TabView` peuvent rester montées : `onDisappear` ne suffit pas, d'où le signal `isShellPlaceActive`, pattern déjà utilisé par `PosterGrid`).
- **CatalogBrowse** : `onDisappear` annule `pageTask`, incrémente `loadGeneration` et remet `loading = false` — aucune publication après disparition, y compris depuis la tâche de retry désormais suivie dans `pageTask`.
- `bootstrap()` est rendu **atomique** : `defer { loading = false }` et rollback `started = false` si annulé — une réactivation relance proprement le bootstrap (bug B7).
- `startNextPage()` (CatalogBrowse) ne démarre une tâche que si aucune n'est en vol : fini l'annulation mútuelle des pages par des `onLast` rapprochés (bug B8).
- Aucune annulation n'est transformée en erreur utilisateur : les gardes `Task.isCancelled` retournent silencieusement, et `catalogPage` ne throw pas.
- Aucun `Task.detached`, aucun `DispatchQueue.main.async`, aucun `@MainActor` ajouté.

### 4.7 Gestion des erreurs et Retry

- Contrats StremioKit **inchangés** (G1 respecté) : `catalogPage` retourne `[]` en cas d'échec comme avant.
- **Retry** : tous les chemins de retry (`reload()` depuis les boutons Discover, `retry()` de CatalogBrowse) relisent le contexte **courant** et repartent de `rawOffset = 0` — jamais une ancienne requête, jamais un offset incohérent. Un retry n'est plus jamais bloqué par un `loading` résiduel.
- **Erreur de pagination** : les items déjà affichés sont conservés ; la page vide résultante marque `exhausted` (limite documentée en §8, bloque G1).
- **Erreur de chargement initial** : page vide → grille vide + état « Try again » existant, inchangé dans son principe.

## 5. Fonctionnement final de la pagination

1. **Chargement initial / rechargement** (`reload`) : capture du `QueryContext` courant → `loadGeneration += 1` → `rawOffset = 0`, `exhausted = false`, `loading = true` → fetch `skip: 0` → gardes (annulation, génération, contexte) → déduplication de la page → `items` remplacés (SWR : remplacement atomique à l'arrivée de la page, grille non vidée avant) → `rawOffset = page.count` → `exhausted` si page vide ou `skip` non supporté.
2. **Chargement supplémentaire** (`more`, déclenché par l'apparition de la dernière carte) : gardes `!loading && !exhausted` + contexte → capture `skip = rawOffset` et de la génération courante → fetch → mêmes gardes → page vide → `exhausted` ; sinon déduplication (`Set`) et ajout des nouveaux items → `rawOffset += page.count` → `exhausted` si `added == 0` ou `skip` non supporté.
3. **Changement de catalogue/filtre/extras** : `querySignature` change → `.task(id:)` annule l'ancien reload et en lance un nouveau → nouvelle génération + nouveau contexte ; toute réponse de l'ancien contexte est rejetée par les gardes, y compris dans la fenêtre avant l'exécution du nouveau `.task` (comparaison de contexte).
4. **Retour sur l'écran** : à la désactivation, génération incrémentée et `loading` réinitialisé ; à la réactivation, le `.task(id:)` existant relance `reload()` sur le contexte courant.

## 6. Revue statique réalisée (étape C)

- Relecture intégrale des deux fichiers modifiés ; signatures inchangées (`reload`, `more`, `bootstrap` privés async ; `startNextPage`/`retry` privés synchrones).
- Tous les appelants revérifiés : `reload()` (4 sites Discover), `more()` (onLast Discover, `.task` initial + `startNextPage` + `retry` CatalogBrowse), `bootstrap()` (3 sites), `startNextPage()`/`retry()` (1 site chacun).
- Gardes après chaque `await` (un seul `await` par opération ; `decorate` est synchrone, pattern inchangé).
- Accès aux propriétés `@State` uniquement depuis des méthodes de View isolées `MainActor` (pattern existant, aucune annotation ajoutée).
- Scénarios d'erreur, d'annulation et de concurrence relus un par un (§9 de la mission) : B1–B8 couverts.
- `git -c core.whitespace=cr-at-eol diff --check` propre ; délimiteurs équilibrés (106/106 et 28/28) ; aucun marqueur de conflit ; fichiers sous 500 lignes (395 et 116) ; aucun `Task.detached`/`DispatchQueue` ajouté ; aucun autre parcours Stremio (Home, Search, Detail, Versions, Player) ni package modifié.

**Non exécuté (interdiction de la mission) :** compilation, type-checking, tests automatisés, CI, build IPA, recette Apple TV.

## 7. Points volontairement non traités

- **ST-010 / G1 — distinction erreur vs vide.** `catalogPage` avale les erreurs en `[]`. Conséquence résiduelle assumée et documentée : une **erreur réseau pendant `more()`** produit une page vide → `exhausted = true` (pagination stoppée jusqu'au prochain rechargement manuel ou changement de contexte), et une erreur au chargement initial affiche l'état vide plutôt qu'une erreur. Corriger cela exige l'évolution des contrats StremioKit (gate G1, volet 2C) — hors périmètre de ce lot. Le choix retenu privilégie l'absence de boucle infinie.
- **`StremioCatalogRef` sans `supportsSkip`** (CatalogBrowse) : ajouter la propriété toucherait `NavigationRoutes.swift` et ses sites de construction (Home), hors périmètre « vues Discover/Catalog ». Le garde-fou `added == 0` borne le surcoût à **une requête supplémentaire** pour un addon sans `skip` (la 2ᵉ page renvoie le même contenu, dédupliquée à zéro ajout → `exhausted`).
- **Home / Search / Favourites** : pas de pagination par `skip` sur ces parcours (rails Home sur une page, recherche sans `onLast`, Favourites dormant) — non modifiés, conformément au périmètre « exclusivement Discover/Catalog ».
- **SWR inter-contextes** (anciens items visibles pendant le chargement du nouveau contexte) : comportement produit existant, conservé.
- **ST-015** (focus des filtres), **ST-021** (largeurs), **ST-023** (prefetch statique de `PosterGrid`) : autres lots de la roadmap, non touchés.
- **Cache SWR de `CatalogPageCache`** (TTL soft 10 min / hard 24 h, pages vides mises en cache) : composant StremioKit partagé, non modifié.

## 8. Risques résiduels

- **R1 (G1)** : confusion erreur/vide décrite en §7 — le point le plus important à recetter (scénario 2A-05).
- **H1** : le garde-fou `added == 0` peut arrêter prématurément un catalogue pathologique dont une page entière serait composée de doublons des pages précédentes **puis** contiendrait plus loin des items uniques (cas non observé, hypothèse à recetter avec un addon à forte duplication).
- **Concurrence** : la correction repose sur la sérialisation `MainActor` des méthodes de View (pattern existant du code) ; elle doit être confirmée par compilation (diagnostics Swift 6) puis par recette.
- **Fenêtre SWR** : entre le changement de filtre et l'arrivée de la 1ʳᵉ page du nouveau contexte, les anciens items restent visibles (choix existant) — à valider en recette produit si gênant.

## 9. Limites de validation

- **Aucune compilation, aucun type-checking Swift, aucun test automatisé, aucune CI, aucun Instruments et aucune recette sur Apple TV n'ont été exécutés.** Les corrections sont issues d'une analyse statique du HEAD `70eba93` et doivent être confirmées par la compilation (typage de `QueryContext: Equatable`, isolation `MainActor`, syntaxe `Set(items.map(\.id))`) puis par les scénarios ci-dessous.
- Les numéros de lignes de l'audit d'origine sont historiques ; le diagnostic a été revérifié sur le code courant.

## 10. Scénarios de recette manuelle (à exécuter par l'utilisateur, après compilation)

| ID | Scénario | Résultat attendu |
|---|---|---|
| 2A-01 | Ouvrir Discover, sélectionner un catalogue | Chargement initial, résultats cohérents avec la sélection |
| 2A-02 | Défiler jusqu'en fin de page | Les items suivants s'ajoutent ; les précédents restent présents ; pas de saut |
| 2A-03 | Charger plusieurs pages avec un addon renvoyant des doublons (internes et inter-pages) | Aucun contenu affiché deux fois ; deux contenus de même titre mais d'id différents restent distincts ; offset continu |
| 2A-04 | Parcourir un catalogue jusqu'à sa fin | Arrêt sans boucle de chargement ; aucun indicateur bloqué (y compris addon à petite taille de page < 20) |
| 2A-05 | Provoquer une erreur réseau pendant `loadMore` | Items déjà affichés conservés ; pagination stoppée (limite G1 documentée) ; Retry/rechargement repart proprement |
| 2A-06 | Ouvrir le catalogue A puis sélectionner immédiatement B pendant le chargement | Seule la réponse de B alimente l'interface ; A ne publie rien |
| 2A-07 | Changer rapidement de filtre (genre/extras) pendant une pagination | Aucune réponse de l'ancien filtre ne publie ; le nouveau filtre est effectivement chargé (bug B1/B2) |
| 2A-08 | Déclencher `loadMore` puis immédiatement un rechargement complet | L'ancienne pagination n'ajoute rien au nouveau catalogue |
| 2A-09 | Deux réponses arrivant dans le désordre (changement A→B avec réseau lent) | Seule la réponse du contexte actif est publiée |
| 2A-10 | Quitter Discover pendant un chargement puis revenir | État non bloqué (`loading` réinitialisé), contexte cohérent, rechargement correct (bug B7) |
| 2A-11 | Déclencher plusieurs événements `onLast` rapprochés | Une seule requête de page active à la fois ; pas d'annulation mútuelle (bug B8) |
| 2A-12 | Annuler en changeant de catalogue puis utiliser Retry | Le Retry relance le contexte courant depuis `skip = 0`, jamais l'ancienne requête |
| 2A-13 | CatalogBrowse : ouvrir « Voir tout », paginer, ouvrir un détail en cours de page, revenir | Pas de publication après disparition ; la pagination reprend au bon offset ; retry depuis l'état vide fonctionne |
| 2A-14 | Addon déclarant `skip` mais l'ignorant (renvoie toujours la 1ʳᵉ page) | Au plus une requête supplémentaire, puis arrêt (garde-fou `added == 0`), sans boucle |

S'y ajoutent les non-régressions nominales : changement de type/addon/catalogue, mode hors-ligne (bandeau + retry), catalogues sans `skip` déclaré (page unique), catalogues réellement vides.
