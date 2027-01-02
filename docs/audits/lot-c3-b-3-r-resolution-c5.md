# LOT C3-B.3-R — Résolution C5, annulation réseau et audit adversarial IPTV

> **Date :** 2 janvier 2027<br>
> **Base :** `main` @ `306186eb89570b2a8040f3e4f8c22b461d6b20c1`<br>
> **Précédent :** LOT C3-B.3 (audit statique, 18 tests ajoutés, aucun code de production modifié)<br>
> **Statut :** corrections implémentées + tests ajoutés, tous `NOT_RUN` (Swift absent du sandbox)<br>
> **Git :** changements locaux non commités, aucun push, aucune branche créée.

---

## 1. Résolution C5 — Contrat de réservation du circuit breaker

### Constat initial (LOT C3-B.3)

`record(sequencedEvent:sequence:)` acceptait une séquence jamais réservée via `reserveEvent()`. Dans `submitLocked` (`AntiBan.swift`), la branche `else` alignait `lastReservedSequence = max(lastReservedSequence, sequence)` et créait une entrée `pending[sequence]`. Un saut de séquence (ex. soumettre `3` sans `1` ni `2`) laissait `pending` non vide indéfiniment, bloquant `allowRequest()` à `false` (`if !pending.isEmpty { return false }`).

### Décision architecturale : Option B — rejet explicite des séquences non réservées

| Option | Description | Verdict |
|---|---|---|
| A. API interne | Rendre `record(sequencedEvent:)` non-public | Rejetée : les tests utilisent `@testable`, la visibilité ne protège pas le contrat |
| **B. Rejet à la soumission** | `guard let current = pending[sequence] else { return }` dans `submitLocked` | **Retenue** : correction minimale, pas de changement de signature publique |
| C. Type opaque | Type de réservation non constructible arbitrairement | Rejetée : refonte d'API disproportionnée pour le bénéfice |

### Correction appliquée

`Packages/IPTVKit/Sources/IPTVKit/AntiBan.swift` — `submitLocked` :

```swift
// Avant :
if let current = pending[sequence] {
    if case .submitted = current { return }
} else {
    lastReservedSequence = max(lastReservedSequence, sequence)  // ← créait le trou
}
// Après :
guard let current = pending[sequence] else { return }  // ← rejette toute séquence non réservée
if case .submitted = current { return }
```

### Invariants garantis après correction

| Invariant | Mécanisme |
|---|---|
| Soumission exige réservation préalable | `guard let current = pending[sequence] else { return }` |
| Pas de double réservation | `reserve()` incrémente sous verrou, chaque séquence n'apparaît qu'une fois dans `pending` |
| Séquence abandonnée non réutilisable | `abandon` → `.submitted(.skip)` → drain → `nextSequence` avance ; resoumission bloquée par `sequence >= nextSequence` |
| Pas de double application | `if case .submitted = current { return }` |
| Séquence invalide ne bloque pas le drain | Rejetée avant d'entrer dans `pending`, aucun effet de bord |
| Livraison hors ordre préservée | Réservation établie l'ordre ; soumission peut arriver dans n'importe quel ordre |
| Événements annulés non appliqués | `.cancelled` → `.submitted(.skip)` dans `submitLocked` |
| Unicité des réservations concurrentes | `NSLock` dans `reserve()` |
| Transitions atomiques | Tout dans `lock.withLock` |
| Pas de nouveau trou à la rejet | `lastReservedSequence` n'est plus modifié dans `submitLocked` |

### Appelants adaptés

| Fichier | Changement |
|---|---|
| `IPTVCircuitBreakerSequencingTests.swift` | 6 tests réécrits : `reserveEvent()` préalable au lieu de numéros arbitraires |
| `IPTVPrefetchPolicyTests.swift` | 2 appels : `reserveEvent()` avant `record` |
| `IPTVPlaybackErrorPolicyTests.swift` | 1 appel (dans `if let`) : `reserveEvent()` ajouté |
| `IPTVCircuitBreakerReservationTests.swift` | Test de documentation C5 remplacé par 5 tests de rejet/contrat |

Le seul appelant de production (`IPTVStore+Breaker.swift:12` → `enqueue()`) réservait déjà systématiquement : **aucun changement requis**.

---

## 2. Audit B — Propagation de l'annulation réseau

### Chaîne d'appel réelle de `playbackURL`

```
IPTVStore+PlayRequest.swift:playbackURL(for:format:)          [TV, @MainActor]
  └── IPTVCatalogService.playbackURL(for:format:)             [IPTVKit, actor]
        ├── .m3u    → return channel.streamURL                 [synchrone, sans réseau]
        └── .xtream → XtreamClient.livePlaybackURL(streamId:format:)
              └── construction d'URL par appending(path:)      [SYNCHRONE, sans réseau]
```

### Constat démonstratif

**`playbackURL` n'effectue aucun appel réseau.** Preuves :

- `XtreamClient.livePlaybackURL(streamId:format:)` (`XtreamClient.swift:179-194`) est `throws -> URL` **synchrone** : il concatène des composants de chemin (`base.appending(path: "live").appending(component: user)...`). Aucun `URLSession`, aucun `await` réseau.
- `IPTVCatalogService.playbackURL` (`IPTVCatalog.swift:209-218`) : le cas `.m3u` retourne `channel.streamURL` (déjà en mémoire) ; le cas `.xtream` appelle la méthode synchrone ci-dessus.
- L'appel réseau réel pour la lecture est effectué par le **moteur AetherEngine** (hors IPTVKit) qui ouvre l'URL du flux.

### Conséquences pour les questions de la mission

| Question | Réponse |
|---|---|
| `Task.cancel()` interrompt-il la requête réseau ? | **Sans objet** : il n'y a pas de requête réseau dans `playbackURL`. La construction d'URL est synchrone et instantanée. |
| Propagation aux tâches enfants | Pas de tâches enfants dans ce chemin. |
| Continuation suspendue | Aucune continuation dans ce chemin. |
| Callback réseau après annulation | Pas de callback réseau dans ce chemin. |
| Résultat obsolète publié | Protégé par les gardes `isCurrentPlayRequest` / `isCurrentOwner` / `Task.isCancelled` dans `buildPlayRequest` (`IPTVStore+PlayRequest.swift:107-127`). |
| Ressources réseau libérées | Aucune ressource réseau allouée dans ce chemin. |
| Erreurs d'annulation comme erreurs métier | `buildPlayRequest` throw `CancellationError()` explicitement ; `IPTVPlaybackErrorPolicy` exclut `CancellationError` (`IPTVPlaybackErrorPolicy.swift:26`). Testé par `playbackCancellationErrorNeverTripsBreaker`. |

### Vrais appels réseau dans IPTVKit (hors chemin `playbackURL`)

Les appels réseau réels utilisent les API async natives de `URLSession` qui **propagent nativement l'annulation de la tâche Swift** (elles throw `CancellationError` sur annulation) :

| Fichier | API | Usage |
|---|---|---|
| `XtreamClient.swift:278` | `session.data(for:)` | API `player_api.php` (auth, catégories, short EPG) |
| `XtreamClient.swift:317` | `session.download(for:)` | Grosses listes JSON, XMLTV |
| `PlaylistLoader.swift:32` | `session.download(for:)` | Playlists M3U |
| `IPTVCatalog+XMLTV.swift:382` | `session.download(for:)` | Guide XMLTV |

Ces API sont `async throws` et respectent la cancellation cooperative de Swift : quand la tâche parente est annulée, `URLSession` interrompt la requête et throw `CancellationError`. **Aucune correction n'est nécessaire** — le mécanisme de propagation existe déjà dans les API utilisées.

### Limites documentées

- Le comportement réseau du **moteur AetherEngine** (qui ouvre réellement le flux IPTV) est hors périmètre IPTVKit et **NOT_VERIFIED**.
- Les tests `URLProtocol` contrôlé pour les chemins `getOnce`/`getJSONArrayOnce` n'ont pas été ajoutés : ils testeraient `URLSession` (API Foundation), pas le code IPTVKit. Les gardes anti-publication obsolète sont testées au niveau des policies.

---

## 3. Audit D2 — IPTVEPGFetchGate

### Analyse de la continuation

```swift
public func acquire() async {
    if inFlight < maxConcurrent { inFlight += 1; return }
    await withCheckedContinuation { continuation in waiters.append(continuation) }
    inFlight += 1
}
public func release() {
    inFlight = max(0, inFlight - 1)
    if !waiters.isEmpty { waiters.removeFirst().resume() }
}
```

### Verdict : défaut NON démontré — gate non modifié

**Preuve que la continuation ne reste pas suspendue indéfiniment dans le codebase actuel :**

1. **Tous les appelants appellent `release()` sur tous les chemins.**
   - `withEPGNetworkSlot` (`IPTVCatalog+EPG.swift:311-323`) : `release()` dans le `do` ET dans le `catch`.
   - `downloadXMLTVFile` (`IPTVCatalog+XMLTV.swift:339-354`) : `release()` après le `switch` ; les fonctions de download (`downloadXtreamXMLTV`, `downloadM3UXMLTV`) catchent **toutes** les erreurs (y compris `CancellationError`) et retournent `nil` — aucun throw entre `acquire()` et `release()`.

2. **Les API `URLSession` async propagent l'annulation** : un holder annulé pendant `body()` reçoit `CancellationError`, qui est catché, et `release()` est appelé.

3. **Pas de double reprise** : le waiter est retiré du tableau avant `resume()` ; `CheckedContinuation` trapperait sur une double reprise — aucun chemin ne le fait.

4. **Un waiter annulé** reste suspendu jusqu'au prochain `release()` (la cancellation ne réveille pas `withCheckedContinuation`), puis consomme brièvement un slot avant de le libérer. C'est une inefficiency mineure, pas une fuite.

### Limites documentées

- Le gate ne gère **pas** l'annulation des waiters : un waiter annulé n'est pas retiré de la file et consomme un slot à son réveil. Si un caller oubliait `release()`, les waiters fuiraient. Tous les callers actuels sont corrects, mais le gate est **fragile** par construction.
- Une évolution future pourrait utiliser `withTaskCancellationHandler` pour retirer les waiters annulés, au prix d'une course à gérer entre annulation et attribution. **Non implémentée** car le défaut n'est pas démontré et la mission interdit de modifier le gate sans preuve.

### Tests ajoutés (`IPTVEPGFetchGateTests.swift`, 6 tests)

Acquisition immédiate, attente du second tugas, restauration de capacité, waiters multiples, waiter annulé (documente le comportement actuel : reprise différée au `release`), releases répétés sans double reprise.

---

## 4. Tests

### Ajoutés dans ce lot (C3-B.3-R)

| Fichier | Tests | Couverture |
|---|---|---|
| `IPTVCircuitBreakerReservationTests.swift` | +5 (27 total) | Rejet non réservé, rejet séquence future, rejet séquence consommée, double abandon, livraison hors ordre réservée |
| `IPTVEPGFetchGateTests.swift` | +6 (nouveau) | Cycle de vie du gate EPG |
| `IPTVCircuitBreakerSequencingTests.swift` | 6 réécrits | Réservation préalable obligatoire |
| `IPTVPrefetchPolicyTests.swift` | 2 adaptés | Réservation préalable |
| `IPTVPlaybackErrorPolicyTests.swift` | 1 adapté | Réservation préalable |

### Couverture des 10 tests obligatoires C5

1. Réservation puis soumission valide → `reserved403IsVisibleToImmediateAllowRequest` ✅
2. Soumission sans réservation → `unreservedSequenceSubmissionIsRejectedAndDoesNotBlockDrain` ✅
3. Séquence future arbitraire → `arbitraryFutureSequenceSubmissionIsRejectedWithoutCreatingHole` ✅
4. Séquence déjà consommée → `consumedSequenceResubmissionIsRejected` ✅
5. Double soumission → `duplicateSubmissionIsIgnored` ✅
6. Double abandon → `doubleAbandonIsSafeAndNextReservationProceeds` ✅
7. Abandon puis nouvelle réservation → `reservedSequencesAreNeverReusedAfterAbandon` ✅
8. Livraison hors ordre réservée → `outOfOrderDeliveryOfReservedSequencesAppliesInReservationOrder` ✅
9. Soumissions concurrentes → `concurrentTasksApplySuccessAndFailureInReservationOrder` + `concurrentReserveEventProducesUniqueSequences` ✅
10. Séquence invalide ne bloque pas → `unreservedSequenceSubmissionIsRejectedAndDoesNotBlockDrain` ✅

### Exécution

- **Tous les tests : `NOT_RUN`** — Swift absent du sandbox Linux.
- `git diff --check` : **exécuté, OK**.
- Scan secrets : **exécuté, zéro occurrence**.
- Vérification lexicale des délimiteurs : **exécutée, OK** sur les 6 fichiers.
- SHA-256 des 5 documents protégés : **IDENTICAL** avant/après.

---

## 5. Risques résiduels

1. **Tests non exécutés** : la correction C5 et les 11 nouveaux tests n'ont pas été compilés ni exécutés. Une erreur de type ou de logique dans les tests est possible.
2. **Fragilité du gate EPG** : l'absence de gestion d'annulation des waiters est documentée mais non corrigée (défaut non démontré).
3. **Moteur AetherEngine** : le comportement réseau réel de la lecture IPTV reste **NOT_VERIFIED** (hors périmètre IPTVKit).
4. **Compteurs `+=` vs `&+=`** : `lastReservedSequence`/`nextSequence` utilisent `+=` (trapping) alors que le reste du codebase utilise `&+=` (wrapping). Risque théorique (2⁶⁴ inatteignable), non corrigé.

---

## 6. REVUE FINALE R2 — LOT C3-B.3-R2

### 6.1 Revue du diff C5

Le diff de production est strictement limité à `submitLocked` (`AntiBan.swift:366-380`) :

```swift
// Avant :
if let current = pending[sequence] {
    if case .submitted = current { return }
} else {
    lastReservedSequence = max(lastReservedSequence, sequence)  // ← trou de séquence
}
// Après :
guard let current = pending[sequence] else { return }            // ← rejet non réservé
if case .submitted = current { return }
```

Vérifié : aucun autre fichier de production modifié par C3-B.3-R. Le correctif RP-29/R1 (`PlayerView+Load.swift`) est indépendant et préservé.

### 6.2 Invariants C5 — reconstruction de la machine d'état

| Invariant | Mécanisme | Preuve | Verdict |
|---|---|---|---|
| Soumission exige réservation | `guard let current = pending[sequence]` — `pending` n'est alimenté que par `reserve()` | `AntiBan.swift:368` | ✅ |
| Pas de double réservation | `lastReservedSequence += 1` sous verrou | `AntiBan.swift:274` | ✅ |
| Abandonné non réutilisable | Drain avance `nextSequence` ; garde `sequence >= nextSequence` | `AntiBan.swift:367,394` | ✅ |
| Pas de double application | `if case .submitted = current { return }` + suppression au drain | `AntiBan.swift:369,393` | ✅ |
| Invalide ne bloque pas le drain | Rejeté avant d'entrer dans `pending` ; aucun effet de bord | `AntiBan.swift:368` | ✅ |
| Hors ordre préservé | `drainLocked` traite depuis `nextSequence` dans l'ordre de réservation | `AntiBan.swift:383-396` | ✅ |
| Annulés sans application métier | `.cancelled` → `.submitted(.skip)` ; `applyLocked(.skip)` = no-op | `AntiBan.swift:371-374,403` | ✅ |
| Unicité des réservations concurrentes | `reserve()` sous `lock.withLock` | `AntiBan.swift:273-279` | ✅ |
| Transitions atomiques | Toutes les mutations sous `lock.withLock` | partout dans `IPTVCircuitBreakerState` | ✅ |
| Pas de nouveau trou au rejet | `lastReservedSequence` n'est plus modifié dans `submitLocked` | diff C5 | ✅ |

**Chemins alternatifs vérifiés** : toutes les écritures dans `pending` sont soit `reserve()` (création légitime), soit des modifications d'entrées existantes (`cancel`, `submitLocked`, `abandon` — toutes gardées par `let current = pending[sequence]`), soit des suppressions (`drainLocked`). **Aucun chemin ne crée une entrée `pending` pour une séquence non réservée après le correctif.**

### 6.3 Audit des appelants

| Appelant | API | Réserve avant ? | Type | Conclusion |
|---|---|---|---|---|
| `IPTVStore+Breaker.swift:12` | `enqueue(event, origin:)` | ✅ (interne à `enqueue`) | **Production** | Protocole respecté |
| `AntiBan.swift:506-514` | `reserveEvent()` + `record(sequencedEvent:)` + `abandonEvent` | ✅ | Production (impl. `enqueue`) | Protocole respecté |
| `XtreamClient.swift` (×12) | `recordFailure` / `recordSuccess` | N/A — **non séquencé** | Production | Hors périmètre C5 (chemin direct, inchangé) |
| `PlaylistLoader.swift` (×8) | `recordFailure` / `recordSuccess` | N/A — **non séquencé** | Production | Hors périmètre C5 |
| `IPTVCatalog+XMLTV.swift` (×3) | `recordFailure` / `recordSuccess` | N/A — **non séquencé** | Production | Hors périmètre C5 |
| 4 fichiers de tests IPTVKit | `reserveEvent` + `record(sequencedEvent:)` | ✅ (adaptés en C3-B.3-R) | Tests | Conformes |

**Aucun appelant de production ne soumet de séquence arbitraire.** Le seul appelant séquencé de production (`IPTVStore+Breaker.swift`) passe par `enqueue()` qui réserve systématiquement.

**Chemins non séquencés** (`recordSuccess`/`recordFailure` → `state.recordSuccess()`/`state.recordFailure()`, `AntiBan.swift:475,526`) : ils modifient l'état du breaker directement sous verrou, **sans passer par `submitLocked`/`pending`/`drainLocked`**. Le correctif C5 ne les affecte pas.

### 6.4 Revue adversariale des tests — comptes exacts

**Total IPTVKit : 206 tests** répartis sur 22 fichiers (2 fichiers de mesures à 0 `@Test` — benchmarks).

| Origine | Fichier | Nombre | Détail |
|---|---|---|---|
| Pré-existant (R6/C2) | `IPTVCircuitBreakerReservationTests.swift` | 18 | Inchangés |
| Ajoutés C3-B.3 | `IPTVCircuitBreakerReservationTests.swift` | +5 | Concurrence reserve, abandon drainé, non-réutilisation, doc C5, cancel→skip |
| Ajoutés C3-B.3 | `IPTVPlaybackErrorPolicyTests.swift` (nouveau) | +13 | Politique d'erreur playback |
| Modifiés C3-B.3-R | `IPTVCircuitBreakerReservationTests.swift` | 1 remplacés + 4 ajoutés | Rejet non réservé, trou de séquence, séquence consommée, double abandon, hors ordre réservé |
| Adaptés C3-B.3-R | `IPTVCircuitBreakerSequencingTests.swift` | 6 | Réservation préalable ajoutée |
| Adaptés C3-B.3-R | `IPTVPrefetchPolicyTests.swift` | 2 sites d'appel | `reserveEvent()` avant `record` |
| Adaptés C3-B.3-R | `IPTVPlaybackErrorPolicyTests.swift` | 1 site d'appel | `reserveEvent()` dans le `if let` |
| Ajoutés C3-B.3-R | `IPTVEPGFetchGateTests.swift` (nouveau) | +6 | Cycle de vie du gate EPG |

**Bilan C3-B.3 + C3-B.3-R** : 13 + 5 + 4 + 6 = **28 tests nouveaux**, 6 + 2 + 1 = **9 tests/call-sites adaptés**, 1 test remplacé. Aucun test supprimé. Aucun test déplacé ou renommé sans raison.

**Revue adversariale des tests clés** :
- `arbitraryFutureSequenceSubmissionIsRejectedWithoutCreatingHole` : trace vérifiée — soumissions 3/1/2 rejetées, `allowRequest == true`, puis `reserveEvent()` retourne 1 et 2 (compteur non corrompu), puis le flux normal fonctionne. **Double vérification** : rejet ET absence de trou.
- `unreservedSequenceSubmissionIsRejectedAndDoesNotBlockDrain` : soumission 999 rejetée, `allowRequest == true`, `reserveEvent()` retourne 1. **Pas de fausse garantie** — le test échouerait si le rejet laissait un résidu dans `pending`.
- `consumedSequenceResubmissionIsRejected` : resoumission d'une séquence drainée bloquée par `sequence >= nextSequence`. Correct.
- `gateCancelledWaiterStillResumesAndReleasesAfterGateRelease` : **documente exactement** le comportement connu du gate (waiter annulé repris au `release` suivant, pas de fuite permanente avec les appelants actuels). Ne prétend pas à une garantie runtime.

**Limite** : tous ces tests sont **NOT_RUN** — leur correction syntaxique et logique est vérifiée statiquement (traces manuelle + vérifications lexicales), pas par exécution.

### 6.5 Non-régression

| Composant | Vérification | Résultat |
|---|---|---|
| Chemins non séquencés (`recordSuccess`/`recordFailure`) | Appellent `state.recordSuccess()`/`state.recordFailure()` directement — ne passent pas par `submitLocked` | ✅ Inchangés |
| `enqueue()` | Réserve (`:506`) avant de soumettre (`:510`) ; annulation → `cancelEvent` + `abandonEvent` | ✅ Protocole intact |
| `IPTVStore+Breaker.swift` | Seul appelant séquencé de production, via `enqueue()` | ✅ Compatible |
| `IPTVPlaybackErrorPolicy` / `IPTVPrefetchPolicy` | Policies pures — produisent des événements, ne soumettent pas | ✅ Inchangées |
| `IPTVEPGFetchGate` | Non modifié par C5 | ✅ Inchangé |
| `IPTVPlaybackLease` | Non modifié par C5 | ✅ Inchangé |
| Zap / reconnexion | Utilisent le breaker via `IPTVStore+Breaker` | ✅ Compatibles |
| RP-29/R1 (`PlayerView+Load.swift`) | Fichier distinct, indépendant | ✅ Préservé |

### 6.6 Validation CI

# **CI_NOT_DISPATCHABLE_WITHOUT_COMMIT**

| Élément | Constat |
|---|---|
| Correctif C5 | Uniquement dans le **working tree** (non commité) sur baseline `306186e` |
| Runs CI précédents | SHAs `5378b6c…` (cancelled/failure) et `3705e9b…` (success) — **aucun ne correspond à `306186e`** ni ne contient C5 |
| Bitrise précédent (`cb5b6db`) | SHA différent de `306186e` — **ne prouve pas** la compilabilité de C5 |
| Workflows disponibles | `build-ipa.yml` (workflow_dispatch, runner `xcode-27`) + `bitrise.yml` |
| Déclenchement possible | **Non** — les workflows clonent le remote ; le working tree n'y est pas présent ; commit/push interdits par la mission |

**Aucune validation CI ne peut être revendiquée pour le correctif C5.** Le run « success » `52404510350` a compilé le SHA `3705e9b…` qui ne contient pas C5.

### 6.7 Limites restantes

1. **Compilation et tests NOT_RUN** — la correction C5 et les 28 tests nouveaux ne sont pas validés par exécution.
2. **CI non dispatchable** sans commit (interdit par la mission).
3. **Fragilité du gate EPG** documentée (waiter annulé) — non corrigée, défaut non démontré.
4. **Compteurs `+=` vs `&+=`** — risque théorique, non corrigé.
5. **Moteur AetherEngine** — NOT_VERIFIED.
