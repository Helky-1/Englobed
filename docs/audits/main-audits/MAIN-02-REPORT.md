# MAIN-02 — Réconciliation du baseline distant et analyse de RP-29/P1-3

> **Mission :** MAIN-02 (suite de MAIN-01) — analyse en lecture seule stricte du commit distant `4177bdd005acce17053c0a61884e2d6bbc798c54`.
> **Date :** 31 décembre 2026.
> **Dépôt :** `https://github.com/Helky-1/Englobed` — clone local `/workspace/github__Helky-1__Englobed`.
> **Statut final : READY_WITH_OPEN_RISKS** (décision Phase G : **Option B — LOT à redéfinir**).

---

## 1. Résumé exécutif

- Le commit distant `4177bdd` est **intégralement analysé depuis l'API GitHub** (source indépendante) : 29 fichiers, +345/−66, **100 % des contenus modifiés examinés** (patchs complets pour les 29 fichiers, aucun fichier inaccessible).
- **Contenu réel :** il s'agit du chantier **« Twitch proxy-only »** (suppression du fallback direct VOD-delay/Usher, suppression de la récupération OAuth de playback, UI Réglages « Proxy only », 4 tests sans réseau, 3 clés de localisation × 15 catalogues). Il **ouvre un nouveau risque P1, RP-31**, et ne concerne **pas** RP-29/P1-3.
- **RP-29/P1-3 (propriété des leases IPTV) : ni corrigé, ni modifié dans son périmètre par `4177bdd`.** Aucun fichier IPTV/lease/lecteur n'est touché. RP-29/P1-3 reste **ouvert** (corrections R6+C2 présentes dans l'historique de `main` mais toutes validations `NOT_RUN`).
- **Constat majeur de réconciliation :** la documentation interne du dépôt est **périmée** — elle décrit les corrections R6/C2 (RP-29), A1–A5 (RP-28) et l'injection `Package.resolved` (LOT 2.4/RS-07) comme « locales, non commitées, non poussées », alors que le code correspondant **est commité sur `main`** (commits `e725d78`, `a78a6a9`, `98c0b41`, `973f702`, `40f2afe`, `e9ce354`). Dérive documentaire confirmée (RS-08).
- **Condition STOP déclenchée en Phase A :** le clone local n'est plus celui de MAIN-01 (clone frais recréé à l'ouverture de session, HEAD = `4177bdd` aligné sur `origin/main`, et non `7d36b42` avec un commit de retard). Conformément à la mission : rien modifié, rien restauré, écarts documentés, opérations risquées suspendues ; l'utilisateur a validé la poursuite en lecture seule (option « Poursuivre l'analyse »).
- **Décision (Phase G) : Option B — LOT à redéfinir.** Le LOT 4.5-C6-R6-C3 tel que proposé par MAIN-01 (« validation et clôture de RP-29/P1-3 ») ne doit pas démarrer en l'état : `4177bdd` introduit une nouvelle dépendance de validation (RP-31, P1, sur la même base, partageant les mêmes ressources de validation) et la baseline documentaire est trompeuse. Proposition : **LOT 4.5-C6-R6-C3-V « Validation transverse RP-29/P1-3 + RP-31 sur base `4177bdd` »**, précédé d'une phase 0 de réconciliation documentaire.
- **Intégrité du clone local : préservée** (contrôle final identique à la Phase A, empreintes comparées — voir §16 et compte rendu final).

---

## 2. État initial du dépôt local (Phase A)

Contrôles exécutés exclusivement sous `GIT_NO_LAZY_FETCH=1` (aucune commande susceptible de déclencher un lazy-fetch) et en lecture seule.

### 2.1 État attendu (briefing MAIN-02, issu de MAIN-01) vs état observé

| Élément | Attendu (briefing) | Observé (Phase A) | Écart |
|---|---|---|---|
| Chemin du dépôt | `/workspace/github__Helky-1__Englobed` | identique | none |
| Branche active | `main` | `main` | none |
| HEAD local | `7d36b42c7b80bef3601e4b9feff0a6786919a2b1` | `4177bdd005acce17053c0a61884e2d6bbc798c54` | **DIVERGENT** |
| `origin/main` | `4177bdd…` | `4177bdd…` | none |
| Retard apparent | 1 commit | 0 (HEAD = origin/main) | **DIVERGENT** |
| Working tree | propre | propre (0 staged, 0 unstaged, 0 non suivi) | none |
| Clone promisor | `blob:none` | `remote.origin.promisor=true`, `partialclonefilter=blob:none` | none |
| Blobs manquants | 29 (commit distant) | 4010 sur l'historique complet de `4177bdd` | non comparable (périmètres différents) |

### 2.2 Explication de l'écart (preuves)

- Reflog local : `fetch --filter=blob:none origin main: storing head` → `main: branch: Created from FETCH_HEAD` → `HEAD: checkout: moving from master to main`. Un seul cycle de clone, aucun fetch ultérieur.
- Tous les mtimes de `.git` et du working tree sont au **2026-12-31 23:24** (minute de création de session) : il s'agit d'un **clone frais recréé à l'ouverture de cette session**, pas du clone audité en MAIN-01.
- L'ancien HEAD `7d36b42` reste présent comme objet commit dans les packs (historique inclus).
- Références locales : `refs/heads/main` = `refs/remotes/origin/main` = `4177bdd…` (2 refs seulement).
- Objets : 2 packs (4,27 Mio, 5032 objets en pack), 0 objet loose.

### 2.3 Traitement de la condition STOP

Conformément à la section 3 de la mission : aucune modification, aucune restauration, documentation des différences (présente section), suspension des opérations risquées. Les opérations residuelles de la mission (lectures API GitHub via `gh`, lectures de fichiers, écriture du rapport dans `/tmp`) sont strictement read-only vis-à-vis du clone. **Décision utilisateur : poursuivre l'analyse** (option recommandée), avec baseline de réconciliation replacée sur `7d36b42` (baseline MAIN-01) vs `4177bdd` via l'API de comparaison distante.

### 2.4 Empreintes figées pour le contrôle final

Fichiers dans `/tmp/englobed-main-audit/` : `phaseA-worktree-sha256.txt` (1069 fichiers), `phaseA-worktree-stat.txt` (chemin|taille|mtime), `phaseA-git-sha256.txt` et `phaseA-git-stat.txt` (34 fichiers `.git`, packs inclus), `phaseA-refs.txt`, `phaseA-head.txt`, `phaseA-status.txt` (vide).

---

## 3. Source distante utilisée

1. **API REST GitHub en lecture seule via le CLI `gh` authentifié** (choix n°1 de la mission) :
   - `GET /repos/Helky-1/Englobed/commits/4177bdd…` → métadonnées + liste des fichiers + **patchs complets** (savegardé : `commit-4177bdd.json`).
   - `GET /repos/Helky-1/Englobed/compare/7d36b42…4177bdd…` → confirmation de parenté (`compare.json`).
   - `GET /repos/Helky-1/Englobed/compare/e725d788…7d36b42…` et `GET /commits/{sha}` pour `a78a6a9`, `98c0b41`, `973f702`, `7d36b42`, `40f2afe`, `e9ce354` → réconciliation de l'historique (`compare-r6base.json`).
2. **Lecture du working tree local** (strictement read-only : `grep`, `sed`, `cat`) uniquement pour **vérifier statiquement** les affirmations repo-wide du commit sur l'état `4177bdd` (le working tree est propre et identique à HEAD). Le clone local n'a **pas** été utilisé comme mécanisme de récupération du commit : aucune commande Git de résolution d'objets, aucun fetch, les 4010 blobs manquants n'ont pas été récupérés.
3. Aucun second clone, aucune archive, aucun token ou secret transmis ou consigné.

---

## 4. Preuves d'identité du commit

| Champ | Valeur | Source |
|---|---|---|
| SHA | `4177bdd005acce17053c0a61884e2d6bbc798c54` | API `commits/{sha}` |
| Message | `feat(Twitch): impose la résolution proxy-only` + trailer `Co-authored-by: Helky-1 <180339141+Helky-1@users.noreply.github.com>` | API |
| Auteur / Committer | `Vibe Agent <vibe@mistral.ai>`, `2026-12-31T22:55:35Z` (identiques) | API |
| Parent | `7d36b42c7b80bef3601e4b9feff0a6786919a2b1` — **exactement le HEAD local de MAIN-01** | API |
| Compare `7d36b42...4177bdd` | `status: ahead`, `ahead_by: 1`, `behind_by: 0`, `total_commits: 1`, `files_changed: 29` | API compare |
| Statistiques | 29 fichiers, +345 / −66 (total 411 lignes changées) | API |
| Correspondance MAIN-01 | Les « 29 blobs du commit distant indisponibles » de MAIN-01 correspondent aux 29 fichiers de ce commit | recoupement |

L'identité est établie par l'API (SHA demandé = SHA retourné, parent = baseline MAIN-01, compare cohort) et recoupée avec le reflog/local refs du clone frais. Le message du commit n'a pas été tenu pour preuve de contenu : l'analyse ci-dessous repose sur les patchs réels.

---

## 5. Analyse du diff complet

### 5.1 Nature globale

- **29 fichiers** : 27 modifiés, 2 ajoutés, **0 supprimé, 0 renommé**.
- **Code Swift** : 5 fichiers (4 modifiés, 1 test ajouté).
- **Tests** : 1 fichier ajouté (4 tests Swift Testing sans réseau).
- **Documentation** : 7 fichiers (1 ajouté `docs/audits/twitch-proxy-only.md`).
- **Localisation** : 16 fichiers (15 catalogues `.strings` + `tv-strings.json`).
- **CI / manifestes** : **aucun** fichier CI (`bitrise.yml`, `codemagic.yaml`, `.github/workflows/*` intacts), **aucun** manifeste (`Package.swift`, `project.yml`, `Package.resolved` intacts).

### 5.2 Changements fonctionnels (preuve : patchs API)

1. **Suppression du fallback direct Twitch** (`TwitchAdFreePlaylistResolver.swift`) : le `do/catch` de `TwitchStreamResolver.resolvePlayback` qui, sur `proxyPassthrough`/`proxyUnavailable`, basculait vers `TwitchLiveVodResolver.resolvePlayback` (VOD-delay ~32 s) puis `TwitchUsherPlaylist.resolvePlayback` (Usher direct) est **supprimé**. Ces erreurs sont désormais **propagées**. La garde `TwitchProxyConfig.isAllowedPlaylistMasterURL(master.url)` (refus d'un master hors allowlist proxy, ex. Usher) est **conservée**.
2. **OAuth retiré du chemin de playback** (`TwitchService.swift`) : suppression de `optionalOAuthToken()` et de son passage aux appels `resolveHLSURL`/`resolvePlayback`. Dans le resolver, les paramètres publics historiques `oauthToken`/`adProtection` sont conservés mais explicitement ignorés (`_ = oauthToken`, `_ = adProtection`).
3. **Injection de test** (`TwitchAdFreePlaylistResolver.swift`) : nouvelle propriété `masterResolver: @Sendable (String, String?) async throws -> TwitchResolvedMaster` et **init interne** (sans modificateur `public`) permettant d'injecter un double de master sans réseau. L'init public `init(customTemplate:)` est inchangé.
4. **UI Réglages** (`SettingsView+Playback.swift`) : le chooser « Ads » (Delay ~32 s / Mute / Off) est remplacé par `fact(L("Playback"), L("Proxy only"))` + une note présentant l'ancienne préférence comme héritée et sans effet sur une lecture directe. `twitchAdProtectionNote` supprimé (zéro appelant restant — vérifié).
5. **Message d'erreur** (`TwitchItemBridge.swift`) : pour `proxyPassthrough`/`proxyUnavailable`, le message utilisateur ajoute `"\n" + L("Error: %@", error.localizedDescription)`.
6. **Commentaires uniquement** (`TwitchHLSPlaylist.swift`) : les raw values `delay`/`mute`/`off` et les computed properties `prefersVodDelay`/`monitorsAds` sont **inchangés** (seuls les commentaires changent).
7. **Tests ajoutés** (`TwitchStreamResolverTests.swift`, 91 lignes) : 4 tests — succès proxy personnalisé pour les 3 modes historiques + `resolveHLSURL` ; propagation de `proxyUnavailable`/`proxyPassthrough` pour les 3 modes ; refus d'un master Usher injecté ; absence d'en-têtes `Authorization`/`Proxy-Authorization`/`OAuth`/`Bearer` dans `streamHeaders`.
8. **Localisation** : exactement **3 mêmes clés ajoutées dans chacun des 15 catalogues** (vérifié par extraction des patchs : 15 occurrences de chaque clé) — « Proxy only », « Kept on this Apple TV. Community and custom proxies only; no direct Twitch fallback. », « Legacy ad preference: %@. It is kept for compatibility and does not enable direct playback. » — plus les 15 traductions dans `tv-strings.json`.
9. **Documentation** : nouveau rapport `docs/audits/twitch-proxy-only.md` (statut `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN`, RP-31 ouvert), nouvelle section dans `docs/validation.md`, nouvelle ligne **RP-31 (P1)** dans le registre, paragraphe « Suivi transverse — Twitch proxy-only » ajouté à la roadmap, index `docs/README.md`, bullet Twitch dans `README.md` racine, section « Contrainte proxy-only » dans `Packages/TwitchKit/README.md`.

---

## 6. Inventaire des fichiers modifiés (fiches)

Légende statuts de preuve : **VERIFIED** = vérifié par mes soins en lecture seule ; **STATICALLY_CONFIRMED** = confirmé statiquement, runtime non prouvé ; **NOT_VERIFIED** = non vérifié.

### Code Swift

| Champ | Fiche |
|---|---|
| Chemin | `Packages/TwitchKit/Sources/TwitchKit/TwitchAdFreePlaylistResolver.swift` |
| Nature | Modification (+29/−26) |
| Composant | TwitchKit — résolution de playlist HLS proxy |
| Intention | Imposer la résolution proxy-only ; rendre le resolver testable sans réseau |
| Impact fonctionnel | Plus aucun fallback VOD-delay/Usher ; erreurs proxy propagées ; `oauthToken`/`adProtection` ignorés ; init interne `masterResolver` ajouté |
| Risque | Disponibilité de lecture réduite si tous les proxys échouent (assumée dans les docs) ; tests `NOT_RUN` |
| Dépendances | `TwitchService`, `TwitchItemBridge`, `TwitchProxyConfig` (inchangé), nouveaux tests |
| Preuve | Patch API complet ; grep local : zéro appelant production Usher/VOD ; signatures publiques inchangées — **STATICALLY_CONFIRMED** |

| Champ | Fiche |
|---|---|
| Chemin | `Packages/TwitchKit/Sources/TwitchKit/TwitchHLSPlaylist.swift` |
| Nature | Modification (+6/−6), commentaires seulement |
| Composant | TwitchKit — modèles HLS |
| Intention | Aligner la doc des modes historiques sur le comportement proxy-only |
| Impact fonctionnel | **Aucun** (raw values et computed properties inchangés — vérifié sur patch) |
| Risque | Aucun identifié |
| Dépendances | `TwitchItemBridge` (lecteur de `prefersVodDelay`/`monitorsAds`) |
| Preuve | Patch API — **VERIFIED** (statique) |

| Champ | Fiche |
|---|---|
| Chemin | `Packages/TwitchKit/Sources/TwitchKit/TwitchService.swift` |
| Nature | Modification (+0/−8) |
| Composant | TwitchKit — service acteur |
| Intention | Ne plus récupérer d'OAuth pour la résolution de playback |
| Impact fonctionnel | `optionalOAuthToken()` supprimé ; signatures publiques de `TwitchService` inchangées |
| Risque | Faible ; perte du « token Helix optionnel pour GQL/Usher » sans objet puisque le chemin Usher/GQL n'est plus appelé |
| Dépendances | `TwitchItemBridge` (seul appelant production de `resolvePlayback` — vérifié) |
| Preuve | Patch API ; grep : zéro référence `optionalOAuthToken` — **STATICALLY_CONFIRMED** |

| Champ | Fiche |
|---|---|
| Chemin | `TV/Sources/SettingsView+Playback.swift` |
| Nature | Modification (+3/−24) |
| Composant | App TV — écran Réglages, section Twitch |
| Intention | UI proxy-only sans casser les préférences stockées |
| Impact fonctionnel | Chooser Delay/Mute/Off supprimé ; `fact` non interactif « Proxy only » ; préférence héritée affichée, jamais réécrite |
| Risque | Recette UI (focus, VoiceOver, Dynamic Type) `NOT_RUN` ; clé `L("Playback")` et fonction `fact(_:_:)` vérifiées présentes |
| Dépendances | `Preferences.twitchAdProtection` (conservée), 3 nouvelles clés de localisation |
| Preuve | Patch API ; grep `fact` (`SettingsView+Rows.swift:35`), clé « Playback » (en:216) — **STATICALLY_CONFIRMED** |

| Champ | Fiche |
|---|---|
| Chemin | `TV/Sources/TwitchItemBridge.swift` |
| Nature | Modification (+1/−1) |
| Composant | App TV — pont MediaItem → PlayRequest Twitch |
| Intention | Rendre l'erreur proxy explicite à l'utilisateur |
| Impact fonctionnel | Message d'erreur enrichi du `localizedDescription` (textes statiques sans nom d'hôte — vérifié dans `TwitchError.errorDescription`) |
| Risque | Faible. À noter : les lignes 97–101 (`monitorsAds && offer.mayContainAds`, `prefersVodDelay ? offer.vodDelayOffsetSeconds : nil`) sont désormais **du code mort** car `mayContainAds == (delivery == .usher)` et `vodDelayOffsetSeconds == nil` hors `.vodDelay`, et le resolver ne produit plus que `.communityProxy` ou une erreur |
| Dépendances | `PlayerModel` via `PlayRequest` (champs `twitchMayContainAds`, `twitchVodDelaySeconds` désormais toujours false/nil via ce pont) |
| Preuve | Patch API + lecture complète du fichier + définitions dans `TwitchHLSPlaylist.swift:127-133` — **STATICALLY_CONFIRMED** |

### Tests

| Champ | Fiche |
|---|---|
| Chemin | `Packages/TwitchKit/Tests/TwitchKitTests/TwitchStreamResolverTests.swift` |
| Nature | **Ajout** (+91) |
| Composant | TwitchKitTests (Swift Testing) |
| Intention | Couvrir le comportement proxy-only sans réseau (double `masterResolver`) |
| Impact fonctionnel | Aucun (tests) |
| Risque | **RS-04** : tests jamais exécutés, compilation non prouvée (captures `@Sendable`, macros `#expect` dans closures async, manipulation `UserDefaults.standard`) |
| Dépendances | Init interne du resolver (`@testable`) ; `TwitchResolvedMaster: Sendable` vérifié |
| Preuve | Patch API complet + lecture ; **NOT_VERIFIED** (exécution) |

### Documentation (7 fichiers)

| Chemin | Nature | Contenu | Preuve |
|---|---|---|---|
| `docs/audits/twitch-proxy-only.md` | Ajout (+92) | Rapport d'audit : arbitrages, matrice de préservation, contrôles statiques revendiqués, validations requises pour clore RP-31 | Patch API complet — VERIFIED (existence/contenu) ; les contrôles revendiqués n'ont pas été rejoués (mission) — NOT_VERIFIED |
| `docs/validation.md` | Modification (+14) | Nouvelle section « Twitch — résolution proxy-only — état courant » en tête de fichier | Patch API — VERIFIED |
| `docs/audits/REGISTRE_RISQUES_VALIDATION_DIFFEREE.md` | Modification (+2) | Nouvelle ligne **RP-31 (P1, ouvert)** | Patch API — VERIFIED |
| `docs/EnglobeD_ROADMAP_TECHNIQUE_UX_UI.md` | Modification (+2) | Paragraphe « Suivi transverse — Twitch proxy-only » appendu au journal | Patch API — VERIFIED |
| `README.md` (racine) | Modification (+1) | Bullet limites : Twitch live via proxys uniquement | Patch API — VERIFIED |
| `docs/README.md` | Modification (+1) | Index vers le rapport proxy-only | Patch API — VERIFIED |
| `Packages/TwitchKit/README.md` | Modification (+10/−1) | Section « Contrainte proxy-only » | Patch API — VERIFIED |

### Localisation (16 fichiers)

| Champ | Fiche |
|---|---|
| Chemins | `TV/Localization/{ar,de,el,en,es,fr,id,it,ms,pl,pt-BR,pt-PT,ro,tr,zh-Hans}.lproj/Localizable.strings` (15) + `scripts/localization/tv-strings.json` |
| Nature | Modification (+3 par catalogue ; +48 pour le JSON) |
| Composant | Localisation TV |
| Intention | Traduire les 3 nouvelles clés UI dans les 15 langues |
| Impact fonctionnel | Affichage des nouveaux textes ; aucune clé existante modifiée ou supprimée (patchs : uniquement des ajouts) |
| Risque | Régénération complète via `build.py <checkout AIOStreams>` non exécutée (revendiqué `NOT_RUN` dans le rapport du commit) ; cohérence à revérifier à la compilation |
| Dépendances | `SettingsView+Playback.swift`, `TwitchItemBridge.swift` |
| Preuve | Extraction des 15 patchs : exactement 3 clés identiques par catalogue (15/15 occurrences de chaque clé) ; contenu `en`/`fr`/`tv-strings.json` lus intégralement — **VERIFIED** (statique) |

### Fichiers inaccessibles

**Aucun.** Les 29 patchs sont complets dans la réponse API (aucun patch tronqué) ; 29/29 fichiers examinés.

---

## 7. Réconciliation de la roadmap (matrice)

Baseline de comparaison : `7d36b42` (HEAD MAIN-01) → `4177bdd` (commit analysé). Diff roadmap entre les deux : **uniquement** le paragraphe « Suivi transverse — Twitch proxy-only » appendu (preuve : patch). Le working tree local étant à `4177bdd`, « main local » = état post-commit ; l'état MAIN-01 est reconstitué par le patch inverse et l'API compare.

| Lot / sujet | Doc avant (`7d36b42`) | Doc après (`4177bdd`) | Ce que le code démontre réellement | Ce qui reste à faire |
|---|---|---|---|---|
| **LOT 2.3** (Mutualisation états UI) | Dev clos 4/4 (C4 `CLOSED_AS_IS`) ; validations matérielles `NOT_RUN` | Inchangé | Commits C1/C2 `5fa3b5c`/`6e4593e`/`7690411` dans l'historique ; preuve CI partielle au `7690411` seulement | Recette Apple TV, revalidation sur tout nouveau SHA (dont `4177bdd`) |
| **LOT 2.4** (Reproductibilité dépendances) | Injection `Package.resolved` dans `make-ipa.sh` décrite « non commitée » (branche `vibe/lot-2-4-e8e10b`) | Inchangé (doc toujours « non commité ») | **Code présent dans l'arbre à `4177bdd`** (`scripts/make-ipa.sh:77-83`, commité via `e9ce354`) ; racine `Package.resolved` **toujours absente** (vérifié) | Génération du `Package.resolved` racine sur Mac, run CI, consignation VD-11 ; **mettre à jour le statut documentaire** |
| **LOT 2.5** (Tests lecteur) | Étude livrée, tests `NOT_RUN` | Inchangé | Pas de changement code dans `4177bdd` | Exécution Phase 6 |
| **LOT 4.5-C6 / R6 / C2** (leases IPTV, RP-29) | R6+C2 décrits « implémentés localement, sans commit ni push » (branches `vibe/lot-4-5-c6-r6-57eaeb`) | Inchangé (doc toujours « non commité ») | **Code commité sur `main`** : `e725d78` (R6), `a78a6a9` (consolidation leases/breakers + C2 : `PlaybackSessionEventGate`, `IPTVPlaybackLease`, politiques prefetch/reopen, 31 tests C2 + 19 tests R6), fixups `98c0b41`, `973f702` ; présents dans l'arbre à `4177bdd` (25 fichiers vérifiés par grep) | **Toutes validations `NOT_RUN`** (compilation, 6 suites, Tasks réelles, recette Apple TV) ; RP-29/P1-3 **ouvert** ; **réconcilier la doc** avec l'état réel d'intégration |
| **LOT 4.6** (Recherche, RP-28) | A1–A5 décrits « non commités » (`vibe/lot-4-6-search-4960dd`) | Inchangé | **Partiellement commité** : `40f2afe` « harmonise la recherche et son socle partagé » (SearchDebouncer + tests, 22 fichiers) dans l'historique ; `7d36b42` retire le focus de recherche Music indisponible (`MusicView.swift`, −3 lignes) ; `SearchDebouncer.swift` présent dans l'arbre | Statut réel des A1–A5 à réconcilier doc/code ; validations `NOT_RUN` ; RP-28 ouvert |
| **LOT 4.8** (Accessibilité, RP-26) | `IMPLEMENTATION_PARTIAL`, `NOT_RUN` | Inchangé | Pas de changement dans `4177bdd` | Arbitrage « skeletons silencieux », tests, recette VoiceOver |
| **RP-29/P1-3** | Ouvert, bloquant pour clôture C6 | Ouvert (ligne registre inchangée par `4177bdd`) | Corrections R6+C2 intégrées sur `main` mais non validées | Voir §8.10 (critères de clôture) |
| **RP-31 (nouveau)** | Absent | **Créé (P1, ouvert)** par `4177bdd` | Code proxy-only bien présent et statiquement cohérent | Validation complète (voir §13) |
| Lots suivants (5.x, Phase 6) | `NOT_RUN`, regroupés Phase 6 | Inchangé + dette RP-31 | — | Ne pas enchaîner sans arbitrage (règle récurrente de la roadmap) |

**Constats de réconciliation :** (1) la documentation interne surestime le caractère « local non commité » de travaux qui sont en réalité **intégrés sur `main`** — la roadmap ne représente donc pas fidèlement l'état d'intégration, dans les deux sens (elle ne prouve ni que le code local décrit = code commité, ni que les validations ont eu lieu) ; (2) `4177bdd` ne déplace aucun lot existant, il **ajoute** un suivi transverse et un risque P1 ; (3) le « main local » de cette session n'est pas une baseline MAIN-01 — voir §2.

---

## 8. Analyse de RP-29/P1-3

### 8.1 Description exacte du risque

RP-29 (P1, registre) agrège les constats du LOT 4.5-C6 sur le lecteur. Son volet **P1-3** est le **problème architectural de propriété des leases IPTV** : acquisitions/libérations de slots de connexion (`IPTVConnectionBarrier`, `maxConnections`) effectuées par des appels globaux sans identité d'owner, permettant doubles acquisitions, fuites de slots, fermetures croisées (ancienne opération fermant le lease d'une session plus récente), reconnexions obsolètes et resets invalidants (matrice B.2 de `docs/audits/lot-4-5-c6-r6-iptv-leases.md`, 12 scénarios). Note de réconciliation documentaire : la section C2 de `docs/validation.md` numérote « P1-1…P1-5 » les cinq défauts de l'audit V1 (load, callbacks, retry, breaker, prefetch) — **numérotation distincte** du P1-3 du registre ; cette ambiguïté de numérotation est à résorber (voir Phase 0 proposée).

### 8.2 Origine technique

Courses autour des `await` dans `IPTVStore+Playback.swift` / `IPTVStore+PlayRequest.swift` / `PlayerView+Live.swift` (base `e725d78` et avant) : `beginPlayback`/`endPlayback` globaux, `lease.didOpen` écrasant, retry max-connections global, handoff de zap sans libération, reset catalogue sans `close`.

### 8.3 Comportement actuel connu

Corrections R6 (contrat owner monotone `IPTVPlaybackLease.Owner`, `PlayRequest.iptvPlaybackOwner`, `begin/didOpen/end(owner:)`) puis C2 (gate génération+requête+owner `PlaybackSessionEventGate`, abonnements recréés par load, retry owner-aware, breaker séquencé par provider, prefetch à identité distincte) : **présentes dans le code de `main` à `4177bdd`** (vérifié par grep : 25 fichiers), mais **jamais compilées ni exécutées** ; aucun défaut n'est déclaré fonctionnellement résolu.

### 8.4 Modifications apportées par `4177bdd`

**Aucune sur le périmètre RP-29/P1-3.** Aucun fichier IPTVKit, `IPTVStore*`, `PlayRequest.swift`, `PlayerView+*` (hors `PlayerView+Twitch.swift`, non modifié), `PlayerScreen+*` n'est touché par le commit. Le seul point de contact indirect : `TwitchItemBridge.makePlayRequest` construit un `PlayRequest` (type qui porte aussi `iptvPlaybackOwner`, `nil` hors IPTV) et appelle l'actor `TwitchService` — le commit n'y change que le message d'erreur et les valeurs dérivées de l'offre (désormais toujours `twitchMayContainAds=false`, `twitchVodDelaySeconds=nil` via ce pont). **Aucun impact sur la mécanique de leases identifié statiquement.**

### 8.5 Preuves de correction

Aucune preuve de correction de RP-29/P1-3 dans `4177bdd` — le commit **ne prétend d'ailleurs pas le corriger** (il documente RP-31, risque distinct). Les preuves de correction de RP-29/P1-3 restent celles, statiques et `NOT_RUN`, des lots R6/C2 (commits `e725d78`, `a78a6a9`, `98c0b41`, `973f702`).

### 8.6 Cas non couverts

-inchangés par `4177bdd` : compilation/type-check des contrats owner, ordonnancement réel des Tasks et callbacks AVPlayer/MainActor (invariant G non prouvé), câblage du singleton `IPTVStore`/`AetherEngine` réel (pas de cible de tests TV), recette zapping/fallback/retry/reconnexion/reset/changement de provider, consommateurs externes de l'API IPTVKit modifiée.

### 8.7 Risques résiduels

RP-29/P1-3 **ouvert et bloquant pour la clôture globale de C6** (inchangé). S'y ajoute désormais **RP-31 (P1)** sur la même base : disponibilité Twitch dégradée assumée, non validée runtime.

### 8.8 Tests existants

19 tests R6 (`IPTVPlaybackLeaseTests.swift`) + 31 tests C2 (`PlaybackSessionEventGateTests`, `IPTVCircuitBreakerSequencingTests`, `IPTVPrefetchPolicyTests`, `IPTVPlaybackReopenResultTests`) — présents dans l'arbre, **tous `NOT_RUN`**. Côté Twitch : suites préexistantes (`TwitchUsherPlaylistTests`, `TwitchLiveVodResolverTests`, `TwitchAdProtectionModeTests`…) conservées + 4 nouveaux tests `4177bdd`, **tous `NOT_RUN`**.

### 8.9 Tests manquants

Tests d'intégration des Tasks réelles et du singleton TV/AetherEngine ; tests de concurrence sur device ; tests de non-régression Twitch de bout en bout (proxy réel, redirections, qualités HLS) ; tests UI des Réglages (focus/VoiceOver/Dynamic Type) ; exécution de toute suite sur le SHA `4177bdd`.

### 8.10 Critères objectifs de clôture (RP-29/P1-3, inchangés)

1. Compilation tvOS + type-check des contrats publics (Xcode/Swift requis).
2. Exécution verte des six suites SPM (dont IPTVKit et TwitchKit) sur le SHA retenu.
3. Tests d'intégration des Tasks réelles (gates génération/requête/owner).
4. Recette Apple TV : zapping, fallback TS/HLS, retry max-connections, reconnexion, reset catalogue, changement de provider — sans fuite de slot ni fermeture croisée.
5. Preuves datées consignées dans `docs/validation.md` ; seulement ensuite passage de RP-29 à « résolu ».

**Conclusion Phase D :** `4177bdd` **ne concerne pas directement RP-29/P1-3** — il ne le corrige pas, n'en modifie pas le périmètre, n'ajoute pas de dépendance technique à son code. Il ajoute en revanche une **dépendance de campagne de validation** (RP-31) et aggrave la **dérive documentaire** (RS-08).

---

## 9. Risques confirmés

| # | Constat | Statut |
|---|---|---|
| 1 | Fallback direct VOD-delay/Usher supprimé du chemin applicatif Twitch ; erreurs `proxyUnavailable`/`proxyPassthrough` propagées | **STATICALLY_CONFIRMED** (patch + grep zéro appelant production) |
| 2 | Récupération OAuth de playback supprimée ; headers proxy sans `Authorization`/`Proxy-Authorization` | **STATICALLY_CONFIRMED** (patch + grep `optionalOAuthToken` = 0) ; absence runtime d'en-tête OAuth **NOT_VERIFIED** |
| 3 | Master direct (ex. Usher) refusé par `isAllowedPlaylistMasterURL` | **STATICALLY_CONFIRMED** (garde conservée + test ajouté, non exécuté) |
| 4 | Signatures publiques et valeurs `delay`/`mute`/`off` conservées | **VERIFIED** (patch : seuls commentaires changent dans `TwitchHLSPlaylist.swift` ; paramètres publics toujours présents, ignorés) |
| 5 | Chemins VOD-delay / moniteur d'annonces de `PlayerView+Twitch.swift` désormais **inatteignables** via le pont Twitch (`mayContainAds == (delivery == .usher)`, `vodDelayOffsetSeconds == nil` hors `.vodDelay`) | **STATICALLY_CONFIRMED** — code mort conservé, non supprimé |
| 6 | 3 clés de localisation ajoutées à l'identique dans les 15 catalogues + `tv-strings.json` | **VERIFIED** (extraction des 15 patchs) |
| 7 | Nouveau risque **RP-31 (P1)** ouvert, statut `IMPLEMENTED` + `STATICALLY_REVIEWED` + `NOT_RUN` | **VERIFIED** (registre, ligne ajoutée) |
| 8 | Dérive documentaire : R6/C2, RP-28 A1–A5, LOT 2.4 décrits « non commités » alors que le code est sur `main` | **VERIFIED** (compare API + grep arbre + `make-ipa.sh:77-83`) |
| 9 | Aucun changement CI/manifeste dans `4177bdd` | **VERIFIED** (liste des 29 fichiers) |
| 10 | `errorDescription` des erreurs proxy = chaînes statiques sans nom d'hôte (pas de fuite d'info dans le nouveau message UI) | **VERIFIED** (lecture `TwitchError.swift`) |

---

## 10. Régressions potentielles

| # | Régression potentielle | Statut | Détail |
|---|---|---|---|
| R1 | **Disponibilité Twitch** : si tous les proxys échouent, la lecture échoue explicitement au lieu de basculer sur Usher/VOD-delay | **POTENTIAL_REGRESSION** (comportement voulu et arbitré dans les docs, mais jamais observé runtime ; fiabilité réelle des proxys community inconnue) | C'est le changement fonctionnel majeur du commit |
| R2 | **Tests ajoutés non compilés** (RS-04) : captures `@Sendable`, macros `#expect` en contexte async, `UserDefaults.standard` | **POTENTIAL_REGRESSION** | Peut casser la suite TwitchKit à la première compilation |
| R3 | **Code mort trompeur conservé** : machinery VOD-delay/moniteur dans `PlayerView+Twitch.swift`, types publics `TwitchUsherPlaylist`/`TwitchLiveVodResolver`/`TwitchGQLPlayback`, lignes 97–101 de `TwitchItemBridge` | **POTENTIAL_REGRESSION** (maintenance/confusion ; consommateurs externes du package non guarantee) | Documenté comme limite dans `twitch-proxy-only.md` §6 |
| R4 | **UI Réglages** : nouveau `fact` + note héritée non recettés (focus tvOS, VoiceOver, Dynamic Type) | **POTENTIAL_REGRESSION** | RS-06 |
| R5 | **Localization** : fusion manuelle via `write_merged_strings` sans régénération complète `build.py` (checkout AIOStreams absent) | **POTENTIAL_REGRESSION** | À revérifier à la compilation / prochaine régénération |
| R6 | Impact sur les fonctionnalités déjà livrées (YouTube, IPTV, Stremio, recherche) | **NOT_VERIFIED** puis **STATICALLY_CONFIRMED** absent : aucun fichier de ces univers touché ; seul `PlayRequest` est partagé mais non modifié | Pas de réouverture de risque justifiée hors Twitch/Réglages/localisation |
| R7 | Contrats d'API / appels inter-modules | **STATICALLY_CONFIRMED** sans casse apparente : signatures publiques inchangées, seul appelant production de `resolvePlayback` = `TwitchItemBridge` | Consommateurs externes de TwitchKit non guarantee (limite documentée) |
| R8 | Concurrence : nouveau stored property closure `@Sendable` dans un struct `Sendable` | **STATICALLY_CONFIRMED** cohérent statiquement ; diagnostics de concurrence stricts **NOT_VERIFIED** (compilation requise) | RS-02 |
| R9 | Workflows CI | **VERIFIED** inchangés par `4177bdd` ; mais RP-01 rappelé : Codemagic ne lance que 4/6 suites (**TwitchKit absent**) — les nouveaux tests Twitch ne tourneraient pas sur Codemagic en l'état | À traiter dans la stratégie de validation |

---

## 11. Éléments non vérifiés

- **Compilation / type-check Swift** de tout le commit (toolchain absente du sandbox ; mission interdit de lancer builds/tests) — **NOT_VERIFIED**.
- **Exécution des 4 nouveaux tests** et des suites existantes sur `4177bdd` — **NOT_VERIFIED**.
- **Comportement runtime** : proxys community/personnalisés réels, redirections, qualités HLS, propagation effective des erreurs sans requête directe sortante, absence effective d'OAuth sur le fil — **NOT_VERIFIED**.
- **Recette Apple TV** : UI Réglages (focus, VoiceOver, Dynamic Type), messages d'erreur, parcours Twitch complet — **NOT_VERIFIED**.
- **CI** (Bitrise / GitHub Actions / Codemagic) sur `4177bdd` : aucun run — **NOT_VERIFIED** (et aucun n'a été lancé, conformément à la mission).
- **Contrôles statiques revendiqués** dans `docs/audits/twitch-proxy-only.md` §5 (ex. `build.py --check-youtube` 364 clés/15) : non rejoués (mission) — certains recoupés par grep (zéro appelant Usher/VOD, zéro `optionalOAuthToken`, 3 clés/15 catalogues) — partiels **VERIFIED**, le reste **NOT_VERIFIED**.
- **Équivalence exacte** entre le working tree local et le contenu distant de `4177bdd` : déduite du `status` propre du clone frais + compare API, pas revérifiée blob par blob (les blobs n'ont pas été résolus dans le clone) — **VERIFIED** au niveau commit/tree via API, **NOT_VERIFIED** au niveau de chaque blob local.

---

## 12. Tests existants et manquants

**Existants (présents dans l'arbre à `4177bdd`, tous `NOT_RUN` sur ce SHA) :** 19 tests R6 leases ; 31 tests C2 ; suites TwitchKit préexistantes (Usher, VOD, AdProtectionMode…) ; 4 nouveaux tests proxy-only ; suites des 5 autres packages.

**Manquants :** (1) exécution de tout ce qui précède sur `4177bdd` ; (2) tests d'intégration Tasks réelles / singleton TV / AetherEngine (RP-29) ; (3) tests réseau réels proxy (succès, `proxyUnavailable`, `proxyPassthrough`, redirections, qualités) avec assertion d'**absence de requête Usher/GQL/VOD** et d'**absence d'en-tête OAuth** ; (4) tests UI Réglages tvOS ; (5) couverture CI de la suite TwitchKit (RP-01 : absente de Codemagic) ; (6) test de non-régression vérifiant que les préférences stockées `delay`/`mute`/`off` ne sont jamais réécrites par la navigation.

---

## 13. Stratégie de validation future (Phase H)

Aucun test ni workflow n'a été lancé. Distinction des niveaux :

| Niveau | Contenu | Plateforme / outils requis |
|---|---|---|
| Revue statique | Rejouer les contrôles du commit + réconciliation documentaire (Phase 0 du lot proposé) | Tout environnement (grep, revue) — **réalisable dans ce sandbox** |
| Compilation / type-check | Build tvOS des deux variants, diagnostics de concurrence stricts, `xcodegen generate` | **macOS + Xcode (SDK tvOS 26.6) indispensables** — absents du sandbox Linux |
| Tests unitaires | Six suites SPM dont `swift test --package-path Packages/TwitchKit` et `Packages/IPTVKit` | Swift toolchain (macOS ou Linux avec Swift) ; **macOS requis pour les cibles tvOS** |
| Tests d'intégration / concurrence | Tasks réelles, gates génération/requête/owner, singleton `IPTVStore` + AetherEngine réel, callbacks AVPlayer | macOS + Xcode ; cible de tests TV à créer (lacune documentée RP-09) |
| Validation macOS | Builds IPA multiplateformes via `scripts/make-ipa.sh` (avec `Package.resolved` racine généré — LOT 2.4) | macOS + Xcode |
| Validation tvOS | Recette Apple TV : zapping/fallback/retry/reconnexion/reset/provider (RP-29) **et** parcours Twitch proxy-only (succès proxy, erreurs explicites sans fallback direct, UI Réglages, VoiceOver/focus/Dynamic Type) (RP-31) | **Apple TV physique** (tvOS 26.6+) |
| CI Bitrise | Preuve de build + suites sur le SHA retenu | Compte Bitrise de l'utilisateur ; histórico : preuve partielle seulement au `7690411` |
| CI GitHub Actions | `.github/workflows/build-ipa.yml` est en `workflow_dispatch` manuel (RP-03) | Déclenchement manuel authentique |
| CI Codemagic | **Ne couvre que 4/6 suites — TwitchKit et YouTubeMusicKit absents (RP-01)** : insuffisant pour valider RP-31 en l'état | Compte Codemagic + correction de la matrice de suites au préalable |
| Recette appareil réel | Indispensable pour les deux risques P1 | Apple TV physique + proxies community/personnalisés réels |

**Exigence explicite : Swift/Xcode sur macOS sont indispensables** pour toute validation au-delà de la revue statique. Les trois CI de l'utilisateur ne sont pas supposées configurées pour tout : Codemagic est structurellement incomplet pour TwitchKit (RP-01), GitHub Actions est manuel (RP-03), Bitrise n'a de preuve que sur un SHA ancien.

---

## 14. Décision concernant LOT 4.5-C6-R6-C3 (Phase G)

**Décision : Option B — LOT à redéfinir.**

Motifs :
1. Le commit est désormais **suffisamment compris** (29/29 fichiers examinés) et **ne modifie pas le périmètre technique de RP-29/P1-3** — à ce titre, l'Option A était défendable sur le seul plan du code IPTV.
2. Mais `4177bdd` **introduit une nouvelle dépendance** au sens de la mission : **RP-31 (P1)**, risque ouvert sur la **même base**, partageant les **mêmes ressources de validation** (compilation, suites SPM, recette Apple TV du lecteur et des Réglages) et touchant le chemin d'adoption `PlayRequest` (`TwitchItemBridge`) adjacent au code lecteur gate-é par C2. Une campagne « validation et clôture de RP-29/P1-3 » menée seule sur `4177bdd` risquerait de clore C6 alors qu'un P1 non validé (régression de disponibilité Twitch) circule sur la même base et croise les mêmes écrans de recette.
3. La **baseline documentaire est trompeuse** (§7) : le lot C3 tel que proposé s'appuierait sur des documents qui décrivent comme « non commité » du code en réalité intégré — risque de reproduire du travail ou de valider un mauvais périmètre.

**Proposition (sans création de fichier) : LOT 4.5-C6-R6-C3-V — « Validation transverse RP-29/P1-3 + RP-31 sur base `4177bdd»»**, périmétre :

- **Phase 0 — Réconciliation documentaire** (statique, sandbox) : aligner roadmap / `docs/validation.md` / registre sur l'état réel d'intégration (R6/C2, RP-28, LOT 2.4 commités) ; résorber l'ambiguïté de numérotation P1-x (registre vs audit V1) ; geler la baseline de validation au SHA `4177bdd`.
- **Phase 1 — Compilation + suites** : build tvOS deux variants, type-check concurrence, six suites SPM **incluant TwitchKit** (corriger RP-01 pour Codemagic ou s'appuyer sur Bitrise/macOS local), 19 tests R6 + 31 tests C2 + 4 tests Twitch.
- **Phase 2 — Intégration + recette device** : tests Tasks réelles (RP-29) ; recette Apple TV couvrant **à la fois** les scénarios leases IPTV **et** le parcours Twitch proxy-only (proxy community + proxy personnalisé réels, `proxyUnavailable`/`proxyPassthrough` sans requête directe, absence d'OAuth, préférences non réécrites, UI Réglages).
- **Critères de clôture** : ceux de §8.10 pour RP-29/P1-3 + ceux de `twitch-proxy-only.md` §7 pour RP-31, consignés datés dans `docs/validation.md` sur le SHA validé.

Si l'utilisateur préfère conserver un C3 strictement scopé RP-29/P1-3 : possible **uniquement après** la Phase 0 de réconciliation documentaire et avec la validation RP-31 **explicitement planifiée dans la même campagne** (mêmes ressources device/CI).

**Option C (bloqué) non retenue** : les preuves sont suffisantes pour décider ; aucun élément d'analyse n'est resté inaccessible.

---

## 15. Conditions préalables à l'implémentation

1. **Arbitrage utilisateur** sur le redéfinition du lot (Option B ci-dessus) — règle récurrente du dépôt : « ne pas enchaîner un autre lot sans nouvel OK utilisateur ».
2. **Phase 0 documentaire** exécutée et relue (baseline `4177bdd`).
3. **Environnement de validation disponible** : macOS + Xcode (SDK tvOS 26.6) pour compiler ; Apple TV physique pour la recette ; décision CI (Bitrise prioritaire, correction RP-01 si Codemagic utilisé).
4. **Génération du `Package.resolved` racine sur Mac** (LOT 2.4 / RP-05 / RS-07) avant tout build IPA reproductible.
5. **Aucune récupération des blobs manquants** dans l'ancien clone promisor de MAIN-01 si celui-ci réapparaît ; traiter toute nouvelle session sur clone frais comme une nouvelle baseline à précontrôler (le présent STOP le démontre).
6. Gel de la base : toute validation établie sur `4177bdd` ne vaudra pas pour les révisions suivantes (règle du registre).

---

## 16. Limites de l'investigation

1. **Condition STOP en Phase A** : le clone local diffère du briefing (clone frais à `4177bdd` au lieu de `7d36b42` en retard d'un commit). Documenté (§2), rien restauré, poursuite validée par l'utilisateur. La comparaison « main local vs distant » de la mission est devenue triviale ; la réconciliation a été replacée sur `7d36b42` → `4177bdd` via API.
2. **Aucune exécution** : compilation, tests, builds, CI, recette — tous **NOT_RUN** (mission en lecture seule + toolchain absente). Les statuts « confirmés » sont **statiques** et ne préjugent pas du comportement runtime.
3. **Source unique distante** : API GitHub via `gh` (patchs complets) ; pas de recoupement par une seconde source indépendante (interface web non utilisée) — mitigé par le compare API et la cohérence avec le clone frais.
4. **Blob-level** : l'équivalence working tree local ↔ `4177bdd` est établie au niveau commit/status, pas revérifiée blob par blob dans le clone (volontairement : aucune résolution d'objets).
5. **Documentation interne périmée** : les statuts « non commité » qu'elle contient n'ont pas pu être datés précisément (quand et par quelle session les commits `a78a6a9`, `40f2afe`, `e9ce354` etc. ont été poussés) — historique des sessions hors périmètre.
6. **Contrôle final d'intégrita** : voir compte rendu final — empreintes Phase A repetées et comparées (worktree 1069 fichiers, `.git` 34 fichiers packs inclus, refs, HEAD, status).

---

*Rapport produit exclusivement hors du dépôt dans `/tmp/englobed-main-audit/MAIN-02-REPORT.md`. Aucun fichier du dépôt, aucune référence Git, aucun objet n'a été modifié. SHA-256 du rapport communiqué dans le compte rendu final et dans `MAIN-02-REPORT.md.sha256`.*
