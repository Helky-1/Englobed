# LOT 4.5-C6-R6 — Propriété et cycle de vie des leases IPTV

> **Date :** 31 décembre 2026<br>
> **Base :** `main` @ `e725d78870801021476467b602798702f17c9882`<br>
> **Branche de travail :** `vibe/lot-4-5-c6-r6-57eaeb`<br>
> **Statut :** C2 `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN`<br>
> **Verdict :** **CORRECTIONS IMPLÉMENTÉES — VALIDATION DIFFÉRÉE** — compilation, tests Swift, câblage TV/AetherEngine réel et recette Apple TV restent à exécuter. RP-29/P1-3 reste ouvert.<br>
> **Git :** changements locaux non commités, aucun push, aucune PR.

---

## C2 — Corrections des défauts P1 après audit indépendant V1

> **État courant :** les sections A–H suivantes conservent l’analyse et l’implémentation R6 initiales à titre historique. Cette section C2 décrit les corrections localement ajoutées après V1, sans commit ni push.

### Architecture ajoutée

- **Load et callbacks :** `PlaybackSessionEventGate` porte génération, `request.id`, owner, annulation, arrêt et exigence de commit. `PlayerView+Load.swift` l’applique avant/après `engine.load`, avant le commit et autour de `play()`/`pause()`. Le cleanup est refusé si la génération/requête a changé ou si un lease de remplacement est actif.
- **Combine :** `PlayerView+Lifecycle.swift` recrée `state` et `playbackPhase` dans `playbackBag` à chaque load, avec réception sur `RunLoop.main`. `dropFirst()` écarte la valeur rejouée ; l’opérateur partagé `playbackSessionEvents` filtre avec l’identité capturée à l’abonnement. `.ended`/`.error` exigent le commit, sans filtrer les autres états pendants nécessaires aux autres univers.
- **Retry :** `IPTVPlaybackReopenResult` conserve l’owner même en échec. `retryLiveLoad` vérifie Task, génération, requête, channel, acquisition courante et owner latest avant adoption ou mutation d’erreur.
- **Breaker :** `IPTVStore+Breaker.swift` attribue une séquence par provider à la création. `IPTVCircuitBreaker.record(sequencedEvent:sequence:)` bufferise puis applique dans l’ordre logique ; `.skip` neutralise un événement obsolète sans bloquer les suivants. Les providers restent indépendants et le cooldown est inchangé.
- **Prefetch :** `latestPlayRequestPrefetchResolutionID` est distinct de la résolution de lecture et de l’owner. `IPTVPrefetchPolicy` autorise les mutations de succès uniquement tant que l’UUID est courant et non annulé. Les erreurs anti-ban pertinentes sont converties en événements breaker ; les erreurs transitoires, annulées ou obsolètes sont ignorées.

### Tests C2 ajoutés — tous `NOT_RUN`

- 11 tests `PlaybackSessionEventGateTests` : reset/provider pendant load, ancien owner/engine récent, comportement non IPTV, playing/ended/error/phase retardés, annulation avec événement en file et replay initial, avec vrais publishers Combine.
- 6 tests `IPTVCircuitBreakerSequencingTests` : inversions success/failure, erreurs successives, skip d’owner, providers indépendants et cooldown.
- 9 tests `IPTVPrefetchPolicyTests` : 403/429/509/max-connections, erreur transitoire, annulation, réponse obsolète, succès courant/obsolète et préservation de l’owner actif.
- 5 tests `IPTVPlaybackReopenResultTests` : acquisition valide, invalidation pendant reopen, échec légitime, provider mismatch et owner précédent requis.

Les 19 tests R6 sont conservés sans modification. Les tests C2 exercent les politiques partagées utilisées en production, Combine et l’actor ; ils ne prouvent pas le câblage exécutable du singleton TV ou du moteur AetherEngine réel, faute de cible de tests TV et de toolchain Apple.

### Validation et limites C2

`git diff --check`, recherches statiques des libérations globales/anciennes API, revue des suspensions et callbacks, diff des manifestes vide, délimiteurs lexicaux de 30 fichiers Swift sans échec, JSON valide, parité YouTube 364 clés / 15 catalogues, scan de motifs de secrets à zéro, liens relatifs Markdown sans cible manquante et SHA-256 inchangé des tests R6 ont été exécutés. **Compilation, type-check, 31 nouveaux tests, 19 tests R6, six suites SPM, builds tvOS et recette device sont `NOT_RUN`.** YouTube, Twitch, VOD et navigation ont seulement été revus statiquement. RP-29/P1-3 reste ouvert et l’invariant G n’est pas déclaré garanti fonctionnellement.

---

## A. État initial — archive R6

### Précontrôles exécutés

- Dépôt vérifié : `https://github.com/Helky-1/Englobed`, racine `/workspace/github__Helky-1__Englobed`.
- Branche initiale : `main`.
- HEAD local initial : `e725d78870801021476467b602798702f17c9882`.
- `origin/main` interrogé avec `git ls-remote` : même SHA.
- `main`, `origin/main` et HEAD : synchronisés, avance/retard `0/0`.
- Working tree initial propre, y compris les fichiers non suivis ; aucune modification préexistante à préserver.
- Branche dédiée créée depuis ce SHA après approbation humaine du contrat : `vibe/lot-4-5-c6-r6-57eaeb`.
- Aucun reset, clean, checkout forcé, stash, commit ou push effectué.

### Documents lus intégralement

- `CLAUDE.md`, `README.md`, `docs/README.md`.
- `docs/EnglobeD_ROADMAP_TECHNIQUE_UX_UI.md` et `docs/audits/englobed-refactoring-roadmap.md`.
- `docs/audits/lot-4-5-lecteur.md`, `docs/audits/lot-4-5-arbitrages.md`.
- `docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md` (RP-29/P1-3).
- `docs/validation.md`, `docs/audits/post-refactoring-static-review.md`.
- `.cursor/rules/englobed-iptv-perf.mdc`, `Packages/IPTVKit/README.md` et `Packages/IPTVKit/Package.swift`.

### Environnement

`swift`, `swiftc`, `xcodebuild`, `xcodegen`, `sourcekit-lsp`, `swift-format` et `swiftlint` sont absents du sandbox Linux. Aucune compilation ou exécution Swift n’est donc déclarée.

---

## B. Diagnostic

Les défauts ci-dessous sont **démontrables statiquement** sur le SHA initial. Ils n’ont pas été reproduits sur Apple TV.

### B.1 Courses démontrées dans le code

1. **Double acquisition et fuite de slot** — `IPTVStore+Playback.swift:9-44` (base). Deux `beginPlayback` pouvaient franchir `await breaker.allowRequest()` sans identité réservée. Avec `maxConnections == 2`, deux `open` réussissaient puis `lease.didOpen` écrasait le même lease. Un seul `endPlayback` ne fermait qu’un slot.
2. **Ancienne opération fermant le nouveau lease** — après `await buildPlayRequest`, une erreur A appelait `endPlayback()` global (`IPTVStore+PlayRequest.swift:71-77,116-146`, base). Si B avait ouvert son lease pendant la suspension, A fermait B. Les mêmes appels globaux existaient dans `PlayFlow.swift:310-313` et `PlayerScreen+Zap.swift:166-176` (base).
3. **Reconnexion obsolète** — `PlayerView+Live.swift:382-400` (base) ne revalidait génération/annulation que sur le succès. Sur `nil` après `await reconnectPlaybackURL`, l’ancienne tâche appelait `handleStreamOpenFailure`, donc une libération globale, sans garde de génération ou d’owner.
4. **Changement de provider avec ancien slot orphelin** — `lease.didOpen(B)` pouvait remplacer le provider A sans `close` de la barrière A (`IPTVStore+Playback.swift:37-40`, base). Les fermetures préventives des appelants ne couvraient pas les courses précédentes.
5. **Reset invalidant une lecture** — `providersChanged()` appelait `tearDownCatalog()` (`IPTVStore+Providers.swift:9-12`, base), qui pouvait vider les barrières et remplacer le lease sans `close` (`:250-275`, base). `activePlaybackProviderId == nil` ne détectait pas non plus une acquisition pendante (`:386-387`, base).
6. **Fallback/retry globales** — claims et formats étaient modifiés après `await` sans owner (`IPTVStore+Playback.swift:221-257,275-295`, base) ; le retry max-connections libérait et rouvrait globalement (`:180-211`, base).
7. **Handoff de zap refusé sans libération** — après `noteZapSlot`, `switchLiveChannel` pouvait refuser une URL invalide ou un modèle arrêté puis retourner sans résultat (`PlayerView+Live.swift:75-93`, base). L’appelant terminait néanmoins le commit sans `endPlayback` (`PlayerScreen+Zap.swift:136-143`, base), tandis que le modèle conservait l’ancienne requête : le nouveau slot pouvait rester orphelin.

### B.2 Matrice exhaustive avant correction

| Scénario | Acquisition | Transfert | Libération | Risque |
|---|---|---|---|---|
| Première lecture | `makePlayRequest` → `begin` → `open` → `didOpen` | Aucun owner | `stop` / erreur global | Courses de begin et fermeture croisée |
| Zapping rapide | Prefetch sans slot puis begin au commit | `zapTurn`, pas owner de lease | `prepareLiveChannelSwitch`, `noteZapSlot` | Ancien token pouvant fermer le nouveau slot |
| Double pression | Debounce + générations UI | Bool `slotOpened` | `endPlayback()` global | Garde UI insuffisante pour le lease |
| Annulation avant open | Attente breaker/grâce | Aucun owner pendant l’attente | Pas de slot si attente annulée | Reprise après breaker sans garde et phases globales |
| Annulation après open | Slot déjà ouvert | Owner absent de `PlayRequest` | Erreur/stale caller global | Fermeture du lease récent ou fuite |
| Fallback TS → HLS | Réutilisation de `holdsSlot` | Claim global | Claim global | Mutation obsolète du format/claim ; pas de double open démontré sur le chemin isolé |
| Reconnexion | URL sur slot existant | Génération moteur seule | Échec global | Branche `nil` sans revalidation après await |
| Retry max-connections | `end` → sleep 3 s → `begin` | Compteur global | Global avant/après attente | Libération/reouverture d’une session plus récente |
| Retour arrière / stop | Slot existant | `PlayerModel` sans owner IPTV | `endPlayback()` global | Ancien écran/modèle fermant une session récente |
| Changement de provider | Barrière du nouveau provider | `didOpen` écrasant l’ancien lease | Ancien slot non fermé sur begin concurrent | Fuite |
| Reset du catalogue | Conservation conditionnée par un flag | `activePlaybackProviderId` comme garde | Reset sans `close` | Lease actif ou pendant invalidé silencieusement |
| Erreur réseau | Selon chemin | Aucun owner | `handleStreamOpenFailure` global | Erreur tardive A fermant B |

---

## C. Architecture retenue

### C.1 Contrat de propriété

- `IPTVPlaybackLease.Owner` est un token `Hashable + Sendable` à `rawValue` monotone, émis par `IPTVPlaybackOwnerGenerator`.
- Le lease distingue `owner`, `providerId`, `isOpening` et `holdsSlot`. `holdsSlot` ne devient vrai que dans `didOpen`, appelé uniquement après un `open` barrière réussi.
- API publique : `begin(owner:providerId:)`, `didOpen(owner:providerId:)`, `end(owner:)`, `isCurrentOwner`, `canReopen(owner:latestOwner:)`.
- `begin` retourne `.needsOpen`, `.alreadyHeld`, `.alreadyOpening`, `.transfer`, `.replace(previousProviderId:)`, `.providerMismatch` ou `.superseded`.
- Un owner plus ancien ne peut ni rouvrir ni transférer ni libérer le lease d’un owner plus récent. `end` d’un owner obsolète est un no-op ; un second `end` est idempotent.
- `PlayRequest` porte `iptvPlaybackOwner` et `iptvLiveFormat`, tous deux `nil` hors IPTV. `PlayerModel` conserve cet owner dans `request` à travers zaps, fallback et reconnexion.
- `IPTVPlaybackAcquisition` retourne le nouvel owner après une réouverture ou un retry max-connections. L’appelant doit l’adopter ou le libérer s’il est obsolète.
- `IPTVZapTurn` conserve le debounce UI. La libération exige en plus l’owner associé ; le booléen `slotOpened` ne suffit plus.

### C.2 Transferts et concurrence

- Nouveau owner, même provider et slot ouvert : `.transfer`, sans second `open`.
- Nouveau owner, autre provider : `.replace(previousProviderId:)`, fermeture de l’ancienne barrière avant la nouvelle acquisition.
- Même owner, même provider et slot ouvert : `.alreadyHeld` pour fallback/reconnexion, sans double open.
- Même owner pendant une acquisition : `.alreadyOpening`, pas de second open.
- Après chaque suspension : revalidation de `latestPlaybackOwner`, du lease courant, de `Task.isCancelled` et, dans `PlayerModel`, de `loadGeneration` et du channel capturé.
- Les requêtes de lecture ont un `UUID` identifiant la résolution la plus récente. Un prefetch utilise un UUID local sans remplacer cette identité globale ; il ne modifie ni le format global ni `lastPlayError` de la session active. Une URL préchargée n’est réutilisée que si son format est toujours courant.
- Les Tasks de circuit breaker revalident leur owner/résolution dans la Task, pas seulement avant son lancement.
- `Task.cancel()` n’est jamais considéré comme une garantie d’arrêt immédiat.

### C.3 Invariants A–L

| Invariant | Mécanisme |
|---|---|
| A. Un seul propriétaire logique | `latestPlaybackOwner` + owner pending/open unique dans le lease |
| B. Ancien owner incapable de fermer le nouveau | Comparaison monotone, garde exacte dans `end`, garde latest dans le store |
| C. `holdsSlot` après open réussi | `didOpen` uniquement dans la branche `barrier.open == true` |
| D. Échec sans slot artificiel | Pending sans `holdsSlot` ; échec d’open sans `didOpen` ; pending release sans `close` |
| E. Fermeture du seul slot de l’owner | `end(owner:)` retourne le provider uniquement pour l’owner exact, puis un seul `close` |
| F. Libération répétée idempotente | Premier `end` efface l’owner ; appels suivants no-op |
| G. Opération obsolète inerte | Owner + résolution + génération + annulation revérifiés après await et dans les Tasks |
| H. Fallback sans double open | Même owner (`.alreadyHeld`), claims owner-guardés |
| I. Reconnexion cohérente | Mid-stream sur le même owner ; retry après release avec nouvel owner et `canReopen` |
| J. Grâce anti-ban préservée | `IPTVConnectionBarrier.releaseGrace` inchangé ; `close` seulement après `end` apparié |
| K. Changement de provider sans fuite | `.replace` ferme l’ancien provider ; teardown provider appelle `endCurrentPlayback` puis invalide les owners |
| L. Reset sans invalidation silencieuse | `IPTVPlaybackResetPolicy` préserve pending/open si demandé et utilise `lease.providerId`, y compris pendant |

---

## D. Modifications

### Code Swift

| Fichier | Justification |
|---|---|
| `Packages/IPTVKit/Sources/IPTVKit/IPTVPlaybackLease.swift` | Nouveau noyau owner, acquisition, génération monotone, reprise et politique de reset |
| `Packages/IPTVKit/Sources/IPTVKit/AntiBan.swift` | Déplacement du lease vers son fichier dédié ; barrière et grâce inchangées |
| `TV/Sources/IPTVStore.swift` | Ajout du générateur, du latest owner et de l’identité de résolution |
| `TV/Sources/IPTVStore+Playback.swift` | Acquisition/transfert/libération owner-aware, retry, fallback, reconnexion et gardes des Tasks |
| `TV/Sources/IPTVStore+PlayRequest.swift` | Owner dans les requêtes, gardes après await et isolation du prefetch/format |
| `TV/Sources/IPTVStore+Providers.swift` | Préservation pending/open au reset et fermeture explicite lors d’un teardown provider |
| `TV/Sources/IPTVStore+EPG.swift` | Alignement des commentaires sur le contrat owner |
| `TV/Sources/PlayRequest.swift` | Propagation de l’owner et du format IPTV, avec défauts `nil` hors IPTV |
| `TV/Sources/PlayFlow.swift` | Libération de l’owner de la requête obsolète au lieu d’un end global |
| `TV/Sources/PlayerScreen.swift` | État owner de l’écran et du commit zap ; libération owner au `onDisappear` |
| `TV/Sources/PlayerScreen+Zap.swift` | Association zap token + owner, libération si le handoff est refusé et protection contre l’arrêt d’un modèle plus récent |
| `TV/Sources/PlayerScreen+Lifecycle.swift` | Gardes owner au start et libération owner au finish |
| `TV/Sources/PlayerView+Lifecycle.swift` | `stop()` ne libère que l’owner IPTV de la requête |
| `TV/Sources/PlayerView+Live.swift` | Recovery/fallback/reconnexion capturant owner + channel + génération ; handoff de zap avec résultat explicite |
| `TV/Sources/PlayerView+Recovery.swift` | Probe TS, timeout et retry live owner-aware, y compris reprise après release |
| `TV/Sources/PlayerView+PlaybackPhase.swift` | Succès de lecture associé à l’owner courant |
| `Packages/IPTVKit/Tests/IPTVKitTests/AntiBanTests.swift` | Retrait de l’ancien test d’API sans owner, remplacé par la suite dédiée |
| `Packages/IPTVKit/Tests/IPTVKitTests/IPTVPlaybackLeaseTests.swift` | 19 tests déterministes avec vrais appels barrière et enregistreur open/close |

### Documentation

- Présent rapport : matrice, contrat, preuves et limites.
- `docs/validation.md` : nouvelle section courante C6-R6 et archivage de R5.
- `docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md` : RP-29/P1-3 mis à jour sans clôture.
- `docs/EnglobeD_ROADMAP_TECHNIQUE_UX_UI.md` : journal v1.7.
- `docs/README.md` : index du présent rapport.
- `README.md`, `Packages/IPTVKit/README.md`, `.cursor/rules/englobed-iptv-perf.mdc` : contrat anti-ban owner-aware.

Aucune dépendance, aucun manifeste, aucun `Package.resolved`, aucun fichier Twitch ou de localisation n’a été modifié.

---

## E. Tests

### Tests ajoutés — tous `NOT_RUN`

| Exigence | Test(s) |
|---|---|
| 1. Acquisition réussie | `acquisitionSucceedsOnlyAfterOpen` |
| 2. Acquisition échouée | `failedAcquisitionLeavesNoArtificialSlot` |
| 3. Libération normale | `normalReleaseClosesOwnedSlot` |
| 4. Double libération | `doubleReleaseDoesNotCloseTwice` |
| 5. Ancien owner libérant le nouveau | `staleOwnerCannotReleaseTransferredLease` |
| 6. Deux acquisitions concurrentes | `concurrentAcquisitionsKeepSingleLogicalOwner` |
| 7. Annulation pendant acquisition | `cancellationDuringAcquisitionReleasesPendingOnly` |
| 8. Annulation après acquisition | `cancellationAfterAcquisitionClosesOwnedSlotOnce` |
| 9. Reconnexion owner valide | `validReconnectReusesExistingSlot`, `retryAfterReleaseRequiresLatestOwner` |
| 10. Reconnexion owner obsolète | `staleReconnectCannotReclaimLease` |
| 11. Fallback sans double open | `fallbackDoesNotDoubleOpen` |
| 12. Retry max-connections | `maxConnectionRetryRespectsGraceAndOwner` |
| 13. Zapping A → B → C | `zappingAtoCRejectsCancelledOwners` |
| 14. Stop pendant reconnexion | `stopDuringReconnectCannotCloseNewOwner` |
| 15. Reset catalogue pendant lecture | `catalogResetPolicyPreservesPendingAndOpenOwnership`, `ownerGeneratorStaysMonotonicAcrossLeaseResets` |
| 16. Changement de provider | `providerChangeClosesOnlyPreviousProvider` |
| Gardes supplémentaires | `sameOwnerCannotDoubleBeginOrChangeProvider` |

Les tests utilisent les vraies méthodes `IPTVConnectionBarrier.open/close`, un enregistreur du nombre d’appels, des owners explicites et des dates injectées. Ils ne contiennent aucun `Task.sleep` ni temporisation arbitraire. Ils valident les transitions du noyau, **pas** l’ordonnancement réel des Tasks de l’application.

### Contrôles réellement exécutés

- `git diff --check` : réussi.
- Recherche repo-wide des anciennes API sans owner : aucun appel Swift restant.
- Recherche de marqueurs de conflit : aucune occurrence.
- Vérification lexicale des délimiteurs sur les 18 fichiers Swift modifiés/créés : réussie.
- `python3 -B -m json.tool scripts/localization/tv-strings.json` : réussi.
- `python3 -B scripts/localization/build.py --check-youtube` : réussi, **364 clés / 15 catalogues**.
- Diff des manifestes et de `project.yml` : vide.
- Revue statique des appelants `beginPlayback`, `endPlayback(owner:)`, `reopenPlayback`, fallback et reconnexion.

### Contrôles non exécutés

- `swift test --package-path Packages/IPTVKit` et les cinq autres suites SPM.
- Compilation/type-check Swift, diagnostics de concurrence et contrats publics par le compilateur.
- Tests des Tasks réelles, courses MainActor, callbacks AVPlayer et ordonnancement réseau.
- `xcodegen generate`, builds tvOS des deux variants, IPA et CI.
- Format/lint Swift et recette Apple TV : zapping, fallback TS/HLS, reconnexion, max-connections, reset et changement de provider.

---

## F. Risques résiduels

### Corrigés statiquement

- Propriété explicite pending/open et transfert monotone.
- Libérations obsolètes et répétées.
- Double open sur acquisitions concurrentes dans le modèle de lease.
- Fermeture croisée lors des zaps, erreurs tardives et reconnexions obsolètes.
- Fuite lors d’un changement de provider, d’un handoff de zap refusé et reset inconsidéré du lease.
- Double open évité pour fallback/reconnexion sur le même owner.
- Annulation HLS/retry nettoyant le claim ou la phase sans toucher à un owner plus récent.

### Non corrigés ou à valider

- **Compilation et concurrence réelles non prouvées** : les gardes statiques peuvent encore contenir une erreur de type, d’isolation ou de capture.
- **API publique IPTVKit modifiée** : les anciennes méthodes `begin(providerId:)`, `didOpen(providerId:)` et `end()` sont supprimées. Tout consommateur externe doit migrer vers les API owner. `IPTVConnectionBarrier.open/close` reste une API de comptage ; la garantie de propriétaire est appliquée par le store et le lease, pas par un token dans la barrière elle-même.
- **Ordonnancement AVPlayer/MainActor** : les callbacks moteur et la reconstruction SwiftUI doivent être recettés sur device. Les sinks Combine actuels ne portent pas d’identifiant d’émission propre à chaque load ; les gardes des Tasks ne prouvent donc pas, à elles seules, le rattachement d’un callback déjà en file à la bonne génération. Aucun dysfonctionnement n’a été reproduit et aucune refonte des abonnements n’a été introduite dans ce lot.
- **Reset avec services temporairement absents** : le lease est préservé, mais une reconnexion peut échouer et présenter une erreur si le catalogue/service n’est pas encore réhydraté.
- **Prefetch** : il ne publie plus `lastPlayError` ni le format global ; le commit refait la résolution si le format a changé. Ce changement doit être recetté pour vérifier l’absence de régression de zapping.
- **Fréquence des owners** : monotone pendant la vie du store ; aucun owner n’est persisté, ce qui est sans objet après un redémarrage où les Tasks disparaissent.

---

## G. État Git

- Branche : `vibe/lot-4-5-c6-r6-57eaeb`.
- Base : `e725d78870801021476467b602798702f17c9882`.
- État final : 23 fichiers suivis modifiés et 3 fichiers non suivis, soit 18 fichiers Swift et 8 fichiers de documentation/règles.
- `git fetch origin main` et `git ls-remote origin refs/heads/main` finaux confirment le même SHA pour HEAD, `main` et `origin/main` ; divergence `0/0`.
- Changements présents uniquement dans le working tree, non commités.
- Aucun commit, push, merge, reset, rebase, stash ou PR.
- `origin/main` n’a pas été modifié.

---

## H. Statut

**BLOQUÉ.**

L’architecture approuvée et l’implémentation ciblée sont présentes et relues statiquement. Les critères d’acceptation exigeant des tests de concurrence qui passent, une compilation et l’absence de régression de zapping ne sont pas démontrés. RP-29/P1-3 ne doit pas être clos avant :

1. compilation tvOS et type-check des contrats publics ;
2. exécution d’IPTVKit et des cinq autres suites ;
3. tests d’intégration des Tasks réelles ;
4. recette Apple TV du zapping, fallback, retry, reconnexion, reset et changement de provider.
