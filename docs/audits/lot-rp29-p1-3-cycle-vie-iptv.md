# LOT RP-29/P1-3 — Audit approfondi du cycle de vie IPTV et des transitions de lecture

> **Date :** 2 janvier 2027<br>
> **Base :** `main` @ `306186eb89570b2a8040f3e4f8c22b461d6b20c1`<br>
> **Précédent :** LOT C3-B.3-R (résolution C5, tests ajoutés, `NOT_RUN`)<br>
> **Statut :** audit statique approfondi — **aucun code de production modifié**, aucun test ajouté<br>
> **Git :** aucun changement par rapport à l'état C3-B.3-R, aucun commit, aucun push.

---

## 1. Cartographie du cycle de vie IPTV

### Responsabilités TV vs IPTVKit vs EnglobeDCore

| Couche | Responsabilité | Fichiers clés |
|---|---|---|
| **TV** (`@MainActor`) | Orchestration UI, `PlayerModel`, tâches de lecture, générations moteur, gates Combine | `PlayerView+*.swift`, `PlayerScreen+*.swift`, `IPTVStore+*.swift`, `PlayFlow.swift` |
| **IPTVKit** (actors/structs) | Leases, barriere anti-ban, circuit breaker, construction d'URL, catalogue, EPG | `IPTVPlaybackLease.swift`, `AntiBan.swift`, `IPTVCatalog.swift`, `XtreamClient.swift` |
| **EnglobeDCore** (pures) | Politiques de reconnexion, stabilité, gates d'événements, zap turn | `LiveReconnectPolicy.swift`, `LivePlaybackPolicy.swift`, `PlaybackSessionEventGate.swift`, `IPTVZapTurn.swift` |

### Chaîne d'appel — démarrage de lecture IPTV

```
PlayFlow.playStraight (PlayFlow.swift:311)
  → IPTVStore.makePlayRequest (IPTVStore+PlayRequest.swift:48)
    → makePlayRequestResolutionID() → UUID (ligne 61)
    → makePlaybackOwner() → Owner monotone (IPTVStore+Playback.swift:9)
    → beginPlayback(owner:providerId:) (IPTVStore+Playback.swift:130)
      → lease.begin() → .needsOpen/.transfer/.replace (IPTVPlaybackLease.swift:40)
      → breaker.allowRequest() (AntiBan.swift:460)
      → barrier.open() dans boucle d'attente (ligne 175)
      → lease.didOpen() (ligne 180)
    → buildPlayRequest() (IPTVStore+PlayRequest.swift:134)
      → playbackURL() → IPTVCatalogService.playbackURL (IPTVCatalog.swift:209)
        → M3U: channel.streamURL (synchrone, sans réseau)
        → Xtream: XtreamClient.livePlaybackURL (XtreamClient.swift:179, SYNCHRONE)
    → PlayRequest avec iptvPlaybackOwner
  → PlayerModel.start() → beginLoad() (PlayerView+Load.swift:121)
    → advanceLoadGeneration() (PlayerView+Scrub.swift:184)
    → observePlayback(generation:) → gates Combine (PlayerView+Lifecycle.swift:36)
    → armStartupTimeout() (PlayerView+Recovery.swift:14)
    → engine.load() (AetherEngine — hors périmètre)
```

### Chaîne d'appel — zapping

```
PlayerScreen+Zap.queueChannelChange (ligne 52)
  → zapTurn.press() → generation+1 (IPTVZapTurn.swift:28)
  → cancelZapWork() → annule prefetch/debounce/EPG (ligne 98)
  → zapPrefetchTask = Task { resolvePlayRequest } (ligne 73)
  → zapDebounceTask = Task { sleep(400ms) → commitChannelChange } (ligne 82)
    → commitChannelChange (ligne 107)
      → makePlayRequest(for:prefetched:) (ligne 132)
      → noteZapSlot(token:owner:) (ligne 174)
      → switchLiveChannel(to:) ou start(request)
```

### Chaîne d'appel — reconnexion mid-stream

```
engine.$state .ended/.error (PlayerView+Lifecycle.swift:57-89)
  → recoveryTask = Task { failOrRecoverLive } (ligne 66/82)
    → failOrRecoverLive (PlayerView+Live.swift:200)
      → guard recoveryGeneration != generation (ligne 203)
      → livePlaybackEstablished ?
        → reconnectLiveAfterCutoff (ligne 337)
          → while isCurrentLiveRecovery (ligne 355)
            → LiveReconnectPolicy.decide (EnglobeDCore)
            → .giveUp → handleStreamOpenFailure
            → .retry(delay,format) → sleep → switchLiveURLForReconnect (ligne 440)
              → IPTVStore.reconnectPlaybackURL (IPTVStore+Playback.swift:460)
              → switchLiveURL (PlayerView+Load.swift:309)
        → retryAfterMaxConnectionsIfNeeded (IPTVStore+Playback.swift:297)
        → hlsFallbackURL (IPTVStore+Playback.swift:400)
        → handleStreamOpenFailure (terminal)
```

### Identifiants de génération (5 systèmes indépendants)

| Génération | Type | Propriétaire | Rôle |
|---|---|---|---|
| `loadGeneration` | `UInt64` `&+=` | `PlayerModel` | Invalide les callbacks moteur obsolètes |
| `Owner.rawValue` | `UInt64` `&+=` | `IPTVPlaybackOwnerGenerator` | Identité monotone du lease IPTV |
| `resolutionID` | `UUID` | `IPTVStore` | Identité de la requête de lecture |
| `zapTurn.generation` | `UInt64` `&+` | `PlayerScreen` | Debounce zapping |
| `playGeneration` | `UInt64` `&+=` | `PlayFlow` | Anti-obsolescence play straight |
| Séquences breaker | `UInt64` `+=` | `IPTVCircuitBreakerState` | Ordre d'application des événements |

---

## 2. Audit leases et zapping — 10 scénarios

| # | Scénario | Protection | Preuve | Verdict |
|---|---|---|---|---|
| 1 | Zap A→B | `.transfer` même provider, `.replace` sinon | `IPTVPlaybackLease.swift:40-65` | **Correct statiquement** |
| 2 | Zap A→B→C avant fin B | `zapTurn.isCurrent(tokenB)` faux → commit B avorté | `PlayerScreen+Zap.swift:108` | **Correct statiquement** |
| 3 | Annulation B pendant acquisition | `Task.isCancelled` dans boucle `beginPlayback` | `IPTVStore+Playback.swift:165-169` | **Correct statiquement** |
| 4 | Transfert lease pendant reconnexion | `advanceLoadGeneration()` → `isCurrentLiveRecovery` faux | `PlayerView+Live.swift:14,349` | **Correct statiquement** |
| 5 | Arrêt pendant reconnexion | `stop()` → `advanceLoadGeneration()` + `recoveryTask?.cancel()` + `endPlayback(owner:)` | `PlayerView+Lifecycle.swift:245-261` | **Correct statiquement** |
| 6 | Changement provider pendant lecture | `tearDownCatalog` → `endCurrentPlayback()` + `invalidatePlaybackOwners()` | `IPTVStore+Providers.swift:274-280` | **Correct statiquement** |
| 7 | Réutilisation ancien owner | `currentOwner.rawValue > owner.rawValue` → `.superseded` | `IPTVPlaybackLease.swift:42` | **Correct statiquement** |
| 8 | Réponse tardive ancien owner | Double garde `isCurrentOwner` + `isLatestPlaybackOwner` | `IPTVStore+Playback.swift:23-30` | **Correct statiquement** |
| 9 | Deux demandes même canal | `@MainActor` sérialise ; second `makePlaybackOwner()` invalide le premier | `IPTVStore+Playback.swift:9-14` | **Correct statiquement** |
| 10 | Nouvelle lecture pendant libération | `releasePlayback` synchrone sur `@MainActor` | `IPTVStore+Playback.swift:106-122` | **Correct statiquement** |

**Invariants vérifiés :** ancien owner ne libère jamais le nouveau (comparaison monotone) ; résultat obsolète jamais publié (double garde) ; générations monotones (`&+=`) ; acquisition avec owner identifiable ; libération idempotente (`end` no-op si owner différent) ; opérations annulées ne modifient pas l'état récent (gardes après chaque `await`).

---

## 3. Audit reconnexion et retry

### Machine à états `LiveReconnectPolicy`

| Paramètre | Valeur | Preuve |
|---|---|---|
| Max tentatives | 4 | `LiveReconnectPolicy.swift:20` |
| Délais | [1, 2, 4, 8] s | `LiveReconnectPolicy.swift:23` |
| Reset après stabilité | 30 s | `LiveReconnectPolicy.swift:22` |
| Ban signal (429/509/403/max-conn) | `.giveUp` immédiat | `LiveReconnectPolicy.swift:43` |
| Hors ligne | `.retry(after: 0)` sans consommer | `LiveReconnectPolicy.swift:52-54` |
| Format `.auto` | HLS à partir de la 3ᵉ tentative | `LiveReconnectPolicy.swift:59-64` |

### Prévention des retries concurrents

- `failOrRecoverLive` : `if recoveryGeneration == generation { return }` (`PlayerView+Live.swift:203`)
- `recoveryTask?.cancel()` avant chaque nouvelle création
- `isCurrentLiveRecovery` revérifié dans la boucle `while` et après chaque `await`

### Max-connections

- **Startup** (pas encore établi) : `retryAfterMaxConnectionsIfNeeded` — 1 seule reprise après 3 s (`IPTVMaxConnectionRetry`)
- **Établi** : `LiveReconnectPolicy.decide` avec `banSignal: true` → `.giveUp` immédiat (pas de retry anti-ban)

**Comportement correct statiquement** : les décisions anti-ban ne provoquent pas de retries contradictoires.

### Finding R1 — `recoveryTask` jamais réinitialisé après complétion (risque plausible)

**Preuve :**
- `recoveryTask` assigné dans 4 endroits : `PlayerView+Live.swift:324`, `PlayerView+Lifecycle.swift:66,82`, `PlayerView+YouTube.swift:46`
- `recoveryTask = nil` seulement dans 2 endroits : `PlayerView+Lifecycle.swift:125` (`liveResumeClamped` `.stall`/`.outage`), `PlayerView+Load.swift:118` (cleanup load obsolète)
- `beginLoad` (`PlayerView+Load.swift:121-180`) ne réinitialise PAS `recoveryTask`
- `armStallWatchdog` exige `recoveryTask == nil` (`PlayerView+Live.swift:295`)

**Scénario :** 1er stall → recovery → `switchLiveURL` → `beginLoad` → 2e stall → `armStallWatchdog` bloqué par `recoveryTask != nil` (référence à une tâche complétée).

**Classification initiale (lot RP-29/P1-3) :** risque plausible, non corrigé.

---

## RÉSOLUTION R1 — LOT RP-29/P1-3-R : **CONFIRMED_DEFECT → CORRIGÉ**

### Décision

**CONFIRMED_DEFECT.** L'analyse statique exhaustive démontre que `recoveryTask` n'est jamais remis à `nil` dans le flux normal post-recovery, et que `armStallWatchdog` (`PlayerView+Live.swift:295`) exige `recoveryTask == nil`. Le stall watchdog proactif ne peut donc plus jamais s'armer après la première recovery, pour toute la durée de vie du `PlayerModel`.

### Preuve du défaut (chaîne statique)

1. Recovery créée → `recoveryTask = Task { failOrRecoverLive }` (NON-NIL)
2. Recovery réussie → `switchLiveURL` → `beginLoad` (`PlayerView+Load.swift:121`)
3. `beginLoad` avance la génération et recrée tout **sans toucher `recoveryTask`**
4. Recovery task se termine → référence à tâche terminée conservée (NON-NIL)
5. Nouveau stall → `armStallWatchdog()` → garde `recoveryTask == nil` **échoue** → return précoce
6. Watchdog jamais réarmé

Seuls 2 chemins remettaient `recoveryTask = nil` : `liveResumeClamped` `.stall`/`.outage` (`PlayerView+Lifecycle.swift:125`, signal moteur réactif non systématique) et cleanup de load obsolète (`PlayerView+Load.swift:118`, ne concerne pas le flux courant).

### Correction appliquée

**`TV/Sources/PlayerView+Load.swift`** — dans `beginLoad`, après `advanceLoadGeneration()` :

```swift
let generation = advanceLoadGeneration()
recoveryTask = nil  // ← ajout
let loadGate = makePlaybackEventGate(generation: generation, requiresCommit: false)
```

### Justification de sûreté

| Préoccupation | Preuve de sûreté |
|---|---|
| Auto-annulation (beginLoad appelé depuis la recovery) | Pas de `.cancel()` — seul le référence est libérée ; la tâche courante achève normalement |
| Ancienne recovery effaçant une nouvelle | Nil synchrone sur `@MainActor`, génération avancée AVANT le nil ; une recovery task ne contient aucun code de remise à nil |
| Recovery encore active masquée | `beginLoad` avance TOUJOURS la génération → toute recovery antérieure est obsolète par ses propres gardes (`generation == loadGeneration`) |
| Double armement du watchdog | `armStallWatchdog` annule `stallWatch` en entrée + double garde `recoveryTask == nil` (ligne 295 ET 312) — inchangé |
| Chemins terminaux (`.giveUp`) | `failure` setté → `shouldArmStallWatchdog` bloque de toute façon par `hasFailure` — pas de régression |
| `stop()` / `prepareLiveChannelSwitch` | Leur `recoveryTask?.cancel()` est inchangé ; le nil dans `beginLoad` est additif |

### Revue adversariale (8 scénarios)

Course entre recoveries ✅ · nil tardif ✅ · watchdog prématuré ✅ · watchdog jamais réarmé (corrigé) ✅ · tâche conservée après terme (corrigé) ✅ · régression stop/remplacement ✅ · beginLoad pendant recovery même génération (impossible — génération toujours avancée) ✅ · chemin YouTube (bénéficie aussi du fix) ✅

### Tests

**Aucun test ajouté** : `PlayerModel` appartient à la cible TV qui n'a pas de cible de tests dans ce projet. La correction est une ligne dans un fichier de la cible application. Compilation : **NOT_RUN**. Comportement runtime : **NOT_VERIFIED** (nécessite Apple TV ou toolchain avec cible de tests TV).

---

## REVUE ADVERSARIALE R2 — LOT RP-29/P1-3-R2 : **SAFE_STATICALLY**

### Question

Le correctif `recoveryTask = nil` dans `beginLoad` crée-t-il une course entre ancienne recovery, nouvelle recovery et nouveau chargement ?

### Méthode

Traçage exhaustif de chaque instruction exécutée après le retour de `beginLoad` dans la chaîne `failOrRecoverLive` → `reconnectLiveAfterCutoff` → `switchLiveURLForReconnect` → `switchLiveURL` → `beginLoad`, et vérification de la garde de génération à **chaque** point de reprise après suspension.

### Conclusions

**1. Continuations post-`beginLoad`** : chaque niveau de la pile recovery n'exécute que `return` après le retour de `beginLoad` — aucune mutation d'état, aucune touche à `recoveryTask`/`failure`/`loadGeneration`. Preuves : `PlayerView+Load.swift:313-322`, `PlayerView+Live.swift:461-462, 425-432, 233-239, 258-259, 280-281`.

**2. Gardes à chaque reprise après `await`** (règle « la génération ne rend pas automatiquement une tâche obsolète ») :

| Reprise après | Garde | Preuve |
|---|---|---|
| `captureZapFreezeFrame` | `isCurrentLiveRecovery` | `Live.swift:346` |
| `Task.sleep(delay)` | `isCurrentLiveRecovery` | `Live.swift:403` |
| `waitUntilNetworkOnline` | `isCurrentLiveRecovery` (interne + appelant) | `Live.swift:470, 410, 418` |
| `reconnectPlaybackURL` (dans `switchLiveURLForReconnect`) | `isCurrentLiveRecovery` | `Live.swift:449` |
| `retryAfterMaxConnectionsIfNeeded` | `generation == loadGeneration` + owner + acquisition | `Live.swift:246-250` |
| `hlsFallbackURL` | annulation + stopped + génération + owner | `Live.swift:273-275` |

`isCurrentLiveRecovery` (`Live.swift:348-353`) combine génération + owner + `Task.isCancelled` + `isCurrentOwner` IPTVStore.

**3. Scénario A (watchdog → A → beginLoad → B)** : la fenêtre `recoveryTask == nil` avec A active (T11-T14) est **entièrement synchrone sur `@MainActor`** — `beginLoad` ne suspend pas avant `loadTask`, les retours post-`beginLoad` sont synchrones. Aucun publisher Combine ne peut s'y interleaver. A n'exécute que des `return` dans cette fenêtre.

**4. Scénario B (lecture indépendante pendant A)** : A reprend après suspension → `isCurrentLiveRecovery(gen N)` échoue (gen N+1) → return immédiat. A ne touche ni taskB ni l'état de la nouvelle génération.

**5. Scénario C (annulation/remplacement)** : `stop()`, `prepareLiveChannelSwitch`, remplacement live — tous avancent la génération ET/ou annulent ; les gardes à chaque reprise font sortir A proprement.

**6. Distinction `recoveryTask == nil` ≠ recovery inactive** : la fenêtre où les deux coexistent est synchrone et inoffensive (retours uniquement). Le double garde du watchdog (`:295` armement + `:312` fire) empêche toute recovery concurrente.

**7. Watchdog** : réarmable après recovery (fix) ✅ · pas de double armement (`stallWatch?.cancel()` en entrée) ✅ · recovery active bloque (double garde) ✅ · nouvelle génération = nouveau cycle (`observePlayback(newGen)`) ✅.

**Réserve pré-existante (hors fix)** : `finished = false` dans `reconnectLiveAfterCutoff:344` sans garde propre — atteignable uniquement depuis `failOrRecoverLive` après garde de génération **sans `await` intermédiaire** ; sûr statiquement.

### Décision : **SAFE_STATICALLY** — aucun code modifié dans R2.

Compilation : **NOT_RUN**. Comportement Apple TV : **NOT_VERIFIED**.

---

## 4. Audit fallback TS/HLS

### Chemins de fallback

| Chemin | Déclencheur | Mécanisme | Preuve |
|---|---|---|---|
| Probe startup | Timeout `formatProbeSeconds` sans démarrage | `hlsFallbackURL` → `commitLiveFormatHLS` → `switchLiveURL` | `PlayerView+Recovery.swift:30-55` |
| Échec ouverture | Erreur avant `livePlaybackEstablished` | `retryAfterMaxConnections` puis `hlsFallbackURL` | `PlayerView+Live.swift:230-270` |
| Reconnexion `.auto` | 3ᵉ tentative de reconnexion | `LiveReconnectPolicy.resolvedFormat` → `.hls` | `LiveReconnectPolicy.swift:63` |
| Fallback natif HLS | Erreur de compatibilité ingest | `LiveHLSFallbackPolicy.shouldFallback` | `PlayerView+Live.swift:160-180` |

### Système de claim

- `liveFallbackClaimed` : empêche la double construction d'URL (`IPTVStore+Playback.swift:412`)
- `liveDidFallback` : marque le fallback comme consommé (`:439`)
- `commitLiveFormatHLS(owner:)` : guardé par `isCurrentOwner` (`:435-442`)
- `releaseLiveFormatClaim(owner:)` : libère si non commité (`:445-448`)
- Reset dans `prepareLiveFormat` et `reopenPlayback` à chaque nouvelle requête

### Finding F1 — `liveFallbackClaimed` non libéré si owner invalidé pendant `await` (mineur)

**Preuve :** `IPTVStore+Playback.swift:420-433` — si le guard `isCurrentOwner(owner)` à la ligne 423 échoue après `await service.playbackURL`, la fonction retourne `nil` sans remettre `liveFallbackClaimed = false`.

**Classification initiale (lot RP-29/P1-3) :** risque plausible mineur, non corrigé.

---

## RÉSOLUTION F1 — LOT RP-29/P1-4 : **ÉTAT RÉSIDUEL SANS IMPACT — AUCUNE CORRECTION**

### Décision

**Pas un défaut fonctionnel.** L'analyse exhaustive démontre qu'aucun chemin réel ne consomme le claim résiduel pour produire un effet observable négatif. Conformément à la règle de mission (« ne modifier le code que si un impact concret est démontré »), **aucun code modifié**.

### Preuve d'absence d'impact

**1. Seul consommateur bloquant** : la garde `!liveFallbackClaimed` dans `hlsFallbackURL` (`IPTVStore+Playback.swift:412`).

**2. Cette garde est précédée de la garde d'entrée** `guard let owner, isCurrentOwner(owner), lease.holdsSlot else { return nil }` (`:400`). Dans le scénario F1, l'owner est **invalidé** pendant l'await — c'est précisément ce qui fait échouer `:423`. Tout appel ultérieur du même owner échoue donc à `:400` **avant** d'atteindre `:412`. Le claim résiduel est inobservable.

**3. Aucun chemin ne met `lease.holdsSlot = false` sans invalider l'owner** (examen exhaustif de `IPTVPlaybackLease` : `end` → owner nil ; `begin .replace` → nouvel owner ; `didOpen` → `holdsSlot = true`). Le cas `isCurrentOwner == true && holdsSlot == false` est inatteignable.

**4. Reset systématique à chaque nouvelle lecture** : `prepareLiveFormat` (`IPTVStore+PlayRequest.swift:315`) et `reopenPlayback` (`IPTVStore+Playback.swift:268`) remettent le claim à `false`. Tout nouvel owner démarre avec un claim propre.

**5. Concurrence** : `IPTVStore` est `@MainActor` — tous les accès au claim sont sérialisés.

### Pourquoi ne pas « corriger par prudence »

Ajouter une libération inconditionnelle avant le `return nil` de `:423` serait :
1. **Inutile** — aucun consommateur accessible (preuves 1-4 ci-dessus) ;
2. **Risqué** — un ancien owner reprenant après une nouvelle lecture pourrait effacer le claim du **nouvel** owner. Les libérations existantes (`:431` dans le `catch`, `:445` dans `releaseLiveFormatClaim`) sont délibérément conditionnées par `isCurrentOwner(owner)` pour éviter exactement cela. Le reset global n'a lieu que dans les points d'entrée de nouvelle lecture où il est légitime.

### Matrice des 10 scénarios ( Résumé)

| # | Scénario | Issue du claim |
|---|---|---|
| 1 | Fallback réussi | Conservé volontairement — `liveDidFallback` prend le relais anti-boucle (`:439`) |
| 2 | Fallback refusé (guards amont) | Jamais acquis (return avant `:420`) |
| 3 | Owner invalidé pendant await (F1) | Résiduel — inobservable (garde `:400` bloque avant `:412`) |
| 4 | Stop pendant fallback | Résiduel — lecture terminée, reset à la suivante |
| 5 | Nouvelle lecture pendant fallback | Reset par `prepareLiveFormat` (`:315`) |
| 6 | Changement de chaîne | Reset par le nouveau `makePlayRequest` |
| 7 | Changement de provider | Reset après `tearDownCatalog` + nouveau `makePlayRequest` |
| 8 | Deux demandes rapprochées | Claim protège — garde `:412` bloque le 2ᵉ |
| 9 | Ancien fallback reprend après nouveau playback | Sort par `:423` ; claim déjà reset (`:315`) |
| 10 | Fallback puis nouvelle interruption | `liveDidFallback` bloque (`:412`) → anti-boucle préservé |

### Revue adversariale

Course entre fallbacks ✅ (claim setté synchrone avant await) · ancien/nouvel owner ✅ (`:400` + reset) · invalidation pendant await ✅ (résiduel inobservable) · arrêt pendant fallback ✅ · nouvelle lecture ✅ · pas de libération prématurée ✅ (libérations conditionnées par owner) · pas de fallback récursif ✅ (`liveDidFallback` + `LiveReconnectPolicy`) · interaction R1 ✅ (indépendants : `recoveryTask` vs claim store).

### Tests

Invariants non extractibles en policy pure sans refonte (claim lié au lease et aux services dans `IPTVStore` `@MainActor`). Cible de tests TV inexistante. Compilation : **NOT_RUN**. Runtime : **NOT_VERIFIED**.

### Comportements impossibles à démontrer sans AetherEngine

- La transition effective TS→HLS dans le moteur
- Le nettoyage de l'ancien lecteur lors de `switchLiveURL`
- La détection du type de flux par le moteur
- Le comportement de `engine.stop()` / `engine.load()`

---

## 5. Audit changement de provider

### Ordre des opérations dans `tearDownCatalog` (`IPTVStore+Providers.swift:247-283`)

1. `cancelRevalidation()` — annulation des travaux obsolètes (ligne 249)
2. `invalidatePlayRequestPrefetch()` — invalidation prefetch (ligne 250)
3. Effacement de l'état catalogue (lignes 251-265)
4. Si `!preservesLease` :
   - `endCurrentPlayback()` — libération du lease courant (ligne 274)
   - `invalidatePlaybackOwners()` — nouvel owner invalide les anciens (ligne 275)
   - Reset barrières/breakers/lease (lignes 276-281)

### Analyse des scénarios

| Scénario | Comportement | Verdict |
|---|---|---|
| Lecture active | `endCurrentPlayback()` libère le lease, `invalidatePlaybackOwners()` invalide | **Correct statiquement** |
| Retry/reconnexion en cours | `advanceLoadGeneration()` dans `beginLoad` invalide ; guards `isCurrentOwner` échouent | **Correct statiquement** |
| Zap pending | `invalidatePlayRequestPrefetch()` + nouveau owner | **Correct statiquement** |
| Préchargement | `invalidatePlayRequestPrefetch()` met `latestPlayRequestPrefetchResolutionID = nil` | **Correct statiquement** |
| Requête réseau suspendue | L'ancien `IPTVCatalogService` est déréférencé (`services = [:]`) ; son résultat ne peut plus atteindre le store | **Correct statiquement** |
| Ancien résultat réseau tardif | Guards `isCurrentOwner`/`isCurrentPlayRequest` échouent | **Correct statiquement** |

**Ordre démontré :** invalidation → annulation → libération → publication. L'ordre est respecté dans `tearDownCatalog`.

---

## 6. Matrice risques et couverture de tests

| Scénario | Protection existante | Test existant | Risque | Validation |
|---|---|---|---|---|
| Zap A→B→C | `IPTVZapTurn` + owners monotones | `IPTVZapTurnTests.swift`, `zappingAtoCRejectsCancelledOwners` | Faible | Statique OK / NOT_RUN |
| Ancien owner libère nouveau | Comparaison monotone `rawValue` | `staleOwnerCannotReleaseTransferredLease` | Faible | Statique OK / NOT_RUN |
| Double soumission breaker | `if case .submitted { return }` | `duplicateSubmissionIsIgnored` | Faible | Statique OK / NOT_RUN |
| Soumission sans réservation | `guard pending[seq]` (C5) | `unreservedSequenceSubmissionIsRejected...` | Faible | Statique OK / NOT_RUN |
| Livraison hors ordre | Séquences réservées + drain ordonné | `outOfOrderDeliveryOfReservedSequences...` | Faible | Statique OK / NOT_RUN |
| Reconnexion max retries | `LiveReconnectPolicy.maxAttempts = 4` | `LiveReconnectPolicyTests.swift` (5 tests) | Faible | Statique OK / NOT_RUN |
| Ban → pas de retry | `decide` retourne `.giveUp` | `liveReconnectBanNeverRetries` | Faible | Statique OK / NOT_RUN |
| Offline → attente | `.retry(after: 0)` sans consommer | `liveReconnectOfflineWaitsWithoutGiveUp` | Faible | Statique OK / NOT_RUN |
| Fallback TS→HLS | Claim system + guards owner | `IPTVFormatFallbackTests.swift`, `LiveHLSFallbackPolicyTests.swift` | Faible | Statique OK / NOT_RUN |
| **Stall watchdog après recovery** | `guard recoveryTask == nil` + `recoveryTask = nil` dans `beginLoad` (fix RP-29/P1-3-R) | **Aucun test** (TV target, pas de cible de tests) | **R1 — CONFIRMED_DEFECT, corrigé statiquement** | **NOT_RUN / NOT_VERIFIED** |
| **Claim fallback non libéré** | Reset à la requête suivante | **Aucun test dédié** | **F1 — risque mineur** | **NOT_VERIFIED** |
| Changement provider | `tearDownCatalog` ordonné | `providerChangeClosesOnlyPreviousProvider` | Faible | Statique OK / NOT_RUN |
| Annulation réseau | `URLSession` async natif | N/A (API Foundation) | Faible | NOT_VERIFIED (AetherEngine) |
| Callbacks moteur obsolètes | `PlaybackSessionEventGate` | `PlaybackSessionEventGateTests.swift` (11 tests) | Faible | Statique OK / NOT_RUN |

### Lacunes de couverture identifiées

1. **R1 (stall watchdog)** : aucun test possible sans cible de tests TV. Le comportement dépend de l'intégration `PlayerModel` ↔ AetherEngine.
2. **F1 (claim fallback)** : testable au niveau `IPTVStore` mais nécessite une cible de tests TV (inexistante).
3. **Intégration AetherEngine** : tous les comportements moteur sont **NOT_VERIFIED**.

**Aucun test redondant ajouté.** Les policies pures sont déjà couvertes de manière extensive.

---

## 7. Corrections

**Aucune correction de code de production appliquée.** Aucun défaut démontré avec impact utilisateur prouvé. Les deux findings (R1, F1) sont des risques plausibles documentés, conformément à la règle « ne modifier que si défaut démontré ».

---

## 8. Classification

| Élément | Classification |
|---|---|
| Code de production | **IDENTICAL** (aucun changement dans ce lot) |
| Tests | **IDENTICAL** (aucun ajout dans ce lot) |
| Documents protégés (5) | **IDENTICAL** (SHA-256 inchangés) |
| Modifications C3-B.3-R | **IDENTICAL** (préservées intactes) |
| Finding R1 (recoveryTask) | **INTENTIONAL_CHANGE** (corrigé dans RP-29/P1-3-R : `recoveryTask = nil` dans `beginLoad`) — runtime **NOT_VERIFIED** |
| Finding F1 (claim fallback) | **IDENTICAL** (RP-29/P1-4 : état résiduel sans impact démontré — aucune correction justifiée) |
| Comportements AetherEngine | **NOT_VERIFIED** |
| Tous les tests (existants + C3-B.3-R) | **NOT_RUN** |
| Recette Apple TV | **NOT_RUN** |

---

## 9. Verdict (lot initial RP-29/P1-3 — historique)

# **PASS_WITH_LIMITATIONS**

L'audit statique approfondi ne révèle **aucun défaut démontré** nécessitant une correction de production. Les 10 scénarios de lease/zapping sont protégés statiquement. La machine à états de reconnexion est correcte et bien testée. Le changement de provider respecte l'ordre d'invalidation. Deux **risques plausibles** (R1, F1) sont documentés sans correction, conformément à la règle de la mission.

**Limitations :** tous les tests sont **NOT_RUN** (Swift absent), l'intégration AetherEngine est **NOT_VERIFIED**, la recette Apple TV est différée. R1 méritera une investigation runtime lors de la prochaine session avec toolchain.

> **Note de clôture (P1-5)** : ce verdict reflète l'état du lot initial P1-3. R1 a depuis été **confirmé et corrigé** (P1-3-R), validé statiquement (P1-3-R2), et F1 **écarté comme non-défaut** (P1-4). Voir la section 10 pour le verdict global consolidé.

---

## 10. CLÔTURE CONSOLIDÉE — LOT RP-29/P1-5

### 10.1 Synthèse R1 / R2 / F1

| Finding | Constat initial | Action | Preuve | Classification finale | Limites |
|---|---|---|---|---|---|
| **R1** — `recoveryTask` jamais nil après complétion | Risque plausible (P1-3) → **CONFIRMED_DEFECT** (P1-3-R) | **Correction** : `recoveryTask = nil` dans `beginLoad` après `advanceLoadGeneration()` (`PlayerView+Load.swift:142`) | Déclaration `PlayerView.swift:229` ; 4 sites de création ; 2 sites de nil pré-existants ; garde `armStallWatchdog:295` ; absence d'`await` entre avancement de génération et nil | **RESOLVED_STATICALLY** — `CONFIRMED_DEFECT → STATICALLY_CORRECTED → SAFE_STATICALLY` | Compilation **NOT_RUN** ; réarmement effectif du watchdog **NOT_VERIFIED** (runtime) |
| **R2** — Revue adversoriale du correctif R1 | — | **Aucune modification de code** | Continuations post-`beginLoad` = `return` uniquement ; gardes `isCurrentLiveRecovery` à chaque reprise après `await` (`Live.swift:348,353,400,419,424,451,476`) ; fenêtre nil synchrone sur `@MainActor` | **SAFE_STATICALLY** | Dépend de l'ordonnancement runtime `@MainActor`/Combine — **NOT_VERIFIED** |
| **F1** — `liveFallbackClaimed` non libéré si owner invalidé pendant await | Risque plausible mineur (P1-3) | **Aucune correction** — état résiduel sans impact | Seul consommateur bloquant `:412` précédé de la garde d'ownership `:400` ; aucun chemin `holdsSlot=false` sans invalidation d'owner ; reset systématique `:315`/`:268` ; libérations conditionnées par owner (`:431`,`:445`) | **NO_DEFECT_DEMONSTRATED** — état résiduel inobservable | Aucun impact runtime attendu ; non testé (cible TV inexistante) |

### 10.2 Cohérence entre les trois conclusions

- **R1** porte sur `PlayerModel.recoveryTask` (`PlayerView.swift:229`) — cycle de vie des tâches de recovery dans la cible TV.
- **F1** porte sur `IPTVStore.liveFallbackClaimed` (`IPTVStore.swift:92`) — claim de format dans le store IPTV.
- **Propriétaires et responsabilités distincts** — vérifié : le diff du correctif R1 ne contient **aucune** occurrence de `liveFallbackClaimed`.
- **La correction R1 n'est pas présentée comme une correction de F1** — ce sont deux mécanismes indépendants, deux lots distincts (P1-3-R vs P1-4), deux conclusions distinctes.
- **Aucune contradiction** entre les rapports : R1 = défaut réel corrigé statiquement ; R2 = correctif sûr statiquement ; F1 = pas un défaut.

### 10.3 Cartographie des risques encore ouverts

| # | Risque | Preuve statique | Limite de la preuve | Validation nécessaire | Priorité | Étape roadmap |
|---|---|---|---|---|---|---|
| 1 | Comportement réel d'AetherEngine (chargements, interruptions, reconnexions) | Chaînes d'appel documentées (section 1) | Le moteur est hors périmètre IPTVKit/TV | Recette Apple TV + instruments | **P1** | Phase 6 — recette device (VD-05) |
| 2 | Réarmement effectif du watchdog sur Apple TV | Correctif R1 statiquement sûr (R2) | L'ordonnancement runtime n'est pas prouvé | Recette Apple TV : stall → recovery → nouveau stall | **P1** | Phase 6 — recette device |
| 3 | Cycle de vie des leases lors de changements rapides de chaîne | 10 scénarios protégés statiquement (section 2) ; tests lease exhaustifs | Tests **NOT_RUN** ; pas de test d'intégration Tasks réelles | `swift test` + recette zapping intensif | **P1** | Exécution tests + Phase 6 |
| 4 | Fallbacks HLS en situation réseau réelle | Politique `IPTVFormatFallback` testée (pure) ; claim F1 écarté | Le comportement réseau réel du moteur n'est pas simulé | Recette Apple TV avec réseau dégradé | **P2** | Phase 6 — recette device |
| 5 | Annulation effective des opérations réseau | `URLSession` async propage nativement l'annulation ; `playbackURL` ne fait pas de réseau | Le comportement du moteur AetherEngine n'est pas vérifié | Recette Apple TV + observation réseau | **P2** | Phase 6 — recette device |
| 6 | Cohérence des états `IPTVStore` / `PlayerModel` / AetherEngine | Gates `PlaybackSessionEventGate` (11 tests) ; gardes de génération documentées | Tests **NOT_RUN** ; pas de preuve d'exécution | `swift test` + recette device | **P1** | Exécution tests + Phase 6 |
| 7 | Absence de cible de tests TV pour les invariants `@MainActor` | Constat structurel du projet | Pas de cible de tests dans le projet Xcode | Créer une cible de tests TV ou extraire les policies pures | **P2** | Lot d'infrastructure de tests (à planifier) |
| 8 | Tests C3-B.3 / C3-B.3-R jamais exécutés | ~100 tests ajoutés documentés | Swift absent du sandbox | `swift test --package-path Packages/IPTVKit` + `Packages/EnglobeDCore` | **P1 — bloquant** | Prochaine session avec toolchain Swift |

**Statuts utilisés** : R1 = **RESOLVED_STATICALLY** ; F1 = **NO_DEFECT_DEMONSTRATED** ; risques 1-7 = **OPEN_RUNTIME_VALIDATION** (ou **OPEN_NOT_VERIFIED** pour ce qui dépend uniquement du runtime) ; risque 8 = **OPEN_NOT_VERIFIED** (bloquant pour toute clôture fonctionnelle).

### 10.4 Registre des risques

Le registre `docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md` (entrée RP-29, ligne 58) statue P1-3 comme **« Ouvert »** avec compilation/tests/recette **« NOT_RUN »**. Cet état **reste exact** après les lots P1-3-R, P1-3-R2 et P1-4 : les conclusions statiques (R1 corrigé, R2 sûr, F1 écarté) ne changent pas le statut runtime pendant. **Aucune reclassification du registre n'est justifiée** — une entrée « Ouvert/NOT_RUN » ne doit pas être close sur la seule base d'une analyse statique. La présente section 10 constitue la trace documentary des conclusions statiques en attendant la validation runtime.

### 10.5 Distinction explicite des niveaux de preuve

| Niveau | État |
|---|---|
| **Code inspecté** | `PlayerView+Load.swift`, `PlayerView+Live.swift`, `PlayerView+Lifecycle.swift`, `PlayerView+Recovery.swift`, `PlayerView.swift`, `IPTVStore+Playback.swift`, `IPTVStore+PlayRequest.swift`, `IPTVStore.swift`, `IPTVPlaybackLease.swift`, `AntiBan.swift`, policies EnglobeDCore — références fichier:ligne dans tout le document |
| **Correction effectivement présente** | `recoveryTask = nil` dans `beginLoad` (`PlayerView+Load.swift:142`) — **une seule ligne de code** ajoutée par toute la série RP-29/P1-3* |
| **Conclusions statiques** | R1 = CONFIRMED_DEFECT → corrigé ; R2 = SAFE_STATICALLY ; F1 = NO_DEFECT_DEMONSTRATED |
| **Tests exécutés** | **Aucun** dans cette série de lots (Swift absent du sandbox) |
| **Tests non exécutés** | Tous — y compris les ~100 tests ajoutés par C3-B.3 / C3-B.3-R : **NOT_RUN** |
| **Comportements runtime non vérifiés** | Réarmement du watchdog, transitions moteur AetherEngine, annulation réseau effective, cohérence d'état store/moteur : **NOT_VERIFIED** |

### 10.6 Verdict global consolidé

# **PASS_WITH_LIMITATIONS** (clôture statique et documentaire uniquement)

La série RP-29/P1-3* est **close statiquement** :
- **R1** : défaut réel identifié, corrigé minimalement (1 ligne), revue adversariale concluante (**SAFE_STATICALLY**) ;
- **F1** : analysé exhaustivement, **écarté comme non-défaut** (état résiduel inobservable) — aucune modification de code justifiée ;
- **Aucun autre défaut** démontré dans les audits leases, zapping, reconnexion, retry, fallback et changement de provider.

**Limitations qui empêchent un PASS fonctionnel** : compilation **NOT_RUN**, ~100 tests **NOT_RUN**, comportement AetherEngine/Apple TV **NOT_VERIFIED**. RP-29/P1-3 **ne peut pas être déclaré fonctionnellement résolu** avant l'exécution des tests et la recette device.

**Registre** : aucune modification justifiée — l'entrée RP-29 reste « Ouvert/NOT_RUN », ce qui est exact.
