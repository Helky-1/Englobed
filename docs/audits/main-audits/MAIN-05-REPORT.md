# MAIN-05 — Campagne de validation RP-31 / Twitch proxy-only

> **Mission :** MAIN-05 (suite de MAIN-01/02/03/04) — campagne de validation contrôlée du chantier Twitch proxy-only (`4177bdd005acce17053c0a61884e2d6bbc798c54`).
> **Date :** 31 décembre 2026.
> **Rapport MAIN-04 de référence :** `/tmp/englobed-main-audit/MAIN-04-REPORT.md`, SHA-256 `961927d99d738e50399b653d5805c3232bc2c6dd27f454af108b83fd9aaff210` (revérifié concordant avec la mission).
> **Décision Phase M : BLOCKED.**
> **Statut final : RP31_BLOCKED.**
> **Règle appliquée :** aucune modification du produit, aucun commit, aucun pipeline lancé par l'agent (décision utilisateur : l'utilisateur exécutera lui-même le workflow GHA), aucun secret affiché, aucun lazy-fetch.

---

## 1. Résumé exécutif

La campagne de validation **n'a pas pu exécuter son cœur** : compilation, six suites de tests, recette Apple TV, tests réseau de l'application et inspection OAuth/redirections en conditions réelles sont **structurellement impossibles dans l'environnement de cette session** (Linux sans Swift/Xcode, pas d'Apple TV, pas de connecteur Bitrise/Codemagic, pipeline GHA non lancé par l'agent sur décision utilisateur).

**Preuves réellement acquises dans cette session (toutes read-only, hors dépôt) :**

1. **Gel du SHA** `4177bdd…` vérifié (branche, HEAD, origin/main local **et distant réel** via API, working tree propre, promisor intact) — fiche : `m05-SHA-FREEZE.md`.
2. **Re-vérification statique de l'absence de fallback direct** (Phase J) : zéro appelant production Usher/GQL/VOD-delay, zéro `optionalOAuthToken`, zéro référence `usher.ttvnw.net`/`gql.twitch.tv` hors code mort et denylist — **cohérent avec MAIN-04, mais statique uniquement**.
3. **Contrôles localisation exécutés** (Phase K, read-only) : JSON `tv-strings.json` **valide** ; parité YouTube **« 364 keys, 15 catalogues » OK** (`build.py --check-youtube`, fonction `check_youtube()` vérifiée read-only avant exécution) ; les **3 clés Proxy-only présentes dans 15/15 catalogues**.
4. **Sondes fonctionnelles minimales des 13 proxys communauté** (Phase E) : 1 GET par proxy, timeout 5 s, sans suivi de redirection, **sans aucun token**, headers répliquant ceux de l'app. Résultat **depuis ce sandbox uniquement** : 5 hôtes répondent (404 ×3, 403 ×2), 8 en timeout. **Non probant pour le produit** : impossibilité de distinguer indisponibilité externe, filtrage de sortie du sandbox, ou channel offline.

**Décision utilisateur enregistrée** : aucun pipeline lancé par l'agent ; **l'utilisateur exécutera lui-même** le workflow GitHub Actions « Build IPA » (workflow_dispatch) sur `main` @ `4177bdd` et transmettra les résultats expurgés de tout secret. Motif : dépôt **public** + workflow injectant `secrets.TWITCH_CLIENT_ID`/`secrets.TMDB_BEARER_TOKEN` (YAML lignes 75-76) + impossibilité pour l'agent de vérifier la configuration des secrets (API refusée : « Resource not accessible by integration », non contournée).

**RP-31 reste ouverte.** Aucun des 10 critères de clôture n'est satisfait à ce jour ; les propriétés de sécurité (transmission OAuth, redirections AVPlayer — R-31-01) restent **non vérifiées**.

---

## 2. SHA exact testé

| Champ | Valeur |
|---|---|
| SHA gelé | `4177bdd005acce17053c0a61884e2d6bbc798c54` |
| Branche | `main` |
| HEAD local / origin/main local / distant réel (API) | tous trois = `4177bdd…` (vérifié en Phase A) |
| Working tree | propre (0/0/0), index inchangé, aucune opération Git en cours |
| Promisor | `blob:none`, 2 packs / 5032 objets — aucun lazy-fetch |
| Empreintes | `m05-phaseA-*` **IDENTIQUES** à `m04-phaseN-*` (final MAIN-04) |
| Fiche de gel | `/tmp/englobed-main-audit/m05-SHA-FREEZE.md` |

**Aucun résultat de cette campagne ne porte sur un autre SHA.** Les sondes réseau (§7) ne testent pas le SHA (elles testent des hôtes tiers depuis le sandbox) — elles sont étiquetées comme telles.

---

## 3. Environnements utilisés (Phase B)

| Environnement | Disponible | Toolchain | Accès dépôt | Capacité | Statut |
|---|---|---|---|---|---|
| macOS local | **Non** (Linux x86_64, noyau 6.18.62) | swift/swiftc/xcodebuild/xcodegen **ABSENTS** | clone local présent | aucune compilation | **BLOCKED** |
| Bitrise | **Non** (pas de CLI, pas de connecteur — `list_unauthenticated_sources` ne liste ni Bitrise ni Codemagic) | n/a | n/a | aucune | **BLOCKED** |
| GitHub Actions | Partiel : workflow « Build IPA » **actif** (id 420463025), token `gh` admin sur le repo | runners GitHub (dont `xcode-27` requis par le YAML post-`e9ce354`) | API lue OK ; dispatch **non effectué** (décision utilisateur) | compilation + 6 suites + IPA **potentielle**, en attente du run lancé par l'utilisateur | **NOT_RUN** (en attente utilisateur) |
| Codemagic | **Non** (pas de CLI, pas de connecteur) | n/a | n/a | aucune | **BLOCKED** |
| Apple TV physique | **Non** | n/a | n/a | aucune recette device, aucun test AVPlayer | **BLOCKED** |
| Sandbox Linux (cet environnement) | **Oui** | python3 3.12.16, curl 8.14.1, jq, gh 2.108.0 | clone local + API GitHub | contrôles statiques read-only, sondes réseau sortantes, JSON/localisation | **Utilisé** (preuves §5, §7, §12, §14) |

**Réseau sortant du sandbox** : partiel — `example.com` répond (HTTP 200) ; `api.github.com` en curl direct répond 403 (gh passe par sa propre configuration proxy) ; les hôtes proxys communauté ont des comportements mixtes (§7). Aucune capture réseau contenant des secrets n'a été produite.

---

## 4. Versions des toolchains (Phase A/B)

| Outil | Version / état |
|---|---|
| Swift / swiftc | **ABSENTS** |
| Xcode / xcodebuild / XcodeGen / sourcekit-lsp | **ABSENTS** (Linux) |
| SDK tvOS | **ABSENT** |
| macOS | N/A (Linux 6.18.62 x86_64) |
| python3 | 3.12.16 |
| curl | 8.14.1 (OpenSSL 3.5.10) |
| gh | 2.108.0 (authentifié, compte « sandbox », permissions admin sur le repo — repo **public**) |
| Configuration de build de référence | `project.yml` (tvOS 26.6, SWIFT_VERSION 5.0, tools 6.1) + `scripts/make-ipa.sh` (Release, `generic/platform=tvOS`, signature ad hoc) — **non exécutée** |

---

## 5. Résultat compilation (Phase C) — **BLOCKED**

- **Commande prévue** : `xcodegen generate && bash scripts/make-ipa.sh` (ou build SPM des packages) — **non exécutable** : aucun Swift/Xcode dans le sandbox, et la mission interdit d'installer une toolchain sur un environnement partagé.
- **Vérifications préalable requises non faisables** : versions Xcode/Swift/SDK, résolution des dépendances, présence de `Package.resolved` (rappel MAIN-03 : fichier racine **toujours absent**, génération sur Mac requise — LOT 2.4 §5).
- **Statut : BLOCKED.** Aucune compilation n'a eu lieu. La compilation de l'app tvOS reste à exécuter sur macOS + Xcode 27+ / SDK tvOS 26.6 ; la voie GHA (run lancé par l'utilisateur) est en attente.
- Rappel MAIN-03/04 : le précédent `98c0b41` a démontré qu'un code « STATICALLY_REVIEWED » peut ne pas compiler — **la compilation est un prérequis non négociable** pour toute conclusion sur RP-31.

## 6. Résultat des six suites (Phase D) — **BLOCKED**

- Suites attendues (vérifiées dans `scripts/test-packages.sh` et `codemagic.yaml` post-`e9ce354`, pas supposées) : `EnglobeDCore`, `YouTubeKit`, `YouTubeMusicKit`, `StremioKit`, `IPTVKit`, `TwitchKit` via `swift test --package-path Packages/<Kit>`.
- Périmètre TwitchKit re-vérifié dans l'arbre : **34 `@Test`** répartis en 9 fichiers (dont les 4 nouveaux `TwitchStreamResolverTests` du commit `4177bdd`).
- **Exécution : impossible** (pas de toolchain Swift ; installation interdite par la mission). Les packages n'ayant **aucune dépendance distante** (audit LOT 2.4 §2.2), une toolchain Swift Linux suffirait pour les six suites — mais elle est absente et non installable ici.

| Suite | Tests sélectionnés | Exécutés | Réussis | Échoués | Statut |
|---|---|---|---|---|---|
| EnglobeDCore | non déterminés (pas d'exécution) | 0 | 0 | 0 | **BLOCKED** |
| YouTubeKit | idem | 0 | 0 | 0 | **BLOCKED** |
| YouTubeMusicKit | idem | 0 | 0 | 0 | **BLOCKED** |
| StremioKit | idem | 0 | 0 | 0 | **BLOCKED** |
| IPTVKit | idem | 0 | 0 | 0 | **BLOCKED** |
| TwitchKit (34 @Test dont 4 nouveaux) | idem | 0 | 0 | 0 | **BLOCKED** |

**Aucune suite n'est déclarée verte** : aucune n'a été exécutée.

---

## 7. Validation des 13 proxys communautaires (Phase E) — **PARTIEL, non probant produit**

**Procédure** (artefact : `m05-proxy-probes.txt`, `m05-proxy-list.txt`) : 1 requête GET par proxy sur `/live/gotaga` avec les 5 query params de l'app, timeout 5 s, **sans suivi de redirection**, headers répliquant ceux de l'app (`Referer`/`Origin: https://player.twitch.tv`, User-Agent Safari) — **aucun token, aucune credential**. Date : 2026-12-31. Environnement : sandbox Linux (réseau sortant partiel).

| Proxy | Accessible | Requête conforme | Redirection | Erreur gérée | Résultat (sandbox) |
|---|---|---|---|---|---|
| eu.luminous.dev | Non (timeout 5 s) | envoyée | non observée | n/a | **000 timeout** |
| eu2.luminous.dev | Non (timeout) | envoyée | non observée | n/a | **000 timeout** |
| eu3.luminous.dev | Non (timeout) | envoyée | non observée | n/a | **000 timeout** |
| as.luminous.dev | **Oui** | envoyée | aucune | HTTP 404 | **404** (hôte joignable ; channel offline ou motif d'URL différent) |
| twitch-al.nadeko.net | **Oui** | envoyée | aucune | HTTP 404 | **404** |
| lb-eu.cdn-perfprod.com | Non (timeout) | envoyée | non observée | n/a | **000 timeout** |
| lb-eu2…lb-eu5.cdn-perfprod.com (4) | Non (timeout) | envoyée | non observée | n/a | **000 timeout** ×4 |
| lb-na.cdn-perfprod.com | **Oui** | envoyée | aucune | HTTP 403 | **403** (hôte joignable, accès refusé — filtrage géo/UA possible) |
| lb-as.cdn-perfprod.com | **Oui** | envoyée | aucune | HTTP 404 | **404** |
| lb-sa.cdn-perfprod.com | **Oui** | envoyée | aucune | HTTP 403 | **403** |

**Limites impératives de lecture** :
- Ces résultats mesurent l'**accessibilité depuis le sandbox**, pas le comportement de l'application. Un timeout peut signifier proxy down **ou** filtrage de sortie du sandbox ; un 404 peut signifier channel offline (le code de l'app traite d'ailleurs « tous 404 » comme `notFound`, pas comme une panne proxy — `raceBest`, `TwitchAdFreePlaylistResolver.swift:181-183).
- **Aucun master HLS valide n'a été récupéré** (aucun 200) : la chaîne « proxy → playlist → qualités » n'a pas été démontrée, même partiellement.
- **Un proxy inaccessible ne signifie pas une régression du produit** (règle de la mission) : ces données alimentent au mieux le critère C5 (mesure datée de disponibilité), à confirmer depuis le réseau d'un appareil réel.
- Aucune charge, aucune agressivité : 13 requêtes unitaires au total.

## 8. Validation des proxys personnalisés (Phase F) — **BLOCKED**

- **Exécution impossible** : tester la résolution custom exige d'exécuter le code Swift du resolver (absent) ; aucun writer UI n'existe (constat MAIN-04 reconfirmé : la clé `customPlaylistProxyURL` n'est écrite nulle part dans TV/Packages).
- **Configurations de test préparées** (pour la campagne device/macOS, sans invention d'interface) : (1) proxy HTTPS valide avec placeholder `$channel` ; (2) `{channel}` ; (3) `[channel]` ; (4) template sans placeholder (comportement « base + /login », piège documenté MAIN-04 §5) ; (5) query params préexistants à conserver ; (6) proxy indisponible (timeout) ; (7) configuration invalide (URL malformée / hôte Twitch → denylist) ; (8) configuration absente. Endpoints : **serveur HTTP contrôlé en loopback uniquement** (jamais un proxy communauté comme cible de test).
- Vérifications attendues lors de l'exécution : résolution, conservation des params, remplacement des placeholders, absence de fuite de secrets, absence de fallback direct, propagation des erreurs.
- **Statut : BLOCKED** (exécution), préparatif documenté.

## 9. Validation Live (Phase H) — **BLOCKED**

Recette fonctionnelle Live sur Apple TV physique : **non exécutable** (pas de device, pas de build). Les 7 scénarios demandés (communautaire dispo/indispo, custom dispo/indispo, multi-proxys, erreur de résolution, erreur réseau en cours de lecture) sont **prêts dans le plan MAIN-04 §16** et restent à exécuter. **Statut : BLOCKED / NOT_RUN.**

## 10. Validation VOD (Phase I) — **documentée statiquement, NOT_RUN device**

- **Constat produit (statique, re-vérifié)** : le produit ne propose **aucun parcours VOD Twitch de contenu** (README : « Ne fait pas : VOD Twitch hors live ») ; les anciens chemins VOD-delay/Usher sont du **code mort inatteignable** (zéro appelant production re-vérifié en Phase J de cette session ; `twitchVodDelaySeconds` toujours nil via le bridge).
- Conformément à la mission : **aucun test inventé pour un parcours inexistant**, aucune réactivation d'Usher/GQL.
- Ce qui reste à vérifier sur device le jour de la recette : l'**absence** de comportement VOD-delay résiduel (aucun seek de retard, aucun master `file://` synthétique) lors de la lecture Live.
- **Statut : NOT_RUN** (device) — constat statique documenté.

## 11. Validation des redirections (Phase G, priorité R-31-01) — **BLOCKED**

- **Environnement contrôlé** : non déployé (aucun serveur de test nécessaire n'a été monté — monter un serveur loopback sans client Swift/AVPlayer ne produirait aucune preuve sur le produit ; ne pas fabriqué de faux positif).
- **Scénarios préparés** (pour exécution future avec client réel) : sans redirection ; 302 vers hôte contrôlé ; 302 vers hôte « Twitch » de test ; destination non autorisée ; chaîne de redirections ; redirection circulaire ; erreur HTTP ; timeout.
- **AVPlayer** : non testable ici. **R-31-01 reste NOT_VERIFIED** — le RedirectGuard du resolver ne couvre pas AVPlayer (constat MAIN-04 §9). Aucune conclusion positive n'est tirée de cette limite.
- **Protection OAuth en redirection** : non inspectable sans exécution de l'app ; aucun token de test n'a été créé ni utilisé ; aucune capture réseau contenant des secrets n'existe.
- **Statut : BLOCKED / NOT_VERIFIED.**

## 12. Résultats de l'inspection OAuth — **statique uniquement**

- Re-vérification statique (cette session) : `streamHeaders` = Referer/Origin/User-Agent uniquement ; `probe` ne pose que ces headers ; `offer.httpHeaders` propagés à AVPlayer sans credential ; paramètre `oauthToken` ignoré (`_ = oauthToken`) ; `optionalOAuthToken` **0 occurrence** ; logs playback = quality id + host uniquement ; `errorDescription` = chaînes statiques. **Cohérent avec MAIN-04 §8.**
- **Inspection réseau réelle (C1) : NOT_RUN** — aucune requête de l'application n'a pu être observée.
- Aucun token réel ou de test n'a été affiché, stocké ou transmis. Aucun secret dans les artefacts de cette mission.

## 13. Absence ou présence de fallback direct — **statique PASS, runtime NOT_VERIFIED**

- **Statique (exécuté cette session, Phase J)** : zéro appelant production de `TwitchUsherPlaylist`/`TwitchLiveVodResolver`/`TwitchGQLPlayback` (seules références restantes : constantes `minimumVodDurationSeconds`/`targetOffsetSeconds` sans réseau) ; zéro `optionalOAuthToken` ; zéro référence `usher.ttvnw.net`/`gql.twitch.tv` hors fichiers morts et denylist. **Cohérent MAIN-04 §11.**
- **Runtime (scénarios proxy indisponible/invalide/timeout/erreur HTTP/échec resolution/échec lecture) : NOT_RUN** — nécessite l'app en exécution avec observation réseau.
- Distinction rappelée : retry même proxy / bascule autre proxy / nouvelle résolution proxy = conformes au modèle ; **connexion directe = interdite** — aucune observée statiquement, aucune pu être observée dynamiquement.

## 14. Validation UI et localisation (Phase K) — **partiel**

**Exécuté (read-only, cette session, artefacts dans l'historique de session) :**
- `python3 -B -m json.tool scripts/localization/tv-strings.json` → **JSON VALIDE**.
- `python3 -B scripts/localization/build.py --check-youtube` (fonction `check_youtube()` inspectée au préalable : lecture seule) → **« YouTube localization parity OK: 364 keys, 15 catalogues »**, exit 0.
- Présence des 3 clés Proxy-only : **15/15 catalogues** pour chacune (« Proxy only », « Kept on this Apple TV. Community and custom proxies only… », « Legacy ad preference: %@… »).

**Non exécuté** : affichage réel sur Apple TV (état Proxy only, compréhension utilisateur, erreurs, absence de message suggérant un fallback direct, focus/VoiceOver/Dynamic Type) → **NOT_RUN/BLOCKED** (pas de device). Aucune traduction modifiée.

---

## 15. Matrice C1–C10 (Phase L)

Critères repris **exactement** de MAIN-04 §15, sans modification de définition :

| Critère | Preuve attendue | Résultat | Référence artefact | Statut |
|---|---|---|---|---|
| C1 — inspection réseau OAuth (fetch + segments) | aucune credential vers les proxys, observée en réseau | non observée (app non exécutable) ; statique cohérente (§12) | session MAIN-05 §12 | **NOT_RUN** |
| C2 — test de redirection (fetch + AVPlayer) | comportement 302 documenté des deux côtés | non exécuté ; R-31-01 ouvert | §11 | **BLOCKED / NOT_VERIFIED** |
| C3 — proxy communauté + custom réels fonctionnels (master, variantes, qualités) | master HLS valide récupéré via l'app | sondes sandbox : 5 hôtes joignables (404/403), 8 timeout, **aucun master valide** | `m05-proxy-probes.txt` | **NOT_RUN** (données partielles non probantes) |
| C4 — config custom existante utilisable sans modification | résolution custom réelle | non exécuté (pas de Swift, pas de writer UI) | §8 | **BLOCKED** |
| C5 — mesure datée de disponibilité des 13 proxys | taux de succès daté | **données datées acquises depuis le sandbox** (5 joignables / 8 timeout) — réseau sandbox, pas device | `m05-proxy-probes.txt` | **NOT_VERIFIED** (partiel, à confirmer depuis appareil réel) |
| C6 — lecture Live complète sur Apple TV | démarrage, qualités, reconstruction, zap | non exécutable | §9 | **BLOCKED** |
| C7 — provoquer proxyUnavailable/passthrough : aucune requête directe, message UI | observation réseau + UI | statique : aucun chemin direct (Phase J) ; runtime non observé | §13 | **NOT_VERIFIED** |
| C8 — recette Réglages (Proxy only, héritage, focus/VoiceOver, 15 catalogues) | recette device | localisation statique **PASS** (JSON, parité 364/15, 3 clés 15/15) ; affichage device non exécuté | §14 | **PARTIEL / NOT_RUN (device)** |
| C9 — arbitrages utilisateur (code mort, denylist/HTTPS, writer UI custom) | décisions utilisateur consignées | **ouverts** (aucun arbitrage rendu dans cette session) | §19 | **OPEN** |
| C10 — compilation tvOS 2 variants + six suites vertes sur le SHA validé | build + tests réels | **non exécutés** ; en attente du run GHA lancé par l'utilisateur | §5–6 | **NOT_RUN** (BLOCKED localement) |

**Aucun critère n'est PASS.** C8 est le seul partiellement evidencé (volet localisation statique).

---

## 16. Anomalies

1. **A-01 (environnementale, pas produit)** : 8/13 proxys communauté injoignables depuis le sandbox (timeout) — indeterminable : indisponibilité externe vs filtrage egress. **Ne pas conclure à une régression produit.**
2. **A-02 (process)** : la campagne n'a pas pu exécuter compilation/tests/device — voir §17. Ce n'est pas une anomalie du produit mais une **limite de preuve** qui maintient RP-31 ouverte.
3. **A-03 (risque de procédure évité)** : le dépôt étant **public** et le workflow injectant des secrets, un dispatch par l'agent aurait pu exposer des credentials dans des logs/artefacts publics ; l'API secrets étant refusée à l'agent (« Resource not accessible by integration », non contournée), la décision a été retournée à l'utilisateur, qui a choisi de lancer le run lui-même. **Aucun secret exposé.**
4. Aucune anomalie fonctionnelle du produit démontrée dans cette session.

---

## 17. Limites

1. **Aucune compilation, aucun test Swift, aucune exécution de l'application** : toolchain absente et installation interdite par la mission.
2. **Aucun device Apple TV** : Live, VOD device, UI, AVPlayer/redirections (R-31-01) non testables.
3. **Aucun pipeline lancé par l'agent** (décision utilisateur) : les preuves GHA dépendront du run que l'utilisateur transmettra.
4. **Sondes proxy non probantes produit** : réseau sandbox partiel, indistinguabilité timeout/filtrage, aucun master valide récupéré.
5. **Preuves statiques uniquement** pour l'absence de fallback direct et la protection OAuth : elles ne remplacent pas l'observation réseau (C1/C2/C7).
6. **Secrets** : configuration des secrets CI non vérifiable par l'agent (API refusée, non contournée) ; aucun secret affiché ou capturé.
7. **Empreintes** : contrôle d'intégrité par SHA-256+mtimes des fichiers, sans ré-résolution des blobs promisor (aucun lazy-fetch survenu).

---

## 18. Décision RP-31 (Phase M)

**Décision : BLOCKED.**

Justification : sur les 10 conditions de clôture exigées par la mission, **aucune n'est satisfaite** — la compilation (1), les six suites (2), les proxys communauté fonctionnels via l'app (3), les proxys personnalisés (4), Live (5), VOD device (6), l'absence de fallback direct **en runtime** (7), la protection OAuth **démontrée en réseau** (8), les redirections AVPlayer (9) et les critères C1–C10 (10) n'ont pas pu être exécutés dans cette session. Conformément à la règle de la mission, **toute impossibilité de tester une propriété de sécurité maintient le risque ouvert** : la protection OAuth et les redirections AVPlayer (R-31-01) restent **non vérifiées**.

Ce BLOCKED est **environnemental et réversible**, pas un constat d'échec du produit : aucune anomalie fonctionnelle n'a été démontrée, et les vérifications statiques exécutées restent **cohérentes avec MAIN-04** (aucun signe de régression).

---

## 19. Actions recommandées

1. **Exécuter le run GHA « Build IPA »** (workflow_dispatch sur `main` @ `4177bdd`) — **action utilisateur déjà choisie** — puis transmettre à l'agent les résultats **expurgés de tout secret** : conclusion du job, résultats des six suites (dont les 34 tests TwitchKit et les 4 nouveaux), warnings. Cela débloque C10 et partiellement C3.
2. **Planifier la campagne macOS + Apple TV** (C1–C9) : macOS + Xcode 27+/SDK tvOS 26.6, génération préalable du `Package.resolved` racine (LOT 2.4 §5), Apple TV physique tvOS 26.6+, serveur de test loopback pour les redirections (scénarios §11), inspection réseau (mitmproxy/Charles) pour C1/C2/C7.
3. **Écrire les tests d'intégration manquants** (MAIN-04 §13) : `raceBest`/`probe`/`RedirectGuard` avec `URLProtocol` mock, fallthrough custom→communauté, non-réécriture de `twitch.adProtection` — à faire **avant** la campagne device pour maximiser son rendement.
4. **Arbitrages C9** (utilisateur) : code mort Usher/GQL/VOD, durcissement denylist/HTTPS, writer UI du proxy custom, gel de la préférence legacy.
5. **Re-mesurer la disponibilité des 13 proxys depuis le réseau réel** (appareil), en distinguant indisponibilité externe et défaut applicatif (C5).
6. **Ne pas clôturer RP-31** avant satisfaction de C1–C10 avec preuves datées consignées dans `docs/validation.md` sur le SHA validé.

---

## 20. Contrôle final (Phase O)

Exécuté en fin de session (résultats dans le compte rendu final) : branche/HEAD/refs/status/empreintes **identiques** à la Phase A de cette mission et au final MAIN-04 ; aucun fichier produit/test/workflow/document modifié ; aucun commit créé ; aucune référence déplacée ; aucun secret exposé ; aucun lazy-fetch ; fichiers temporaires isolés hors du dépôt (`/tmp/englobed-main-audit/`, jamais de `git clean`).

---

*Rapport produit exclusivement hors du dépôt : `/tmp/englobed-main-audit/MAIN-05-REPORT.md`. Artefacts associés : `m05-SHA-FREEZE.md`, `m05-proxy-probes.txt`, `m05-proxy-list.txt`, `m05-phaseA-*`, `m05-phaseO-*`. SHA-256 du rapport communiqué dans le compte rendu final et dans `MAIN-05-REPORT.md.sha256`.*
