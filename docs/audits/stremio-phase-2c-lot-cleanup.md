# EnglobeD — Phase 2C / Lot 2C-3 — Nettoyage ST-014 et cache IntroDB ST-035

- **Date :** 29 décembre 2026
- **Base :** `main` à `f0e0451` (« fix stremio : phase 2c lot 2c-2 (ST-010) »), aligné sur `origin/main`, arbre de travail initial propre.
- **Méthode :** analyse et correction statiques uniquement. **Aucune compilation, aucun `xcodebuild`, `swift build`, `swift test` ou `swiftc`, aucun script de compilation, aucun test automatisé, aucune CI et aucune recette Apple TV n’ont été exécutés.** L’utilisateur gère les builds et les tests.
- **Git :** travail direct sur `main` ; aucune branche, aucun commit, aucun push, aucun merge et aucune modification de données locales préexistantes.
- **Documents parents :** [audit Phase 2C](stremio-phase-2c-audit.md), [roadmap Phase 2C](stremio-phase-2c-roadmap.md), [lot 2C-2](stremio-phase-2c-lot-errors.md) et rapports des lots précédents.

## 1. Fichiers modifiés ou créés

| Fichier | Changement |
|---|---|
| `TV/Sources/SettingsView+Playback.swift` | Suppression du toggle et de la note de preload des versions. |
| `TV/Sources/DetailView.swift` | Suppression du `.task(id: target?.id)` qui lisait `preloadVersions` et appelait le stub. |
| `TV/Sources/Versions.swift` | Suppression de `VersionSearches`, sans toucher au chargement normal des streams. |
| `Packages/EnglobeDCore/Sources/EnglobeDCore/IntroDBClient.swift` | Erreurs typées et propagées, décodage explicite, annulation et restriction du cache négatif aux payloads 2xx valides vides. |
| `Packages/EnglobeDCore/Sources/EnglobeDCore/IntroDBFetchError.swift` | Nouveau type d’erreur typé pour HTTP, réseau, décodage, annulation et cooldown. |
| `Packages/EnglobeDCore/Sources/EnglobeDCore/IntroDBModels.swift` | Séparation des statistiques `emptyResponses` / `decodingErrors`, retrait de la source d’échec `.none`. |
| `TV/Sources/IntroDB.swift` | Adaptation de la façade au `fetch` throwing, en conservant son repli non bloquant existant pour le lecteur. |
| `Packages/EnglobeDCore/Tests/EnglobeDCoreTests/IntroDBCacheClientTests.swift` | Migration des appels throwing ; 404 et cooldown ne sont plus présentés comme des succès vides ; couverture HTTP conservée. |
| `Packages/EnglobeDCore/Tests/EnglobeDCoreTests/IntroDBOutcomeTests.swift` | Nouveaux fixtures et tests des succès, erreurs, annulation, retry et expiration du cache négatif. |
| `docs/audits/stremio-phase-2c-lot-cleanup.md` | Présent rapport. |
| `docs/validation.md` | Entrée datée additive pour le lot. |
| `docs/README.md` | Ajout du rapport à l’index documentaire. |

## 2. ST-014 — Suppression du preload factice

### 2.1 Vérifications effectuées avant suppression

- **`preloadVersions` :** deux usages Swift actifs trouvés, dans `SettingsView+Playback.swift` et `DetailView.swift`. Aucun test, mock, `PrefKey`, propriété typée ou autre consommateur.
- **`VersionSearches` :** une déclaration vide dans `Versions.swift` et son unique appel dans `DetailView.swift`. Les autres occurrences sont des archives historiques.
- **Persistance :** le toggle utilisait `Preferences.flag` / `Preferences.set`, donc le dictionnaire `englobed.prefs.custom`. Une installation ayant activé l’option peut contenir `preloadVersions = "1"` dans ce dictionnaire. La valeur par défaut `false` n’était pas persistée. Les préférences réelles d’une Apple TV ne sont pas accessibles depuis le dépôt et restent à vérifier manuellement.
- **Migrations :** aucune migration ne référençait cette clé. Aucune migration destructive n’a été ajoutée et aucune donnée existante n’a été effacée.
- **Interface et documentation :** le toggle et sa note explicative sont supprimés. Les mentions dans l’audit Phase 2C, la roadmap et `refonte-r4.md` sont conservées comme archives datées. Les deux chaînes devenues orphelines dans `scripts/localization/tv-strings.json` et les catalogues `.strings` sont laissées intactes, car ce lot n’autorise pas de modification de `TV/Localization` ou `scripts/localization` ; elles ne sont plus appelées par aucune vue.
- **Tests et mocks :** aucune référence de preload trouvée dans les tests ou mocks.

### 2.2 Usages supprimés

1. Le toggle « Find versions when a title opens » et sa note dans Settings Playback.
2. La lecture de `prefs.flag("preloadVersions", false)` à l’ouverture de Detail.
3. Le `.task(id: target?.id)` associé et l’appel `VersionSearches.start(target.id)`.
4. Le type `@MainActor enum VersionSearches` et sa méthode `start` vide.

### 2.3 Éléments volontairement conservés

- `VersionsView.load(refresh:)`, `service.streamEvents`, le filtrage, le tri, les erreurs partielles, le refresh et l’ouverture d’une version : c’est le mécanisme réel utilisé par l’écran Versions.
- `PlayFlow`, `LastVersions`, `autoPlayFirst`, le calcul de `target`, `openPlayback` et le comportement d’ouverture des fiches.
- Les caches et fonctions partagées qui ne sont pas exclusivement liés au stub.
- Une ancienne clé `preloadVersions` éventuellement déjà persistée : elle est désormais ignorée, sans migration ni suppression de données. Elle ne provoque aucune requête.

Après édition, aucune occurrence de `preloadVersions`, `VersionSearches` ou des deux libellés ne subsiste dans `TV/Sources` ou `Packages`.

## 3. ST-035 — Cartographie IntroDB avant correction

1. **Appelants :** `PlayFlow` pour le prefetch, `PlayerView+Skip.loadExtras` pour les segments, `PlayerView+Lifecycle` pour l’annulation, Settings About/Data pour les statistiques et la purge.
2. **Façade :** `TV/Sources/IntroDB.swift` résout la requête IMDb puis appelle `IntroDBClient.fetch`.
3. **Requête :** `IntroDBClient.performNetwork` → `requestOnce` / `requestWithRetry` → protocole `IntroDBHTTPPerforming` ; l’implémentation live utilise `URLSession`, les tests utilisent `IntroDBMockHTTP`.
4. **Décodage :** `IntroDBDecode.decode` décode le payload puis produit `[IntroDBSegment]` en secondes.
5. **Caches :** `IntroDBCache` mémoire + disque. Le cache positif brut conserve sept jours ; le cache négatif conserve 24 heures. La validation durée/normalisation reste effectuée à chaque lecture par `IntroDBValidate.normalize`.
6. **Déduplication et retry :** une `Task` par clé, retry existant sur certaines erreurs réseau et 5xx, cooldown 429 et `Retry-After` conservés.
7. **Statistiques :** hits/misses, `networkOK`, réponses vides, 429, erreurs générales, erreurs de décodage et rejets de validation.
8. **Défauts confirmés sur la base :** `(try? IntroDBDecode.decode(data)) ?? []` confondait JSON malformé et absence ; tous les 4xx, y compris 404, alimentaient aussi le cache négatif ; les échecs étaient représentés par `RawOutcome(segments: [], source: .none)` au lieu d’une erreur distincte.

## 4. ST-035 — Comportement après correction

| Cas | Résultat Core | Cache | Statistiques |
|---|---|---|---|
| 2xx valide avec segments | `FetchOutcome` avec segments normalisés | Positif brut, TTL 7 jours inchangé | `networkOK += 1` |
| 2xx valide sans segment, par exemple `{}` | `FetchOutcome` avec liste vide et source `.network` | **Négatif autorisé**, TTL 24 h inchangé | `emptyResponses += 1` |
| Erreur HTTP, y compris 404/5xx | Throw `IntroDBFetchError.http(status:)` | Aucun | `errors += 1` ; 429 conserve son compteur dédié |
| Erreur réseau ou réponse non HTTP | Throw `IntroDBFetchError.network` | Aucun | `errors += 1` |
| 2xx malformé ou corps HTTP vide | Throw `IntroDBFetchError.decoding` | **Aucun cache négatif** | `errors += 1` et `decodingErrors += 1` |
| `CancellationError` ou `URLError.cancelled` | Throw `IntroDBFetchError.cancelled` | Aucun | Pas d’erreur réseau/décodage incrémentée |
| Cooldown 429 actif | Throw `IntroDBFetchError.coolingDown` | Aucun | Comportement 429 existant conservé |

Autres points :

- `IntroDBClient.fetch` est désormais `async throws`. Un échec n’est plus transformé en faux `RawOutcome` vide dans EnglobeDCore.
- Un `Task.checkCancellation()` est effectué avant le traitement de la réponse et avant toute écriture de cache après décodage.
- Seule une réponse 2xx que `IntroDBDecode.decode` accepte et qui produit réellement une liste vide écrit `isEmpty: true`. Un corps vide, un JSON incompatible ou une erreur de décodage ne l’écrit jamais.
- Un payload non vide dont tous les segments sont rejetés par la validation conserve le comportement existant : cache positif brut et résultat normalisé potentiellement vide, pas de cache négatif.
- La façade TV reste non throwing et retourne son repli visuel existant sans marqueurs en cas d’échec, afin de ne pas modifier le comportement non bloquant du lecteur. Cette valeur de présentation n’alimente jamais le cache et n’est plus produite comme un faux succès par Core.
- Les règles de skip, d’intro/outro, les seuils, les identifiants IntroDB, le lecteur et AetherEngine sont inchangés. Les TTL positif et négatif sont inchangés.

## 5. Fixtures et tests ajoutés ou adaptés — non exécutés

### Nouveau fichier `IntroDBOutcomeTests.swift`

- `IntroDBOutcomeFixtures.segments` : JSON valide avec segments en secondes et millisecondes ; vérifier résultat et cache positif.
- `IntroDBOutcomeFixtures.empty = "{}"` : JSON valide vide ; vérifier cache négatif, hit mémoire sans seconde requête, puis nouvelle requête après 25 h.
- `IntroDBOutcomeFixtures.malformed` : type JSON invalide pour un timestamp ; vérifier throw `.decoding`, statistiques, absence de cache et succès de la requête suivante.
- Corps HTTP 200 vide : vérifier qu’il est distingué du JSON valide `{}` et ne crée aucun cache.
- `URLError.cannotFindHost` : vérifier `.network`, absence de cache et retry ultérieur.
- Acteur `CancellationHTTP` : annulation réelle via `cancelInFlight()` pendant la requête ; vérifier `.cancelled`, absence de cache et absence de fausse statistique d’erreur.
- `URLError.cancelled` : vérifier qu’une annulation URL n’est pas comptée comme une erreur réseau.

### Fichier `IntroDBCacheClientTests.swift` adapté

- Appels `fetch` migrés vers `throws`, y compris la déduplication en vol.
- 500 avec retry : erreur typée, absence de cache puis succès à la requête suivante.
- Ancien test « 404 cached negatively » remplacé par `http404IsNotCachedNegatively`.
- 429 : erreur HTTP puis `.coolingDown`, sans nouvel appel pendant le cooldown ; succès après expiration.
- Retry sur timeout et TTL positif/négatif existant conservés.

**Aucun de ces tests n’a été exécuté et aucun résultat de réussite n’est revendiqué.**

## 6. Contrôles statiques réalisés

- Revue des usages de `preloadVersions`, `VersionSearches`, des préférences, migrations, mocks, appelants IntroDB et écritures `cache.put`.
- Recherche des anciens symboles `empty404`, `source: .none`, `case none` et `try? IntroDBDecode.decode` : aucune occurrence restante dans les sources et tests.
- Revue de tous les appelants de `fetch` après changement de signature.
- `git -c core.whitespace=cr-at-eol diff --check` propre ; aucun marqueur de conflit ; fichiers Swift modifiés sous 500 lignes.
- Revue statique des chemins HTTP, réseau, décodage, annulation, cache et statistiques. Ces contrôles ne constituent ni une compilation ni une exécution des tests.

## 7. Risques et limites

1. **Compilation non vérifiée :** le typage des erreurs, les `async let` throwing, la concurrence des acteurs, les continuations du test d’annulation et l’adaptation de la façade doivent être confirmés par Xcode/SwiftPM.
2. **Anciennes entrées négatives :** une entrée créée par une version antérieure peut rester lisible jusqu’à son expiration de 24 h. Le format historique ne permet pas de distinguer une ancienne erreur d’un vide légitime ; aucune migration destructive n’a été faite. Pour la recette, purger une fois le cache IntroDB via Settings Data ou attendre l’expiration.
3. **Payload vide réel du service :** seul un payload accepté par le décodeur existant et produisant `[]` est considéré comme vide valide. Le contrat réel d’IntroDB pour une absence doit être confirmé pendant la recette ; un autre type JSON échouera sûrement sans cache négatif.
4. **Localisation :** les anciennes chaînes du toggle restent orphelines dans les catalogues, sans consommation UI, en attendant un lot de localisation explicitement autorisé.
5. **Validation device :** le nombre réel de requêtes, l’apparition des marqueurs, l’annulation à la fermeture et les statistiques restent à observer sur Apple TV.

## 8. Recette manuelle préparée — non exécutée

### ST-014

| ID | Scénario | Résultat attendu |
|---|---|---|
| 2C3-01 | Ouvrir Settings Playback | Ni le toggle de preload ni son ancienne note ne sont visibles ; les autres réglages sont inchangés. |
| 2C3-02 | Avec une ancienne préférence activée, ouvrir plusieurs fiches en surveillant les requêtes addons | Aucune recherche de versions anticipée à l’ouverture. |
| 2C3-03 | Ouvrir Versions depuis Play/Choose a version | La recherche normale aboutit aux versions, au vide ou à l’erreur selon la réponse réelle des addons. |
| 2C3-04 | Redémarrer avec l’ancienne clé encore présente dans les préférences | Aucun crash ni erreur de migration ; la clé est ignorée et aucune requête preload n’est émise. |

### ST-035

Commencer après une purge unique de l’ancien cache IntroDB pour écarter les entrées historiques.

| ID | Scénario | Résultat attendu |
|---|---|---|
| 2C3-05 | Réponse 2xx valide avec segments | Marqueurs normalisés affichés ; cache positif réutilisé ; `ok` incrémenté. |
| 2C3-06 | Réponse 2xx valide vide puis même requête avant 24 h | Résultat vide mis en cache négatif ; pas de seconde requête réseau ; `empty` incrémenté une fois. |
| 2C3-07 | Même réponse vide après expiration de 24 h | Nouvelle requête effectuée ; segments obtenus si le service en retourne désormais. |
| 2C3-08 | JSON 2xx malformé puis réponse valide immédiate | `err` et `decode` incrémentés, `empty` non incrémenté ; aucun cache négatif ; les marqueurs apparaissent à la tentative suivante. |
| 2C3-09 | Corps 2xx vide puis JSON valide `{}` | Le corps vide est une erreur de décodage sans cache ; seul `{}` alimente le cache négatif. |
| 2C3-10 | Réponses 404 puis 500 | Erreurs HTTP sans cache négatif ; une tentative ultérieure peut aboutir ; retry 5xx et cooldown 429 conservés. |
| 2C3-11 | Réseau indisponible puis rétablissement | Erreur réseau sans cache négatif ; la requête suivante peut obtenir les marqueurs. |
| 2C3-12 | Fermer le lecteur pendant une requête IntroDB | Annulation sans entrée de cache ; la prochaine ouverture peut relancer la requête. |
| 2C3-13 | Lecture normale avec intros, recaps, credits et chapitres | Règles de skip, seuils, priorité IntroDB/chapitres et comportement AetherEngine inchangés. |

## 9. Compte rendu Git et validation

- Branche de travail : `main`, sans création de branche.
- Aucun commit, push ou merge effectué.
- Aucun build exécuté.
- Aucun test automatisé exécuté.
- Aucune CI ou recette Apple TV exécutée.
- **`git status --short --branch` final :**

```text
## main...origin/main
 M Packages/EnglobeDCore/Sources/EnglobeDCore/IntroDBClient.swift
 M Packages/EnglobeDCore/Sources/EnglobeDCore/IntroDBModels.swift
 M Packages/EnglobeDCore/Tests/EnglobeDCoreTests/IntroDBCacheClientTests.swift
 M TV/Sources/DetailView.swift
 M TV/Sources/IntroDB.swift
 M TV/Sources/SettingsView+Playback.swift
 M TV/Sources/Versions.swift
 M docs/README.md
 M docs/validation.md
?? Packages/EnglobeDCore/Sources/EnglobeDCore/IntroDBFetchError.swift
?? Packages/EnglobeDCore/Tests/EnglobeDCoreTests/IntroDBOutcomeTests.swift
?? docs/audits/stremio-phase-2c-lot-cleanup.md
```
