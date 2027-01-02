# Roadmap YouTube / YouTube Music

## Cadre courant

- Référentiel intégré : `main` au commit `c2d20456b596a12d494bb2a2c94076ddad455a41`, le **27 décembre 2026**. La PR [#69](https://github.com/Helky-1/Englobed/pull/69) du LOT 10 est **MERGED** avec ce commit.
- Le LOT 11 est préparé sur `vibe/lot-11-local-statistics-eeba1b` depuis ce `main`. US-11.1 dérive des statistiques et mixes Music locaux, sans nouveau champ persisté ni changement du schéma 9. US-4.1, US-1.1, US-1.2, US-5.2 et US-7.2 conservent leurs blocages fixtures ; US-10.2 reste **BLOQUÉE R4** sans réponse DeArrow réelle anonymisée.
- Les preuves de compilation, de CI et de recette device sont centralisées dans [validation.md](validation.md). Aucun succès CI sur le SHA courant n’est revendiqué.
- Les sections datées par lot ci-dessous sont historiques. L’état de la convergence YouTube est distingué dans la section suivante et dans le tableau par capacité.

## LOT 4.7 — Shuffle, Now Playing et décisions produit — 1er janvier 2027

- **LOT 4.7-1 (livré)** : commit `176e6cbe36e2281f8e2150582fce1f0c166a7a37` sur `main` — le bouton « Shuffle » d'une fiche collection transmet l'ordre original réel (`originalQueueIDs`) via `MusicQueuePlayback` → `VersionChoice` → `PlayRequest`, neutralisant le double shuffle (gardes `musicOriginalQueueIDs == nil` de `MusicPlaybackSession.start` et `PlayerScreen.start` inchangées). Audit post-push : `PASS_WITH_RESERVATIONS` — livraison Git conforme (local = distant), câblage cohérent statiquement, aucun défaut fonctionnel démontré, **aucun test, build CI ni recette Apple TV exécutés sur ce SHA**. Le chemin « rejouer depuis la file » transmet également `originalQueueIDs` (extension intentionnelle du périmètre, arbitrée en LOT 4.7-1-R) : le replay d'une file déjà mélangée conserve son ordre courant sans second shuffle.
- **LOT 4.7-1-R (documentaire, non commité)** : corrections de `docs/validation.md` (affirmation replay, diffstat 8 fichiers de code/test +125/−5, 9 fichiers avec le document). Travail présent dans le working tree au moment de la rédaction de cette section.
- **LOT 4.7-2 (audit produit, UX et architecture — lecture seule)** : architecture actuelle formalisée. `MusicPlaybackSession` (@Observable, @MainActor) est la **source de vérité runtime** (model `PlayerModel` → `PlayRequest` : item, file, historique, `originalQueueIDs`, radio) ; `YouTubeLocalDataCenter` (snapshot schéma 9) est la **source persistée** (réglages + `musicQueue`), synchronisée par `apply(queue:)` avec garde d'identité (`ignoreMismatchedSession` si divergence). `PlayerModel`/`AetherEngine` forment le socle moteur partagé avec la vidéo ; YouTube Music est le seul provider musical réel. Now Playing plein écran = `MusicNowPlayingView` (présentation « Roadmap ») ; le routage initial de `PlayFlow` oriente les requêtes Music vers cette vue (`PlayFlow.swift:185-205`), sans démontrer l’inaccessibilité des démarrages secondaires directs de `PlayerScreen` (`PlayerScreen+YouTubePlayback.swift:9-37`).
- **Décisions produit validées (1er janvier 2027)** :
  1. **Mini-player** (description officielle, corrigée par le LOT 4.7-2-A-R) : une **insertion par surface**, et non deux insertions concurrentes sur le même écran — (a) l'écran principal via `MainViewContent.safeAreaInset` (`MainViewContent.swift:124-135`) ; (b) l'habillage spécifique des trois surfaces présentées en `fullScreenCover` (Versions, Player vidéo, Collection YouTube) via `.musicMiniPlayerOverlay` (`PlayFlow.swift:161, 210, 215`, chacun dans la closure de son cover, le contenu sous-jacent étant masqué pendant la présentation). Conditions de visibilité inchangées (`shouldShowMiniPlayer` : session active et plein écran absent) ; le modifier porte aussi un `@FocusState` local pour le bouton d'ouverture. **Correction NP-01** : le constat initial de « double insertion structurelle » (P1) est **invalide** — erreur d'audit corrigée le 1er janv. 2027 (audit avec numéros de ligne) ; aucune double apparition simultanée démontrée ; comportement réel sur Apple TV `NOT_VERIFIED`. Action : préserver les deux mécanismes et documenter leur périmètre (LOT 4.7-2-A reformulé : cartographie et non-régression, aucune suppression).
  2. **Reprise après relance** : pas de reprise audio automatique après fermeture ou relance de l'application ; la persistance existante (file, progression, réglages) est conservée ; restauration de la file ≠ reprise audio automatique.
  3. **Legacy Player** : les branches Music de `PlayerScreen`/`PlayerView` sont conservées temporairement comme **legacy défensif** (gardes shuffle notamment, volontairement préservées par LOT 4.7-1) ; aucun retrait avant preuve de non-régression (LOT 4.7-2-D).
  4. **Vitesse et sleep timer** : accès uniquement via la feuille Options de Now Playing ; pas de raccourci direct. La décision initiale de ne pas supprimer les closures sur seule apparence d’inutilisation est historique : le cleanup autorisé a été intégré dans `106be989cde2fc77752bda104c6152f87b791ac5`, avec retrait des choosers directs et de ces closures ; Options (`MusicNowPlayingOptionsView`) reste le chemin actif. Accessibilité et fonctionnement réels restent à vérifier en recette.
- **Découpage retenu** : LOT 4.7-2-A (mini-player : cartographie et non-régression, reformulé par le LOT 4.7-2-A-R), 4.7-2-B (Now Playing), 4.7-2-C (file d'attente), 4.7-2-D (legacy) — périmètre, fichiers, tests, critères d'acceptation, stratégie de retour arrière et risques détaillés dans [la roadmap technique](EnglobeD_ROADMAP_TECHNIQUE_UX_UI.md) § LOT 4.7. Les validations CI et Apple TV restent des réserves explicites (Phase 6) et ne bloquent pas la phase documentaire.
- **État courant post LOT 4.7-2-E (`106be989cde2fc77752bda104c6152f87b791ac5`)** : l’ancien ensemble de vues Now Playing supprimé intentionnellement en R11 (`2f973254c6b7154953d8e536062b8f0e6127db27`), les branches Legacy défensives `PlayerScreen`/`PlayerView` et les composants d’état orphelins conservés sont distincts. Le cleanup B3-2 est intégré : choosers directs et `MusicSleepTimerLabel.swift` retirés, Options chemin actif, catch `MusicError.cancelled` présent. **Réserves :** revue statique/documentaire seulement ; tests, six suites et build `NOT_RUN` ; aucun run CI démontré sur ce SHA (`check-runs` et statuses à zéro) ; recette Apple TV `NOT_RUN` ; focus et scroll des paroles `NOT_VERIFIED` ; aucun défaut runtime affirmé sans reproduction.

## Convergence de présentation YouTube — 29 décembre 2026

Sur la base `7eca4f4`, la révision de convergence remplace les variantes Legacy/Roadmap par une présentation unique dérivée de Roadmap. `YouTubePresentationMode` et le second modifier de menu sont supprimés ; Home et Library conservent leurs responsabilités, Watch Later son retrait confirmé et son focus, et les routes externes utilisent la Collection unifiée. Trente-quatre fichiers Swift sont modifiés et deux supprimés. **Les contrôles locaux n’ont exécuté ni compilation, ni suite, ni CI, ni recette Apple TV ; les gates du lot 5 restent ouvertes.** Voir le [plan et le résultat statique](audits/youtube-convergence-plan.md#9-implémentation-statique-réellement-appliquée) et [validation.md](validation.md).

## Lot intégré — 27 décembre 2026, LOT 10

La PR #69 est **MERGED** au commit `c2d2045`. **US-10.1** étend les huit catégories déjà modélisées avec un réglage **Off / Manual / Automatic** : seules les catégories actives sont demandées et l’ancien interrupteur `sponsor` est repris comme `sponsor = Automatic`. Le mode manuel affiche un bouton de saut fokussable ; le mode automatique consomme le segment avant son seek et le réarme seulement après un retour avant son début. Les réponses asynchrones sont liées à la requête et au video ID. **US-10.2 DeArrow reste bloquée R4** : aucun client, parseur ou fixture n’a été inventé. Les contrôles statiques et la parité de localisation à **356 clés / 15 catalogues** sont consignés dans [validation.md](validation.md) ; Swift, Xcode, les tests et la recette Apple TV n’ont pas été exécutés localement.

## Travail en cours — 27 décembre 2026, LOT 11

La branche `vibe/lot-11-local-statistics-eeba1b` implémente **US-11.1** dans la Bibliothèque Music : Top titles, Top artists et mixes History, Favorites et artiste, calculés localement à la demande depuis l’historique Music et les favoris existants. Le score est une hypothèse produit **récence + boost favoris**, pas un compteur de lectures : l’historique schéma 9 ne conserve pas de nombre de lectures. Les entrées sont bornées, les mixes limités à 25 titres, la vue affiche au maximum 6 titres et 3 artistes, et aucun résultat n’est persisté. **Clear statistics data** demande une confirmation Cancel-first puis supprime seulement l’historique Music et les favoris sources ; l’historique YouTube, les files et les playlists sont conservés. Cinq tests sont ajoutés mais **non exécutés** car Swift et Xcode sont absents ; la parité de localisation réussit avec **368 clés / 15 catalogues**.

## Lot intégré — 27 décembre 2026, LOT 9

La PR #68 est **MERGED** au commit `7317cd4`. **US-9.1** livre deux sessions QR à jeton unique sur le LAN : téléchargement du snapshot **schéma 9** complet par `GET /youtube-local-data/export`, puis upload multipart strict par `POST /youtube-local-data/import`. Le JSON est borné à **1 Mio**, les clés de premier niveau et la normalisation sont vérifiées, et une confirmation **Cancel-first** précède le remplacement atomique. Un fichier invalide ne change aucune donnée. Sept tests ont été ajoutés, **non exécutés** car Swift et Xcode sont absents ; cette intégration ne constitue pas une validation Swift ou device.

## Lot intégré — 27 décembre 2026, LOT 8

La PR #67 est **MERGED** au commit `9176cf9`. **US-8.1** livre le transport groupé et le menu Options plein écran derrière **Legacy Now Playing** (`545632c`). **US-8.2** désactive le repli SwiftUI Play/Pause lorsque AetherEngine possède Now Playing (`9a01c88`). **US-8.3** recharge la radio à **5 titres restants**, déduplique les `videoID` et tokens pendant la session, rejette les réponses obsolètes et plafonne la file à **100 titres** (`9176cf9`). Quatre tests restent **non exécutés** et le focus, l’arrière-plan et la radio de plus de 50 titres restent à recetter.

## Lot intégré — 27 décembre 2026, LOT 7

La PR #66 est **MERGED** au commit `d1deafb`. US-7.1 livre les albums, playlists et artistes enregistrés, trois rails dans Library, le snapshot **schéma 9** et la copie UserDefaults **v2** avec repli v1. Neuf tests ont été ajoutés sans être exécutés. **US-7.2 reste BLOQUÉE R4** : il manque une réponse InnerTube réelle anonymisée de page artiste avec titres phares, albums, singles et artistes similaires. Aucun parseur ni fixture n’a été inventé. Cette intégration ne constitue pas une validation Swift ou device.

## Lot intégré — 27 décembre 2026, LOT 5

La branche `vibe/lot-05-filters-eeba1b`, basée sur `main` `8bdc5af`, a été poussée sur `main` jusqu’à `87e3104` et la PR #64 est **MERGED**. US-5.1 fait passer le snapshot au **schéma 8** : « Not interested », masquage d’une chaîne ou des Shorts, listes réversibles dans Settings → Content filters, filtrage de l’accueil/recherche/collections/rails/Up next et conservation des pages brutes pour réafficher sans refetch. Les masquages persistent après redémarrage, mais restent exclus de la copie de secours v1 après purge. Les liens directs et les occurrences explicitement mises en file restent lisibles. Sept tests ont été ajoutés, **non exécutés** car Swift était absent ; la parité de localisation réussissait alors avec **300 clés / 15 catalogues**. US-5.2 reste **bloquée R4** : aucune réponse InnerTube réelle anonymisée avec onglets Vidéos/Directs/Playlists et paramètres de tri n’est disponible, donc aucun parseur n’est inventé. Cette intégration ne constitue pas une validation Swift ou device de la révision courante.

## Lot intégré — 27 décembre 2026, LOT 4

La branche `vibe/lot-04-player-eeba1b` a été poussée sur `main` jusqu’à `8bdc5af` et la PR #63 est **MERGED**. US-4.2 et US-4.3 livrent le rail « Up next » horizontal avec file prioritaire, Play next/Add to queue, clic direct, focus stable, ancien player derrière « Legacy YouTube player » et compte à rebours annulable par Cancel ou Menu. US-4.1 reste **bloquée R4** en attendant une réponse InnerTube réelle anonymisée avec au moins trois chapitres croissants à partir de `0:00`. Cette intégration ne constitue pas une validation Swift ou device de la révision courante.

## Lot intégré — 27 décembre 2026, LOT 3

La branche `vibe/lot-03-navigation-eeba1b`, basée sur `main` `d2ea6b7`, a été poussée sur `main` jusqu’à `f2a3223` et la PR #62 est **MERGED**. Elle implémente US-3.1 à US-3.4 : navigation Accueil/Abonnements/Explorer/Bibliothèque avec bouton Recherche, ancien navigateur conservé derrière « Legacy YouTube navigation », accueil ordonné avec rail « Related to your history », cartes roadmap enrichies et retrait Watch Later par menu long avec restauration du focus. Le rail utilise le client `/next` et le parseur existants pour la vidéo d’historique la plus récente, avec au maximum 12 recommandations ; aucun nouveau parseur InnerTube ni changement de schéma n’est introduit. Les contrôles statiques et de localisation sont consignés dans [validation.md](validation.md). Les suites Swift, l’IPA et la recette Apple TV restent à exécuter.

## Travail en cours — 24 décembre 2026

La branche `vibe/youtube-tv-lots-2860cc` intègre la refonte `main` `913baca` (tokens, surfaces glass et focus), puis ajoute le diagnostic persistant, la lecture directe, les fondations UI, les sept onglets YouTube, l’accueil revu, SponsorBlock `sponsor` opt-in et l’accueil Music avec menu par appui long. Le lot 1 de correction lecture reste **bloqué** en attendant un journal produit par le lot 0 ou une réponse InnerTube réelle anonymisée. Les compilations, suites Swift, la CI et la recette Apple TV ne sont **pas exécutées** sur cette branche ; les seules preuves locales sont les contrôles statiques et de localisation consignés dans [validation.md](validation.md).

## Lecture des statuts et de la numérotation

| Statut | Signification produit |
| --- | --- |
| **Mergé** | Le code est dans `main` ; la validation de la révision courante reste à établir selon `validation.md`. |
| **Partiel** | Seulement une partie du périmètre est présente, ou une intégration reste absente. |
| **Bloqué** | Une mesure, une décision produit/sécurité ou une validation moteur est requise avant de poursuivre. |
| **Exclu** | Décision produit explicite ; ne pas réintroduire sans nouveau arbitrage. |

Les anciennes fiches utilisent deux numérotations qui se chevauchent : le « lot 6 » de la lecture YouTube avancée et celui des paroles, ainsi que le « lot 7 » de la file puis du mini-lecteur. **Le suivi courant se fait par capacité, pas par numéro de lot.** Les fiches d’origine sont conservées comme archives dans [l’index documentation](README.md).

## État par capacité

| Capacité | État | Périmètre et limite |
| --- | --- | --- |
| Navigateur YouTube invité et link player | **Convergence statique — validation requise** | Présentation unique dérivée de Roadmap ; Home/Library distincts, cartes et menus unifiés, routes externes sur Collection unifiée. Onglets/tri de chaîne US-5.2 toujours bloqués R4 ; compilation, suites et recette device requises avant livraison. |
| Lecture YouTube avancée | **Mergé** | Vitesse 0,25–2× hors direct, préférences stables de pistes, DVR optionnel basé sur la plage publiée et fiche enrichie ; comportement AetherEngine à recetter. |
| File et autoplay YouTube | **Mergé — LOT 4, partiel** | Rail horizontal, file prioritaire, Play next/Add to queue et annulation du compte à rebours. Chapitres US-4.1 bloqués R4, suites et recette device requises. |
| Données locales YouTube / Music | **Mergé — LOT 9, schéma 9, validation requise** | Migrations v1 à v9, collections et export/import QR local du snapshot complet sur `main`, limités à 1 Mio avec confirmation. Tests Swift et recette requis. |
| Filtres de contenu YouTube | **Mergé — LOT 5** | Vidéos, chaînes et Shorts masqués sur accueil/recherche/collections/suggestions, liste réversible et persistance dans le snapshot courant après redémarrage. Liens directs/file explicite inchangés ; filtres exclus de la copie après purge. |
| Copie de secours après purge | **Mergé — LOT 7, enveloppe v2** | Collections enregistrées, abonnements, playlists locales, favoris et Watch Later ; repli/migration v1, limite 200 Kio et priorité documentée. Filtres exclus et recette de purge requise. |
| Albums et playlists Music | **Mergé — LOT 7, validation requise** | En-têtes, menus et enregistrement local des albums / playlists / artistes sont sur `main` via PR #65 et #66 ; compilation et recette device requises. |
| Durées des collections et Humeurs/genres | **Bloqué — fixtures R4** | Une réponse réelle avec `fixedColumns` et durées, puis une avec `gridRenderer`, sont requises avant tout nouveau parseur. |
| File et bibliothèque Music | **Mergé — LOT 7, validation requise** | File persistée, favoris, playlists locales, menus et rails Albums / Playlists / Artistes enregistrés sur `main` ; tests Swift et recette requis. |
| Statistiques et mixes Music | **Branche LOT 11, validation requise** | Top titles / Top artists et mixes History / Favorites / artiste dérivés de l’historique Music et des favoris, sans persistance ajoutée ; score de récence + boost favoris, effacement confirmé des sources et tests Swift/device requis. |
| Mini-lecteur et « En lecture » | **Mergé — LOT 8, validation requise** | Transport groupé et menu Options ; ancien ensemble de vues Legacy Now Playing supprimé intentionnellement en R11 (`2f973254`), branches `PlayerScreen`/`PlayerView` défensives distinctes et conservées ; propriété Play/Pause conditionnée à AetherEngine. Focus, arrière-plan et absence de double commande à recetter. Cartographie clarifiée (LOT 4.7-2-A-R, 1er janv. 2027) : **une insertion par surface** — écran principal via `MainViewContent.safeAreaInset`, surfaces `fullScreenCover` (Versions, Player vidéo, Collection YouTube) via `.musicMiniPlayerOverlay` ; aucune double insertion simultanée démontrée (finding NP-01 initial invalide, corrigé) ; comportement device `NOT_VERIFIED`. |
| Accueil Music et menus | **Mergé — LOT 6, validation requise** | En-tête unique derrière un mode legacy et menus Play next / Add to queue / View artist sur `main` ; geste, focus et écritures à recetter. |
| Contrôles Music | **Mergé — LOT 8, validation requise** | Shuffle, repeat, vitesse et sleep timer dans Options ; choosers directs retirés et `MusicSleepTimerLabel.swift` supprimé dans `106be98`, sans ancien écran Legacy Now Playing (vues R11 déjà supprimées). Focus et écritures à recetter. Options constitue le chemin actif pour vitesse/sleep timer, sans raccourci direct. |
| Radio et prefetch Music | **Mergé — LOT 8, validation requise** | Radio explicite rechargée à 5 titres restants, déduplication de session et file de 100 ; prefetch opt-in inchangé. Plus de 50 titres et retry à recetter ; pas de gapless. |
| Paroles LrcLib | **Mergé / branche** | LRC/texte, recherche manuelle, cache borné et offset ±120 s dans `main` ; indicateur de chargement ajouté sur la branche. Mapping audio↔clip non activé. |
| Mode invité | **Mergé** | Aucun compte Google ni provider OAuth livré ; le protocole d’autorisation injectable ne constitue pas une connexion OAuth. |
| Socle 10A — renderers et SponsorBlock | **Partiel** | Politiques pures et consommation anti-répétition dans `main` ; le filtrage des renderers reste non branché au parsing. |
| SponsorBlock / DeArrow intégrés | **Partiel — LOT 10 mergé** | Les huit catégories modélisées ont des modes Off / Manual / Automatic, avec requête filtrée, cache borné et gardes de génération/seek sur `main`. DeArrow reste **BLOQUÉ R4** sans fixture réelle anonymisée ; vote, revue confidentialité et validation device restent absents. |
| Caches génériques, recovery qualité et prefetch coalescé 10C | **Non implémenté** | Le prefetch Music spécifique existant ne livre pas ce périmètre général. |
| Shorts vertical, onglets chaîne complets, commentaires, chapitres, chat et storyboards | **Bloqué / non livré** | US-4.1 attend une réponse réelle anonymisée avec `shortDescription` et au moins trois horodatages croissants dont le premier à `0:00`. US-5.2 attend des réponses réelles avec onglets Vidéos/Directs/Playlists et paramètres de tri. Les autres formes InnerTube et comportements device ne sont pas validés ; aucun faux contenu ne doit être simulé. |
| 4K / HDR | **Bloqué / non livré** | Plafond manuel visible de 1080p ; toute évolution exige mesures et arbitrage produit. |
| Radio rechargée, gapless et crossfade | **Radio mergée LOT 8, validation requise ; gapless/crossfade non implémentés** | La radio explicite recharge sa file sans persister les tokens. Gapless et crossfade requièrent une validation des routes audio-only et du moteur sur Apple TV. |
| Égaliseur, normalisation et skip-silence | **Bloqué** | Les préférences ou API moteur existantes ne prouvent pas ces comportements. |
| Téléchargements | **Exclu par décision produit** | Ne pas réintroduire dans les prochaines passes. |
| WebDAV, Navidrome, Last.fm, Party Mode, Jellyfin et connecteurs associés | **Exclu** | Aucun connecteur de ce type n’est livré. |

## Socle 10A présent dans le code

- `YouTubeRendererFilterPolicy` filtre récursivement des clés publicitaires/promotionnelles avec une profondeur bornée. La politique n’est pas branchée sur `YouTubeDiscoveryClient` ou les parseurs.
- `SponsorBlockPolicy` modélise catégories `Hashable`, modes off/manuel/automatique et décisions `.none`, `.showToast`, `.skip`, avec bornes, exclusions et gardes de seek. `SponsorBlockSettings` conserve les modes par catégorie et reprend l’ancien booléen `sponsor`.
- `SponsorBlockSkipPolicy` rend la consommation unique et le réarmement après rewind testables ; le player lie aussi chaque réponse à sa requête et à son video ID.
- `SponsorBlockPolicyTests.swift` contient des tests hermétiques. Leur présence ne prouve ni leur exécution sur la révision courante ni un comportement device.
- Les volets 10C et caches/recovery de 10A restent des propositions dans [youtube-smarttube-optimizations.md](youtube-smarttube-optimizations.md). DeArrow reste bloqué R4. Aucune garantie « zéro pub », aucun contournement BotGuard/PO-token, proxy, VPN, tunnel ou telemetry.

## Priorités produit recommandées

1. **P0 — Valider avant d’étendre :** exécuter les six suites et le build sur le SHA courant, puis la recette Apple TV de [validation.md](validation.md).
2. **P1 — Mesurer les fondations :** endpoints InnerTube, expiration des URLs, qualité effective, migrations v1→v9, collections enregistrées, commandes Now Playing, continuation radio, focus, arrière-plan et consommation mémoire.
3. **P2 — Arbitrer les intégrations tierces :** valider les modes SponsorBlock par catégorie sur device, puis obtenir une réponse DeArrow réelle anonymisée et une revue produit/confidentialité avant US-10.2 ; ne pas ajouter de mapping audio↔clip sans spike.
4. **P3 — Ne planifier les fonctions bloquées qu’après levée de leurs gates :** pas de promesse de date tant que les mesures moteur et device sont absentes.

## Vérification documentaire

Lors de la revue de la branche LOT 11, la parité YouTube réussit avec **368 clés dans 15 catalogues** et le JSON de traduction est valide. Les liens relatifs des documents modifiés sont contrôlés séparément ; ces résultats ne constituent pas une validation Swift ou device. Les commandes Swift/Xcode et les critères de livraison sont dans [validation.md](validation.md).
