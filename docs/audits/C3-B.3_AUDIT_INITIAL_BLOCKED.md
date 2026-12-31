# C3-B.3 — Remédiation du circuit breaker IPTV + consolidation documentaire

**Verdict : BLOCKED**

- **Date :** 31 décembre 2026 (16:50 UTC)
- **SHA initial :** `7d36b42c7b80bef3601e4b9feff0a6786919a2b1` (`main`, synchronisé avec `origin/main`)
- **SHA final :** `7d36b42c7b80bef3601e4b9feff0a6786919a2b1` — **aucun changement de code produit**
- **Branche :** `main` (aucune branche créée, aucun commit, aucun push)

---

## 1. État Git initial et final

| Contrôle | Initial | Final |
|---|---|---|
| Branche | `main` | `main` (inchangé) |
| HEAD | `7d36b42c7b80bef3601e4b9feff0a6786919a2b1` | identique |
| `origin/main` | `7d36b42c7b80bef3601e4b9feff0a6786919a2b1` | identique |
| Working tree | Propre (0 modifié, 0 non suivi, aucun conflit) | Propre hors présent rapport (non commité) |
| SHA-256 du diff initial | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` (diff vide) | — |
| Dernier commit | `7d36b42` « fix(tvOS): retire le focus de recherche Music indisponible » | identique |

Instructions du dépôt lues : `CLAUDE.md` (aucun `AGENTS.md` présent). Aucune règle enfreinte : pas de `reset --hard`, pas de `clean`, pas d'amend, pas de rebase, pas de commit/push, périmètre inchangé.

## 2. Bloqueurs ayant provoqué l'arrêt (condition §1.1)

1. **Toolchain Swift 6 / Xcode absente.** Sandbox Linux : `swift`, `swiftc`, `xcodebuild`, `xcodegen` introuvables. Conformément à §1.1, aucune compilation ni aucun test n'a été prétendu ; seules des opérations statiques (lecture, grep, revue) ont été effectuées.
2. **Rapports C3-B précédents inaccessibles.** Les rapports C3-B.1, C3-B.2-A et C3-B.2-A.1 sont introuvables : absents du working tree, de `docs/audits/`, et de tout l'historique git (`git log --all --grep="C3-B"` vide). L'ancienne branche `vibe/lot-4-5-c6-r6-57eaeb` n'existe plus (locale ni distante). L'ancienne base `e725d78870801021476467b602798702f17c9882` existe bien comme commit. Conséquence : l'architecture cible de la Phase B, qui se réfère explicitement à C3-B.2-A.1 comme « référence », n'a pas pu être vérifiée contre sa source.
3. **`main` a évolué au-delà de la base C3-B.** Les commits `a78a6a9` « fix(lot-4-5-c6): consolide les leases et breakers IPTV », `98c0b41` et `973f702` touchent les mêmes fichiers breaker/lease postérieurement à `e725d78`. Toute reprise devra repartir de l'état réel `7d36b42`, pas des rapports historiques.

**Arbitrage utilisateur :** à la question posée en fin de Phase A, l'option « Audit + rapport BLOCKED » a été choisie — arrêt après Phase A, aucun fichier de code modifié.

## 3. Phase A — Audit de l'état actuel (seule phase exécutée)

### 3.1 Fichiers inspectés

- `Packages/IPTVKit/Sources/IPTVKit/AntiBan.swift` (etat `IPTVCircuitBreakerState`, actor `IPTVCircuitBreaker`)
- `Packages/IPTVKit/Sources/IPTVKit/IPTVCircuitBreakerEvent.swift` (`IPTVCircuitBreakerEventValidity`)
- `Packages/IPTVKit/Sources/IPTVKit/IPTVPlaybackLease.swift`
- `Packages/IPTVKit/Sources/IPTVKit/IPTVPlaybackErrorPolicy.swift`, `IPTVPrefetchPolicy.swift`
- `TV/Sources/IPTVStore.swift`, `IPTVStore+Breaker.swift`, `IPTVStore+Playback.swift`, `IPTVStore+PlayRequest.swift`, `IPTVStore+Providers.swift`, `IPTVStore+Catalog.swift`, `IPTVStore+EPG.swift`
- `Packages/IPTVKit/Sources/IPTVKit/IPTVCatalog.swift`, `XtreamClient.swift`, `PlaylistLoader.swift` (consommateurs catalogue/EPG)
- Tests : `IPTVCircuitBreakerReservationTests.swift`, `IPTVCircuitBreakerSequencingTests.swift`, `IPTVPrefetchPolicyTests.swift`, `AntiBanTests.swift`, `IPTVPlaybackLeaseTests.swift`
- Documents : `docs/validation.md`, `docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md` (RP-29), `docs/EnglobeD_ROADMAP_TECHNIQUE_UX_UI.md`, `docs/audits/lot-4-5-c6-r6-iptv-leases.md`

Les chemins listés en §2.1 de la mission sont tous toujours valides sur `main`.

### 3.2 Matrice de flux (établie en lecture seule, avant toute correction)

| Flux | Origine | Contexte d'exécution | Réservation | Soumission | Annulation |
|---|---|---|---|---|---|
| Succès playback | `notePlaybackSuccess` (`IPTVStore+Playback.swift:291`) | MainActor (store `@MainActor`) | `reserveEvent()` dans `enqueue` | `Task` non structurée → actor | Handle ignoré par l'appelant ; `onCancel` lance une **nouvelle** `Task` (`AntiBan.swift:516`) |
| Échec playback | `handleStreamOpenFailure` (`IPTVStore+Playback.swift:312`) | MainActor | idem | idem | idem |
| Échec PlayRequest | `applyPlayURLError` / `applyPlayURLFailure` (`IPTVStore+PlayRequest.swift:219,263`) | MainActor, après `await` | idem | idem | `Task.isCancelled` vérifié **avant** l'enqueue seulement |
| Prefetch | `resolvePlayRequest` (owner `nil`, résolution prefetch dédiée) | MainActor | idem | idem | idem |
| Catalogue/EPG | `XtreamClient.swift:119-338`, `PlaylistLoader.swift` via `epgBreaker(for:)` | Actor `IPTVCircuitBreaker` | Pas de séquence : `allowRequest` / `recordSuccess` / `recordFailure` directs | Synchrone dans l'actor | N/A |
| Reset provider | `IPTVStore+Providers.swift:277` (`circuitBreakers = [:]`, `epgBreakers = [:]`) | MainActor | — | — | Instances jetées ; **`breakerEventValidity` n'est pas réinitialisé** et aucun identifiant de génération dedicated n'est renouvelé |

Identités en jeu : owner playback (`IPTVPlaybackLease.Owner`, générateur `&+=` hors périmètre), provider playback, `latestPlayRequestResolutionID`, `latestPlayRequestPrefetchResolutionID`. Constats d'identité : pas d'UUID dédié au reset des breakers de lecture ; `catalogRevision` n'est pas utilisé comme identifiant de reset (conforme à la mission) ; `breakerEventValidity` survit au reset provider, ce qui peut laisser des événements anciens encore « valides » après recréation des breakers.

### 3.3 Matrice P1/P2 — constats AVANT (état `7d36b42`) / APRÈS (inchangé)

| Défaut | Constat AVANT (preuves statiques) | APRÈS |
|---|---|---|
| **P1-1** verrou synchrone sur chemin MainActor | Confirmé. `IPTVCircuitBreakerState` possède `NSLock` (`AntiBan.swift:239`). `drainLocked()` (`AntiBan.swift:383`) draine les événements contigus **sous verrou**, appelle `clock()` **sous verrou** (`:304`, `:427`, `:433`) et `eventValidity.withValidity` (lui-même à `NSLock`, `IPTVCircuitBreakerEvent.swift:26`) **sous verrou** → verrous imbriqués + closure sous verrou. Chemin atteignable depuis le MainActor via `enqueueBreakerEvent` (`IPTVStore+Breaker.swift:12`) → `enqueue` | Inchangé (aucune correction) |
| **P1-2** propagation d'annulation incomplète | Confirmé. `enqueue()` (`AntiBan.swift:497-521`) crée une `Task` non structurée dont **tous** les appelants TV ignorent le handle ; le `onCancel` (`:514-518`) appelle `cancelEvent` puis lance une **nouvelle** `Task` pour `abandonEvent` — mécanisme explicitement interdit par la mission §5 | Inchangé |
| **P1-3** API publique de séquences brutes | Confirmé. `reserveEvent()` (`:465`), `record(sequencedEvent:sequence:)` (`:481`, `:485`), `abandonEvent(sequence:)` (`:493`) sont **publiques** et acceptent un `UInt64` brut. `submitLocked` (`:361-381`) accepte toute séquence future non réservée (`:370 `lastReservedSequence = max(...)`) → un trou bloque définitivement `drainLocked` et `allowRequest` retourne `false` tant que `pending` n'est pas vide (`:302`) | Inchangé |
| **P2** overflow | Confirmé. `lastReservedSequence += 1` (`:274`) et `nextSequence += 1` (`:394`) trappent sur `UInt64.max` | Inchangé |
| **P2** horloge/callbacks sous verrou | Confirmé (voir P1-1) : `clock()` appelé sous verrou ; `withValidity` exécute une closure sous double verrou | Inchangé |
| **P2** sections critiques excessives | Confirmé : `drainLocked` est une boucle O(n) sous verrou ; `allowRequest` bloque conservativement si `pending` non vide | Inchangé |

Règles métier actuellement implémentées (à préserver lors d'une reprise) : succès → reset compteurs (`:413-416`) ; seuil défaut 3 ; 403/429/509 et « max connections » → ouverture immédiate ; `Retry-After` prioritaire (`:420`) ; expiration du cooldown sans reset artificiel du compteur ; indépendance par provider et par instance ; breakers lecture (`circuitBreakers`) et catalogue/EPG (`epgBreakers`) séparés.

## 4. Architecture retenue

**Aucune.** La Phase B n'a pas été démarrée : sa référence (C3-B.2-A.1) est inaccessible et toute architecture conçue sans compilation ni tests serait une spéculation non validée. Les exigences de la mission (§3.1 à §3.3 : `IPTVCircuitBreakerCore` value type recevant `Date` explicitement, wrapper `@MainActor` `IPTVPlaybackCircuitBreaker` sans verrou ni Task interne, actor `IPTVCircuitBreaker` partagé pour catalogue/EPG, UUID dédié au reset) restent des **exigences non satisfaites**, à reconfirmer contre les rapports C3-B retrouvés.

## 5. Fichiers modifiés et justification

| Fichier | Modification | Justification |
|---|---|---|
| `docs/audits/C3-B.3_IMPLEMENTATION_REPORT.md` | Créé (présent fichier) | Rapport final obligatoire §12 |

Aucun fichier de code, de test, de CI, de signature ou de documentation existant n'a été modifié.

## 6. Tests

- **Ajoutés :** 0. **Migrés :** 0. **Supprimés :** 0.
- **Exécutés :** 0 — toolchain absente (`NOT_RUN`). Les suites existantes (`IPTVCircuitBreakerReservationTests` ~50 sites d'appel des API de séquence publique, `IPTVCircuitBreakerSequencingTests`, `IPTVPrefetchPolicyTests` avec séquences littérales `sequence: 1`) n'ont pas été touchées ; elles dépendront de toute suppression des API publiques prévue en Phase E et devront être migrées lors d'une reprise outillée.

## 7. Résultats de validation — statuts stricts

| Niveau | Statut |
|---|---|
| IMPLEMENTED (code présent) | **Non applicable** — aucune correction implémentée |
| STATICALLY_REVIEWED | Phase A uniquement : constats P1-1/P1-2/P1-3/P2 **confirmés statiquement** sur `7d36b42` (preuves en §3.3) |
| COMPILED | **NOT_RUN** (toolchain absente) |
| TESTED | **NOT_RUN** |
| CI_VALIDATED | **NOT_RUN** — aucun workflow lancé, aucun SHA testé |
| DEVICE_VALIDATED | **NOT_RUN** — aucune recette Apple TV |
| IPA | Non généré ; `ENGLOBED_MULTIPLATFORM_IPA_REPORT.md` non modifié (aucun nouveau build à y consigner) |

Contrôles statiques exécutés : `git status`/`git log`/`git diff` (état propre vérifié), `git diff --check` sans objet (diff vide), recherches exhaustives des usages (`reserveEvent`, `record(sequencedEvent:)`, `abandonEvent`, `enqueue`, `cancelEvent`, `NSLock`, `lastReservedSequence`, `nextSequence`, `pending`) sur l'ensemble des sources Swift du dépôt.

## 8. Documentation

Seul le présent rapport est créé. `README.md`, `docs/validation.md`, `docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md`, `docs/EnglobeD_ROADMAP_TECHNIQUE_UX_UI.md` et `ENGLOBED_MULTIPLATFORM_IPA_REPORT.md` sont **volontairement inchangés** : aucune correction n'a été implémentée, il n'y a donc aucun fait nouveau à y consigner. Les ajouter aurait créé exactement le type de validation fictive interdit par la mission. Lors d'une reprise, RP-29 devra recevoir une entrée C3-B.3 en conservant son historique (actuellement « Ouvert », P1-3 bloquant pour C6).

## 9. Risques résiduels

Tous les risques audités restent **ouverts et inchangés** :

- RP-29 / P1-3 (propriété des leases IPTV) : ouvert, bloquant pour la clôture de C6.
- P1-1, P1-2, P1-3 breaker : confirmés présents sur `main` @ `7d36b42`, non corrigés.
- P2 (overflow, horloge sous verrou, drainage O(n) sous verrou) : confirmés, non corrigés.
- Risque complémentaire découvert en Phase A : `breakerEventValidity` survit au reset provider (`IPTVStore+Providers.swift:277`) sans renouvellement d'identifiant de génération — à traiter lors de la reprise (exigence §3.2 de la mission).
- Risque owner-generator (`&+=`) : hors périmètre, non modifié, non déclaré résolu.

## 10. Validations restant à effectuer (ordre §10 de la mission)

1. Retrouver ou reconstituer les rapports C3-B.1 / C3-B.2-A / C3-B.2-A.1 (référence architecture Phase B).
2. Disposer d'une toolchain Swift 6 / Xcode (Mac) — sans elle, toute implémentation restera `NOT_RUN`.
3. Refaire les précontrôles §1.1 depuis l'état réel de `main` (qui aura pu avancer).
4. Phases B→H (architecture, P1-1, P1-2, P1-3, P2, tests déterministes, documentation).
5. Phase I : `git diff --check`, tests IPTVKit, six suites SPM, compilation tvOS, IPA + SHA-256, workflows Bitrise/GitHub Actions/Codemagic, recette Apple TV réelle.

## 11. Décision concernant le lot suivant

**Ne pas ouvrir P1-02 ni aucun lot dépendant.** Les critères de sortie §11 ne sont satisfaits sur aucun point (aucune case cochable) : les trois P1 sont confirmés mais non corrigés, rien n'est compilé ni testé, et la référence d'architecture est manquante. C3-B n'est pas clôturé.

## 12. Politique Git

Aucun commit, aucun push, aucune branche créée. Le présent rapport est un fichier non suivi dans le working tree. Conformément à §13, toute suite (commit/push du rapport, ou reprise de l'implémentation) requiert une autorisation explicite.
