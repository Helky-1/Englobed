# C3-B.3 — Remédiation du circuit breaker IPTV — Implementation Report

**Verdict : PARTIAL**

- **Date :** 31 décembre 2026 (UTC)
- **SHA initial :** `7d36b42c7b80bef3601e4b9feff0a6786919a2b1` (`main`, identique à `origin/main` au précontrôle)
- **SHA final :** `7d36b42c7b80bef3601e4b9feff0a6786919a2b1` — **aucun commit à date** (commit/push soumis à autorisation utilisateur, §15 de la mission)
- **Branche :** `vibe/c3-b3-circuit-breaker-0a7fcd` (créée depuis le HEAD réel d'`origin/main` ; suffixe de session `0a7fcd`)
- **Justification du verdict :** les corrections P1-1/P1-2/P1-3/P2 et le risque de reset sont `IMPLEMENTED` + `STATICALLY_REVIEWED`, mais `COMPILED`, `TESTED`, `CI_VALIDATED` et `DEVICE_VALIDATED` sont tous `NOT_RUN` (toolchain absente du sandbox ; push non autorisé à date, donc aucun runner macOS n'a pu être sollicité). Les critères de sortie §14 ne sont donc pas satisfaits.

> **Trace de l'audit initial conservée.** La première passe (même jour, 16:50 UTC) s'était terminée sur un verdict **BLOCKED** après audit statique seul. Ce rapport est conservé **verbatim** dans [C3-B.3_AUDIT_INITIAL_BLOCKED.md](C3-B.3_AUDIT_INITIAL_BLOCKED.md) (SHA-256 `19fd10526f32d6e380f2d4492b286c1bec22bd10cd376273cfcde71cf5cdf479`, identique à l'original annoncé). La partie 1 ci-dessous en résume la trace ; la partie 2 couvre la reprise autorisée. L'audit initial a été effectué **avant** toute correction et n'a pas été réécrit comme s'il avait été fait après.

---

## Partie 1 — Trace de l'audit initial (verdict BLOCKED, avant corrections)

**Précontrôles (16:50 UTC) :** dépôt `Helky-1/Englobed` → `/workspace/github__Helky-1__Englobed` ; branche `main`, HEAD = `origin/main` = `7d36b42c7b80bef3601e4b9feff0a6786919a2b1` ; working tree propre (0 modifié, 0 non suivi hors rapport, aucun conflit) ; SHA-256 du diff initial `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` (vide) ; dernier commit `7d36b42` ; `CLAUDE.md` lu (pas d'`AGENTS.md`).

**Bloqueurs constatés à l'époque :** (1) toolchain Swift/Xcode absente (sandbox Linux) ; (2) rapports C3-B.1/C3-B.2-A/C3-B.2-A.1 introuvables (repo, `docs/audits/`, historique git) et ancienne branche `vibe/lot-4-5-c6-r6-57eaeb` disparue — la référence d'architecture de la Phase B était invérifiable ; (3) `main` avait évolué au-delà de la base `e725d78` (commits `a78a6a9`, `98c0b41`, `973f702` sur les mêmes fichiers). Arbitrage utilisateur : arrêt après Phase A, rapport BLOCKED, aucun code modifié.

**Constats confirmés statiquement sur `7d36b42` (preuves dans le rapport archivé) :**

| Défaut | Constat initial |
|---|---|
| P1-1 | `IPTVCircuitBreakerState` à `NSLock` (`AntiBan.swift:239`) ; `drainLocked()` O(n) sous verrou (`:383`), `clock()` sous verrou (`:304`, `:427`, `:433`), `eventValidity.withValidity` à double verrou imbriqué ; chemin atteignable depuis le MainActor via `enqueueBreakerEvent` |
| P1-2 | `enqueue()` (`AntiBan.swift:497-521`) : Task non structurée, handle ignoré par tous les appelants TV, `onCancel` relançant une nouvelle Task |
| P1-3 | `reserveEvent()`/`record(sequencedEvent:sequence:)`/`abandonEvent(sequence:)` publiques acceptant des `UInt64` bruts ; `submitLocked` acceptant les séquences futures non réservées (`:370`) → drainage bloquable définitivement |
| P2 | `lastReservedSequence += 1` (`:274`), `nextSequence += 1` (`:394`) trappant sur overflow ; sections critiques excessives |
| Risque supplémentaire | `breakerEventValidity` survivant au reset provider (`IPTVStore+Providers.swift:277`) sans génération dédiée renouvelée |

**Matrice de flux initiale :** établie en lecture seule (succès playback, échec playback, échec PlayRequest, prefetch, catalogue/EPG, reset provider) — détaillée dans le rapport archivé ; elle a été revérifiée à l'identique lors de la reprise (Phase A de la partie 2).

---

## Partie 2 — Reprise, corrections et validation (mission C3-B.3 reprise)

### 1. Verdict

**PARTIAL.** Corrections implémentées et relues statiquement ; aucune compilation, aucun test, aucun run CI, aucune recette device exécutés. C3-B.3 n'est **pas** déclaré clôturé.

### 2. SHA initial et final ; branche et état Git

| Contrôle | Initial (reprise) | Final |
|---|---|---|
| Branche | `main` → création de `vibe/c3-b3-circuit-breaker-0a7fcd` depuis `origin/main` | `vibe/c3-b3-circuit-breaker-0a7fcd` |
| HEAD | `7d36b42c7b80bef3601e4b9feff0a6786919a2b1` | inchangé (travail non commité) |
| `origin/main` | `7d36b42c7b80bef3601e4b9feff0a6786919a2b1` (fetch effectué, identique) | inchangé |
| Working tree | Propre hors rapport BLOCKED non suivi (SHA-256 vérifié `19fd1052…cdf479`) | 15 fichiers Swift modifiés/créés + 5 documents + 2 rapports d'audit non suivis |
| Protections | — | aucun `reset --hard`, `clean`, amend, rebase ; aucun commit sur `main` ; aucun push ; rapport initial sauvegardé avant actualisation |

### 3. Architecture réellement implémentée

- **`IPTVCircuitBreakerCore`** (nouveau, `Packages/IPTVKit/Sources/IPTVKit/IPTVCircuitBreakerCore.swift`) : value type `Sendable` synchrone, purement métier (seuil, compteur d'échecs, `openUntil`, cooldown, `Retry-After`). Aucun verrou, aucune `Task`, aucune closure d'horloge ; chaque opération temporelle reçoit `Date` explicitement (`allowRequest(now:)`, `recordFailure(..., now:)`). Ne connaît ni owners, ni providers, ni tâches, ni UI.
- **`IPTVPlaybackCircuitBreaker`** (nouveau, `IPTVPlaybackCircuitBreaker.swift`) : wrapper `@MainActor` propriétaire de son `core` ; `allowRequest(now:)` et `record(_:origin:now:)` synchrones, O(1), **aucun `NSLock`, aucune Task interne, aucun backlog**. `record` vérifie `Task.isCancelled` puis `validity.isCurrent(origin)` **immédiatement avant mutation**, dans la même opération atomique. Frontière de linéarisation documentée dans le code.
- **`IPTVCircuitBreaker`** (déplacé dans `IPTVCircuitBreaker.swift`) : actor catalogue/EPG inchangé dans son rôle, réduit à `allowRequest(now:)`, `recordSuccess()`, `recordFailure(statusCode:retryAfter:forceOpen:now:)` + accesseurs `failureThreshold`/`defaultCooldown`. Partage le même noyau ; isolation actor et indépendance des instances préservées. Consommateurs (`XtreamClient`, `PlaylistLoader`, `IPTVCatalog+XMLTV`, `epgBreaker(for:)`) inchangés — leurs appels compilent avec les paramètres `now:` par défaut.
- **`IPTVCircuitBreakerEventValidity`** (réécrit, `IPTVCircuitBreakerEvent.swift`) : confinée `@MainActor`, **sans verrou**. Chaque identité (owner+provider, résolution PlayRequest, résolution Prefetch) est horodatée avec la génération courante lors de sa mise à jour ; `updateGeneration(_:)` renouvelle la génération UUID dédiée ; `isCurrent(_:)` rejette toute identité d'une génération antérieure. `releasePlayback`/`endPlayback` ne touchent pas la validité.
- **Store TV** : `circuitBreakers: [String: IPTVCircuitBreaker]` → `playbackBreakers: [String: IPTVPlaybackCircuitBreaker]` ; fabrique `playbackCircuitBreaker(for:)` ; `enqueueBreakerEvent` → **`recordBreakerEvent` synchrone** (VOID, plus de Task) ; `beginPlayback` appelle `allowRequest()` sans `await` ; `tearDownCatalog` renouvelle `breakerEventValidity.updateGeneration(UUID())` exactement lorsque les breakers de lecture sont remplacés ; `playbackBreakerIsOpen` conserve sa signature `async` (appelant `SettingsView+IPTV.swift` inchangé). `epgBreakers` (catalogue/EPG) inchangé — séparation lecture/catalogue préservée.
- **Supprimé :** `IPTVCircuitBreakerState`, `IPTVCircuitBreakerSubmission`, `IPTVCircuitBreakerPendingEvent`, `reserveEvent`, `record(sequencedEvent:sequence:)` (2 surcharges), `abandonEvent`, `cancelEvent`, `enqueue` (2 surcharges), paramètre `eventValidity` de l'init de l'actor, closure d'horloge `now` de l'init. `AntiBan.swift` passe de 625 à 315 lignes.

### 4. Matrice P1/P2 avant → après

| Défaut | Avant (`7d36b42`) | Après (branche, non commité) | Statut |
|---|---|---|---|
| P1-1 verrou synchrone chemin MainActor | `NSLock` + drainage O(n) + `clock()` + validation imbriquée sous verrou | Wrapper `@MainActor` sans verrou ; validité MainActor sans verrou ; O(1) par événement ; zéro drainage | `IMPLEMENTED` + `STATICALLY_REVIEWED` — `NOT_RUN` |
| P1-2 annulation | Task non structurée, handle ignoré, `onCancel` → nouvelle Task | Plus aucune Task breaker en production playback ; enregistrement synchrone ; `Task.isCancelled` + identité contrôlés à l'entrée ; sémantique de linéarisation documentée | `IMPLEMENTED` + `STATICALLY_REVIEWED` — `NOT_RUN` |
| P1-3 séquences brutes | API publiques acceptant des `UInt64` arbitraires ; trou bloquant | API supprimées (aucun consommateur de production ne les utilisait : seul le chemin playback via `enqueue` et les tests) ; plus aucun état `pending` ; plus aucune API n'accepte un entier | `IMPLEMENTED` + `STATICALLY_REVIEWED` — `NOT_RUN` |
| P2 overflow | `+=` trappant sur `UInt64.max` | Séquenceur supprimé → incrémentations éliminées ; aucun wrap/réutilisation possible. Frontières `UInt64.max` sans objet (plus de séquence) ; générateur d'owners `&+=` **inchangé (hors périmètre)** | `IMPLEMENTED` + `STATICALLY_REVIEWED` — `NOT_RUN` |
| P2 horloge/réentrance | `clock()` sous verrou, closure de validation sous double verrou | Noyau recevant `Date` explicitement ; plus aucune closure d'horloge dans le chemin breaker ; plus aucun callback sous verrou | `IMPLEMENTED` + `STATICALLY_REVIEWED` — `NOT_RUN` |
| Reset/invalidation | `breakerEventValidity` survivant au reset sans génération | Génération UUID dédiée renouvelée dans `tearDownCatalog` ; identités horodatées ; résultats pré-reset rejetés ; identités non effacées (réhorodatage par toute opération valide) | `IMPLEMENTED` + `STATICALLY_REVIEWED` — `NOT_RUN` |
| Règles métier | succès → reset ; seuil 3 ; 403/429/509/max-connections immédiat ; `Retry-After` prioritaire ; expiration sans reset du compteur ; indépendance providers/instances ; séparation lecture/catalogue | Strictement préservées (noyau repris à l'identique de `recordSuccessLocked`/`recordFailureLocked`/`allowRequest` hors `pending`) ; séparation `playbackBreakers`/`epgBreakers` conservée | `STATICALLY_REVIEWED` — `NOT_RUN` |

**Changement de sémantique assumé et documenté :** la validation d'identité passe du temps de drainage (différé) au temps d'enregistrement (immédiat, MainActor). Les gardes d'identité des appelants du store étant déjà présentes avant l'appel, le comportement est équivalent ou plus strict. Les appelants joueur (`PlayerView+Live.swift:282` etc.) gardent déjà `!Task.isCancelled` avant `handleStreamOpenFailure` — le nouveau contrôle d'entrée est cohérent avec eux.

### 5. Fichiers modifiés et justification

| Fichier | Changement | Justification |
|---|---|---|
| `Packages/IPTVKit/Sources/IPTVKit/IPTVCircuitBreakerCore.swift` | Créé | Noyau métier pur partagé (mission §4.1) |
| `Packages/IPTVKit/Sources/IPTVKit/IPTVCircuitBreaker.swift` | Créé (actor déplacé depuis `AntiBan.swift`) | Actor catalogue/EPG allégé, partageant le noyau (§4.3) |
| `Packages/IPTVKit/Sources/IPTVKit/IPTVPlaybackCircuitBreaker.swift` | Créé | Wrapper `@MainActor` playback (§4.2, P1-1/P1-2) |
| `Packages/IPTVKit/Sources/IPTVKit/IPTVCircuitBreakerEvent.swift` | Réécrit | Validité MainActor sans verrou + génération de reset (P1-1, Phase G) |
| `Packages/IPTVKit/Sources/IPTVKit/AntiBan.swift` | −310 lignes | Suppression état à verrou, séquenceur, actor déplacé (P1-1/P1-3/P2) |
| `TV/Sources/IPTVStore.swift` | Type de `playbackBreakers` | Propriété de l'état playback MainActor |
| `TV/Sources/IPTVStore+Providers.swift` | Fabrique + reset avec `updateGeneration(UUID())` | Phase G (génération dédiée au reset) |
| `TV/Sources/IPTVStore+Breaker.swift` | `enqueueBreakerEvent` → `recordBreakerEvent` synchrone | P1-2 |
| `TV/Sources/IPTVStore+Playback.swift` | 3 appelants migrés, `allowRequest` sans `await` | P1-1/P1-2 |
| `TV/Sources/IPTVStore+PlayRequest.swift` | 2 appelants migrés | P1-2 |
| `TV/Sources/IPTVStore+Catalog.swift` | `playbackBreakerIsOpen` sur le wrapper MainActor | P1-1 (signature `async` conservée) |
| Tests : `AntiBanTests.swift`, `IPTVPrefetchPolicyTests.swift` | Migrés (horloge explicite `now:`, helper d'application d'événement) | Nouveaux contrats de l'actor |
| Tests : `IPTVCircuitBreakerSequencingTests.swift` → `IPTVCircuitBreakerCoreTests.swift` | `git mv` + réécriture (16 tests) | Migration vers le noyau pur ; historique préservé |
| Tests : `IPTVCircuitBreakerReservationTests.swift` → `IPTVPlaybackCircuitBreakerTests.swift` | `git mv` + réécriture (28 tests) | Migration vers le wrapper MainActor ; historique préservé |
| `docs/validation.md`, `docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md` (RP-30 + réf. RP-29), `docs/EnglobeD_ROADMAP_TECHNIQUE_UX_UI.md` (v1.9), `ENGLOBED_MULTIPLATFORM_IPA_REPORT.md` (addendum §16), présent rapport, `docs/audits/C3-B.3_AUDIT_INITIAL_BLOCKED.md` (archive verbatim) | Documentation | Phase I |

**README.md : relu, volontairement inchangé.** Aucune information qui y figure n'est devenue obsolète du fait de C3-B.3 : les règles anti-ban décrites (§« coupe-circuit provider sur 429/509/403… ») sont préservées, les commandes de test et les workflows CI sont inchangés, et la ligne 9 renvoie déjà à `docs/validation.md` pour l'état daté. La référence `c2d2045` ligne 9 est un risque pré-existant tracké (RP-04), hors périmètre de cette mission.

### 6. Tests ajoutés, migrés, supprimés — avec justification

**Ajoutés/migrés : 44 tests breaker** (16 noyau + 28 wrapper) + migrations dans `AntiBanTests` (3 tests) et `IPTVPrefetchPolicyTests` (4 usages). Total suite IPTVKit : 198 `@Test` (inchangé en nombre de fichiers, couverture breaker renforcée).

**Correspondance ancienne → nouvelle couverture (aucun test historique supprimé sans remplacement) :**

| Ancien test (séquenceur) | Nouveau test |
|---|---|
| `successCreatedBeforeFailureIsAppliedFirstDespiteLateExecution` / `failureCreatedBeforeSuccess…` (Sequencing) | `failureThenSuccessAppliesInCallOrder` / `successThenFailureAppliesInCallOrder` (Core + Wrapper) — l'ordre d'application est désormais l'ordre d'appel |
| `successiveFailuresAreNotLostWhenDeliveredOutOfOrder` | `successiveOrdinaryFailuresAccumulateInCallOrder` (Core) |
| `supersededOwnerSkipDoesNotBlockFollowingEvent` | `skipEventDoesNotMutateState` + `noPendingStateRemainsAfterPublicCalls` (Wrapper) |
| `providersHaveIndependentEventSequences` | `independentInstancesDoNotShareState` (Core + Wrapper) |
| `sequencedFailurePreservesCooldown` | `retryAfterTakesPriorityOverDefaultCooldown` + `ordinaryFailureUsesDefaultCooldown` (Core + Wrapper) |
| `reserved403IsVisibleToImmediateAllowRequest` / `reserved429…` (Reservation) | `validFailure403TripsImmediatelyAndCooldownExpires` / `validFailure429RespectsRetryAfter` |
| `delayedRelevantFailureIsNotLost` / `delayedRelevantPrefetchFailureIsNotLost` | `relevantFailureIsAppliedSynchronously` / `relevantPrefetchFailureIsAppliedSynchronously` (plus de délai : application synchrone) |
| `ownerInvalidatedWhileTaskIsDelayedSkipsFailure` | `staleOwnerEventIsIgnored` |
| `ownerInvalidatedAfterSubmissionBeforeApplicationSkipsBufferedFailure` | `appliedMutationPersistsAfterOwnerChangeAndStaleOriginIsRejected` (plus de buffer : mutation engagée non réversible + origine obsolète rejetée) |
| `prefetchInvalidatedWhileTaskIsDelayedSkipsFailure` / `…AfterSubmissionBeforeApplication…` | `stalePrefetchEventIsIgnored` / `appliedPrefetchMutationPersistsAfterInvalidation` |
| `cancelledTaskAbandonsReservationAndAllowsFollowingSequence` | `cancelledTaskBeforeEntryAppliesNothingThenFollowingEventApplies` (gate déterministe) |
| `abandonedEventNeverSubmittedDoesNotBlockFollowingSequence` | `noPendingStateRemainsAfterPublicCalls` (plus de réservation du tout) |
| `reservedSuccessThenFailure…` / `reservedFailureThenSuccess…` (ordre de réservation) | `successThenFailureAppliesInCallOrder` / `failureThenSuccessAppliesInCallOrder` |
| `providersKeepIndependentReservationsAndBreakerState` | `independentInstancesDoNotShareState` (Wrapper) |
| `sequencedFailurePreservesDefaultCooldown` / `sequencedFailurePreservesRetryAfter` | `ordinaryFailureUsesDefaultCooldown` / `retryAfterTakesPriorityOverDefaultCooldown` (Wrapper) |
| `concurrentTasksApplySuccessAndFailureInReservationOrder` | `concurrentTasksApplyInExecutionOrder` (gates contrôlant l'ordre d'exécution) |
| `duplicateSubmissionIsIgnored` | `repeatedIdenticalFailuresEachApply` — **nouveau contrat documenté** : plus de token de séquence, donc plus de déduplication ; chaque appel s'applique (seuil 2 → 2 échecs identiques ouvrent) |
| `providerChangeInvalidatesBufferedOwnerEvent` | `providerChangeInvalidatesOwnerEvent` |

**Tests nouveaux sans équivalent ancien (exigences Phase G/H) :** `eventAcceptedBeforeCancellationRemainsApplied`, `eventAfterResetIsRejectedThenNewIdentityApplies`, `resetDuringResolutionRejectsLateResult`, `lateAntiBanEventAfterReleaseStillApplied`, `newPlaybackBeforeOldEventArrives`, `stalePlayRequestResolutionIsIgnored`, `validSuccessRearmsOpenBreaker`, `stress100Events`, `stress1000Events` (Wrapper) ; `threeOrdinaryFailuresOpenBreaker`, `ordinaryFailureBelowThresholdDoesNotOpen`, `successAfterOpenRearmsBreaker`, `successResetsFailureCount`, `http403TripsImmediately`, `http429TripsImmediately`, `http509TripsImmediately`, `maxConnectionsForceOpenTripsImmediately`, `cooldownExpiryPreservesFailureCount`, `repeatedIdenticalFailuresEachApply` (Core).

**Supprimés :** aucun fichier de test supprimé (2 renommés par `git mv`). Le séquenceur de test (`ReservationSubmissionGate`, réservations `UInt64`) a disparu avec l'API qu'il testait — c'est la suppression demandée en P1-3, couverte par la table ci-dessus. Aucun `Task.sleep` dans les nouveaux tests (gates à continuations). Tests de stress : rafales synchrones de 100 et 1 000 événements avec changements d'identité et événements tardifs injectés — **non présentés comme preuve d'absence de course**.

**Overflow :** plus de séquence `UInt64` n'existant, les frontières `UInt64.max-1`/`UInt64.max` sont sans objet ; le risque est éliminé par suppression plutôt que par incrément contrôlé. Générateur d'owners `&+=` : inchangé, hors périmètre, non déclaré résolu.

### 7. Commandes et résultats locaux (statiques uniquement)

| Commande | Résultat |
|---|---|
| `git fetch origin main` + `git rev-parse HEAD origin/main` | `7d36b42…` identique des deux côtés |
| `git checkout -b vibe/c3-b3-circuit-breaker-0a7fcd origin/main` | Branche créée |
| `git diff --check` | OK (aucune erreur de whitespace) |
| grep repo-wide anciennes API (`reserveEvent`, `sequencedEvent`, `abandonEvent`, `cancelEvent`, `withValidity`, `enqueueBreakerEvent`, `lastReservedSequence`, `nextSequence`, `IPTVCircuitBreakerState`…) | **0 occurrence** dans les sources et tests |
| grep `NSLock`/`withLock` dans `Packages/IPTVKit/Sources` | 0 occurrence (hors commentaire doc) |
| grep `Task {`/`Task.detached` dans les 4 nouveaux fichiers breaker | 0 occurrence |
| Contrôle lexical des délimiteurs `{}` `()` `[]` (hors chaînes/commentaires) sur les 15 fichiers Swift touchés | Équilibrés |
| Revue statique des frontières d'isolation Swift 6 | 1 défaut trouvé et corrigé en revue (`makeValidity` des tests marqué `@MainActor`) |
| `swift test` / `swift build` / `xcodebuild` | **NOT_RUN** — toolchain absente (Linux) |

### 8. Résultats Bitrise

**NOT_RUN.** Le workflow `build_ipa` (`bitrise.yml` inspecté : clone complet, vérif Xcode, localisation, `scripts/test-packages.sh` — six suites SPM —, `scripts/make-ipa.sh`, ZIP deploy) n'a pas été déclenché : il nécessite un push de la branche, non autorisé à date. Aucun run ID, URL, log ou durée à consigner. Tout résultat serait fictif.

### 9. Résultats GitHub Actions

**NOT_RUN.** Workflow `Build IPA` (`.github/workflows/build-ipa.yml`, `workflow_dispatch` manuel) non déclenché (même raison). Documenté séparément conformément à la mission ; son indisponibilité n'est pas masquée.

### 10. Résultats Codemagic

**NOT_RUN.** Workflow `englobed-tvos` (`codemagic.yaml`) non déclenché (même raison). Documenté séparément.

### 11. Métadonnées IPA

**Aucune.** Aucun IPA généré pour cette branche : pas de SHA-256, pas de manifeste toolchain, pas de version Xcode/Swift/SDK tvOS à consigner. L'addendum §16 de `ENGLOBED_MULTIPLATFORM_IPA_REPORT.md` le constate explicitement sans toucher à la photographie figée des sections 1-15. Distinction IPA généré / signé / accepté Signulous / installé / testé device : entièrement à établir.

### 12. Documentation modifiée

`docs/validation.md` (section C3-B.3 datée, statuts stricts), `docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md` (nouvelle entrée **RP-30** + référence C3-B.3 ajoutée dans le statut de RP-29, historique conservé), `docs/EnglobeD_ROADMAP_TECHNIQUE_UX_UI.md` (paragraphe « Priorité immédiate v1.9 »), `ENGLOBED_MULTIPLATFORM_IPA_REPORT.md` (addendum §16 factuel), présent rapport actualisé, `docs/audits/C3-B.3_AUDIT_INITIAL_BLOCKED.md` (archive verbatim du verdict BLOCKED initial, SHA-256 `19fd1052…cdf479`). README relu et inchangé (justification §5).

### 13. Risques résiduels

1. **Tout reste `NOT_RUN`** : compilation Swift 6 (mode strict du package), diagnostics de concurrence, six suites SPM, build tvOS — des erreurs de type ou d'isolation peuvent subsister malgré la revue statique (ex. patterns `@Test @MainActor` des tests, captures de tâches).
2. **Changement de sémantique de validation** (temps d'enregistrement vs temps de drainage) : équivalent ou plus strict statiquement, à confirmer par les tests et la recette.
3. **Contrôle `Task.isCancelled` à l'entrée de `record`** : un événement porté par une tâche annulée est désormais ignoré (avant : appliqué via Task non structurée si l'identité restait valide). Conforme à la mission ; à surveiller en recette (événements anti-ban portés par des callbacks annulés).
4. **RP-29/P1-3** (propriété des leases IPTV) : **ouvert**, inchangé par C3-B.3.
5. **Risque owner-generator** (`&+=`) : hors périmètre, inchangé, **non déclaré résolu**.
6. **RP-30** (concurrence breaker) : ouvert jusqu'aux preuves d'exécution.
7. Les tests du wrapper n'exercent pas le câblage réel du singleton `IPTVStore` ni d'AetherEngine (pas de cible de tests TV).
8. Rapports C3-B.1/C3-B.2-A/C3-B.2-A.1 toujours introuvables : l'architecture implémentée suit le mandat de la mission de reprise, pas une référence historique vérifiable.

### 14. Validations manquantes (ordre §12.2 de la mission)

1. Commit + push de `vibe/c3-b3-circuit-breaker-0a7fcd` (**autorisation utilisateur requise**).
2. Bitrise `build_ipa` sur le SHA final (premier validateur distant) : six suites SPM via `scripts/test-packages.sh`, build tvOS, IPA, SHA-256, manifeste.
3. GitHub Actions `Build IPA` puis Codemagic `englobed-tvos` sur le **même SHA**, résultats documentés séparément (run ID, URL, Xcode, Swift, SDK tvOS, suites, logs).
4. Analyse de tout échec CI et correction du problème réel (sans désactiver de tests).
5. Recette Apple TV réelle (playback, zapping, focus) — `DEVICE_VALIDATED` restant `NOT_RUN`.
6. À l'issue : mise à jour des statuts dans `docs/validation.md`, RP-30 et le présent rapport ; seule une succès CI sur le SHA final + recette device permettrait d'envisager la clôture.

### 15. Décision concernant le lot suivant

**Ne pas ouvrir P1-02 ni aucun lot dépendant.** Les critères de sortie §14 ne sont satisfaits que statiquement (corrections implémentées, revue faite, documentation cohérente) ; les critères d'exécution (tests Swift, compilation tvOS, run Bitrise sur le SHA final) sont tous `NOT_RUN`. Toute ouverture de lot dépendant avant ces preuves serait contraire au mandat.

### 16. Distinction des statuts (preuves)

| Statut | État | Preuve |
|---|---|---|
| IMPLEMENTED | ✅ corrections présentes dans le working tree de la branche | diff ci-dessus, fichiers listés §5 |
| STATICALLY_REVIEWED | ✅ revue du code et des flux effectuée | contrôles §7, matrices §3-4, défaut d'isolation corrigé en revue |
| COMPILED | ❌ NOT_RUN | toolchain absente ; aucun log de compilation |
| TESTED | ❌ NOT_RUN | 44 tests breaker écrits/migrés, zéro exécuté |
| CI_VALIDATED | ❌ NOT_RUN | aucun run Bitrise/GHA/Codemagic déclenché (push non autorisé) |
| DEVICE_VALIDATED | ❌ NOT_RUN | aucune recette Apple TV |

---

*Rapport actualisé le 31 décembre 2026. L'audit initial BLOCKED est conservé verbatim dans `C3-B.3_AUDIT_INITIAL_BLOCKED.md` ; la présente partie 2 ne réécrit pas cet audit et ne lui attribue pas de résultats postérieurs.*
