# MAIN-04 — Audit technique complet RP-31 : Twitch proxy-only

> **Mission :** MAIN-04 (suite de MAIN-01/02/03) — audit technique approfondi, strictement en lecture seule, du chantier Twitch proxy-only intégré par `4177bdd005acce17053c0a61884e2d6bbc798c54`.
> **Risque :** RP-31 — **P1**.
> **Date :** 31 décembre 2026.
> **Dépôt :** `https://github.com/Helky-1/Englobed` — clone `/workspace/github__Helky-1__Englobed`, HEAD `4177bdd`.
> **Méthode :** lecture intégrale des sources TwitchKit et du chemin applicatif TV, greps exhaustifs, patchs API GitHub du commit. `GIT_NO_LAZY_FETCH=1` partout. Aucun build, aucun test, aucun pipeline. Aucun token réel affiché.
> **Décision Phase K : OPEN_WITH_POTENTIAL_REGRESSIONS.**
> **Statut final : READY_FOR_VALIDATION.**

---

## 1. Résumé exécutif

Réponses aux six questions directrices, établies statiquement sur HEAD `4177bdd` :

| Question | Réponse statique | Confiance |
|---|---|---|
| Proxys communautaires préservés ? | **Oui** — 13 bases intactes, `TwitchProxyConfig.swift` non touché par `4177bdd`, course parallèle/sticky/cooldown inchangés | **STATICALLY_CONFIRMED** |
| Proxys personnalisés préservés ? | **Oui** dans le mécanisme (clé UserDefaults, placeholders, query params conservés) — mais **aucun writer n'existe dans l'app** (préexistant, non causé par le commit) | **STATICALLY_CONFIRMED** + limite documentée |
| Modèle proxy-only strict ? | **Oui au niveau résolution** (denylist ttvnw/twitch.tv appliquée à 4 points, passthrough CDN détecté, RedirectGuard sur le fetch) — **non couvert au niveau lecture AVPlayer** (redirections non gardées) | **STATICALLY_CONFIRMED** (résolution) / **POTENTIAL_REGRESSION** (playback) |
| OAuth jamais transmis aux proxys ? | **Oui statiquement** — `streamHeaders` = Referer/Origin/User-Agent uniquement ; aucun token dans les URLs, query params, headers proxy, logs ; le token Helix ne va qu'à `api.twitch.tv` | **STATICALLY_CONFIRMED** ; comportement de redirection système **NOT_VERIFIED** |
| Parcours Live/VOD préservés ? | Live : chaîne complète intacte (PlayFlow → bridge → service → resolver → proxy → AVPlayer). VOD-delay/Usher : **supprimés intentionnellement** (documenté), code mort conservé et **inatteignable** (revérifié) | **STATICALLY_CONFIRMED** |
| Régressions hors changements documentés ? | Aucun défaut fonctionnel démontré dans le nouveau code ; **5 risques potentiels** identifiés (redirect AVPlayer, disponibilité, denylist/http, code mort trompeur, tests non exécutés) | voir §14 |

**Conclusion** : l'implémentation proxy-only est **statiquement cohérente et ne détruit aucun usage existant** ; elle n'est **ni compilée ni exécutée**, et deux garanties de sécurité (redirections en cours de lecture, en-têtes sur redirections système) ne peuvent être prouvées sans tests réseau. RP-31 reste **ouvert** ; le dossier est **prêt pour la campagne de validation** dont les critères objectifs sont définis en §15–16.

---

## 2. Baseline Git (Phase A)

| Contrôle | Résultat | vs MAIN-03 final |
|---|---|---|
| Branche | `main` | identique |
| HEAD | `4177bdd005acce17053c0a61884e2d6bbc798c54` | identique |
| `origin/main` local + **distant réel (API GitHub)** | `4177bdd…` des deux côtés | identique, aucun commit amont |
| Working tree / index / non suivis | propres (0/0/0), index 130906 octets inchangé | identique |
| Opérations Git en cours | aucune | identique |
| Promisor | `true` / `blob:none` ; 2 packs, 5032 objets, 0 loose | identique |
| Empreintes `m04-phaseA-*` (worktree 1069 fichiers SHA-256+stat, `.git` 34 fichiers, refs, HEAD, status) | figées | **IDENTIQUES** à `m03-phaseF-*` |

**STOP : non déclenchée.**

---

## 3. Architecture Twitch (Phase B)

### 3.1 Modules

- **`Packages/TwitchKit`** (20 fichiers sources) : `TwitchProxyConfig` (configuration proxys), `TwitchAdFreePlaylistResolver` (resolver proxy + `TwitchStreamResolver`), `TwitchService` (façade actor), `TwitchHelixClient` (API Helix), `TwitchAuthService` + `TwitchTokenManager` + `TwitchTokenStore` (OAuth), `TwitchHTTP` (session URLSession commune), `TwitchHLSPlaylist` (modèles offer/qualités/parser), `TwitchUsherPlaylist` / `TwitchGQLPlayback` / `TwitchLiveVodResolver` (**code mort historique**), `TwitchAdPlaylist` (moniteur d'annonces), `TwitchChatClient` (IRC), DTOs, `TwitchError`, `TwitchConfig`.
- **App TV** : `TwitchItemBridge` (MediaItem → PlayRequest), `PlayFlow.swift:299-306` (point d'entrée lecture), `PlayerView+Twitch.swift` (qualités, moniteur, VOD-delay — machinery conservée), `SettingsView+Playback.swift` (réglages), `TwitchLiveView`/`TwitchLinkView`/`SearchView` (browse, Helix).

### 3.2 Cartographie des appels (chaîne principale Live)

```
TwitchLiveView / SearchView (item Twitch)
  → PlayFlow.playStraight (PlayFlow.swift:299-306)
  → TwitchItemBridge.makePlayRequest (TwitchItemBridge.swift:70-118)
      → TwitchService.shared.resolvePlayback (TwitchService.swift:171-179)
      → TwitchStreamResolver.resolvePlayback (TwitchAdFreePlaylistResolver.swift:270-292)
          [oauthToken et adProtection ignorés : lignes 275-276]
      → masterResolver → TwitchAdFreePlaylistResolver.resolveMaster (:64-103)
          → template personnalisé ? expandCustomTemplate (TwitchProxyConfig.swift:41-64) → probe (:191-220)
          → sinon/si échec : builtinCandidateURLs (:66-78, 13 hôtes + sticky + cooldown)
          → raceBest (:142-189) : race parallèle, timeout 3 s, pick meilleur ladder, early-exit ≥1440p
          → probe via URLSession éphémère + RedirectGuard (:26-49)
      ← TwitchResolvedMaster (url, body, maxVideoHeight)
      → garde isAllowedPlaylistMasterURL (:281-283) + parse qualités
  ← TwitchPlaybackOffer(delivery: .communityProxy, httpHeaders: streamHeaders)
  → MediaSource.requiredHttpHeaders = offer.httpHeaders (TwitchItemBridge.swift:84-91)
  → PlayRequest → PlayerModel → AVPlayer (segments avec les mêmes headers)
Erreur : TwitchError propagé → lastPlayError (TwitchItemBridge.swift:111-117)
  → PlayFlow.showPlayError (PlayFlow.swift:303-304)
```

### 3.3 Chemins secondaires recherchés (contournement potentiel)

- **Usher/GQL/VOD-delay** : zéro appelant de production (grep repo-wide, re-vérifié — seules références hors fichiers morts : la denylist `TwitchProxyConfig.swift:130`, un commentaire, le case `.usher` et `mayContainAds` dans `TwitchHLSPlaylist.swift:70,127`).
- **Autre point d'entrée playback Twitch** : aucun — `TwitchItemBridge.makePlayRequest` est appelé uniquement par `PlayFlow.swift:300`.
- **Chat IRC** : `wss://irc-ws.chat.twitch.tv:443` (first-party), login anonyme `PASS SCHMOOPIIE` — hors chaîne playback, aucun token OAuth.
- **AVPlayer** : reçoit les URLs de variantes du master proxy ; c'est le seul maillon **hors garde applicative** (voir §9, R-31-01).

---

## 4. Inventaire des proxys communautaires (Phase C)

**Nombre réel dans HEAD : 13** (`TwitchProxyConfig.livePlaylistBases`, `TwitchProxyConfig.swift:12-26`) — conforme au rapport MAIN-01. **Fichier non modifié par `4177bdd`** (absent des 29 fichiers du commit) → matrice avant/après **identique** :

| # | Base | Origine config | Construction URL | Paramètres | Priorité | Disponibilité | Live | VOD |
|---|---|---|---|---|---|---|---|---|
| 1-4 | `https://eu.luminous.dev/live`, `eu2`, `eu3`, `as.luminous.dev/live` | liste statique code | `base/<login>` + 5 query items | `allow_source`, `allow_audio_only`, `fast_bread`, `include_unavailable`, `supported_codecs=av1,h265,h264` (:146-158) | sticky host d'abord (:70-77), puis ordre liste | race parallèle 3 s ; 404 = offline (pas de blacklist) ; échec/passthrough → cooldown 10 min en mémoire (:28-31, :86-110) | **Oui** (resolveMaster) | Non (VOD-delay = domaines CloudFront séparés, code mort) |
| 5 | `https://twitch-al.nadeko.net/live` | idem | idem | idem | idem | idem | Oui | Non |
| 6-13 | `https://lb-eu.cdn-perfprod.com/live`, `lb-eu2`…`lb-eu5`, `lb-na`, `lb-as`, `lb-sa` | idem | idem | idem | idem | idem | Oui | Non |

**Vérifications anti-régression du commit** (patch complet de `4177bdd` examiné) : aucun proxy retiré, aucun identifiant modifié, aucune URL de base changée, aucun paramètre modifié, aucune branche de code rendue inaccessible. `TwitchProxyConfig.swift` et la partie `resolveMaster`/`probe`/`raceBest` de `TwitchAdFreePlaylistResolver.swift` sont **hors des hunks du commit** (les hunks `@@ -234` et `@@ -251` ne touchent que le struct `TwitchStreamResolver`).

**Compatibilité « Proxy only »** : le mode proxy-only **réutilise** exactement cette machinery — c'est le seul chemin de résolution restant. Sélection : meilleur `maxVideoHeight`, tie-break sticky host (`pickBestCandidate`, :106-121) ; early-exit dès qu'un proxy expose ≥1440p (:159-164).

**Limite structurelle (documentée, préexistante)** : la « validation » d'hôte est une **denylist** (`isCommunityPlaylistProxyHost` = « pas un hôte Twitch porteur de pubs », :123-137), **pas une allowlist** — tout hôte non-Twitch est accepté, y compris en `http://` (aucune obligation HTTPS, :33-39 ne vérifie pas le scheme). C'est un choix documenté de `twitch-proxy-only.md` §6 (« aucune allowlist ou obligation HTTPS… sans arbitrage de compatibilité »).

---

## 5. Audit des proxys personnalisés (Phase D)

| Point | Constat | Preuve | Statut |
|---|---|---|---|
| Stockage | Clé UserDefaults `customPlaylistProxyURL` (`TwitchProxyConfig.swift:7`), lue dans `resolveMaster` (:71-73) si aucun template explicite | code | **STATICALLY_CONFIRMED** |
| **Writer dans l'app** | **Aucun** — grep exhaustif TV+Packages : la clé n'est **jamais écrite** nulle part ; pas d'UI de configuration proxy | grep | **STATICALLY_CONFIRMED** — caractéristique **préexistante** : le diff complet de `4177bdd` ne supprime aucun writer (ses suppressions sont le chooser Ads et `optionalOAuthToken`, sans rapport) |
| Écrasement par une valeur par défaut | Impossible : lecture seule, aucune écriture de défaut | code | **STATICALLY_CONFIRMED** |
| Placeholders | `$channel`, `{channel}`, `[channel]` → login lowercasé (:45-55) ; **sans placeholder**, la chaîne est traitée comme **base** et `/<login>` est ajouté (:56-59) — une URL complète sans placeholder produit une URL dupliquée (`.../gotaga/gotaga`) qui échouera silencieusement au probe puis basculera sur les proxys communauté | code | **STATICALLY_CONFIRMED** (piège d'usage préexistant) |
| Query parameters | Existants **préservés** (prioritaires), standards ajoutés seulement s'ils manquent (`playlistQueryItems` :148-151 `if items.contains… { return }`) | code + test `customTemplateKeepsExistingParamsAndFillsMissing` | **STATICALLY_CONFIRMED** |
| Schemes | `http://` **accepté** (pas de contrôle de scheme) | code | **STATICALLY_CONFIRMED** — limite documentée ; aucun token n'étant transmis, l'impact se limite à la confidentialité du flux |
| Config invalide | `expandCustomTemplate` → `nil` → **bascule sur les proxys communauté** (fallback proxy→proxy, pas direct) ; hôte Twitch → refusé par la denylist | code :74-87 | **STATICALLY_CONFIRMED** — **pas d'erreur utilisateur explicite** sur la config invalide (silencieux) |
| Compatibility anciennes configurations | Inchangée : clé, placeholders, enrichissement de requête identiques à l'avant-commit (fichier non touché) | patch | **STATICALLY_CONFIRMED** |
| Fallback direct si config invalide | **Non** — le seul recours est la race communauté, puis `proxyUnavailable` | code | **STATICALLY_CONFIRMED** |

**Conclusion Phase D** : le mécanisme de proxy personnalisé est **préservé intégralement** ; ses limites (pas de writer UI, http accepté, config invalide silencieuse, piège sans placeholder) sont **préexistantes et documentées**, non introduites par `4177bdd`. Toute incompatibilité potentielle résiduelle : aucune identifiée dans le diff.

---

## 6. Audit du parcours Live (Phase E)

| Étape | Constat | Preuve | Statut |
|---|---|---|---|
| Résolution du stream | `resolvePlayback` → `resolveMaster` : template custom puis race des 13 communautaires | `TwitchAdFreePlaylistResolver.swift:64-103` | **STATICALLY_CONFIRMED** |
| Utilisation effective du proxy | 4 gardes denylist : `livePlaylistURL`/`expandCustomTemplate` (:37, :61), `probe` (:192-194), `accepted` (:123-126), `resolvePlayback` (:281-283) | code | **STATICALLY_CONFIRMED** |
| Passthrough CDN | Master dont les variantes pointent vers ttvnw → rejeté (`masterPassesThroughTwitchCDN`, `TwitchProxyConfig.swift:140-143` ; probe :212-214) | code + test | **STATICALLY_CONFIRMED** |
| Paramètres de lecture | Offer `delivery: .communityProxy`, qualités parsées, `httpHeaders: streamHeaders` propagés à AVPlayer via `MediaSource.requiredHttpHeaders` | `TwitchItemBridge.swift:84-91` | **STATICALLY_CONFIRMED** |
| Changement de qualité | `selectTwitchQuality` → `reloadLive(url:)` avec URL de variante **déjà résolue** (pas de re-résolution, pas de direct) | `PlayerView+Twitch.swift:19-35` | **STATICALLY_CONFIRMED** |
| Redirections | Fetch resolver : **RedirectGuard** bloque les redirections vers hôtes Twitch (:26-38). **Lecture AVPlayer : aucune garde applicative** (voir §9, R-31-01) | code | **PARTIEL** |
| Gestion des erreurs | `notFound` (404 partout), `proxyPassthrough`, `proxyUnavailable` propagés ; `raceBest` : notFound seulement si **tous** 404 (:181-183) ; passthrough si au moins un passthrough sans succès (:184-186) | code | **STATICALLY_CONFIRMED** |
| Propagation UI | `TwitchError` → `lastPlayError` avec message localisé + `localizedDescription` (chaînes statiques, sans hôte ni token — `TwitchError.swift:17-31`) → `PlayFlow.showPlayError` | `TwitchItemBridge.swift:111-117,126-144` ; `PlayFlow.swift:303-304` | **STATICALLY_CONFIRMED** |
| Moniteur d'annonces / mute | Machinery conservée (`startTwitchAdMonitorIfNeeded`, `PlayerView+Twitch.swift:69-114`) mais **inatteignable** via le bridge : `mayContainAds == (delivery == .usher)` = false pour `.communityProxy` (`TwitchHLSPlaylist.swift:127`) | code | **STATICALLY_CONFIRMED** (code mort) |

**Matrice Live** : Parcours Live | Resolver `TwitchStreamResolver`→`TwitchAdFreePlaylistResolver` | Proxy utilisé : custom puis 13 communauté | Connexion directe possible : **non au niveau résolution** (denylist 4 points) ; **non prouvée au niveau lecture** (redirections AVPlayer) | Gestion erreur : typée, propagée à l'UI | **STATICALLY_CONFIRMED (résolution) / NOT_VERIFIED (lecture réseau)**.

---

## 7. Audit du parcours VOD (Phase E)

- **VOD Twitch (replay/clips)** : hors périmètre produit — README « Ne fait pas : VOD Twitch hors live ». Aucun chemin VOD de contenu n'existe, avant comme après le commit.
- **VOD-delay (technique de retard sur le live)** : c'est le chemin **supprimé intentionnellement** par `4177bdd`. État dans HEAD :
  - `TwitchLiveVodResolver` (14,6 Ko) : `fetchStreamMeta` (GQL `gql.twitch.tv` **sans token** — `streamHeaders()` sans argument), probe de 19 domaines CloudFront `vodDomains` (:28-47), écriture d'un master synthétique `file://` (`writeMasterPlaylist` :269), `resolvePlayback` → `delivery: .vodDelay`. **Zéro appelant de production** (grep re-vérifié).
  - `TwitchUsherPlaylist` / `TwitchGQLPlayback` : idem, zéro appelant ; `streamHeaders(oauthToken:)` peut produire un header `Authorization: OAuth …` mais **uniquement à destination de `gql.twitch.tv` / `usher.ttvnw.net` (first-party)** et uniquement si un appelant externe au package les invoque (limite documentée).
  - `PlayerView+Twitch.swift` : `configureTwitchAdProtectionAfterLoad`, `seekTwitchVodDelayIfNeeded` (:58-67), branche `file://` de `isPlayablePlaybackURL` (:39-44) — **inatteignables** car `request.twitchVodDelaySeconds` est toujours `nil` via le bridge (`vodDelayOffsetSeconds` = nil hors `.vodDelay`, `TwitchHLSPlaylist.swift:130-133` ; seule affectation : `TwitchItemBridge.swift:99-101`).
  - `TwitchItemBridge.swift:97-101` : logique `monitorsAds`/`prefersVodDelay` **morte** (AND avec des flags toujours faux/nil) — conservée.
- **Constat MAIN-02 revérifié** : chemins VOD-delay/Usher inatteignables, code mort conservé — **confirmé statiquement**. Aucun chemin VOD encore appelé ; aucune référence de code mort **active**.

**Matrice VOD** : Parcours VOD-delay | Resolver `TwitchLiveVodResolver` (mort) | Proxy utilisé : domaines CloudFront (mort) | Connexion directe possible : **chemin inatteignable** (aucun appelant) | Gestion erreur : n/a | **STATICALLY_CONFIRMED (inatteignable) — code mort non supprimé conformément à la mission**.

---

## 8. Audit OAuth (Phase F)

### 8.1 Responsabilités et stockage

- `TwitchTokenManager` (propriétaire unique load/save/refresh) : stockage **Keychain** (`KeychainTwitchTokenStore`, service `com.englobed.tv.twitch`) sur plateformes Apple (`#if canImport(Security)`), repli `UserDefaultsTwitchTokenStore` ailleurs (`TwitchTokenManager.swift:5-11`, `TwitchTokenStore.swift`).
- Refresh : `POST https://id.twitch.tv/oauth2/token` (first-party) avec `refresh_token` en body (`TwitchAuthService.swift:70-87`) ; refresh **proactif** planifié (lead 600 s, `TwitchTokenManager.swift:133-145`) et bootstrap au démarrage.
- **Nuance d'audit demandée** : le commit n'a **pas** supprimé le mécanisme de refresh — il a supprimé `TwitchService.optionalOAuthToken()`, c.-à-d. la **récupération d'un token *pour la résolution de playback***. Le refresh continue d'exister pour Helix (browse) ; il n'alimente plus aucun appel proxy. Cohérent avec l'objectif « ne jamais transmettre OAuth à un proxy » sans casser le browse authentifié.

### 8.2 Destinations des tokens (statique)

| Flux | Token | Destination | Verdict |
|---|---|---|---|
| Helix (browse/search) | `Authorization: Bearer <token>` + Client-ID (`TwitchHelixClient.swift:121-127`) | `config.helixBaseURL` = `https://api.twitch.tv` (**first-party**, `TwitchConfig.swift:13`) | **Autorisé** — jamais vers un proxy |
| Refresh/device flow | `refresh_token`/`client_secret` en body POST | `https://id.twitch.tv` (first-party, `TwitchConfig.swift:14`) | **Autorisé** |
| GQL playback (code mort) | `Authorization: OAuth <token>` **si token fourni** (`TwitchGQLPlayback.swift:37-39`) | `https://gql.twitch.tv/gql` (first-party) | Autorisé mais **inatteignable** (zéro appelant) |
| Usher (code mort) | `sig`/`token` (jeton de playback GQL, **pas** OAuth) en query | `https://usher.ttvnw.net` (first-party) | Autorisé mais **inatteignable** |
| **Fetch proxy (resolver)** | **aucun** — headers = `Referer`, `Origin`, `User-Agent` uniquement (`TwitchAdFreePlaylistResolver.swift:51-55`) ; `probe` ne pose que ces headers (:196-199) | hôtes proxy (tiers) | **Aucune credential transmise** — **STATICALLY_CONFIRMED** |
| **Segments AVPlayer** | `offer.httpHeaders` = mêmes `streamHeaders` → `MediaSource.requiredHttpHeaders` | hôtes proxy (tiers) | **Aucune credential** — **STATICALLY_CONFIRMED** |
| Query params proxy | `allow_source`, `allow_audio_only`, `fast_bread`, `include_unavailable`, `supported_codecs` (`:152-156`) | — | **Aucun token en query** — **STATICALLY_CONFIRMED** |
| URL construites dynamiquement | `base/<login>` + query ; login = channel lowercasé | — | Pas de token ; le login de chaîne est une donnée publique |
| Logs | `AppLog` playback : quality id + **host uniquement** (`PlayerView+Twitch.swift:33,65,104,112`) ; grep token/oauth/authorization dans les logs : **0 occurrence** ; `errorDescription` = chaînes statiques | — | **Aucune fuite** — **STATICALLY_CONFIRMED** |
| Messages d'erreur UI | `localizedDescription` des erreurs proxy = textes statiques (« No ad-free playlist proxy responded. » etc., `TwitchError.swift:27-28`) | — | Pas de donnée sensible — **STATICALLY_CONFIRMED** |
| Paramètre public `oauthToken` | Conservé pour compatibilité mais **explicitement ignoré** (`_ = oauthToken`, `TwitchAdFreePlaylistResolver.swift:275`) | — | Un appelant externe ne peut plus fuiter de token via ce paramètre — **STATICALLY_CONFIRMED** |
| Chat IRC | login anonyme `PASS SCHMOOPIIE`, `wss://irc-ws.chat.twitch.tv` (first-party) | — | Hors playback, pas de token OAuth |

### 8.3 Garanties vs vérifications runtime

- **Protections statiques présentes** : headers proxy sans credential ; paramètre OAuth ignoré ; destinations first-party fixes pour les flux authentifiés ; denylist + RedirectGuard côté fetch.
- **Garanties déléguées au système (NON vérifiées par test)** : comportement d'`URLSession` sur redirection cross-domaine pour la session `TwitchHTTP` (Helix/GQL, **sans delegate de redirection**) — le strip de l'en-tête `Authorization` sur redirection cross-hôte est un comportement système (conforme RFC 9110), **NOT_VERIFIED** ici ; idem pour AVPlayer sur les segments.
- **Caveat API publique** : `TwitchConfig` est `public init` — un consommateur externe du package pourrait pointer `helixBaseURL` ailleurs avec un token. Hors contrôle de l'app ; à documenter si TwitchKit devient un SDK publié (même réserve que RP-28/A1).

---

## 9. Audit des redirections (Phase F suite)

| Session | Delegate | Politique | Verdict |
|---|---|---|---|
| `TwitchAdFreePlaylistResolver.session` (fetch proxy) | **`RedirectGuard`** (`:26-49`) | Refuse (`return nil`) toute redirection vers hôte Twitch porteur de pubs (`isTwitchAdBearingPlaylistHost`) ; **autorise les redirections vers tout autre hôte tiers** | **STATICALLY_CONFIRMED** — protège contre le contournement redirect→Usher **au fetch** ; les headers redirigés ne contiennent aucune credential ( Referer/Origin/UA ) donc pas de fuite même sur redirection tierce |
| `TwitchHTTP.session` (Helix/GQL/auth) | **aucun** | défaut système | Destination first-party fixe ; strip d'`Authorization` cross-hôte = comportement système **NOT_VERIFIED** (test réseau requis) — R-31-09 |
| **AVPlayer (lecture segments)** | **aucun garde applicative** | défaut système AVPlayer | **R-31-01** : si un proxy répond 302 vers `usher.ttvnw.net` en cours de lecture (master, variante ou segment), rien dans le code applicatif ne l'en empêche — le RedirectGuard ne couvre que le fetch du resolver. **POTENTIAL_REGRESSION / NOT_VERIFIED** — test réseau indispensable |

---

## 10. Analyse de la préférence « Proxy only » (Phase G)

**Constat structurant** : il n'existe **pas de nouvelle préférence stockée**. « Proxy only » est un `fact` **non interactif** (`SettingsView+Playback.swift:63`). Le mode proxy-only est **inconditionnel** dans le code. La matrice demandée avec un toggle « Activé/Désactivé » n'a donc pas de sens littéral ; voici la matrice **déduite du code** :

| Configuration proxy | Mode (toujours « activé ») | Résultat attendu (déduit du code) | Connexion directe autorisée |
|---|---|---|---|
| Communautaire disponible | proxy-only | Lecture via le meilleur proxy communauté (race, sticky, ladder max) | **Non** |
| Communautaire indisponible (tous en échec) | proxy-only | `proxyUnavailable` propagé → message d'erreur UI explicite ; **aucune** tentative Usher/VOD | **Non** |
| Personnalisé disponible (template valide) | proxy-only | Probe du custom d'abord ; succès → lecture via custom | **Non** |
| Personnalisé indisponible/invalide | proxy-only | Bascule **proxy→proxy** sur la race communauté (silencieux) ; si tout échoue → `proxyUnavailable` | **Non** |
| Configuration absente | proxy-only | Race communauté seule | **Non** |
| Master résolu pointant vers ttvnw/twitch.tv | proxy-only | Refusé (`proxyUnavailable`) aux 4 gardes + détection passthrough | **Non** |
| Ancienne préférence `delay`/`mute`/`off` (quelconque) | proxy-only | **Ignorée** par le resolver (`_ = adProtection`) ; affichée comme « héritée » dans les Réglages ; **aucun writer ne subsiste** (le chooser était le seul — supprimé par `4177bdd` ; grep : aucune affectation hors `PrefKey`/`Preferences`) | **Non** |

**Interaction avec l'existant** : la clé `twitch.adProtection` (`PrefKey.swift:25`) et sa valeur stockée sont **conservées, lues** (`TwitchItemBridge.swift:122`, défaut `delay`) et **affichées** (`SettingsView+Playback.swift:64,78`) mais **gelées** (plus aucun writer) et **sans effet** sur la résolution. Cohérent avec la documentation (« conservée pour compatibilité, ne permet aucune lecture directe »).

**Conséquences** : proxys communauté/personnalisés : inchangés (§4–5). Parcours Live : proxy-only inconditionnel. VOD-delay : inatteignable (§7). **Ambiguïtés identifiées** : (a) l'UI ne permet plus de *modifier* la préférence legacy — gel non documenté comme tel dans l'UI (seulement « kept for compatibility ») ; (b) l'absence de writer pour `customPlaylistProxyURL` signifie que la fonctionnalité « proxy personnalisé » n'est configurable que hors de l'app (UserDefaults externe) — préexistant, à documenter pour les utilisateurs.

**Cohérence interface/messages** : 3 clés localisées × 15 catalogues (vérifié MAIN-02) ; `fact` + note ; messages d'erreur réutilisent les clés existantes + `Error: %@`. Rendu/focus/VoiceOver : **NOT_VERIFIED** (recette device requise).

---

## 11. Analyse du fallback et de la gestion des erreurs (Phase H)

**Fallback supprimé (intentionnel, documenté)** : le `catch proxyPassthrough/proxyUnavailable → TwitchLiveVodResolver (VOD-delay ~32 s) → TwitchUsherPlaylist (direct)` de l'ancien `resolvePlayback` — supprimé par `4177bdd` (patch examiné, MAIN-02).

**Fallbacks restants dans TOUTE la production (grep exhaustif)** — aucun n'est une connexion directe :

| # | Fallback | Type | Fichier | Intentionnel documenté ? |
|---|---|---|---|---|
| F1 | Template custom en échec/404/passthrough → race des 13 communauté | **proxy → proxy** | `TwitchAdFreePlaylistResolver.swift:74-87` | Préexistant, non modifié par le commit ; non décrit explicitement dans `twitch-proxy-only.md` (à documenter) |
| F2 | Race parallèle multi-proxys + cooldown 10 min + sticky host | **proxy → proxy / nouvelle tentative** | `:87-102, :142-189` ; `TwitchProxyConfig.swift:66-110` | Oui (« course parallèle, timeouts, sticky host, cooldown inchangés ») |
| F3 | Early-exit ≥1440p puis choix du meilleur ladder | sélection, pas un fallback | `:159-164` | Oui |
| F4 | Helix : retry unique avec `forceRefresh` sur 401 | nouvelle tentative authentifiée (browse, hors playback) | `TwitchHelixClient.swift:100-109` | Préexistant, hors périmètre playback |
| F5 | Changement de qualité → `reloadLive` sur URL de variante déjà résolue | réutilisation, pas de re-résolution | `PlayerView+Twitch.swift:19-35` | Préexistant |

**Erreurs** : typées (`TwitchError`), non transformées ni masquées dans le chemin playback ; `raceBest` agrège : notFound seulement si 100 % 404, passthrough prioritaire sur failed, sinon `proxyUnavailable` (:181-187). **Aucune erreur proxy ne déclenche un appel direct caché** — vérifié par (a) le diff (le catch est supprimé), (b) le grep repo-wide (zéro appelant Usher/GQL/VOD en production), (c) la lecture de tous les points d'entrée TV.

**États UI** : échec → `makePlayRequest` retourne `nil` + `lastPlayError` → `showPlayError` (PlayFlow.swift:303-304) ; pas d'état bloquant silencieux identifié statiquement. Comportement runtime des états : **NOT_VERIFIED**.

---

## 12. Inventaire des tests (Phase I)

**34 `@Test` dans `Packages/TwitchKit/Tests/TwitchKitTests/`** (9 fichiers, comptés dans l'arbre) :

| Fichier | @Test | Objet | Réseau ? |
|---|---|---|---|
| `TwitchProxyPlaylistTests.swift` | 7 (+1 suite 1440p) | query params, template custom (params conservés), rejet hôtes Usher, détection passthrough, `pickBestCandidate`, cooldown hôtes en échec, offer 1440p | Non (pur) |
| `TwitchStreamResolverTests.swift` **(nouveau, `4177bdd`)** | 4 | (1) succès proxy custom pour les 3 modes legacy + `resolveHLSURL`, transmission du template, headers sans Authorization ; (2) propagation `proxyUnavailable`/`proxyPassthrough` pour les 3 modes ; (3) refus d'un master Usher injecté ; (4) `streamHeaders` sans `Authorization`/`Proxy-Authorization`/`OAuth`/`Bearer` | Non — `masterResolver` injecté (init interne, `@testable`) |
| `TwitchAdPlaylistTests.swift` | 6 | parser moniteur d'annonces | Non |
| `TwitchAdProtectionModeTests.swift` | 4 | `prefersVodDelay`/`monitorsAds` des valeurs legacy | Non |
| `TwitchHLSPlaylistTests.swift` | 3 | parser master HLS | Non |
| `TwitchLiveVodResolverTests.swift` | 5 | **code mort** VOD-delay (slug, hash, durée) | Non |
| `TwitchUsherPlaylistTests.swift` | 3 | **code mort** Usher (URL, headers) | Non |
| `TwitchSearchChannelsTests.swift` | 1 | mapping DTO recherche | Non |
| `TwitchThumbnailTests.swift` | 1 | URLs thumbnails | Non |

**Limites des 4 nouveaux tests** (analysés ligne à ligne) : doubles injectés → **aucun réseau** ; le test 1 manipule `UserDefaults.standard` (clé sticky host) avec restauration par `defer` ; les assertions `#expect` dans la closure `@Sendable` et l'usage de `Testing` en contexte async sont **non compilés** (RS-02/RS-04) ; aucun test ne couvre `probe`, `raceBest`, `RedirectGuard`, ni le câblage `TwitchService`→resolver réel.

---

## 13. Matrice de couverture (Phase I suite)

| # | Scénario exigé | Test présent | Test suffisant | Runtime nécessaire | Statut |
|---|---|---|---|---|---|
| 1 | Sélection proxys communautaires | Partiel (`pickBestCandidate`, cooldown) | Non — `raceBest`/`probe` non testés | **Oui** (vraie race réseau) | **PARTIEL / NOT_RUN** |
| 2 | Sélection proxys personnalisés | Partiel (template transmis, params conservés) | Non — pas de test du fallthrough custom→communauté ni du probe custom réel | **Oui** | **PARTIEL / NOT_RUN** |
| 3 | Absence de fallback direct | **Oui** (propagation des 2 erreurs × 3 modes ; refus master Usher injecté) | Suffisant **statiquement** ; ne prouve pas l'absence de contournement réseau (redirects) | **Oui** (test redirect) | **STATICALLY_CONFIRMED / NOT_RUN** |
| 4 | Propagation des erreurs | **Oui** (4 nouveaux tests) | Statiquement oui ; chaîne UI (PlayFlow) non testée | Oui (recette UI) | **STATICALLY_CONFIRMED / NOT_RUN** |
| 5 | Comportement Proxy only | Partiel (3 modes legacy ignorés) | UI non testée | Oui (recette Réglages) | **PARTIEL / NOT_RUN** |
| 6 | Configurations héritées | Partiel (valeurs iterées) | **Non** — aucun test n'assert que `twitch.adProtection` n'est pas réécrit | Oui | **PARTIEL / NOT_RUN** |
| 7 | Protection tokens OAuth | Partiel (`streamHeaders` sans Authorization) | Non — pas de test au niveau requête (URLProtocol mock absent), pas de test query/redirect | **Oui** (inspection réseau réelle des headers) | **PARTIEL / NOT_RUN** |
| 8 | Redirections | **Aucun** (RedirectGuard non testé) | Non | **Oui** (proxy répondant 302) | **ABSENT / BLOCKED sans réseau** |
| 9 | Parcours Live | Aucun de bout en bout | Non | **Oui** (Apple TV + proxys réels) | **ABSENT / NOT_RUN** |
| 10 | Parcours VOD | Tests du code mort VOD-delay (5) | Non pertinent (chemin supprimé) | Recette de l'**absence** de comportement VOD-delay | **PARTIEL / NOT_RUN** |

**Rappel** : aucun test n'a été exécuté pendant cette mission ; un test présent n'est pas un test exécuté ; les tests mockés ne prouvent pas la sécurité réseau.

---

## 14. Risques de régression (Phase J)

| ID | Gravité | Fichier:Lignes | Scénario | Preuve | Conséquence | Recommandation | Test nécessaire | Classe |
|---|---|---|---|---|---|---|---|---|
| **R-31-01** | **Élevée** | `TwitchAdFreePlaylistResolver.swift:26-49` vs AVPlayer | Un proxy répond **302 vers usher.ttvnw.net** en cours de **lecture** (master/variante/segment) | RedirectGuard ne couvre que le fetch resolver ; AVPlayer suit les redirections sans garde applicative | Contournement direct possible **en lecture** malgré le proxy-only de résolution | Test réseau dédié ; si confirmé, envisageables : re-écriture d'URL, delegate AVPlayer (`AVAssetResourceLoader`), ou contrat proxy documenté | Proxy 302→ttvnw sur master, variante et segment, observation des requêtes réelles | **POTENTIAL_REGRESSION / NOT_VERIFIED** |
| **R-31-02** | Moyenne | `TwitchProxyConfig.swift:119-137` | Denylist (pas d'allowlist) + `http://` accepté | `isCommunityPlaylistProxyHost` = « pas Twitch » ; aucun contrôle de scheme | Un custom proxy http en clair ou un hôte tiers arbitraire est accepté (choix documenté) ; pas de token transmis donc impact limité | Arbitrage produit séparé si durcissement souhaité (documenté comme tel dans `twitch-proxy-only.md` §6) | Test de config http + hôte arbitraire | **STATICALLY_CONFIRMED** (limite documentée) |
| **R-31-03** | Moyenne | `TwitchAdFreePlaylistResolver.swift:64-103` | **Tous les proxys échouent** | Suppression du fallback direct | **Indisponibilité de lecture Twitch** assumée — changement de comportement majeur vs avant-commit | Communication utilisateur + mesure réelle de la disponibilité des 13 proxys | Recette device : taux de succès par proxy, par région | **STATICALLY_CONFIRMED** (changement intentionnel) / impact **NOT_VERIFIED** |
| **R-31-04** | Faible | `TwitchItemBridge.swift:97-101`, `PlayerView+Twitch.swift:39-114`, `TwitchUsherPlaylist.swift`, `TwitchGQLPlayback.swift`, `TwitchLiveVodResolver.swift` | Code mort conservé + API publiques Usher/GQL/VOD | Grep : inatteignable en production, mais types `public` | Confusion de maintenance ; un consommateur **externe** du package pourrait réactiver un chemin direct hors app | Arbitrage ultérieur de suppression (hors mission) ; documenter la réserve API | Revue d'API si TwitchKit publié | **STATICALLY_CONFIRMED** |
| **R-31-05** | Faible | `TwitchAdFreePlaylistResolver.swift:71-87` ; clé `customPlaylistProxyURL` | Config custom invalide **silencieusement ignorée** (bascule communauté sans message) ; aucun writer UI de la clé | Code + grep | Utilisateur croit utiliser son proxy custom alors que c'est un proxy communauté | Documenter ; envisager un indicateur UI (arbitrage) | Recette avec config custom invalide | **STATICALLY_CONFIRMED** (préexistant) |
| **R-31-06** | Faible | `TwitchHTTP.swift:4-9` | Session Helix/GQL **sans delegate de redirection** avec `Authorization: Bearer` | Code | Si `api.twitch.tv` redirigeait cross-hôte, le sort du header dépend du système | Test réseau de redirection ; destination first-party fixe en pratique | Redirection cross-hôte simulée | **NOT_VERIFIED** (comportement système) |
| **R-31-07** | Élevée (process) | Tous les fichiers du commit | **Rien n'est compilé ni exécuté** (RS-02/RS-04) ; `98c0b41` (MAIN-03) a prouvé qu'un « STATICALLY_REVIEWED » peut laisser passer une erreur de compilation | Historique MAIN-03 | Défauts de type/concurrence possibles dans le nouveau code (closure `@Sendable`, init interne, tests) | Compilation + six suites avant toute conclusion | `swift test` TwitchKit + build tvOS | **NOT_VERIFIED** |
| **R-31-08** | Faible | `SettingsView+Playback.swift:59-65` | UI « Proxy only » + note héritée non recettées (focus, VoiceOver, Dynamic Type) ; préférence legacy **gelée** sans writer | Code + grep | Régression UI possible non détectable statiquement | Recette Apple TV des Réglages | Recette UI device | **NOT_VERIFIED** |
| **R-31-09** | Faible | `TwitchProxyConfig.swift:30` | `nonisolated(unsafe)` + `NSLock` sur `failedHosts` (concurrence Swift 6) | Code | Diagnostic de concurrence strict possible à la compilation | Compilation avec StrictConcurrency | Build | **NOT_VERIFIED** |

**Aucun VERIFIED_DEFECT fonctionnel** n'a été démontré dans le nouveau code : les constats sont des limites documentées, du code mort, ou des points impossibles à trancher sans exécution.

---

## 15. Critères objectifs de clôture de RP-31 (Phase K)

RP-31 ne pourra être clos que lorsque **tous** les critères suivants sont prouvés et consignés datés dans `docs/validation.md` sur le SHA validé :

**Sécurité OAuth**
- [ ] C1. Inspection réseau réelle (proxy de debug type Charles/mitmproxy ou logs URLSession) : **aucune** requête vers un hôte proxy ne porte `Authorization`, `Proxy-Authorization`, `Client-ID` de compte, cookie de session, ni token en query — sur fetch master **et** segments AVPlayer.
- [ ] C2. Test de redirection : un proxy répondant 302 vers un hôte tiers puis vers `usher.ttvnw.net` — vérifier (a) le comportement au fetch (RedirectGuard), (b) **le comportement en lecture AVPlayer** (R-31-01) et statuer.

**Compatibilité proxy**
- [ ] C3. Au moins **un proxy communauté réel** et **un proxy personnalisé réel** (template avec placeholder + query params préexistants) fonctionnent : master, variantes, qualités, 1440p le cas échéant.
- [ ] C4. Une configuration custom **existante** (pré-commit) reste utilisable sans modification ; une config invalide produit le comportement documenté (bascule communauté) sans connexion directe.

**Disponibilité du playback**
- [ ] C5. Mesure datée de la disponibilité des 13 proxys communauté (taux de succès, latences, régions) — quantification du risque R-31-03.
- [ ] C6. Lecture Live complète sur Apple TV : démarrage, changement de qualité, reconstruction après erreur, zap.

**Absence de fallback direct**
- [ ] C7. Provoquer `proxyUnavailable` et `proxyPassthrough` (proxys coupés / master passthrough) : vérifier **qu'aucune requête** vers `usher.ttvnw.net`, `gql.twitch.tv` ou domaines VOD n'est émise, et que le message UI détaille la cause.

**Validation utilisateur**
- [ ] C8. Recette Réglages : « Proxy only », préférence héritée affichée non modifiable, focus/VoiceOver/Dynamic Type, 15 catalogues.
- [ ] C9. Arbitrage utilisateur sur les points ouverts : code mort Usher/VOD (R-31-04), durcissement denylist/HTTPS (R-31-02), writer UI du proxy custom (R-31-05).

**Process**
- [ ] C10. Compilation tvOS (deux variants) + six suites SPM vertes **incluant les 4 nouveaux tests TwitchKit** sur le SHA validé ; preuve CI (Bitrise/GHA — Codemagic désormais 6 suites post-`e9ce354` mais jamais exécuté).

---

## 16. Plan de validation (Phase L)

| Niveau | Contenu | Environnement requis | Contraintes réelles |
|---|---|---|---|
| Tests unitaires | 34 tests TwitchKit dont les 4 nouveaux ; six suites SPM | Swift toolchain (macOS pour les cibles tvOS ; Linux possible pour les packages purs) | `swift` absent du sandbox ; **aucun test exécuté à ce jour** |
| Tests d'intégration | Chaîne resolver → proxy → playlist avec `URLProtocol` mock : race, cooldown, sticky, fallthrough custom→communauté, RedirectGuard | macOS/Xcode ou Swift Linux | À **écrire** (aucun test de ce niveau n'existe — §13) |
| Tests réseau | Vrais proxys communauté + custom ; inspection des headers et redirections (C1, C2, C5) | Machine avec réseau + outil d'inspection (mitmproxy/Charles) | Nécessite des proxys tiers réels ; résultats variables dans le temps |
| Tests de compatibilité | Configs custom existantes, placeholders, query params, http/https | Idem + dispositif de config UserDefaults | Le writer UI étant absent, la config se fait hors app |
| Tests fonctionnels | Live complet, qualités, erreurs, absence VOD-delay | **Apple TV physique tvOS 26.6+** | Indispensable ; simulateur insuffisant pour AVPlayer/focus |
| Tests de sécurité | C1/C2/C7 (headers, redirections, absence de requête directe) | Apple TV + inspection réseau | Le point le plus critique (R-31-01) |
| Tests UI | Réglages Proxy only, héritage, erreurs, localisation | Apple TV physique | Focus/VoiceOver/Dynamic Type non observables ailleurs |
| Compilation/builds | Deux variants tvOS, IPA, `Package.resolved` (LOT 2.4) | **macOS + Xcode 27+ / SDK tvOS 26.6** | Obligatoire ; générer `Package.resolved` racine au préalable |
| CI | Bitrise (preuve historique 7690411), GitHub Actions (manuel, runner `xcode-27` post-`e9ce354`), Codemagic (6 suites post-`e9ce354`) | Comptes de l'utilisateur | **Aucune de ces CI n'a exécuté sa version actuelle** ; Codemagic/Bitrise ne remplacent pas la recette device ni l'inspection réseau ; GHA est manuel |

**Séquencement recommandé** : (1) compilation + suites sur macOS → (2) tests d'intégration mockés à écrire → (3) campagne réseau + device sur Apple TV (C1–C9) → (4) consignation datée et arbitrages C9. Ne pas supposer que les trois CI suffisent : elles ne couvrent ni la recette device, ni l'inspection réseau de sécurité.

---

## 17. Limites de l'audit

1. **Statique uniquement** : aucune compilation, aucun test, aucun réseau. Tous les verdicts « confirmés » sont des constatations de code, pas des comportements observés.
2. **Redirections AVPlayer et comportement `URLSession` cross-hôte** : non vérifiables sans exécution (R-31-01, R-31-06) — les garanties correspondantes reposent sur le système, pas sur le code audité.
3. **Disponibilité réelle des 13 proxys** : non mesurable statiquement ; le risque R-31-03 (indisponibilité) est quantifiable uniquement par des mesures réseau datées.
4. **Writer de `customPlaylistProxyURL`** : l'absence de writer dans HEAD est prouvée ; l'historique complet (existence passée d'un writer supprimé avant `4177bdd`) n'a pas été re-vérifié blob par blob — mais le diff complet de `4177bdd` prouve que **ce commit** n'en a supprimé aucun.
5. **Consommateurs externes de TwitchKit** (types publics Usher/GQL/VOD, `TwitchConfig` public) : non mesurables depuis ce dépôt.
6. **Tests non compilés** : l'analyse des 4 nouveaux tests est une relecture, pas une validation de compilation (cf. le précédent `98c0b41` en MAIN-03).
7. **Blob-level** : comme MAIN-02/03, l'équivalence working tree ↔ HEAD est établie au niveau status/empreintes, sans ré-résolution des blobs promisor.

---

## 18. Décision finale

### Décision Phase K : **OPEN_WITH_POTENTIAL_REGRESSIONS**

La statique est **largement favorable** — proxys communauté (13) et personnalisés préservés, proxy-only strict au niveau résolution, OAuth jamais dirigé vers les proxys, erreurs propagées, aucun fallback direct résiduel — mais des **régressions potentielles spécifiques** restent ouvertes (R-31-01 redirections en lecture, R-31-03 disponibilité, R-31-07 absence de compilation) et la sécurité réseau n'est pas prouvée. RP-31 **reste ouvert**.

### Statut final de mission : **READY_FOR_VALIDATION**

L'audit statique est **complet** (tous les fichiers du périmètre lus, tous les greps exhaustifs exécutés, aucune zone d'ombre documentaire sur le commit) et **aucun défaut confirmé ne bloque** l'entrée en validation. Le dossier est prêt pour la campagne de validation dont les critères objectifs (C1–C10) et le plan par environnement sont définis en §15–16. Cette prêt-à-valider est **conditionné** : la campagne **doit** couvrir explicitement R-31-01 (redirections en lecture) et C1/C7 (inspection réseau OAuth/absence de direct), sans quoi RP-31 ne pourra pas être clos.

### Conclusions explicites demandées

- **Préservation des proxys communautaires** : **oui, statiquement prouvée** (13 bases intactes, machinery inchangée, non touchée par le commit).
- **Préservation des proxys personnalisés** : **oui pour le mécanisme** (clé, placeholders, query params, denylist) ; limites préexistantes documentées (pas de writer UI, http accepté, config invalide silencieuse).
- **Protection OAuth** : **statiquement prouvée** sur tout le chemin proxy (headers, query, URLs, logs, paramètre ignoré) ; **à prouver en réseau** pour les redirections système et AVPlayer (C1/C2).
- **Absence de fallback direct** : **prouvée au niveau résolution** (diff + grep exhaustif) ; **non prouvée au niveau lecture** (R-31-01) — test réseau obligatoire.
- **Compatibilité Live/VOD** : Live préservé statiquement (chaîne complète) ; VOD-delay supprimé **intentionnellement et documenté**, code mort inatteignable vérifié ; VOD de contenu hors périmètre produit.
- **Risques restants** : R-31-01 à R-31-09 (§14), dont 2 à gravité élevée (redirections lecture, absence de compilation).
- **Tests indispensables** : compilation + 6 suites (C10), tests d'intégration à écrire (race/probe/RedirectGuard), campagne réseau + Apple TV (C1–C9).
- **Critères de clôture RP-31** : C1–C10 (§15), consignés datés sur le SHA validé.

---

*Rapport produit exclusivement hors du dépôt : `/tmp/englobed-main-audit/MAIN-04-REPORT.md`. Aucun fichier du dépôt, aucune référence, aucun objet Git n'a été modifié ; aucun token ni secret n'y figure. SHA-256 communiqué dans le compte rendu final et dans `MAIN-04-REPORT.md.sha256`.*
