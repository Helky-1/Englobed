# MAIN-03 — Réconciliation documentaire de la roadmap EnglobeD

> **Mission :** MAIN-03 (suite de MAIN-01 et MAIN-02) — établissement d'une source de vérité technique par réconciliation entre historique réel de `main`, commits intégrés, code présent, tests présents, rapports d'audit, roadmap, registre des risques et preuves CI.
> **Date :** 31 décembre 2026.
> **Dépôt :** `https://github.com/Helky-1/Englobed` — clone local `/workspace/github__Helky-1__Englobed`.
> **Lecture seule stricte** : `GIT_NO_LAZY_FETCH=1` sur toutes les commandes Git ; sources distantes = API GitHub via `gh` uniquement ; aucune production écrite dans le dépôt (tout sous `/tmp/englobed-main-audit/`).
> **Statut final : READY_WITH_OPEN_RISKS.**

---

## 1. Résumé exécutif

1. **Baseline MAIN-02 confirmée à l'identique** : branche `main`, HEAD = `origin/main` = `4177bdd005acce17053c0a61884e2d6bbc798c54` (vérifié aussi **dans le distant réel** via API GitHub : `main` n'a pas avancé), working tree propre, promisor `blob:none`, 2 packs / 5032 objets, aucune opération Git en cours. Empreintes initiales **strictement identiques** aux empreintes finales de MAIN-02. Pas de condition STOP.
2. **Tous les lots documentés comme « non commités » sont en réalité intégrés sur `main`** : LOT 2.4 (`f81a61e`), LOT 2.5 (`a4a6030` + `806e649`), LOT 4.5-C6 initial (`e725d78`), R6+C2/RP-29 (`a78a6a9` + `98c0b41` + `973f702`), LOT 4.6/RP-28 (`40f2afe`), LOT 4.8/RP-26 (`fed2c39`), harmonisation CI multiplateforme (`e9ce354`), RP-31 (`4177bdd`). **Aucun lot n'est à réimplémenter.**
3. **Schéma directeur de la dérive documentaire** : les fiches de lot sont rédigées *avant* le push, puis jamais mises à jour *après* le push direct sur `main`. Certaines sections ont été mises à jour (roadmap LOT 2.3, LOT 2.5), d'autres non (LOT 2.4, LOT 4.6, LOT 4.8, R6/C2, RP-01, A3 focus Music).
4. **Découverte prioritaire** : le commit `7d36b42` a **retiré le focus de recherche Music** (`.searchFocused` / `.defaultFocus`) introduit par l'A3 du LOT 4.6 — **ce retrait n'est documenté nulle part**, alors que `docs/validation.md:209` et `docs/audits/lot-4-6-recherche.md:78` affirment encore que Music « gagne `.searchFocused` et `.defaultFocus` ». Évolution de périmètre non arbitrée dans les documents → **arbitrage utilisateur/produit requis** (ne pas restaurer unilatéralement).
5. **Preuve de défaut de compilation corrigé post-hoc** : `98c0b41` corrige dans `IPTVPlaybackLease.begin` un `if let currentOwner = owner` qui capturait le paramètre non-optionnel au lieu de `self.owner` — le code de `a78a6a9` **ne pouvait pas compiler en l'état**. Cela illustre concrètement RS-02 et confirme qu'aucune compilation n'est consignée pour ces SHA.
6. **Zéro preuve CI sur le HEAD actuel** : la preuve d'exécution la plus récente est le run **Bitrise `7690411`** (30/12, ExitCode 0, six suites vertes, build tvOS default variant) — soit **16 commits derrière HEAD**. Aucun run GitHub Actions après le 29/12 (dernier succès 28/12, Xcode 26.3/SDK 26.2, antérieur à la cible tvOS 26.6 → non applicable). Codemagic : aucun run accessible ; sa configuration a été corrigée dans `e9ce354` (six suites, RP-01 côté code) sans exécution.
7. **RP-29/P1-3 et RP-31 restent ouverts** (P1), tout comme RP-28, RP-26, RP-05/RS-07/VD-11, RP-09. Les corrections sont intégrées et statiquement cohérentes ; **rien n'est validé runtime sur le HEAD**.

---

## 2. État Git initial (Phase A)

| Contrôle | Résultat | Comparaison MAIN-02 |
|---|---|---|
| Branche | `main` | identique |
| HEAD local | `4177bdd005acce17053c0a61884e2d6bbc798c54` | identique |
| `origin/main` (réf locale) | `4177bdd…` | identique |
| `main` distant réel (API GitHub `git/ref/heads/main`) | `4177bdd…` — **aucun commit amont nouveau** | confirmé à jour |
| Working tree | propre : 0 staged, 0 unstaged, 0 non suivi | identique |
| Index | `.git/index` 130906 octets, mtime 2026-12-31 23:24 (inchangé) | identique |
| Opérations Git en cours | aucune (pas de MERGE_HEAD/CHERRY_PICK_HEAD/rebase/sequencer) | identique |
| Configuration promisor | `remote.origin.promisor=true`, `partialclonefilter=blob:none` | identique |
| Packs | 2 packs (4,27 Mio), 5032 objets en pack, 0 loose, 0 garbage | identique |
| Références | `refs/heads/main` + `refs/remotes/origin/main` uniquement, toutes deux à `4177bdd` | identique |
| Empreintes (worktree 1069 fichiers SHA-256+stat, `.git` 34 fichiers SHA-256+stat, refs, HEAD, status) | figées dans `m03-phaseA-*` | **IDENTIQUES aux `phaseF-*` de MAIN-02** |

**Condition STOP : non déclenchée.** L'historique local contient 459 commits (objets commit présents ; blobs historisés toujours non résolus localement, non récupérés).

---

## 3. Documents consultés (Phase B)

| Document | Date / base déclarée | Statut annoncé | Niveau de preuve | Contradictions constatées |
|---|---|---|---|---|
| `docs/EnglobeD_ROADMAP_TECHNIQUE_UX_UI.md` (927 l.) | journal jusqu'à v1.8 + suivi Twitch | statuts par lot | déclaratif | Sections LOT 2.3/2.5 **à jour** post-commit ; sections LOT 2.4, 4.6, 4.8, R6/C2 **périmées** (« non commité ») |
| `docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md` (87 l.) | 30–31/12 | registre central | déclaratif | RP-01 dit « Codemagic 4/6 suites » alors que `e9ce354` a corrigé la config ; RP-28/29/31 cadrés « branche non commitée » alors que intégrés ; RS-07 « non commité » |
| `docs/validation.md` (889 l.) | archives 23–31/12 | source de vérité datée des preuves | déclaratif + liens de runs | §LOT 4.6 A3 (ligne 209) contredit par `7d36b42` ; §LOT 2.4 « non commité » contredit par `f81a61e` ; §R6/C2 « non commité » contredit par `a78a6a9` |
| `docs/audits/lot-2-4-dependances.md` (97 l.) | base `fdd6958`, branche `vibe/lot-2-4-e8e10b` « non commité » | IMPLEMENTED+STATICALLY_REVIEWED+NOT_RUN | contrôles statiques listés | Contenu **identique** au commit `f81a61e` (patch `make-ipa.sh` vérifié ligne à ligne) — seul l'en-tête Git est périmé |
| `docs/audits/lot-2-5-etude-tests-lecteur.md` (114 l.) | 30/12, branche `vibe/lot-2-5-tests-lecteur-82a11d` | approche 1 validée, NOT_RUN | contrôles statiques | Correspond aux commits `a4a6030`+`806e649` ; section roadmap **à jour** |
| `docs/audits/lot-4-5-c6-r6-iptv-leases.md` (272 l.) | base `e725d78`, branche `vibe/lot-4-5-c6-r6-57eaeb` « non commité » | C2 IMPLEMENTED+STATICALLY_REVIEWED+NOT_RUN, RP-29 ouvert | contrôles statiques | Code intégré via `a78a6a9`+`98c0b41`+`973f702` ; en-tête Git périmé |
| `docs/audits/lot-4-6-recherche.md` (215 l.) | base `1cd563d`, branche « sans commit ni push » | A1–A5 IMPLEMENTED+NOT_RUN | contrôles statiques | Intégré via `40f2afe` ; §3.3 A3 (focus Music) **contredit par `7d36b42`** |
| `docs/audits/lot-4-8-accessibilite.md` (117 l.) | base `027b985`, branche `vibe/lot-4-8-accessibility-35bf2b` | IMPLEMENTATION_PARTIAL | contrôles statiques | F1–F4 intégrés via `fed2c39` (liste de fichiers identique) ; statut périmé |
| `docs/audits/twitch-proxy-only.md` (92 l.) | base `7d36b42`, « changements locaux sans commit ni push » | IMPLEMENTED+STATICALLY_REVIEWED+NOT_RUN, RP-31 ouvert | contrôles statiques | Le commit `4177bdd` **est** ce travail ; cadrage « non commité » périmé, contenu technique exact |
| `ENGLOBED_MULTIPLATFORM_IPA_REPORT.md` (281 l.) | HEAD audité `e725d78` | snapshot d'audit + modifs locales | audit statique + inspection d'artifact historique | Assume lui-même être une « photographie avant push direct » ; le push a eu lieu (`e9ce354`) — document historique exact mais ne décrit plus l'état Git |
| `docs/audits/lot-4-5-lecteur.md`, `lot-4-5-arbitrages.md` | 31/12 (`41829ab`, `41c958e`) | audit RP-27, arbitrages A1–A4 proposés | lecture statique | Historique exact ; RP-27 toujours ouvert, aucun code |
| `docs/audits/lot-2-3-c3-matrice-accessibilite.md` | 30/12 (`027b985`) | C3 documentaire | inventaire statique | Exact ; recette device NOT_RUN |
| `bitrise.yml`, `codemagic.yaml`, `.github/workflows/build-ipa.yml`, `scripts/make-ipa.sh`, `scripts/test-packages.sh` | état HEAD | config CI courante | lecture + patchs API | Post-`e9ce354`, **jamais exécutés** dans cette version |

**Enseignement transverse** : les fiches de lots sont des archives pré-push. La mention « branche X, sans commit ni push » dans un document ne décrit pas l'état de `main` — seul l'historique Git et les patchs API font foi. `docs/validation.md` le rappelle lui-même en fin de fichier (« les fiches de lots sont des archives historiques »), mais ses propres sections « état courant » violent cette règle.

---

## 4. Historique réel des lots (Phase C)

Reconstitué par `git log` local (459 commits, objets commit présents) + patches/statistiques API GitHub par commit. Ordre chronologique (plus ancien → plus récent) :

| Lot | Commits (rôle) | Fichiers / volume | Présent dans HEAD `4177bdd` |
|---|---|---|---|
| **LOT 2.3** | `5fa3b5c` (C1 helper+7 tests, +143) → `6e4593e` (C1 3 appelants) → `ba823ee`/`2fd3e6c` (fixes build Direct focus) → `7690411` (C2 MusicNowPlayingState, 6 fichiers) → `de0e62f` (doc preuve CI) → `027b985` (C3 doc matrice) → `fdd6958` (clôture doc C4 CLOSED_AS_IS) ; configs Bitrise `2b61cb5`, `d7eabe5` | code C1/C2 + docs | **Oui** — vérifié : `ContentPresentationResolver.swift` + tests, `MusicNowPlayingState.swift`, appelants migrés |
| **LOT 2.5** | `a4a6030` (étude, approche 1) → `806e649` (4 tests RP-24 + docs, +89/−8) | 1 fichier de test + docs | **Oui** — 21 `@Test` dans `LiveTVChannelUIWindowTests.swift` (dont les 4 cas limites) |
| **LOT 4.8** | `fed2c39` (F1–F4, 21 fichiers, +226/−22) | 15 fichiers Swift + `EnglobedLoadingAccessibility.swift` (nouveau) + `PlayButtonInfoTests.swift` + docs | **Oui** — liste de fichiers du commit **identique** à la fiche ; 14 `@Test` dans `PlayButtonInfoTests.swift` (dont les 4 nouveaux) |
| **LOT 2.4** | `f81a61e` (injection `Package.resolved` dans `make-ipa.sh` + audit + docs, 5 fichiers, +126/−7) | patch `make-ipa.sh` vérifié | **Oui** — `make-ipa.sh:77-83` ; **racine `Package.resolved` toujours absente** (revérifié) |
| **LOT 4.5** (audit) | `41829ab` (audit lecteur) → `41c958e` (arbitrages A1–A4) | docs uniquement | Oui — RP-27 ouvert, **aucun code** (conforme) |
| **LOT 4.6** (RP-28) | `1cd563d` (audit doc) → `40f2afe` (A1–A5, 22 fichiers, +749/−454 : 4 suppressions, `SearchDebouncer`+tests, 9 modifiés) → **`7d36b42` (retrait focus Music, `MusicView.swift` −3 lignes)** | code + tests + docs | **Oui, avec retrait partiel A3** — suppressions A1 vérifiées dans l'arbre (0 symbole résiduel), `SearchDebouncer` utilisé dans 3 stores/écrans |
| **LOT 4.5-C6 initial** (RP-29 P1-1/P1-2/P2-1) | `e725d78` (18 fichiers Swift lecteur + 2 docs, +1342/−218) | seeks/génération, chrome/UIKit, états temporaires | **Oui** — `advanceLoadGeneration()` présent (`PlayerView+Scrub.swift:184`, appelé dans `PlayerView+Load.swift`) |
| **R6 + C2** (RP-29/P1-3) | `a78a6a9` (40 fichiers, +3478/−394 : `IPTVPlaybackLease.swift`, `PlaybackSessionEventGate.swift`, `Publisher+PlaybackSession.swift`, politiques prefetch/reopen/breaker, `IPTVStore+*`, `PlayerView+Load.swift`, `PlayRequest.swift`, 19 tests R6 + 31 tests C2, docs) → **`98c0b41`** (fix compile `self.owner`, +1/−1) → **`973f702`** (fix tests `didOpen` hors `#expect`, +6/−3) | cœur leases + gate + tests | **Oui** — vérifié dans l'arbre : `self.owner` (ligne 33), `let didOpen = …` (3 occurrences), typealias `PlayerPlaybackEventGate = PlaybackSessionEventGate<UUID, IPTVPlaybackLease.Owner>` (`PlayerView.swift:15`), gate utilisé dans `PlayerView+Load.swift` (`makePlaybackEventGate`, `gate.accepts`), `playbackSessionEvents` dans `PlayerView+Lifecycle.swift`, API owner complète dans `IPTVStore+Playback.swift` (`begin(owner:)`, `didOpen(owner:)`, `end(owner:)`, `canReopen`, `latestPlaybackOwner`), `PlayRequest.iptvPlaybackOwner` (ligne 49) |
| **CI multiplateforme** | `e9ce354` (7 fichiers, +400/−34 : 3 configs CI + `make-ipa.sh` + `test-packages.sh` nouveau + README + rapport IPA) | runner `xcode-27`, Xcode 27+ requis, runner de tests commun 6 suites, artifacts SHA-256/manifeste | **Oui** — **jamais exécuté** dans cette version |
| **RP-31** | `4177bdd` (29 fichiers, +345/−66) | cf. rapport MAIN-02 | **Oui** (HEAD) |

**Dépendances entre lots établies** : LOT 2.5 et LOT 2.3 C1/C2 sont **ancêtres du run Bitrise `7690411`** (preuve CI qui les couvre) ; R6/C2 dépend du C6 initial (`e725d78`) ; RP-31 dépend de `7d36b42` lui-même postérieur à R6/C2 ; la campagne de validation future devra couvrir **tous** ces lots ensemble sur un même SHA.

---

## 5. Matrice de vérité technique (Phase D)

Statuts cumulatifs. « Intégré » = présent dans `main` @ `4177bdd` (preuve : patchs API + grep arbre). « Runtime » = exécution réelle consignée.

| Lot | Implémentation | Tests présents | Commit intégré | Revue statique | Runtime | Risques | **Statut réel** |
|---|---|---|---|---|---|---|---|
| LOT 2.3 C1 | IMPLEMENTED | 7 `@Test` | `5fa3b5c`+`6e4593e` INTEGRATED | STATICALLY_REVIEWED | **Partiel** : run Bitrise `7690411` (7 tests C1 verts, build default) ; recette device NOT_RUN | RP-25 ouvert (recette) | **IMPLEMENTED + INTEGRATED + STATICALLY_REVIEWED + RUNTIME_VALIDATED(partiel, SHA 7690411 uniquement) + OPEN** (gate Phase 6) |
| LOT 2.3 C2 | IMPLEMENTED | pas de test dédié | `7690411` INTEGRATED | STATICALLY_REVIEWED (revue indépendante acceptée) | Partiel : suites vertes au `7690411` sans test C2 dédié ; recette NOT_RUN | RP-25 | **IMPLEMENTED + INTEGRATED + STATICALLY_REVIEWED + NOT_RUN(device) + OPEN** |
| LOT 2.3 C3 | IMPLEMENTED (documentaire) | n/a | `027b985` INTEGRATED | STATICALLY_REVIEWED | NOT_RUN | RP-25, VD-08 | **IMPLEMENTED + INTEGRATED + STATICALLY_REVIEWED + NOT_RUN + OPEN** |
| LOT 2.3 C4 | CLOSED_AS_IS (statu quo documenté) | n/a | pas de commit (décision) | documenté | n/a | RP-22/C6 soldé | **CLOSED** (développement) — recette globale Phase 6 |
| LOT 2.4 | IMPLEMENTED (injection script) | n/a | `f81a61e` INTEGRATED | STATICALLY_REVIEWED (`bash -n`) | NOT_RUN | RP-05, RS-07, VD-11 ouverts | **IMPLEMENTED + INTEGRATED + STATICALLY_REVIEWED + NOT_RUN + OPEN** |
| LOT 2.5 | IMPLEMENTED (approche 1) | 4 tests RP-24 (+suite existante) | `a4a6030`+`806e649` INTEGRATED | STATICALLY_REVIEWED | **Partiel** : ancêtre du run Bitrise `7690411` (suite EnglobeDCore verte, 214 tests — tests RP-24 non individualisés dans la preuve) ; RP-09 ouvert par design | RP-09, RP-24 | **IMPLEMENTED + INTEGRATED + STATICALLY_REVIEWED + RUNTIME_VALIDATED(partiel, suite globale) + OPEN** (RP-09) |
| LOT 4.5 (audit) | documentaire | n/a | `41829ab`+`41c958e` INTEGRATED | STATICALLY_REVIEWED | NOT_RUN | RP-27 ouvert | **IMPLEMENTED(doc) + INTEGRATED + STATICALLY_REVIEWED + NOT_RUN + OPEN** |
| LOT 4.5-C6 initial | IMPLEMENTED (P1-1/P1-2/P2-1) | aucun test ajouté | `e725d78` INTEGRATED | STATICALLY_REVIEWED | NOT_RUN | RP-29 | **IMPLEMENTED + INTEGRATED + STATICALLY_REVIEWED + NOT_RUN + OPEN** |
| R6+C2 (RP-29/P1-3) | IMPLEMENTED | 19 R6 + 31 C2 `@Test` (comptés dans l'arbre : 19/11/6/9/5) | `a78a6a9`+`98c0b41`+`973f702` INTEGRATED | STATICALLY_REVIEWED — **mais `98c0b41` prouve un défaut de compilation échappé à la revue** | NOT_RUN | RP-29 **OPEN bloquant C6**, RS-02 | **IMPLEMENTED + INTEGRATED + STATICALLY_REVIEWED + NOT_RUN + OPEN** |
| LOT 4.6 (RP-28) | IMPLEMENTED A1/A2/A4/A5 ; **A3 partiellement retiré** (`7d36b42`) | 3 `SearchDebouncerTests` + 3 tests YouTube réécrits | `40f2afe` INTEGRATED + `7d36b42` (retrait) | STATICALLY_REVIEWED | NOT_RUN | RP-28 OPEN + retrait focus non documenté | **IMPLEMENTED + INTEGRATED + PARTIALLY_IMPLEMENTED(A3) + STATICALLY_REVIEWED + NOT_RUN + OPEN** |
| LOT 4.8 (RP-26) | IMPLEMENTED F1–F4 | 4 tests `PlayButtonInfo` (14 `@Test` total fichier) | `fed2c39` INTEGRATED | STATICALLY_REVIEWED | NOT_RUN | RP-26 OPEN (skeletons silencieux à arbitrer, VD-08) | **IMPLEMENTED + INTEGRATED + STATICALLY_REVIEWED + NOT_RUN + OPEN** |
| CI multiplateforme | IMPLEMENTED (configs) | runner 6 suites | `e9ce354` INTEGRATED | STATICALLY_REVIEWED (YAML parsé, smoke test factice) | **NOT_RUN — jamais exécuté** | RP-01 (config corrigée, non prouvée), RP-03 | **IMPLEMENTED + INTEGRATED + STATICALLY_REVIEWED + NOT_RUN + OPEN** |
| RP-31 (Twitch proxy-only) | IMPLEMENTED | 4 `@Test` | `4177bdd` INTEGRATED (HEAD) | STATICALLY_REVIEWED | NOT_RUN | RP-31 **OPEN** (P1) | **IMPLEMENTED + INTEGRATED + STATICALLY_REVIEWED + NOT_RUN + OPEN** |

**Rappel des distinctions (aucun lot ne cumule « compilé » et « validé device » sur HEAD)** : code présent ≠ compilé ; tests présents ≠ exécutés ; exécutés une fois sur un SHA ancestor ≠ validés sur HEAD ; aucune recette Apple TV n'est consignée pour aucun lot des 30–31/12.

---

## 6. Analyse LOT 2.4 (Phase E)

- **Réellement intégré** (`f81a61e`, patch vérifié) : injection du `Package.resolved` racine dans le workspace XcodeGen dans `scripts/make-ipa.sh` (avec avertissement stderr si absent) ; audit `docs/audits/lot-2-4-dependances.md` ; mises à jour roadmap/registre/validation. Arbitrage Option A (versionner) documenté.
- **Documenté comme non intégré** : l'en-tête de la fiche (« branche `vibe/lot-2-4-e8e10b`, travail non commité »), la section roadmap LOT 2.4 (implicite), le registre RS-07 (« implémentée statiquement… non commité ») et `docs/validation.md` §LOT 2.4 (« travail **non commité** »). **Contredit par le commit `f81a61e`.**
- **Critères de sortie initiaux vs satisfaits** :

| Critère initial | Satisfait ? |
|---|---|
| Décision `Package.resolved` documentée et appliquée | **Oui** (Option A, injection intégrée) |
| Stratégie de mise à jour documentée | **Oui** (§6 de la fiche) |
| Résolutions transitives contrôlées et consignées (VD-11) | **Non** — `Package.resolved` racine **toujours absent** (revérifié dans l'arbre) ; génération sur Mac requise |
| Zéro changement de version hors périmètre | **Oui** (aucun manifeste modifié) |
| Registre (RP-05, RS-07, VD-11) mis à jour | **Non** — statuts périmés (« non commité ») |
| Build reproductible prouvé | **Non** — NOT_RUN |

- **Validations encore absentes** : génération initiale du fichier sur Mac (procédure §5, deux variants), run CI avec le fichier commité, consignation VD-11 (Phase 6 étape 2), durcissement CI (échec si fichier absent) après premier run.
- **Conclusion LOT 2.4 : DELIVERED_WITH_OPEN_RISKS** — ne pas réimplémenter l'injection ; l'action restante est la génération du fichier sur Mac + preuve de build.

## 7. Analyse LOT 2.5 (Phase E)

- **Approche 1 confirmée** : arbitrage utilisateur du 30/12 documenté ; `project.yml` n'a toujours **que 2 targets** (`EnglobeD`, `EnglobeDTopShelf`) — aucune target de tests applicatif (approche 2 non implémentée, conforme à l'arbitrage).
- **Commits d'implémentation** : `a4a6030` (étude) et `806e649` (4 tests de cas limites `LiveTVViewportPrefetch` dans `LiveTVChannelUIWindowTests.swift`, +58 lignes de test, aucun test existant modifié) — **intégrés sur `main`**, contrairement à l'en-tête de la fiche (« branche `vibe/lot-2-5-tests-lecteur-82a11d` »). La section roadmap LOT 2.5, elle, est **à jour** (« étude commitée `a4a6030` et implémentation commitée `806e649` »).
- **Tests présents** : oui (21 `@Test` dans le fichier, dont les 4 cas limites RP-24). **Présence dans main** : oui. **Preuves de revue statique** : valores recalculées manuellement, `git diff --check` (déclarés). **Validations historiques** : `806e649` est **ancêtre du run Bitrise `7690411`** dont la suite EnglobeDCore (214 tests) est verte — les 4 tests RP-24 ont donc très probablement été **exécutés et verts** dans ce run, mais la preuve consignée ne les individualise pas.
- **RP-09** : confirmée ouverte — `makeLoadOptions()` n'a aucun test (grep vide dans `Packages/*/Tests`) et aucune target de tests applicatif n'existe ; maintien ouvert = décision documentée (approche 1), réévaluation approche 2 après Phase 6.
- **Critères de clôture** : exécution explicite des suites sur le SHA de livraison + documentation des lacunes `makeLoadOptions()` + recette device lecteur.
- **Conclusion LOT 2.5 : DELIVERED_WITH_OPEN_RISKS** — implémentation intégrée et partiellement couverte par une exécution CI ancestrale ; **ne pas recommencer LOT 2.5** ; RP-09 reste ouverte par choix documenté.

---

## 8. Analyse R6/C2 (Phase F, prioritaire)

Vérification des quatre commits (existence, position, fichiers, changements effectifs, tests, présence dans HEAD) :

| Commit | Position | Contenu vérifié (patch API) | Tests | Dans HEAD |
|---|---|---|---|---|
| `e725d78` | parent de `a78a6a9` ; 31/12 12:50 | C6 initial : 18 fichiers Swift lecteur (seeks/génération `advanceLoadGeneration`, chrome/UIKit `PressHold`/`SwipeScrub`, états temporaires) + registre + validation.md. **Écart mineur** : la fiche C6 liste 16 fichiers Swift ; le commit en contient 18 (`PlayerView+Skip.swift` et `PlayerView+Twitch.swift` en plus) | aucun ajouté | **Oui** (grep : `advanceLoadGeneration` présent et appelé) |
| `a78a6a9` | parent de `e9ce354` ; 31/12 15:34 | R6+C2 combinés : 40 fichiers, +3478/−394 — `IPTVPlaybackLease.swift` (contrat owner), `PlaybackSessionEventGate.swift` + `Publisher+PlaybackSession.swift` (gate C2), politiques prefetch/reopen/breaker, `IPTVStore+*`, `PlayerView+Load.swift`, `PlayRequest.swift`, `PlayFlow.swift`, `PlayerScreen+Zap.swift`, 19 tests R6 + 31 tests C2, docs | 19+31 `@Test` comptés dans l'arbre | **Oui** — câblage applicatif vérifié (`PlayerView.swift:15` typealias, `PlayerView+Load.swift` `gate.accepts`, `PlayerView+Lifecycle.swift` `playbackSessionEvents`, `IPTVStore+Playback.swift` API owner complète) |
| `98c0b41` | parent de `973f702` ; 31/12 15:49 | **Correctif de compilation** : `if let currentOwner = owner` → `if let currentOwner = self.owner` dans `IPTVPlaybackLease.begin`. L'original capturait le paramètre non-optionnel `owner` → **le code de `a78a6a9` ne compilait pas en l'état** | n/a | **Oui** (ligne 33 vérifiée) |
| `973f702` | parent de `7d36b42` ; 31/12 16:01 | Correctif de tests : 3 appels mutants `didOpen` sortis des autoclosures `#expect` (problème classic Swift Testing sur méthodes `mutating`) | 3 tests ajustés | **Oui** (3 occurrences `let didOpen = …` vérifiées) |

**Enseignements** :
1. Les corrections R6/C2 sont **réellement intégrées et câblées** dans le code applicatif —MAIN-02 l'avait établi, MAIN-03 le confirme au niveau du câblage (`gate.accepts` dans le load, API owner dans le store).
2. **`98c0b41` est la preuve qu'une revue « STATICALLY_REVIEWED » a laissé passer un défaut bloquant de compilation** (RS-02 illustré concrètement). Aucun run CI n'est consigné entre `a78a6a9` et ses fixups ; l'origine de la détection (revue ou compilation locale sur Mac) n'est **pas documentée**.
3. **RP-29 n'est pas résolu** : voir §10. Les corrections sont intégrées mais `NOT_RUN` ; l'invariant G n'est pas fonctionnellement garanti.

---

## 9. Analyse RP-28 (Phase F)

- **Corrigé et vérifié dans l'arbre** : A1 (4 fichiers morts supprimés dans `40f2afe` — `YouTubeSearchBar.swift`, `MediaTextFieldStyle.swift`, `YouTubeSearchClient.swift`, `YouTubeSearchParser.swift` ; **zéro symbole résiduel** repo-wide, revérifié) ; A2/A5 (`SearchDebouncer.swift` + `SearchDebounceToken`, utilisé dans `SearchView.swift`, `YouTubeStore.swift`, `MusicStore.swift` ; 3 `@Test` présents) ; A4 (erreurs IPTV/Twitch remontées — visible dans le patch `40f2afe` de `MusicView.swift` : état idle distinguant saisie initiale et recherche annulée, `EnglobedMessageStateView` d'erreur avec Retry).
- **Partiellement retiré** : A3 — `MusicView` a bien migré vers `.searchable` (toujours présent, ligne 113), mais `.searchFocused`/`$.defaultFocus` ont été **retirés par `7d36b42`** (patch complet examiné : suppression de `@FocusState searchFocused` et des deux modificateurs).
- **Reste à valider** : compilation, 3 tests debounce + 3 tests YouTube réécrits (NOT_RUN), recette focus/clavier/Siri Remote/VoiceOver des trois recherches, réserve API publique des types YouTube supprimés (consommateur externe non mesurable), chargement IPTV non observé après la requête (limite documentée §9 de la fiche).
- **Statut réel RP-28 : PARTIELLEMENT_CORRIGÉ + INTÉGRÉ + NON_VALIDÉ + OPEN**, avec en sus une **évolution de périmètre non documentée** (retrait focus Music) nécessitant un arbitrage.

---

## 10. Analyse RP-29 (Phase F)

- **Périmètre exact** : RP-29 (P1) = constats LOT 4.5-C6 : P1-1 (génération de seek capturée trop tard), P1-2 (callbacks UIKit/timers survivant à `onDisappear`), P2-1 (états temporaires sans reset garanti) — corrigés dans `e725d78` ; **P1-3** (problème architectural de propriété des leases IPTV) — corrigé dans `a78a6a9` (R6) + `a78a6a9` (C2, cinq défauts de l'audit V1 : load, callbacks, retry, breaker, prefetch) + fixups `98c0b41`/`973f702`. *Note de réconciliation* : la numérotation « P1-1…P1-5 » de la section C2 de `docs/validation.md` (défauts V1) est **distincte** du « P1-3 » du registre — ambiguïté documentaire à résorber.
- **Corrections déjà intégrées** : toutes (cf. §8) — contrat owner monotone, `PlayRequest.iptvPlaybackOwner`, transfers/libérations owner-aware, gate génération+requête+owner, abonnements recréés par load, retry owner-aware, breaker séquencé, prefetch à identité distincte.
- **Corrections restantes** : aucune correction de code identifiée comme manquante dans les documents ; le restant est **validation** (compilation, tests, Tasks réelles, device).
- **Tests existants** : 19 R6 + 31 C2, présents et comptés dans l'arbre, **tous NOT_RUN** sur HEAD. **Tests manquants** : tests d'intégration des Tasks réelles et du singleton TV/AetherEngine (pas de target de tests applicatif), tests de concurrence device, scénarios de recette (zapping, fallback TS/HLS, retry max-connections, reconnexion, reset, changement de provider).
- **Conditions de clôture** (inchangées, `lot-4-5-c6-r6-iptv-leases.md` §H) : (1) compilation tvOS + type-check des contrats publics ; (2) six suites SPM vertes sur le SHA ; (3) tests d'intégration Tasks réelles ; (4) recette Apple TV des scénarios leases ; (5) preuves datées dans `docs/validation.md`.
- **Statut réel RP-29 : CORRIGÉ_STATIQUEMENT + INTÉGRÉ + NON_VALIDÉ + OPEN (P1, bloquant pour la clôture de C6).** Le défaut de compilation corrigé par `98c0b41` rappelle que « intégré » ne signifie même pas « compilé ».

---

## 11. Analyse LOT 4.6 (Phase G)

1. **Commits d'intégration** : `1cd563d` (audit documentaire), `40f2afe` (corrections A1–A5), `7d36b42` (retrait focus Music).
2. **Fichiers** : cf. §4 — suppressions A1 vérifiées dans l'arbre, `SearchDebouncer` présent et utilisé, tests présents.
3. **Tests** : 3 `SearchDebouncerTests` + 3 tests YouTube réécrits — présents, NOT_RUN.
4. **Modifications ultérieures** : `7d36b42` (−3 lignes dans `MusicView.swift`).
5. **Différence rapport de livraison / code actuel** : la fiche et `docs/validation.md:209` décrivent A3 avec `.searchFocused`+`.defaultFocus` ; le code actuel ne les a plus. Le reste (A1/A2/A4/A5) correspond.
6. **Risques encore ouverts** : RP-28 (validation), réserve API publique YouTube, recette focus/VoiceOver, chargement IPTV non observé.

**Focus Music (attention particulière de la mission)** :
- **Si le retrait est volontaire** : oui — message de commit explicite « fix(tvOS): retire le focus de recherche Music indisponible » ; le modificateur `.searchable` lui-même est conservé (la saisie reste possible).
- **S'il est documenté** : **non, nulle part**. Aucun document ne mentionne `7d36b42` ni le retrait ; deux documents affirment au contraire que le focus est en place (`docs/validation.md:209`, `docs/audits/lot-4-6-recherche.md:78` et §3.3).
- **Évolution de périmètre ou régression potentielle** : les deux lectures sont possibles. « Indisponible » suggère un constat device (focus initial non fonctionnel sur tvOS) — mais **aucune preuve de recette n'est consignée** nulle part pour le justifier. Sans arbitrage documenté, c'est une **régression potentielle de l'A3** (perte du focus initial à l'ouverture de la recherche Music) autant qu'un correctif.
- **Validation utilisateur/produit nécessaire** : **oui, requise** — arbitrer (a) conserver le retrait et mettre à jour les documents + consigner la justification device, ou (b) restaurer le focus avec recette. **Aucune restauration n'a été effectuée** pendant cette mission (lecture seule).

## 12. Analyse LOT 4.8 (Phase G)

1. **Commit d'intégration** : `fed2c39` (31/12 00:10, 21 fichiers, +226/−22).
2. **Fichiers** : la liste du commit est **strictement identique** à la table « Fichiers de code modifiés » de la fiche (F1–F4) — y compris `EnglobedLoadingAccessibility.swift` (ajouté) et `PlayButtonInfoTests.swift`.
3. **Tests** : 4 tests Swift Testing des formateurs (14 `@Test` au total dans `PlayButtonInfoTests.swift`) — présents, NOT_RUN.
4. **Modifications ultérieures** : aucune sur ces fichiers dans les commits postérieurs (vérifié par les listes de fichiers de `f81a61e`…`4177bdd`).
5. **Différence rapport / code** : uniquement le **statut** — la fiche dit `IMPLEMENTATION_PARTIAL` sur branche non intégrée ; le code est intégré. Le contenu technique correspond.
6. **Risques ouverts** : RP-26 ouvert — recette VoiceOver/focus Siri Remote NOT_RUN (VD-08), **skeletons silencieux hors liste initiale** (ex. `YouTubePageContentView.swift`, grille Direct) **toujours non arbitrés** et non modifiés, RS-02/RS-04 sur les 4 nouveaux tests.
- **Statut réel : IMPLEMENTED + INTEGRATED + STATICALLY_REVIEWED + NOT_RUN + OPEN.**

---

## 13. Analyse RP-31 (Phase H)

RP-31 est bien suivi **indépendamment de RP-29** : ligne dédiée au registre (P1), rapport dédié (`docs/audits/twitch-proxy-only.md`), section dédiée dans `docs/validation.md`, paragraphe roadmap transverse. Cohérence documentary vérifiée :

| Élément à suivre | Cohérence documentary | Preuve technique |
|---|---|---|
| Proxys communautaires / personnalisés | documentés « inchangés » | `TwitchProxyConfig.swift` absent du diff de `4177bdd` — **cohérent** |
| Résolution des playlists | documentée proxy-only | patch resolver examiné (MAIN-02) — **cohérent** |
| Suppression du fallback direct | documentée | patch : catch VOD-delay/Usher supprimé — **cohérent** |
| Suppression du refresh OAuth playback | documentée | `optionalOAuthToken()` supprimé, 0 référence — **cohérent** |
| Gestion des erreurs | documentée (propagation + détail UI) | patchs resolver + `TwitchItemBridge` — **cohérent** |
| Préférence « Proxy only » | documentée | patch `SettingsView+Playback.swift` + 3 clés × 15 catalogues — **cohérent** |
| Compatibilité configurations existantes | documentée (valeurs conservées) | raw values et signatures inchangés — **cohérent** ; code mort `PlayerView+Twitch` conservé (limite documentée) |
| Tests ajoutés | 4 tests documentés | 4 `@Test` comptés — **cohérent**, NOT_RUN |
| Validation réelle des chemins de lecture | documentée « requise » | **absente** — NOT_RUN, c'est l'objet de la campagne de validation et de MAIN-04 |

**Seule incohérence** : le cadrage Git (« branche `vibe/twitch-proxy-only-cd0b3f`, changements locaux sans commit ni push ») est périmé — `4177bdd` **est** le commit de ce travail sur `main`. Le fond technique des documents est exact. **Aucun élément ne permet de conclure à une résolution de RP-31** : statut réel **IMPLEMENTED + INTEGRATED + STATICALLY_REVIEWED + NOT_RUN + OPEN**. L'analyse technique approfondie est réservée à MAIN-04.

---

## 14. Matrice des risques (Phase I)

| Risque | Statut documentaire | Preuve dans le code | Tests | **Statut réel** | Action |
|---|---|---|---|---|---|
| **RP-01** (Codemagic 4/6 suites) | « Reporté » (config 4 suites) | **Corrigé dans `e9ce354`** : `codemagic.yaml` appelle `scripts/test-packages.sh` (6 suites) + contrôle localisation | runner commun présent | **Corrigé dans la config, NON validé** (aucun run Codemagic) — ne pas clôturer sans run | Exécuter un run Codemagic sur un SHA récent ; mettre à jour le registre |
| **RP-03** (GHA manuel) | Reporté | inchangé (`workflow_dispatch`) | n/a | **Toujours ouvert** (choix assumé) | À réévaluer avec LOT 0.3 |
| **RP-05** (`Package.resolved` absent) | Ouvert | fichier **toujours absent** (revérifié) ; injection intégrée (`f81a61e`) | n/a | **Partiellement corrigé, ouvert** | Génération sur Mac (LOT 2.4 §5) + preuve de build |
| **RP-09** (`makeLoadOptions()` non testé) | Ouvert (approche 1) | confirmé : 0 test, 0 target de tests applicatif | aucun | **Toujours ouvert, par décision documentée** | Phase 6 + réévaluation approche 2 après compilation de référence |
| **RP-24** (couverture `LiveTVViewportPrefetch`) | « Tests ajoutés NOT_RUN » | 4 tests présents (`806e649`) | présents ; **ancêtre du run Bitrise `7690411`** (suite verte, non individualisés) | **Corrigé, preuve CI partielle ancestrale** | Consigner l'exécution individuelle lors de la prochaine campagne |
| **RP-26** (LOT 4.8 a11y) | Ouvert, IMPLEMENTATION_PARTIAL | F1–F4 **intégrés** (`fed2c39`) | 4 tests présents NOT_RUN | **Corrigé statiquement, non validé, ouvert** + skeletons silencieux non arbitrés | Recette VoiceOver device + arbitrage skeletons |
| **RP-27** (LOT 4.5 constats lecteur) | Ouvert, arbitrages A1–A4 proposés | aucun code (conforme) | n/a | **Toujours ouvert** | Arbitrage utilisateur puis sous-lots |
| **RP-28** (LOT 4.6) | Ouvert, « non commité » | A1/A2/A4/A5 intégrés et vérifiés ; **A3 partiellement retiré** (`7d36b42`, non documenté) | 3+3 tests NOT_RUN | **Partiellement corrigé + évolution non documentée + ouvert** | **Arbitrage focus Music** + mise à jour doc + validation |
| **RP-29** (leases IPTV, P1) | Ouvert, « non commité » | R6+C2 **intégrés et câblés** (`a78a6a9`+fixups) ; fix compile `98c0b41` | 19+31 présents NOT_RUN | **Corrigé statiquement, non validé, ouvert bloquant C6** | Campagne de validation (§17) ; ne pas clôturer sans preuves runtime |
| **RP-31** (Twitch proxy-only, P1) | Ouvert | intégré (`4177bdd`), cohérent statiquement | 4 présents NOT_RUN | **Corrigé statiquement, non validé, ouvert** | MAIN-04 (audit) puis campagne de validation |
| **RS-01** (dette de validation cumulative) | Ouvert | s'aggrave : 16 commits sans aucune exécution | — | **Toujours ouvert, aggravé** | Campagne de validation sur SHA gelé |
| **RS-02** (erreurs de type non détectées) | Ouvert | **illustré** : `98c0b41` corrige un défaut de compilation de `a78a6a9` | — | **Toujours ouvert, preuve concrète** | Compilation systématique avant toute revue « statiquement reviewé » |
| **RS-04** (tests écrits jamais exécutés) | Ouvert | 19+31+4+3+4+4 nouveaux tests NOT_RUN (seuls les 4 RP-24 sont ancêtres d'un run vert) | — | **Toujours ouvert** | Exécution des six suites sur HEAD |
| **RS-05** (refactorings sans filet) | Ouvert | LOT 2.2/2.3 intégrés, compilation du HEAD non prouvée | — | **Toujours ouvert** | Compilation Phase 6 |
| **RS-07** (transitives flottantes) | Ouvert, « non commité » | injection intégrée ; fichier racine absent | — | **Partiellement corrigé, ouvert** | Idem RP-05 + VD-11 |
| **VD-11** (consignation versions liées) | BLOCKED / Phase 6 étape 2 | pas de `Package.resolved`, pas de manifeste de versions liées | — | **BLOCKED** (en attente Mac) | Génération + consignation lors de la campagne |
| **VD-08** (VoiceOver/focus device) | ouvert | recette jamais exécutée pour les lots 30–31/12 | — | **Ouvert** | Recette Apple TV |

**Risques obsolètes/mal documentés identifiés** : RP-01 (statut « reporté » périmé côté code), RS-07 et sections RP-28/29/31 (cadrage « non commité » périmé), RP-24 (statut « NOT_RUN » partiellement périmé depuis le run `7690411`). **Aucun risque ne doit être clôturé** sur la seule disparition du symptôme dans le code : RP-01 et RP-24 illustrent le cas « corrigé côté code, preuve d'exécution manquante ou ancestrale ».

---

## 15. Matrice des validations CI (Phase J)

Sources : `docs/validation.md`, `ENGLOBED_MULTIPLATFORM_IPA_REPORT.md`, API GitHub Actions (lecture seule), patchs API des commits CI. Aucun pipeline lancé.

| Preuve | Workflow / plateforme | SHA testé | Date | Suites / résultats | Limites | Lots couverts | Lots NON couverts |
|---|---|---|---|---|---|---|---|
| Run `52404510350` | GitHub Actions `Build IPA` | `3705e9b` | 28/12 23:02 | 6 suites vertes + build + upload (196 EnglobeDCore, 162 YouTubeKit, 193 YouTubeMusicKit, 66 StremioKit, 103+4 IPTVKit, 30 TwitchKit) | **Xcode 26.3 / SDK tvOS 26.2, MinimumOSVersion 18.0 — antérieur à la cible tvOS 26.6 → non applicable au projet actuel** | historique ≤ 28/12 | tout le 30–31/12 |
| Runs GHA du 28–29/12 | GitHub Actions | `5378b6c` etc. | 28–29/12 | échecs puis `cancelled` | dernier run GHA **au 29/12** ; aucun run pour aucun SHA du 30–31/12 (vérifié par API) | — | tout le 30–31/12 |
| Run `51389484084` | GitHub Actions | `f73fd23` | ≤ 23/12 | 6 suites + IPA verts (audit du 23/12) | historique ancien | historique | tout le 30–31/12 |
| Build `8dcd73ff…` | **Bitrise** `build_ipa` | **`7690411`** | 30/12 ~16:04 | localisation OK ; **6 suites vertes** (EnglobeDCore 214 dont 7 tests C1 explicites, YouTubeKit 162, YouTubeMusicKit 193, StremioKit 96, IPTVKit 122+4 XCTest, TwitchKit 30) ; **BUILD SUCCEEDED** app+Top Shelf ; ZIP IPA 18,93 MiB ; ExitCode 0, 7,2 min, Xcode 27.3 | **variant default uniquement** ; recette device absente ; **antérieur à 16 commits** ; ne couvre pas le `bitrise.yml` actuel (modifié par `d7eabe5` puis `e9ce354`) | **tout l'ancestral de `7690411`** : LOT 2.2, 2.3 C1/C2, **2.5**, 3.1–3.6, fixes Direct | `027b985`→`4177bdd` : LOT 2.3 C3, **LOT 4.8, LOT 2.4, LOT 4.5, LOT 4.6 (code), C6 initial, R6/C2, CI multiplateforme, retrait focus Music, RP-31** |
| Échecs Bitrise | Bitrise | `5fa3b5c`, `ba823ee` | 30/12 | échecs build tvOS (`isFocused`, `AnyShape.strokeBorder`) puis corrigés (`ba823ee`, `2fd3e6c`) | runs intermédiaires | fixes Direct | — |
| « Build OK » LOT 1 | non vérifiable | `5eec8a7` (branche) | 27/12 | « rapporté par l'utilisateur, sans run GitHub visible » | **preuve non revérifiable** | — | — |
| Codemagic | `englobed-tvos` | aucun run accessible | — | config corrigée dans `e9ce354` (6 suites + localisation) | **jamais exécuté** dans cette version ; pas de connecteur (déclaré inaccessible) | — | tout |
| Configs CI actuelles | GHA `xcode-27` + Xcode 27+ requis ; Bitrise runner commun ; Codemagic 6 suites | `e9ce354` et suivants | 31/12 | **NOT_RUN** | aucune exécution de ces versions | — | **HEAD `4177bdd` : zéro preuve CI** |

**Conclusion Phase J** : la preuve d'exécution la plus récente est **Bitrise @ `7690411`** (30/12), soit **16 commits derrière HEAD** (`027b985`, `d7eabe5`, `fed2c39`, `fdd6958`, `f81a61e`, `41829ab`, `1cd563d`, `40f2afe`, `41c958e`, `e725d78`, `a78a6a9`, `e9ce354`, `98c0b41`, `973f702`, `7d36b42`, `4177bdd`). **Aucune validation CI ne peut être attribuée au HEAD `4177bdd` ni à aucun commit du 31/12.** Les validations Bitrise/Codemagic effectives des services n'ont pas pu être auditées (pas de connecteur — déclaré inaccessible, non contourné).

---

## 16. Contradictions documentaires (consolidé)

| # | Document | Affirmation | Réalité (preuve) |
|---|---|---|---|
| D1 | fiche LOT 2.4, roadmap, registre RS-07, validation.md | injection `Package.resolved` « non commitée » (branche `vibe/lot-2-4-e8e10b`) | commit `f81a61e` sur `main` (patch `make-ipa.sh` identique) |
| D2 | fiche R6/C2, roadmap v1.7/v1.8, registre RP-29, validation.md | R6/C2 « implémentés localement, sans commit ni push » | commits `a78a6a9`+`98c0b41`+`973f702` sur `main`, câblage applicatif vérifié |
| D3 | fiche LOT 4.6, roadmap LOT 4.6, registre RP-28, validation.md | A1–A5 « non commitées » (branche `vibe/lot-4-6-search-4960dd`) | commit `40f2afe` sur `main` |
| D4 | `docs/validation.md:209`, fiche LOT 4.6 §3.3 | « Music gagne `.searchFocused` et `.defaultFocus` » | retirés par `7d36b42` — **retrait lui-même non documenté** |
| D5 | fiche LOT 4.8, roadmap LOT 4.8, registre RP-26 | `IMPLEMENTATION_PARTIAL` sur branche non intégrée | commit `fed2c39` sur `main` (fichiers identiques) |
| D6 | registre RP-01 | « Codemagic ne lance que 4 des 6 suites » | `codemagic.yaml` post-`e9ce354` lance les 6 via `test-packages.sh` (non exécuté) |
| D7 | `ENGLOBED_MULTIPLATFORM_IPA_REPORT.md` §3/§14 | modifications CI « locales, non commitées et non poussées » | poussées dans `e9ce354` (le rapport l'anticipe : « photographie avant push direct ») |
| D8 | fiche `twitch-proxy-only.md`, validation.md, roadmap | travail Twitch « sans commit ni push » (branche `vibe/twitch-proxy-only-cd0b3f`) | le commit `4177bdd` **est** ce travail |
| D9 | fiche C6 (validation.md) | 16 fichiers Swift modifiés | `e725d78` en contient 18 (+`PlayerView+Skip.swift`, `+PlayerView+Twitch.swift`) |
| D10 | validation.md section C2 vs registre RP-29 | numérotation « P1-1…P1-5 » (défauts V1) vs « P1-3 » (leases) | deux numérotations différentes pour des périmètres différents — ambiguïté à résorber |
| D11 | fiche LOT 2.5 (en-tête) | branche `vibe/lot-2-5-tests-lecteur-82a11d` | commits `a4a6030`+`806e649` sur `main` (la section roadmap, elle, est à jour — maintenance incohérente selon les sections) |

**Motif racine** : les documents décrivent l'état **au moment de la rédaction** (pré-push) ; les pushs directs sur `main` n'ont déclenché **aucune mise à jour documentaire** systématiques. Seules quelques sections (roadmap LOT 2.3, LOT 2.5) ont été resynchronisées.

---

## 17. Synthèse et actions prioritaires (Phase K)

### Vue 1 — État technique (réellement intégré vs reste à développer)

**Intégré sur `main` @ `4177bdd` (ne pas réimplémenter)** : LOT 2.2 (découpes), LOT 2.3 C1/C2/C3 (C4 clos as-is), LOT 2.4 (injection script), LOT 2.5 (approche 1, 4 tests RP-24), LOT 3.1–3.6 (design system), LOT 4.5 (audit + arbitrages documentaires), LOT 4.5-C6 initial, **R6+C2 (leases IPTV)**, LOT 4.6 A1–A5 (**moins le focus Music A3 retiré**), LOT 4.8 F1–F4, harmonisation CI multiplateforme, **RP-31 (Twitch proxy-only)**.

**Reste à développer / arbitrer** : (1) génération du `Package.resolved` racine sur Mac (LOT 2.4 §5) ; (2) **arbitrage focus Music** (retrait `7d36b42` non documenté) ; (3) arbitrage skeletons silencieux (RP-26) ; (4) arbitrages RP-27 (A1–A4 lecteur) ; (5) réévaluation approche 2 de tests (RP-09) après compilation de référence ; (6) lots Phase 5 (5.1…) — **à ne démarrer qu'après campagne de validation** ; (7) durcissement CI (échec si `Package.resolved` absent) après premier run reproductible.

### Vue 2 — État des validations

- **Exécuté (une fois, sur SHA ancestraux)** : run Bitrise `7690411` (30/12) — compile default variant + 6 suites vertes ; couvre LOT 2.3 C1/C2 et LOT 2.5 entre autres. Runs GHA ≤ 28/12 (non applicables, SDK 26.2).
- **Jamais exécuté** : tout commit du 31/12 (C6, R6/C2, LOT 4.6 code, LOT 4.8, LOT 2.4, CI multiplateforme, focus Music, RP-31) — compilation, type-check, six suites, builds deux variants, IPA, les trois CI dans leur version actuelle.
- **Jamais exécuté nulle part** : recette Apple TV de tous les lots des 30–31/12 (focus, VoiceOver, zapping, leases, proxys Twitch réels), tests d'intégration Tasks réelles, VD-08, VD-11.
- **HEAD `4177bdd` : 0 preuve d'exécution, tous niveaux confondus.**

### Vue 3 — État documentaire

- **Correct** : contenu technique des fiches de lot (correspond aux patchs des commits) ; preuve Bitrise `7690411` consignée avec sa portée ; limites NOT_RUN honnêtement déclarées dans chaque fiche.
- **Obsolète** : tous les cadrages Git « branche non commitée » (D1–D8, D11) ; RP-01 côté config (D6) ; A3 focus Music (D4).
- **Contradictoire** : D4 est la seule contradiction **fonctionnelle** (le doc décrit un comportement que le code n'a plus) ; les autres sont des contradictions d'**état d'intégration**.
- **Non relié à des commits vérifiables** : la détection à l'origine des fixups `98c0b41`/`973f702` (aucun run consigné) ; le « build OK » du LOT 1 (non revérifiable) ; les runs Bitrise/Codemagic postérieurs au 30/12 (inaccessibles, non déclarés).

### Actions prioritaires (ordre justifié)

1. **Réconciliation documentaire des lots déjà livrés** (D1–D11) — prérequis de tout le reste : tant que les documents contredisent l'historique, tout pilotage (clôture de risque, reprise de lot) risque de dupliquer du travail ou de clôturer prématurément. Statique, sans risque, réalisable en sandbox. **C'est l'action n°1 car toutes les autres s'y appuient.**
2. **Arbitrage utilisateur sur le focus Music** (`7d36b42`) — décision produit requise avant toute recette de la recherche Music et avant de figer les documents ; ne pas restaurer unilatéralement.
3. **Préparation puis exécution de la campagne de validation sur `4177bdd`** (ou SHA gelé équivalent) : génération `Package.resolved` sur Mac → compilation deux variants + six suites + builds → recette Apple TV couvrant **en une seule passe** RP-29 (leases), RP-28 (recherches), RP-26 (VoiceOver), RP-31 (proxys réels), LOT 2.4 (build reproductible, VD-11). **Dépend de macOS+Xcode 27+/SDK tvOS 26.6 et d'un Apple TV physique** — c'est le chemin critique.
4. **Audit technique RP-31 (MAIN-04)** — statique, réalisable en sandbox **en parallèle** de (1) et (2), sans attendre (3) ; il alimentera la recette de (3).
5. **Reprise contrôlée des lots encore ouverts** (RP-27, skeletons, Phase 5) — **après** (3), pour éviter d'empiler du non-validé sur du non-validé (RS-01).

**Écart par rapport à l'ordre proposé par la mission** : la mission suggérait « clarification des critères de clôture de RP-29 » en position 2 et MAIN-04 en position 3. Les preuves montrent que (a) les critères de clôture de RP-29 sont **déjà écrits et stables** (§10) — ce qui manque est leur exécution, pas leur clarification ; (b) l'**arbitrage focus Music** est une dépendance non listée qui conditionne la recette RP-28 et la fiabilisation documentaire. D'où l'insertion de l'arbitrage en position 2 et le maintien de MAIN-04 en parallèle plutôt qu'en série.

---

## 18. Prochain lot recommandé

**Pas de nouveau lot de développement.** Recommandation : un **lot de réconciliation documentaire + préparation de campagne de validation** (statique, sandbox) — mise à jour des statuts d'intégration (D1–D11), arbitrage focus Music fait consigner, gel du SHA de validation, rédaction du plan de recette unique RP-28/29/26/31/LOT 2.4. En parallèle : **MAIN-04 (audit statique RP-31)** peut démarrer immédiatement sans duplication. Tout lot de développement nouveau (Phase 5, RP-27) est **déconseillé avant la campagne de validation** (RS-01).

---

## 19. Limites et incertitudes

1. **Lecture seule stricte** : aucune compilation, aucun test, aucun pipeline exécuté ; tous les statuts « runtime » proviennent de preuves **consignées par des tiers** (documents du dépôt, API GitHub Actions), pas de ré-exécution par cette mission.
2. **Services Bitrise/Codemagic non auditables** (pas de connecteur) : l'existence éventuelle de runs postérieurs au 30/12 sur ces plateformes n'a pas pu être vérifiée — déclaré inaccessible, non contourné. L'API GitHub Actions, elle, a été interrogée directement.
3. **Blobs historisés non résolus localement** (promisor `blob:none`) : l'examen des changements effectifs s'est fait via les **patchs API GitHub** et le working tree à HEAD ; les diffs anciens n'ont pas été re-vérifiés blob par blob dans le clone.
4. **Origine des fixups `98c0b41`/`973f702` non documentée** : l'inférence « défaut de compilation » repose sur l'analyse syntaxique du patch (binding non-optionnel, autoclosure mutating), pas sur un journal de compilation accessible.
5. **Intention du retrait focus Music inconnue** : le message de commit (« indisponible ») sugere un constat device, mais aucune preuve de recette n'est consignée ; impossible de trancher entre correctif et régression sans arbitrage utilisateur.
6. **Consommateurs externes des packages** (types publics supprimés A1, types Usher/VOD conservés RP-31) : non mesurables depuis ce dépôt.
7. **Empreintes** : le contrôle d'intégrité final comparé porte sur les fichiers et métadonnées (SHA-256 + mtime) ; il ne re-résout pas les objets Git distants.

---

## 20. Décision de sortie

**Statut final : READY_WITH_OPEN_RISKS.**

Justification :
- **READY** : la source de vérité technique est établie — chaque lot documenté est rattaché à ses commits réels, son code vérifié dans HEAD, ses tests comptés, ses preuves CI datées et bornées. **Aucun lot n'est à réimplémenter** ; MAIN-04 (audit statique RP-31) et la réconciliation documentaire peuvent démarrer sans duplication et sans risque.
- **WITH_OPEN_RISKS** : deux risques **P1 ouverts** (RP-29/P1-3, RP-31) sans aucune validation runtime sur HEAD ; RP-28/RP-26/RP-05/RS-07/VD-11 ouverts ; **zéro preuve CI sur les 16 derniers commits** ; une **contradiction fonctionnelle non arbitrée** (focus Music) ; un défaut de compilation découvert post-hoc (`98c0b41`) qui rappelle que « intégré » ≠ « compilé ». Aucune clôture de risque n'est propositionnée sans preuves d'exécution.
- **Ni BLOCKED** (aucune preuve manquante pour l'analyse statique ; les sources distantes ont répondu) **ni INSUFFICIENT_EVIDENCE** (l'historique, les patchs et l'arbre ont été examinés de manière exhaustive sur le périmètre demandé).

---

*Rapport produit exclusivement hors du dépôt : `/tmp/englobed-main-audit/MAIN-03-REPORT.md`. Aucun fichier du dépôt, aucune référence, aucun objet Git n'a été modifié. SHA-256 communiqué dans le compte rendu final et dans `MAIN-03-REPORT.md.sha256`.*
