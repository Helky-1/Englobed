# EnglobeD — Phase 2C / Lot 2C-2 — Contrats d'erreur typés StremioKit (G1 / ST-010)

- **Date :** 29 décembre 2026
- **Base :** `main` à `b55994b94f3c2193ec9466a23e3594e40725ffbb` (« fix stremio : phase 2c lot 2c-1 (ST-001, ST-011, ST-012) »), arbre de travail initial propre, aucune modification locale à préserver.
- **Vérification des prérequis :** branche `main`, HEAD identique à `origin/main`, lots 1 / 2A / 2B / 2C-1 présents dans l'historique.
- **Méthode :** analyse et correction statiques uniquement. **Aucune compilation, aucun type-checking, aucun test automatisé, aucune CI et aucune recette Apple TV n'ont été exécutés**, conformément à la mission. Rien n'est déclaré compilé, testé ou validé sur appareil. L'utilisateur gère les builds et les tests.
- **Git :** travail direct sur `main` ; **aucune branche créée, aucun commit, aucun push, aucun merge, aucune réinitialisation**.
- **Documents parents :** [audit Phase 2C](stremio-phase-2c-audit.md), [roadmap Phase 2C](stremio-phase-2c-roadmap.md), [Lot 1](stremio-phase-2c-lot-1.md), [Lot 2A](stremio-phase-2c-lot-2a.md), [Lot 2B](stremio-phase-2c-lot-2b.md).

## 1. Périmètre arbitré

Ce lot traite uniquement les contrats d'erreur des services StremioKit listés dans la mission :

- `LiveCatalogService` (fichier `CatalogServiceLive.swift`) — recherche et pages de catalogue.
- `LiveStreamService` (fichier `StreamServiceLive.swift`) — versions / streams.
- `LiveSubtitleService` (fichier `SubtitleServiceLive.swift`) — sous-titres.

ainsi que leurs appelants applicatifs tvOS : `SearchView`, `DiscoverView`, `CatalogBrowseView`, `VersionsView`, le chargement de sous-titres du lecteur (`PlayerScreen+Lifecycle`), et les constructions de `StremioCatalogRef` (`Home+Load`, `NavigationRoutes`).

**Hors périmètre (non modifiés) :**

- Les traitements d'erreur **Twitch, IPTV, YouTube et YouTube Music** (ex. `SearchView.twitchSearch` / `iptvSearch`, `TwitchService`, `IPTVCatalogService`).
- `PlayFlow`, `AetherEngine` et les règles de résolution — aucune adaptation n'a été nécessaire : `LiveStreamService.collect` conserve sa signature `[StreamOption]`.
- `MetaService` / `LiveMetaService` — le protocole `meta(...)` est déjà `throws` (erreur typée `StremioAPIError`) ; le `fetchMeta` interne qui sonde les addons un par un (`nil` par addon puis throw agrégé) est hors des 4 services ciblés.
- Le moteur de rendu des sous-titres et `AetherEngine`.
- `homeRowsStream` / `HomeCatalogEmission` — déjà typé (`HomeCatalogSource.empty` / `.failed`) et au diagnostic complet ; conservé tel quel.

## 2. Problème résolu

Plusieurs services transformaient des erreurs HTTP / réseau / JSON en tableaux vides, rendant indiscernables :

- un catalogue vide d'un catalogue en erreur ;
- un addon indisponible d'un addon sans contenu ;
- une erreur de stream d'une absence de version ;
- une erreur de sous-titres d'une absence de sous-titres ;
- une erreur de pagination d'une fin normale de catalogue.

### Anciens contrats (avant)

| Service | Signature | Défaut |
|---|---|---|
| `CatalogService.search` | `async -> [StremioMeta]` | `fetchSearchCatalog` / `refreshGated` renvoyaient `nil` puis `?? []` → échec confondu avec vide |
| `CatalogService.catalogPage` | `async -> [StremioMeta]` | `fetch` → `refreshNetwork() ?? []` → échec confondu avec fin de pagination |
| `StreamService.streams` | `AsyncStream<StreamOption>` | `fetch` retournait `[]` sur toute erreur → addon en échec invisible |
| `SubtitleService.subtitles` | `async -> [StremioSubtitle]` | `fetch` retournait `[]` sur toute erreur → erreur confondue avec absence |

## 3. Nouveaux contrats

Nouveaux types dans `Packages/StremioKit/Sources/StremioKit/AddonResult.swift` :

- **`AddonErrorKind`** — `invalidURL`, `network`, `http`, `decoding`, `cancelled`.
- **`AddonFailure`** — `addonID`, `addonName`, `kind`, `detail` (redacted). `isCancellation` (jamais affiché), `isRetryable` (network/http uniquement). `AddonFailure.from(_:addonID:addonName:)` mappe `CancellationError` / `URLError` / `DecodingError` vers le bon kind. Aucun jeton, URL privée, identifiant de session ou donnée de requête exposé.
- **`CatalogPageOutcome`** — `success(metas:)` (y compris vide = fin réelle) / `failure(AddonFailure)`.
- **`CatalogSearchOutcome`** — `metas`, `failures`, `queriedCount`, `succeededCount` + `hasNoSource`, `isTotalFailure`, `isPartial`, `isEmptySuccess`, `displayableFailures`.
- **`StreamEvent`** — `option(StreamOption)`, `addonEmpty(addonID:addonName:)`, `addonFailed(AddonFailure)`, `finished`. Une annulation termine le flux **sans** `.finished`.
- **`SubtitleOutcome`** — `subtitles`, `failures`, `queriedCount`, `succeededCount` + mêmes propriétés calculées.

### Raisons du choix

- **Typé et minimal** : pas de framework de résultat générique complexe ; des types concrets lisibles (`CatalogSearchOutcome`, `SubtitleOutcome`) plutôt qu'un `Result` générique empilé.
- **Quatre situations distinguées** : succès vide (`isEmptySuccess`), succès partiel (`isPartial`), échec total (`isTotalFailure`), aucune source (`hasNoSource`).
- **Annulation jamais affichable** : `AddonErrorKind.cancelled` + `displayableFailures` qui l'exclut ; côté stream, pas d'événement `.finished` en cas d'annulation.
- **Chargement progressif conservé** : `StreamEvent.option` est émis dès qu'un addon répond, sans attendre les autres.
- **`Sendable`** : tous les nouveaux types sont `Sendable` pour franchir les frontières d'acteurs (`AsyncStream`, task groups).

### Matrice des cas

| Situation | CatalogSearchOutcome / SubtitleOutcome | CatalogPageOutcome | StreamEvent |
|---|---|---|---|
| Succès avec résultats | `metas`/`subtitles` remplies, `failures` vide | `.success(metas)` | `.option(...)` puis `.finished` |
| Succès vide | `isEmptySuccess` | `.success([])` | `.addonEmpty` puis `.finished` |
| Succès partiel | `isPartial` (résultats + `failures`) | n/a (mono-addon) | `.option` + `.addonFailed` + `.finished` |
| Échec total | `isTotalFailure` | `.failure(...)` | `.addonFailed` × N + `.finished` |
| Aucune source | `hasNoSource` (`queriedCount == 0`) | n/a | flux terminé sans événement |
| Annulation | `failures` contient `.cancelled`, exclu de `displayableFailures` | `.failure(.cancelled)` (appelant garde `Task.isCancelled`) | flux terminé **sans** `.finished` |

## 4. Changements de protocoles (`StremioServices.swift`)

| Protocole | Avant | Après |
|---|---|---|
| `CatalogService.search` | `async -> [StremioMeta]` | `async -> CatalogSearchOutcome` |
| `CatalogService.catalogPage` | `(baseURL:type:catalogID:skip:extras:) -> [StremioMeta]` | `(addonID:addonName:baseURL:type:catalogID:skip:extras:) -> CatalogPageOutcome` (+ surcharge sans `extras`) |
| `StreamService.streams` | `AsyncStream<StreamOption>` | `streamEvents(...) -> AsyncStream<StreamEvent>` |
| `SubtitleService.subtitles` | `async -> [StremioSubtitle]` | `async -> SubtitleOutcome` |
| `CatalogRow` | sans `addonID` | champ `addonID` ajouté (pour identifier l'addon dans les erreurs de page) |

Ces protocoles ne sont conformés que par les trois implémentations `Live*` (aucune utilisation existentielle `any`, aucun mock de test) : la cartographie des appelants était donc complète.

## 5. Appelants migrés

| Fichier | Changement |
|---|---|
| `TV/Sources/SearchView.swift` | `search` → `CatalogSearchOutcome` ; `searchError` posé si échec **total** Stremio sans résultat d'une autre source (hors ligne prioritaire). Twitch/IPTV inchangés. Succès partiel discret (résultats affichés). |
| `TV/Sources/DiscoverView.swift` | `reload()` / `more()` → `CatalogPageOutcome` ; sur `.failure` (hors annulation) `loadError` posé, `rawOffset` n'avance pas, `exhausted` non forcé ; SWR conserve les items déjà affichés. |
| `TV/Sources/CatalogBrowseView.swift` | `more()` → `CatalogPageOutcome` ; nouvel état `loadError` + `reachability` ; état d'erreur distinct de l'état vide ; `retry()` réinitialise `loadError`. |
| `TV/Sources/Versions.swift` | consomme `streamEvents` ; suit `loadFailures` / `emptyAddonCount` / `addonsWithOptions` ; erreur bloquante si échec total ou aucun résultat, bandeau discret si partiel (pas de bandeau si auto-ouverture). Chargement progressif, tri, dédoublonnage et auto-ouverture conservés. |
| `TV/Sources/PlayerScreen+Lifecycle.swift` | `subtitles` → `SubtitleOutcome` ; ajoute `outcome.subtitles` (la lecture n'est jamais bloquée) et journalise les échecs hors annulation via `AppLog`. |
| `TV/Sources/NavigationRoutes.swift` | `StremioCatalogRef` gagne `addonID` / `addonName`. |
| `TV/Sources/Home+Load.swift` | les deux constructions de `StremioCatalogRef` renseignent `addonID` / `addonName`. |
| `Packages/StremioKit/.../CatalogServiceLive.swift` | `search` / `catalogPage` typés ; `NetworkCatalogResult.failed` porte `(AddonErrorKind, String)` ; `refreshNetworkDetailed` mappe annulation/HTTP/décodage/réseau ; `refreshGated` non optionnel ; suppression de `fetch` / `refreshNetwork` / `urlErrorDetail` (remplacé par `stremioURLErrorDetail` partagé). |
| `Packages/StremioKit/.../StreamServiceLive.swift` | `streamEvents` + `fetchAndEmit` + `fetch` typé ; `collect` conservé (signature `[StreamOption]`). |
| `Packages/StremioKit/.../SubtitleServiceLive.swift` | `subtitles` → `SubtitleOutcome` ; `fetch` typé. |

## 6. Comportements conservés

- **Cache / SWR** : `CatalogPageCache` inchangé ; repli sur le périmé en cas d'échec réseau conservé pour `catalogPage` (stale) et `fetchSearchCatalog` (stale). Seul le cas « sans cache + échec » remonte désormais une erreur au lieu de `[]`.
- **Concurrence / gate** : `HomeCatalogNetworkGate` (global + par hôte) et `retryFailedOnce` conservés pour la recherche ; `catalogPage` reste sans gate (comme avant).
- **Pagination** : `rawOffset` avance du brut reçu ; fin sur page vide ; garde-fou anti-boucle (`added == 0`) ; un échec n'avance pas l'offset et ne force pas `exhausted`.
- **Streams** : filtrage tvOS (`isPlayableOnTV`), ordre (`StreamTriage.compare`), identifiants d'options, dédoublonnage (`dedupeKey`), sélection, protections d'ouverture concurrente (`opening`, générations), mécanismes Retry et règles de lecture inchangés. `collect` conserve son comportement (ordre addon + dédoublonnage).
- **Sous-titres** : dédoublonnage par URL, filtre `isHTTP`, timeout par addon (2,5 s) ; une erreur n'empêche jamais la lecture.
- **Home** : `homeRowsStream` / `HomeCatalogEmission` / `HomeRowsReport` inchangés.

## 7. Tests et vérifications statiques

- `CatalogSearchTests.swift` migré vers `CatalogSearchOutcome` (`.metas`, `.failures`, `.isTotalFailure`).
- Nouveau `AddonResultTests.swift` (non exécuté) : mapping `AddonFailure.from`, propriétés calculées des outcomes, distinction vide/échec, et un test d'intégration `searchKeepsPartialResultsAndSurfacesFailure` (un addon 200 + un addon 500 → résultats conservés + échec signalé).
- **Vérification statique des `try?` / `catch { return [] }`** dans le périmètre : il ne reste dans les 4 services que des `catch` qui mappent vers des kinds typés (`.http`, `.decoding`, `.network`, `.cancelled`) et des `try?` de cache disque (`CatalogPageCache`) qui sont appropries. `LiveMetaService.fetchMeta` (`catch { return nil }`) est hors périmètre (MetaService déjà `throws`) — à traiter dans un lot dédié si souhaité.

## 8. Risques et limites

- **Non compilé / non testé** : aucun build ni test exécuté. Les nouveaux keys `L(...)` (« Couldn't load versions… », « Some addons couldn't be reached. », « This catalog couldn't be loaded… », « Couldn't load results from your addons… ») retomberont sur le texte anglais tant que les traductions ne sont pas ajoutées dans `tv-strings.json` (comportement de repli de `L(_:)`).
- **`LiveStreamService.collect`** (utilisé par `PlayFlow` et `playOnStremio`) replie toujours les échecs sur `[]` pour préserver le comportement de lecture rapide ; dans ce cas l'écran Versions (alimenté par `streamEvents`) expose le détail de l'erreur. Limite assumée pour ne pas modifier `PlayFlow`.
- **Erreur de pagination avec items déjà affichés** (`DiscoverView` / `CatalogBrowseView`) : les items sont conservés et l'erreur n'est pas affichée tant que la grille n'est pas vide (discrétion volontaire) ; la prochaine sollicitation retente la même page (offset inchangé).
- **`homeRows`** (version non-stream de `CatalogService`) reste sur `[CatalogRow]` et n'a aucun appelant ; candidat à retrait ultérieur, non traité ici.
- **Concurrence des yields** : `StreamEvent` est émis depuis des tâches enfants concurrentes via `AsyncStream.Continuation.yield`, qui est thread-safe ; à confirmer à la recette.

## 9. Scénarios de recette (à exécuter par l'utilisateur)

### Catalogues
- Tous les addons répondent avec des résultats → rangées/grille remplies.
- Tous répondent sans résultat → état vide (pas d'erreur).
- Un addon échoue, les autres répondent → résultats conservés + erreur discrète.
- Tous échouent → état d'erreur avec « Try again » (pas un catalogue vide).
- Aucun addon compatible → message « aucun addon » existant.
- Erreur pendant une pagination → items conservés, offset inchangé, pas de fin forcée.
- Retry après erreur → recharge depuis le début.
- Changement de filtre pendant chargement → génération invalide l'ancienne opération.

### Recherche
- Résultats sur plusieurs addons → fusion dédoublonnée.
- Un addon en erreur → résultats partiels affichés.
- Aucun résultat (tous vides) → état vide.
- Échec total → message d'erreur avec retry.
- Recherche annulée (frappe) → aucun état d'erreur.

### Streams
- Un addon renvoie des versions immédiatement → affichage progressif.
- Un addon renvoie zéro version → `.addonEmpty`, pas d'erreur.
- Un addon échoue → `.addonFailed`, autres versions conservées.
- Tous échouent → erreur bloquante avec retry.
- Retry / annulation de la fiche → comportement existant préservé.

### Sous-titres
- Sous-titres disponibles → ajoutés au lecteur.
- Aucun sous-titre → comportement actuel inchangé.
- Erreur réseau / décodage → lecture toujours fonctionnelle, échec journalisé.
