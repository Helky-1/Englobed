# EnglobeD — Phase 2C / Lot 1 — Corrections ST-003, ST-006, ST-007, ST-008

- **Date :** 29 décembre 2026
- **Base :** `main` à `b2ff17e` (« docs stremio : audit phase 2c et roadmap »), arbre de travail initial propre, aucune modification locale à préserver.
- **Méthode :** analyse et correction statiques uniquement. Aucune compilation, aucun type-checking, aucun test automatisé, aucune CI, aucune recette Apple TV n'ont été exécutés, conformément à la mission. Rien n'est déclaré compilé, testé ou validé sur appareil.
- **Git :** travail direct sur la branche courante `main` ; aucune branche créée, aucun commit, aucun push, aucun merge.
- **Document parent :** [audit Stremio Phase 2C](stremio-phase-2c-audit.md).

## 1. Fichiers modifiés

| Fichier | Modification | Justification |
|---|---|---|
| `TV/Sources/SearchView.swift` | +1 ligne : `searching = false` dans la branche « requête < 2 caractères » de `search()` | ST-003 |
| `TV/Sources/DetailView+Load.swift` | `loadEpisodesStremio` et `mergeTMDBEpisodesIfNeeded` : capture de `season?.id` + garde d'identité de saison après l'`await` TMDB ; `applyLibraryUserData` : branche film à affectations inconditionnelles + branche `lib == nil` explicite | ST-006, ST-007 |
| `TV/Sources/Versions.swift` | `@State failedOption`, garde `opening == nil` dans `open(_:)`, erreur générique non-YouTube, réinitialisation de `failedOption` dans `load` et `open` | ST-008 |
| `TV/Sources/VersionsView+UI.swift` | Message d'erreur d'en-tête encadré d'un `HStack` avec bouton « Try again » (style `RefonteCommandButtonStyle` existant) quand une option a échoué | ST-008 |
| `docs/validation.md` | Entrée datée additive pour ce lot | Documentation |
| `docs/audits/stremio-phase-2c-lot-1.md` | Présent document | Documentation |

Aucun autre fichier touché. Aucun changement de contrat StremioKit, de modèle partagé, de résolution de flux, de synchronisation cloud, de navigation, de sidebar, de lecteur ou de Design System.

## 2. ST-003 — État de recherche bloqué

### Comportement actuel et cause confirmée

`SearchView.search()` (piloté par `.task(id: term)`) :

1. Une recherche valide passe par `searching = true` puis `defer { if term == query { searching = false } }`.
2. Quand l'utilisateur revient à moins de 2 caractères pendant qu'une recherche est en vol, la tâche précédente est annulée et la nouvelle tâche entre dans la branche `guard query.count >= 2 else { ... return }`, qui **ne remettait pas `searching` à `false`**.
3. Le `defer` de l'ancienne tâche annulée s'exécute bien, mais sa condition `term == query` est fausse (le terme a changé) : il ne réinitialise rien, par conception (une ancienne tâche ne doit pas toucher à l'état de la nouvelle).

Résultat : `searching` reste `true` indéfiniment et `SearchResultsGrid` affiche le skeleton (`if searching && results.isEmpty { RefonteSkeletonGrid }`) sans fin. Cause confirmée, conforme à l'audit (`SearchView.swift:54-57,63-65`).

### Correction

La branche « requête courte » réinitialise maintenant les trois états : `searching = false`, `results = []`, `searchError = nil`. C'est la seule ligne nécessaire :

- la branche est synchrone depuis le début de la tâche (aucun `await` avant le `guard`), donc `query` lu depuis `term` est toujours le terme courant sur le `MainActor` — une tâche annulée qui démarrerait tardivement lirait le terme *actuel* et suivrait le chemin normal, protégé par les gardes `!Task.isCancelled, term == query` existantes ;
- l'identité de requête est déjà garantie par l'annulation structurée `.task(id: term)` + les gardes `term == query` après chaque `await` + la condition du `defer`. **Aucune génération supplémentaire n'a été ajoutée**, conformément à la mission (ne pas ajouter de mécanisme si l'existant garantit l'identité).

### Effets sur les appelants et risques résiduels

- `onRetry` (`Task { await search() }`) et `.task(id: term)` inchangés ; `SearchResultsGrid` inchangé.
- Comportement nominal préservé : recherche valide → chargement puis résultats ; SWR (anciens résultats conservés pendant la frappe) inchangé ; erreur hors-ligne inchangée.
- Risque résiduel : la fenêtre de debounce de 500 ms affiche l'état « aucun résultat » fugitivement pour une requête valide fraîche (comportement préexistant, non signalé par l'audit, hors périmètre).

## 3. ST-006 — Réponses obsolètes entre saisons

### Comportement actuel et cause confirmée

`loadEpisodesStremio` et `mergeTMDBEpisodesIfNeeded` capturent `season?.indexNumber` puis, après `await session.services.tmdb.episodes(...)`, ne vérifiaient que `gen == loadGeneration` et `!Task.isCancelled`.

Or un changement de saison (`SectionPills.onSelect` → `season = candidate` → `Task { await loadEpisodes() }`) **n'incrémente pas `loadGeneration`** (seul `load()` le fait) et ne annule pas la tâche précédente (non structurée). Deux chargements de saisons différentes peuvent donc avoir la même génération valide :

1. Saison 1 en vol → l'utilisateur sélectionne la saison 2 → les épisodes 2 sont publiés.
2. La réponse TMDB de la saison 1 arrive : garde de génération satisfaite → `episodes` est écrasé avec les épisodes de la saison 1 (dans `loadEpisodesStremio`, via `loaded` local ; dans `mergeTMDBEpisodesIfNeeded`, pire : `overlayTMDB` fusionne les métadonnées TMDB de la saison 1 **sur les épisodes actuellement affichés**, ceux de la saison 2, par numéro d'épisode).

Cause confirmée, conforme à l'audit (`DetailView+Sections.swift:20-24`, `DetailView+Load.swift:318-346,355-369`).

### Correction

Chaque chargement capture l'identité stable de la saison (`let seasonID = season?.id`, l'identifiant `"\(meta.id):season:\(number)"` construit par `paintSeriesShell`, pas le seul numéro) et la revérifie après l'`await` :

```swift
guard gen == loadGeneration, !Task.isCancelled, season?.id == seasonID else { return }
```

- `loadEpisodesStremio` : la garde protège la publication de `episodes` et l'écriture du cache `seasonTMDBByNumber`.
- `mergeTMDBEpisodesIfNeeded` : la même garde protège la fusion TMDB (qui lit l'état courant `episodes`).
- Les publications synchrones (avant tout `await`) sont atomiques sur le `MainActor` : lecture de `season` et publication sans yield → cohérentes par construction.

### Choix techniques

- **Pas de `.task(id: season?.id)` ajouté** : il créerait un deuxième système concurrent de la génération existante et des chargements redondants (apparition + changement + `loadStremio`). La mission demande de consolider le mécanisme existant.
- **Identité = `season?.id`** (identifiant stable de l'item saison), pas le seul `indexNumber`, conformément à la mission.
- Le cas ABA (saison A → B → A rapide) est correct par construction : la garde compare la saison *courante* à celle des données ; une réponse pour A publiée quand A est re-sélectionnée est valide.
- Une réponse obsolète n'écrit plus le cache TMDB de son saison : un retour ultérieur sur cette saison re-déclenchera un fetch (surcoût réseau acceptable, correction garantie).

### Effets sur les appelants et risques résiduels

- Appelants inchangés : `loadStremio` (passe 1 `applyTMDB: false` — chemin synchrone, non concerné ; passe 2 via `mergeTMDBEpisodesIfNeeded`), `loadEpisodes()` (sélection de saison). `PlayerScreen+Panels.loadEpisodes()` est une fonction distincte, non touchée.
- Focus et scroll : une réponse obsolète ne publie plus rien, donc ne peut plus modifier la liste qui pilote `EpisodeRail` (`.id(season?.id)`) ; aucun changement de code de focus.
- Risque résiduel : le chargement initial de `loadStremio` reste protégé par la génération + `contentId == item.id` (existant) ; la sélection de saison pendant la passe 2 est maintenant couverte par la nouvelle garde.

## 4. ST-007 — Progression film conservée après remise à zéro

### Comportement actuel et cause confirmée

`applyLibraryUserData(_:to:episodeIDs:)` part de `var data = item.userData ?? UserData()` (les anciennes valeurs) puis, dans la branche film :

```swift
data.played = lib.state.isWatched
if lib.state.timeOffset > 0 { data.playbackPositionTicks = ... }   // sinon : ancienne valeur conservée
if lib.state.duration > 0   { data.playedPercentage = ... }        // sinon : ancienne valeur conservée
```

`refreshUserData()` (notification `watchStateChanged`, retour de lecture) réapplique cette fonction à l'item **existant** `full`. Après `markUnwatched` (qui met `timeOffset = 0`, `LibrarySyncLive.swift:257-264`), `playbackPositionTicks` n'est pas réaffecté → l'ancienne position persiste → `MediaItem.resumeMs` (`guard let ticks = userData?.playbackPositionTicks, ticks > 0`) continue d'alimenter le bouton Resume et « timeLeft ». Si `duration == 0`, `playedPercentage` reste également obsolète (barres de progression des cartes, `PosterLink`, `Home+Load`). Le cas `lib == nil` retournait silencieusement en conservant tout l'ancien état. Cause confirmée, conforme à l'audit (`DetailView+Load.swift:219-231`).

### Correction

1. **Branche film** : affectations inconditionnelles avec `nil` explicite, calquées sur la branche série et sur la référence existante `StremioLibraryBridge.applyLibraryState` (branche non-série) :
   - `playbackPositionTicks = timeOffset > 0 ? … : nil`
   - `playedPercentage = duration > 0 ? offset/duration*100 : nil` (conserve le `0.0` quand `duration > 0` et `offset == 0`, comme la référence).
2. **Cas `lib == nil` traité explicitement** : si l'item porte un `userData`, la progression et l'état derived de la bibliothèque sont réinitialisés (`played = false`, `playbackPositionTicks = nil`, `playedPercentage = nil`, `unplayedItemCount = nil`). Si `userData` est déjà `nil` (items frais de `asItem` dans `loadStremio`/`applyCachedSheet`), la fonction ne fait rien — aucune création d'état par défaut, les comparaisons `full != painted` restent stables.

### Choix techniques et périmètre préservé

- **Sémantique `removed`, favoris, inclusion bibliothèque, push cloud : inchangés.** Dans la branche `lib == nil`, `isFavorite` et `lastPlayedDate` ne sont **volontairement pas** réinitialisés : les règles de favoris sont hors périmètre ST-007 (« ne pas modifier les règles de favoris ») et ce choix est documenté comme limite assumée.
- `markUnwatched` / `LibrarySyncLive` : **non modifiés** (le reset `timeOffset = 0` y est correct ; le défaut était côté exposition UI).
- Sémantique des valeurs : `nil` = pas de progression à exposer ; `0.0` = progression nulle calculée (durée connue) ; les consommateurs (`resumeMs`, `isInProgress`, cartes) traitent `nil` et `0` comme « pas de reprise ».

### Effets sur les appelants et risques résiduels

- Cinq appelants vérifiés : `loadStremio` (×2, items frais — sans effet de bord), `applyCachedSheet` (item frais), `refreshUserData`, `refreshUserDataWithoutMeta` (items existants — c'est là que le correctif agit).
- Risque résiduel assumé : si un lookup bibliothèque échouait transitoirement (alias d'ID, cf. ST-011, lot séparé) alors que l'item affiche une progression valide, la branche `lib == nil` effacerait cette progression jusqu'au prochain refresh réussi. Le lookup de `refreshUserData` utilise les mêmes IDs que celui de `loadStremio` qui a réussi, ce qui rend ce cas peu probable ; il est documenté plutôt que masqué.
- ST-007-B (favori conservé après reset) : `markUnwatched` pose `removed = false` et l'entrée existe toujours → `lib != nil` → `isFavorite = !removed` inchangé.

## 5. ST-008 — Échec de résolution de version silencieux

### Comportement actuel et cause confirmée

`VersionsView.open(_:)` :

```swift
guard let request else {
    if option.stream.hasYouTubeReference {
        error = YouTubeItemBridge.lastPlayError ?? L("This YouTube video didn't play.")
    }
    return   // sinon : aucun retour utilisateur
}
```

Seule la branche YouTube définissait une erreur. Analyse statique complète du parcours : aujourd'hui, pour un stream non-YouTube passé le garde `isPlayableOnTV`, `makePlayRequest` construit un `PlayRequest` direct (non nil) — le chemin nil non-YouTube est donc difficile à atteindre *avec le code actuel*, mais la branche silencieuse existe structurellement et toute évolution de la résolution (ex. résolution de liens debrid asynchrones) hériterait du silence. L'audit qualifie le défaut de démontré statiquement sur la structure de la branche ; la mission demande de couvrir tout échec sans requête exploitable. Cause confirmée sur la structure, conformément à l'audit (`Versions.swift:132-150`).

### Correction

1. **Erreur générique** : toute résolution aboutissant à `request == nil` pose désormais un message — YouTube (existant) ou `L("This version didn't play")` (chaîne **déjà localisée dans les 14 langues**, réutilisée de `PlayFlow`/`PlayerScreen` — aucune nouvelle clé de localisation).
2. **Retry fiable** : `failedOption` mémorise l'option en échec ; l'en-tête de `VersionsView+UI` affiche le message d'erreur accompagné d'un bouton « Try again » (`RefonteCommandButtonStyle` existant, même usage que `EnglobedMessageStateView`) qui relance `open(failedOption)` — le parcours de résolution **normal**, avec la sélection courante (`fromStart`, `choice.startMs` relus à chaque appel), sans réutiliser de requête obsolète. `failedOption` est réinitialisé au départ de `open`, de `load` et en cas de succès.
3. **Une seule ouverture active** : `guard opening == nil else { return }` en tête de `open(_:)` (garde synchrone sur le `MainActor`, avant le premier `await`) + bouton Retry `.disabled(opening != nil)`. Les lignes étaient déjà `.disabled(opening != nil)` ; la garde couvre aussi les pressions rapides avant application réactive du `disabled`.
4. **Annulation** : `guard !Task.isCancelled else { return }` précède la branche d'erreur — une annulation volontaire (fermeture du panneau, changement d'écran) ne produit aucune erreur parasite.

### Focus tvOS

- Le bouton Retry est un `Button` avec le style de commande du Design System : focusable à la Siri Remote, anneau de focus blanc existant.
- Le focus initial (`defaultVersionID`) et le focus de la ligne pressée sont inchangés ; après une erreur, la liste reste montée et le focus ne disparaît pas ; le bouton est atteignable en remontant vers l'en-tête.
- `OptionsPanel.onExitCommand` (Back) inchangé. Aucun `DispatchQueue.main.asyncAfter` de réassertion de focus ajouté.
- Pas de verre-sur-verre : le bouton utilise l'apparence `.prominent` (accent), pas `.glass`, dans le panneau déjà verre.

### Effets sur les appelants et risques résiduels

- Appelants de `open` : clic sur ligne (`VersionRowView`), auto-ouverture d'`load()` (une seule version playable), nouveau bouton Retry. L'auto-ouverture est sautée si une ouverture est déjà en cours — comportement souhaité.
- L'erreur s'affiche dans l'en-tête quand `rows` est non vide (cas d'une résolution de ligne) ; le chemin `rows` vide + erreur (`EnglobedMessageStateView` avec « Try again » → `load(refresh:)`) est inchangé.
- Risque résiduel : ST-009 (double ouverture/reload) n'est que **partiellement** couvert par la nouvelle garde — les courses de `load(refresh:)` pendant une ouverture et le renouvellement d'UUID de `VersionChoice` restent ouverts (lot séparé).

## 6. Contrôles statiques réalisés

- Revue du diff complet : 4 fichiers Swift, modifications minimales, aucun changement opportuniste.
- Recherche de tous les appelants et consommateurs : `search()` (`.task(id:)`, `onRetry`), `loadEpisodesStremio` / `mergeTMDBEpisodesIfNeeded` / `loadEpisodes()` (Detail), `applyLibraryUserData` (5 sites), `open(_:)` (3 sites), `resumeMs` / `playedPercentage` / `playbackPositionTicks` (MediaItem, PosterLink, EpisodeCard, Home+Load, Home+WideRow, PlayButtonInfo).
- Vérification des signatures et de l'isolation : `open` et `load` `@MainActor` appelées depuis des contextes `MainActor` ; `@State failedOption: StreamOption?` (struct `Hashable, Sendable`) ; `season?.id == seasonID` compare des `String?` ; aucun `Task.detached` ajouté ; aucun `@MainActor` arbitraire ajouté.
- Chaînes réutilisées existants dans `tv-strings.json` (« This version didn't play », « Try again ») : aucune clé de localisation nouvelle, aucun fichier généré `.strings` édité à la main.
- `git status` final : uniquement les 4 fichiers Swift + 2 documents modifiés.

**Non exécuté (interdiction de la mission) :** compilation, type-checking, tests automatisés, CI, build IPA, recette Apple TV.

## 7. Recette manuelle à exécuter (par l'utilisateur, après compilation)

| ID | Scénario | Résultat attendu |
|---|---|---|
| ST-003-A | Rechercher « ab », puis revenir à « a » | Skeleton supprimé, message initial affiché |
| ST-003-B | Saisir rapidement plusieurs requêtes | Seuls les résultats de la dernière requête sont affichés |
| ST-003-C | Annuler une recherche pendant son chargement (quitter l'écran) | Aucun état bloqué au retour |
| ST-006-A | Passer rapidement de saison 1 à saison 2 | Seuls les épisodes de saison 2 sont affichés |
| ST-006-B | Réponse TMDB de saison 1 arrivant après sélection de saison 2 (TMDB ralenti) | Aucune publication obsolète, pas de fusion croisée |
| ST-006-C | Fermer la fiche pendant le chargement | Aucun état d'écran obsolète à la réouverture |
| ST-007-A | Démarrer un film, revenir, marquer « non vu » | Ancienne position et pourcentage supprimés, Resume disparaît |
| ST-007-B | Remettre à zéro un film favori | Favori conservé |
| ST-007-C | Film sans entrée bibliothèque | État cohérent, aucune ancienne progression |
| ST-008-A | Échec de résolution d'une version non-YouTube | Message « This version didn't play » visible |
| ST-008-B | Appuyer sur « Try again » | Résolution relancée sur la même version |
| ST-008-C | Appuyer rapidement plusieurs fois sur Retry | Une seule ouverture active |
| ST-008-D | Fermer le panneau pendant une ouverture en cours | Aucune erreur parasite |

S'y ajoutent les scénarios de non-régression nominal : recherche valide avec résultats, changement de saison nominal, reprise d'un film en cours, lecture d'une version nominale, erreur YouTube existante.

## 8. Points non corrigés et raisons

- **ST-001, ST-002, ST-004, ST-005, ST-009 à ST-035** : hors périmètre de ce lot (autres lots de la roadmap Phase 2C). Notamment ST-009 n'est que partiellement attenuation par la garde `opening == nil` ; ST-010 (erreurs transformées en tableaux vides dans StremioKit) nécessite un lot de contrat séparé ; ST-011 (alias d'ID) interact avec le risque résiduel documenté en ST-007.
- **`lastPlayedDate` / `isFavorite` en cas `lib == nil`** : volontairement non réinitialisés (règles de favoris et historique hors périmètre ST-007) ; à réexaminer dans le lot bibliothèque.
- **Fenêtre de debounce de 500 ms de la recherche** (message « aucun résultat » fugitif) : préexistante, non signalée par l'audit, non touchée.
- **Aucun point bloquant découvert** : aucune correction n'a nécessité de modifier un contrat de synchronisation, un modèle partagé ou la résolution des flux.
