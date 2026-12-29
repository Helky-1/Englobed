# EnglobeD — Phase 2C / Lot 2C-1 — Intégrité bibliothèque Stremio (ST-001, ST-011, ST-012)

- **Date :** 29 décembre 2026
- **Base :** `main` à `fa3a6ab396c519de8e8857376b8aa0a2ebd87f98` (« fix stremio : phase 2c lot 2b (ST-009, ST-026) »), arbre de travail initial propre, aucune modification locale à préserver.
- **Vérification des prérequis :** branche `main`, HEAD identique à `origin/main`, Lots 1, 2A et 2B présents dans l'historique.
- **Méthode :** analyse et correction statiques uniquement. **Aucune compilation, aucun type-checking, aucun test automatisé, aucune CI et aucune recette Apple TV n'ont été exécutés**, conformément à la mission. Rien n'est déclaré compilé, testé ou validé sur appareil.
- **Git :** travail direct sur `main` ; aucune branche créée, aucun commit, aucun push, aucun merge, aucune réinitialisation.
- **Documents parents :** [audit Phase 2C](stremio-phase-2c-audit.md), [roadmap Phase 2C](stremio-phase-2c-roadmap.md), [Lot 1](stremio-phase-2c-lot-1.md), [Lot 2A](stremio-phase-2c-lot-2a.md), [Lot 2B](stremio-phase-2c-lot-2b.md).

## 1. Gate G0 — sémantique officiel vérifiée sur les sources primaires

Le gate G0 (« confirmer le sens de `removed` / `temp` et la différence retrait du Continue / favori / bibliothèque ») est levé par la lecture des sources officielles citées par la mission, récupérées sur `development` le 29 décembre 2026 :

| Source | Extrait retenu |
|---|---|
| `stremio-web` `src/components/ContinueWatchingItem/ContinueWatchingItem.js` | Le bouton de retrait d'un item Continue Watching dispatche `RewindLibraryItem` **puis** `DismissNotificationItem` — deux actions distinctes, aucune ne touche `removed`. |
| `stremio-core` `src/models/ctx/update_library.rs` (`ActionCtx::RewindLibraryItem`) | `library_item.state.time_offset = 0` ; `last_watched = None` **uniquement si `is_live()`**. Aucun autre champ modifié : ni `removed`, ni `temp`, ni `flagged_watched`, ni `times_watched`, ni `watched`, ni `video_id`, ni `duration`. |
| `stremio-core` `update_library.rs` (`ActionCtx::RemoveFromLibrary`) | Action distincte : `removed = true` **et** `temp = false`, + `DismissNotificationItem`. C'est la sémantique « retrait de bibliothèque », pas celle du Continue Watching. |
| `stremio-core` `src/types/library/library_item.rs` (`is_in_continue_watching`) | `type != "other" && (!removed || temp) && time_offset > 0` — la règle officielle Continue Watching inclut bien `(!removed \|\| temp)` et une progression positive. |
| `stremio-core` `library_item.rs` (`mark_as_watched`) | Un « mark as watched » explicite remet aussi `time_offset = 0` (« no unfinished playback to continue »). |

Conséquences pour EnglobeD :

- « Remove from Continue Watching » = **rewind** (`timeOffset = 0`), pas `removed = true`.
- `removed` = retrait de la bibliothèque (et détermine le favori local via `isFavorite = !removed`) ; `temp` = entrée temporaire qui conserve une progression sans constituer une entrée normale de bibliothèque.
- La règle Continue Watching officielle est `(!removed || temp)` + progression positive.

## 2. Diagnostic préalable (obligatoire avant correction)

| Constat | Preuve dans le code (HEAD `fa3a6ab`) | Impact | Correction minimale |
|---|---|---|---|
| **ST-001** — `removeFromContinueWatching` écrit `removed = true` | `LibrarySyncLive.swift` (`removeFromContinueWatching`) : `updated.removed = true` puis `recordProgress(debounce: false)` → push cloud. `removed` filtre `libraryBoard()`, détermine `isFavorite = !removed` (`StremioLibraryBridge+Episodes.swift`, `applyLibraryState`) et, au pull suivant, **supprime la ligne locale** (`performPull`, `.takeRemote` → `local.removeValue`). | P0 : perte du favori et de l'inclusion bibliothèque, push cloud interprétée comme une suppression, suppression locale au pull suivant. | Réwind : `timeOffset = 0` + `_mtime`, en préservant `removed`, `temp`, favori, historique. Ne pas supprimer les lignes `removed && temp` au pull ; filtre Continue Watching aligné sur `(!removed \|\| temp)`. |
| **ST-011** — lookups par ID exact qui court-circuitent le crosswalk existant | 3 sites : `PlayFlow.swift` (`playChoice`, `library.item(id: item.stremioID)`), `PlayerScreen+Panels.swift` (`loadEpisodes`, `item(id: meta.id)`), `PlayerScreen+Lifecycle.swift` (`onProgress`, `item(id: seriesKey)`). Le crosswalk `item(matching:)` (tt/tmdb/ancres/bitfield) existe dans `LibrarySyncLive` et est utilisé par ItemMenu, DetailView+Library et `StremioLibraryBridge+Board.decorate`. | R (conditionné aux IDs réellement renvoyés par les addons) : `onProgress` avec `existing = nil` et sans `preferredLibraryID` crée une **seconde ligne** sous `seriesKey` → progression/watched divisés, doublon cloud tt…/tmdb:…. `playChoice` et `loadEpisodes` lisent une bibliothèque vide → prochain épisode / coches faux. | Réutiliser `item(matching:)` aux 3 sites avec les mêmes ids candidats qu'ailleurs ; dans `onProgress`, capturer `episodeLibraryContext` (déjà fetché) et passer `preferredLibraryID` au bridge. Aucune nouvelle règle de fusion. |
| **ST-012** — échecs de sync avalés, écriture disque qui perd le drapeau `diskDirty` | `try?` sur push dans `recordProgress`, `schedulePush`, `performPull`, `PlayerScreen+Lifecycle` (flush immédiat), `StremioLibraryBridge+Board.enrichBoard` ; `saveDisk` met `diskDirty = false` **avant** `try? encode/write` → un échec d'écriture perd les modifications locales sans trace ; `loadDisk` ignore silencieusement un `library.json` corrompu. Notifications `watchStateChanged` postées inconditionnellement. | R : divergence local/cloud invisible ; perte locale possible sur échec disque (défaut démontré dans l'algorithmique de `saveDisk`). | Rendre les échecs visibles sans changer les contrats : hook `diagnosticLog` (pattern `LiveTMDBService`) + `lastSyncError` ; `saveDisk` re-dirty en échec ; `loadDisk` loggue. Pas de retry ajouté (le pull suivant réconcilie déjà via `_mtime`). Contrats d'erreur et notifications UI inchangés → frontière documentée en section 5.4. |

Aucun de ces constats n'était déjà corrigé par un commit récent (vérifié sur `fa3a6ab` : les codes fautifs étaient tous présents).

## 3. ST-001 — Comportement de rewind retenu

### 3.1 Sémantique des champs

| Champ | « Remove from Continue Watching » (après correction) | Justification |
|---|---|---|
| `state.timeOffset` | **Remis à `0`** | Cœur du `RewindLibraryItem` officiel. |
| `removed` | **Inchangé** (reste `false` pour une ligne bibliothèque) | Le rewind n'est pas un retrait de bibliothèque. |
| `temp` | **Inchangé** | Préservé tel quel, conformément au core officiel. |
| `state.flaggedWatched` | Inchangé | Le core officiel ne le touche pas dans `RewindLibraryItem`. |
| `state.timesWatched`, `state.watched` (bitfield), `state.video_id`, `state.duration`, `state.lastWatched` | Inchangés | Historique préservé ; `last_watched` n'est remis à nil que pour les items **live** dans le core — EnglobeD ne crée pas de lignes library live. |
| `_mtime` | Mis à jour (`Date()`) | Pour que le rewind gagne le merge `_mtime` au pull et soit poussé au cloud. |
| Champs dérivés UI (`playbackPositionTicks`, `playedPercentage`, `resumeMs`) | Déduits de `timeOffset` → nil / 0 après rewind | `applyLibraryState` et `applyLibraryUserData` (Lot 1, ST-007) affectent déjà les optionnels dans tous les cas ; `resumeMs` exige `ticks > 0`. Aucune reprise obsolète. |

### 3.2 Filtre Continue Watching local

`continueWatching()` filtre désormais `(!$0.removed || $0.temp) && !$0.state.isWatched && $0.state.timeOffset > 0`.

- **Ajout de `|| temp`** : aligne le filtre local sur la règle officielle `is_in_continue_watching`. Justifié par le parcours réel : EnglobeD ne crée jamais d'entrées `temp` localement (le bridge écrit `temp: false`) mais **en reçoit du cloud** ; une entrée `removed = true, temp = true` avec progression doit pouvoir apparaître dans Continue Watching, comme sur Stremio officiel.
- **Conservation de `!isWatched`** (écart assumé avec la règle officielle, documenté) : EnglobeD conserve `timeOffset = duration` en fin de lecture (le bridge pose `offsetMs = durationMs` quand le seuil watched est atteint), alors que le core officiel remet `time_offset = 0` via `mark_as_watched`. Sans ce garde, les titres terminés réapparaîtraient dans le rail. Ce garde existait avant ce lot et n'est pas modifié dans son principe.

### 3.3 Cas particulier `temp` au pull

`performPull` (`.takeRemote`) ne supprime plus la ligne locale que si `removed && !temp`. Une entrée `removed = true, temp = true` reçue du cloud est **conservée** localement (elle porte une progression temporaire) au lieu d'être effacée. Un retrait de bibliothèque franc (`removed = true, temp = false`) supprime toujours la ligne locale — comportement inchangé.

### 3.4 Propagation cloud du rewind

Le rewind passe par `recordProgress(debounce: false)` : upsert mémoire → `saveDisk(force: true)` → `push([item])`. Le push envoie la ligne complète avec `removed: false`, `temp` préservé et `state.timeOffset: 0` : le cloud l'interprète comme un rewind, pas une suppression. En cas d'échec du push, la ligne locale (plus récente par `_mtime`) est re-poussée au pull suivant via la réconciliation `.pushLocal` existante — le rewind n'est pas perdu.

### 3.5 Opérations inchangées

`markWatched`, `markUnwatched`, `setInLibrary` (y compris `included: false` = retrait de bibliothèque/favori, sémantique `removed = true` conservée), `recordProgress` et les règles de reprise/lecture ne sont pas modifiés. Seul `removeFromContinueWatching` change de sémantique. À noter : le `RemoveFromLibrary` officiel pose aussi `temp = false` ; `setInLibrary(included: false)` d'EnglobeD ne touche pas `temp` — écart théorique sans effet pratique (EnglobeD ne crée pas d'entrées `temp`), documenté sans correction (hors périmètre démontré).

## 4. ST-011 — Identifiants, alias et déduplication

### 4.1 Cartographie

- **Ids natifs Stremio** : `tt…` (IMDb), `tmdb:…`, ids quelconques d'addons ; épisodes `series:season:episode`.
- **Crosswalk existant** (`LibrarySyncLive.item(matching:)` + `expandedLibraryIDs`) : extraction racine `tt`, strip du préfixe `tmdb:`, ancrage épisode → série (`StremioMeta.seriesID(fromEpisodeID:)`), repli par `video_id` / ancre de bitfield, repli « une seule série locale au même titre normalisé **avec bitfield non vide** » ; en cas de hits multiples, préférence au plus de coches puis à la clé IMDb.
- **Ids meta** : `StremioMeta.libraryLookupIDs` = `id` + `imdbID` + racine `tt` + `tmdb:moviedbID` + `moviedbID`.
- **Clés de bibliothèque** : `_id` de la ligne (choisi par `StremioLibraryBridge.item` : `existing?._id ?? preferredLibraryID ?? seriesID`, `preferredLibraryID` = IMDb de la meta si dispo).
- **Déduplication** : par `_id` dans le dictionnaire local ; pas de fusion par titre (le repli par titre du crosswalk exige une seule série candidate **et** des coches existantes — règle préexistante, réutilisée telle quelle, aucune fusion universelle créée).

### 4.2 Sites corrigés (3)

| Site | Avant | Après |
|---|---|---|
| `PlayFlow.swift` — `playChoice` (branche série) | `library.item(id: item.stremioID)` | `item(matching: meta.libraryLookupIDs + [item.stremioID, meta.id], nameHint: meta.name)` — identique à `DetailView+Library.refreshUserData`. |
| `PlayerScreen+Panels.swift` — `loadEpisodes` | `library.item(id: meta.id)` | `item(matching: meta.libraryLookupIDs + [seriesID, meta.id], nameHint: meta.name)`. |
| `PlayerScreen+Lifecycle.swift` — `player.onProgress` | `library.item(id: seriesKey)` à chaque tick, sans `preferredLibraryID` | Contexte capturé une fois au démarrage (`episodeLibraryContext` — même fetch meta qu'avant) ; à chaque tick `item(matching: lookupIDs + [seriesKey, item.stremioID], nameHint:)` et `preferredLibraryID` transmis au bridge. |

Le helper `StremioLibraryBridge.episodeIDs(for:session:)`, rendu sans appelant par cette correction, a été retiré (zéro référence restante dans le dépôt).

### 4.3 Scénarios examinés

- **Même contenu reçu avec deux ids compatibles** (ligne cloud `tt…`, lecture sous `tmdb:…` ou id d'épisode) : le crosswalk résout la ligne existante via les candidats expandus et les ancres ; `onProgress` réutilise son `_id` au lieu de créer un doublon.
- **Contenu avec IMDb et TMDB** : `libraryLookupIDs` couvre les deux ; `preferredLibraryID` (IMDb) est utilisé pour toute nouvelle ligne, aligné sur ItemMenu/Detail.
- **Identifiant secondaire absent** : les candidats se réduisent à l'id disponible ; comportement identique à avant quand aucune ligne n'existe.
- **Enrichissement d'un identifiant** (meta reçue plus tard avec `imdbID`) : les lookups suivants incluent le nouvel alias ; la ligne existante est trouvée par le crosswalk.
- **Deux contenus distincts au même titre** : pas de fusion — le repli par titre exige une candidate unique avec bitfield non vide, règle inchangée.
- **Entrée déjà synchronisée / reçue du cloud** : `_id` cloud réutilisé prioritairement (`existing?._id`).

### 4.4 Risque résiduel assumé

Pour un **film** lu sous un id `tmdb:` alors que la ligne cloud est sous `tt…` (ou inversement), le crosswalk ne peut pas mapper tmdb↔tt sans meta : `onProgress` ne fetch pas de meta pour les films (comportement existant, pas de requête réseau ajoutée). Le repli par ancre/bitfield couvre les séries ; le cas film tmdb↔tt divergent reste documenté comme limite, à traiter seulement si des données réelles le démontrent (fixture cloud requise).

## 5. ST-012 — Échecs de synchronisation cloud

### 5.1 Cartographie

- **Points d'entrée** : `pull(force:)` (Home, Detail, Session sign-in, Settings réimport, Places/Activity dormant, Favourites dormant), `push(_:)` (recordProgress immediate, debounce `schedulePush`, flush player `replaceProgressSync`, réconciliation `.pushLocal` du pull, `enrichBoard`).
- **Erreurs** : réseau (encapsulées `StremioAPIError("Impossible de joindre Stremio")`), HTTP (`StremioAPIError` avec `code`), décodage (`StremioEnvelope.decode`), disque (encode/write/load).
- **Mécanismes existants conservés** : debounce 2 s par ligne, `minPullInterval` 30 s, déduplication des pulls concurrents, merge par `_mtime` (`LibraryMerge`), réconciliation `.pushLocal` au pull (re-pousse les lignes locales plus récentes — **mécanisme de retry existant, non dupliqué**), réimport manuel Settings → Data.

### 5.2 États distingués

| État | Traitement |
|---|---|
| Succès | `lastSyncError` remis à nil (dans `push` et après décodage du pull). |
| Échec temporaire (réseau, 5xx, décodage) | Enregistré dans `lastSyncError` + log `diagnosticLog` préfixé « temporaire ». |
| Échec définitif (HTTP 4xx) | Enregistré + log préfixé « définitif ». |
| Annulation | `Task.isCancelled` / `CancellationError` : **non enregistrée** comme erreur, propagée. |
| Conflit / état concurrent | Géré par le merge `_mtime` existant (`LibraryMerge`) — inchangé. |
| Absence de sync nécessaire | `push` sans authKey ou sans changements : retour silencieux, **pas une erreur**, `lastSyncError` intact. Pull dans l'intervalle `minPullInterval` : idem. |

### 5.3 Corrections réalisées

1. **Hook `diagnosticLog`** sur `LiveLibrarySyncService` (pattern identique à `LiveTMDBService.diagnosticLog`), passé à l'init (paramètre optionnel rétrocompatible) pour couvrir aussi `loadDisk` ; branché sur `AppLog.warn("Library", …)` dans `StremioServicesHost` — visible dans les logs Settings, redacté par `AppLog`, aucun secret journalisé.
2. **`lastSyncError`** (lecture protégée par lock, écriture dans `push`/`performPull` puis relance de l'erreur) : tout échec push/pull est désormais enregistré **même quand l'appelant utilise `try?`** — les 5 sites `try?` existants sont couverts sans modifier leur code ni les contrats.
3. **`saveDisk`** : en cas d'échec d'encode/write, `diskDirty` est **remis à `true`** (le prochain save réessaie) et l'échec est loggué — avant, le drapeau était effacé avant l'écriture et les modifications locales pouvaient être perdues silencieusement. En cas de succès, comportement inchangé.
4. **`loadDisk`** : un `library.json` corrompu est loggué au lieu d'être ignoré silencieusement ; fichier absent = premier lancement, toujours silencieux.
5. **Aucune boucle de retry ajoutée**, aucun contrat de protocole modifié, aucune notification UI changée.

### 5.4 Frontière documentée (blocage asumé)

Rendre les notifications `watchStateChanged` **conditionnées au résultat cloud** nécessiterait de faire thrower `recordProgress` / `markWatched` / `markUnwatched` / `setInLibrary` / `removeFromContinueWatching` (actuellement `async` non throwing) — évolution transverse du protocole `LibrarySyncService` et de tous ses appelants, explicitement hors périmètre de ce lot (« ne modifie pas les contrats d'erreur G1 / ST-010 »). De même, afficher `lastSyncError` dans l'UI demanderait de nouvelles chaînes `L()` (localisation hors demande explicite interdite). **État livré** : les échecs sont visibles dans les logs (AppLog « Library ») et exposés via `lastSyncError` pour un lot UI ultérieur ; la divergence local/cloud reste possible mais n'est plus silencieuse. L'affichage UI de `lastSyncError` est du travail restant pour un lot ultérieur.

## 6. Fichiers modifiés

| Fichier | Modification | Constat |
|---|---|---|
| `Packages/StremioKit/Sources/StremioKit/LibrarySyncLive.swift` | `removeFromContinueWatching` → rewind (`timeOffset = 0`, `removed`/`temp`/historique préservés) ; filtre `continueWatching()` aligné `(!removed \|\| temp)` ; `performPull` conserve les lignes `removed && temp` ; `push`/`performPull` enregistrent les échecs (`lastSyncError` + `diagnosticLog`) ; `saveDisk` re-dirty + log en échec ; `loadDisk` loggue un fichier corrompu ; init : paramètre optionnel `diagnosticLog` | ST-001, ST-012 |
| `TV/Sources/PlayFlow.swift` | `playChoice` : lookup bibliothèque par crosswalk `item(matching:)` | ST-011 |
| `TV/Sources/PlayerScreen+Panels.swift` | `loadEpisodes` : lookup par crosswalk | ST-011 |
| `TV/Sources/PlayerScreen+Lifecycle.swift` | `onProgress` : contexte capturé une fois, lookup par crosswalk à chaque tick, `preferredLibraryID` transmis au bridge | ST-011 |
| `TV/Sources/StremioLibraryBridge.swift` | Retrait du helper `episodeIDs(for:session:)` devenu sans appelant | ST-011 (hygiène) |
| `TV/Sources/StremioServicesHost.swift` | Branche `diagnosticLog` de la library sur `AppLog.warn("Library", …)` | ST-012 |
| `docs/audits/stremio-phase-2c-lot-integrity.md` | Présent document | — |
| `docs/validation.md` | Entrée additive pour le Lot 2C-1 | — |

## 7. Revue statique et non-régression

- Relecture intégrale de tous les fichiers modifiés après édition ; `git diff --check` propre.
- Recherche de tous les appelants de `removeFromContinueWatching` (seul ItemMenu), de `library.item(id:)` (plus aucun appelant restant), de `episodeIDs(for:)` (retiré, zéro référence), de `LiveLibrarySyncService(` (seul `StremioServicesHost`, mis à jour).
- Vérification des champs dérivés de progression : `positionSeconds`, `playbackPositionTicks`, `playedPercentage`, `resumeMs`, filtre Continue Watching, Top Shelf (utilise `continueWatching()` via le bridge) — tous déduits de `timeOffset`, tous cohérents après rewind.
- Vérification des chemins pull/push du rewind : merge `_mtime`, `.pushLocal`, `.takeRemote`, absorption de bitfield distant — le rewind ne peut pas être interprété comme une suppression (`removed` inchangé, ligne conservée).
- Aucun `Task.detached`, `DispatchQueue`, `asyncAfter`, nouveau `@MainActor` transverse ou marqueur de conflit ajouté ; aucune dépendance ajoutée ; aucun fichier ne dépasse 500 lignes.
- **Préservé statiquement** : `markWatched`, `markUnwatched`, `setInLibrary`, debounce, intervalles, merge `_mtime`, absorption de bitfield, règles de reprise, autres univers (IPTV, Twitch, YouTube, YouTube Music), AetherEngine et cycle de vie du lecteur, contrats d'erreur G1/ST-010, navigation/Shell/Design System, notifications watched et previews scrub.

**Non exécuté :** compilation, type-checking Swift, tests automatisés, CI, build IPA, Instruments et recette Apple TV.

## 8. Risques résiduels et limites

1. **Compilation non vérifiée** : isolation `MainActor` de `episodeLibraryContext` appelé depuis `start(_:)`, captures de la closure `onProgress`, `@Sendable` du hook `diagnosticLog`, typage optionnel — à confirmer par Xcode.
2. **ST-011 film tmdb↔tt** : pas de mapping sans meta pour les films (section 4.4) — limite documentée, pas de correction spéculative.
3. **ST-012 UI** : les notifications `watchStateChanged` restent inconditionnelles et `lastSyncError` n'est pas encore affiché (frontière section 5.4) ; la classification temporaire/définitif repose sur le code HTTP (4xx = définitif), approximations documentées.
4. **`temp` côté board** : `libraryBoard()` filtre toujours `!removed` seul ; une entrée `removed = false, temp = true` reçue du cloud apparaîtrait sur le board. Comportement préexistant inchangé faute de données réelles justifiant un filtre supplémentaire.
5. **Course disque** : si une modification arrive pendant l'écriture disque, le drapeau reste dirty et un save ultérieur la persistera — le garde-fou ajouté ne couvre que l'échec d'écriture, pas cette course bénigne préexistante.
6. **Validation device** : comportement cloud réel (datastorePut/Get), rendu des rails Continue Watching, Top Shelf et focus restent à recetter sur Apple TV.

## 9. Recette manuelle à exécuter par l'utilisateur (préparée, non exécutée)

### Bibliothèque (ST-001)

| ID | Scénario | Résultat attendu |
|---|---|---|
| 2C1-01 | Film favori avec progression : « Remove from continue watching » | Progression remise à zéro ; le film **reste dans la bibliothèque** ; favori conservé. |
| 2C1-02 | Même action sur un film non favori | Idem, sans favori à préserver. |
| 2C1-03 | Vérifier le détail du film après rewind | Pas de bouton Resume, pourcentage nul, pas d'ancienne progression. |
| 2C1-04 | Vérifier Home / Top Shelf après rewind | Le film n'apparaît plus dans Continue Watching. |
| 2C1-05 | Vérifier sur Stremio Web après synchro | Progression à zéro, titre toujours dans la bibliothèque, pas de suppression. |
| 2C1-06 | Épisode de série : retrait du Continue | `timeOffset` série remis à zéro ; bitfield `watched` et coches des autres épisodes inchangés ; `timesWatched` préservé. |
| 2C1-07 | Entrée `temp` (si présente dans le cloud du compte) | Conservée au pull, visible dans Continue Watching si progression positive, non supprimée. |
| 2C1-08 | « Remove favourite » / retrait de bibliothèque | Comportement inchangé (retire bien la ligne) — non-régression. |
| 2C1-09 | Rewind puis reprise du film | La lecture repart de zéro, nouvelle progression enregistrée normalement. |

### Identifiants (ST-011)

| ID | Scénario | Résultat attendu |
|---|---|---|
| 2C1-10 | Contenu disponible sous ids `tt` et `tmdb` : lire un épisode puis ouvrir la fiche série | Une seule ligne bibliothèque, progression et coches communes. |
| 2C1-11 | Deux contenus distincts au même titre | Aucune fusion, deux lignes distinctes. |
| 2C1-12 | Contenu sans identifiant secondaire | Comportement inchangé. |
| 2C1-13 | Identifiant secondaire enrichi ensuite (meta avec `imdb_id`) | La ligne existante est retrouvée par le crosswalk, pas de doublon. |
| 2C1-14 | Lecture d'un contenu déjà synchronisé avec le cloud sous un autre alias | Réutilisation du `_id` cloud, pas de nouvelle ligne. |
| 2C1-15 | Panneau épisodes du player sur une série dont la ligne est sous un alias | Coches et progression des épisodes correctes. |

### Synchronisation (ST-012)

| ID | Scénario | Résultat attendu |
|---|---|---|
| 2C1-16 | Réseau indisponible puis action bibliothèque (favori/watched) | Action locale appliquée et persistée disque ; échec visible dans les logs « Library » et `lastSyncError` ; pas de perte des modifications locales. |
| 2C1-17 | Erreur HTTP (4xx/5xx) au push | Logué « définitif »/« temporaire » selon le code ; état local intact. |
| 2C1-18 | Erreur de décodage au pull | Logué ; ancienne bibliothèque locale conservée. |
| 2C1-19 | Reconnexion puis navigation (pull suivant) | Réconciliation `.pushLocal` : les modifications locales en échec sont re-poussées, sans action utilisateur. |
| 2C1-20 | Modification locale pendant une synchronisation | Pas de perte ni d'écrasement silent ; merge `_mtime` arbitre. |
| 2C1-21 | Échec partiel (pull OK, push de réconciliation KO) | Opérations réussies préservées ; échec logué ; pas de boucle de retry. |
| 2C1-22 | Settings → Data → réimport avec réseau coupé | Échec affiché (« Échec ») et logué — comportement existant conservé. |
| 2C1-23 | `library.json` corrompu au démarrage | Log « library disk load failed » ; pas de crash, bibliothèque cloud re-pullée. |

## 10. Compte rendu Git

- Branche : `main` (aucune branche créée).
- Aucun commit, aucun push, aucun merge exécuté.
- `git status` final : modifications locales non commitées sur les 6 fichiers Swift + 2 documents listés en section 6.
- **Confirmation explicite : aucune compilation, aucun `xcodebuild`/`swift build`/`swift test`/`swiftc`, aucun test automatisé, aucune CI, aucun Instruments et aucune recette Apple TV n'ont été exécutés. Aucun commit et aucun push n'ont été faits.**
