# Roadmap YouTube / YouTube Music

## Cadre courant

- Référentiel intégré : `main` au commit `9176cf986afe40dc3f22d777b902fccd43a09a99`, le **27 décembre 2026**. La PR [#67](https://github.com/Helky-1/Englobed/pull/67) du LOT 8 est **MERGED** avec ce commit.
- Le LOT 9 est préparé sur `vibe/lot-09-local-backup-eeba1b` depuis ce `main` ; US-9.1 est locale, non compilée et non recettée. US-7.2 reste **BLOQUÉE R4**.
- Les preuves de compilation, de CI et de recette device sont centralisées dans [validation.md](validation.md). Aucun succès CI sur le SHA courant n’est revendiqué.

## Travail en cours — 27 décembre 2026, LOT 9

La branche `vibe/lot-09-local-backup-eeba1b` implémente **US-9.1** avec deux sessions QR à jeton unique sur le LAN : téléchargement du snapshot **schéma 9** complet par `GET /youtube-local-data/export`, puis upload multipart strict par `POST /youtube-local-data/import`. Le JSON est borné à **1 Mio**, les clés de premier niveau et la normalisation sont vérifiées, et une confirmation **Cancel-first** précède le remplacement atomique. Un fichier invalide ne change aucune donnée. Sept tests sont ajoutés, **non exécutés** car Swift et Xcode sont absents ; la parité réussit avec **345 clés / 15 catalogues**.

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
| Navigateur YouTube invité et link player | **Mergé — LOT 5, partiel** | Navigation roadmap et mode legacy, accueil ordonné, cartes enrichies et filtres de contenu implémentés. Onglets/tri de chaîne US-5.2 bloqués R4 ; API InnerTube, compilation et parcours device à revalider. |
| Lecture YouTube avancée | **Mergé** | Vitesse 0,25–2× hors direct, préférences stables de pistes, DVR optionnel basé sur la plage publiée et fiche enrichie ; comportement AetherEngine à recetter. |
| File et autoplay YouTube | **Mergé — LOT 4, partiel** | Rail horizontal, file prioritaire, Play next/Add to queue et annulation du compte à rebours ; ancienne carte derrière un réglage. Chapitres US-4.1 bloqués R4, suites et recette device requises. |
| Données locales YouTube / Music | **Partiel — branche LOT 9, schéma 9** | Migrations v1 à v9 et collections sur `main` ; export/import QR local du snapshot complet en branche, limité à 1 Mio avec confirmation. Tests Swift et recette requis. |
| Filtres de contenu YouTube | **Mergé — LOT 5** | Vidéos, chaînes et Shorts masqués sur accueil/recherche/collections/suggestions, liste réversible et persistance dans le snapshot courant après redémarrage. Liens directs/file explicite inchangés ; filtres exclus de la copie après purge. |
| Copie de secours après purge | **Mergé — LOT 7, enveloppe v2** | Collections enregistrées, abonnements, playlists locales, favoris et Watch Later ; repli/migration v1, limite 200 Kio et priorité documentée. Filtres exclus et recette de purge requise. |
| Albums et playlists Music | **Mergé — LOT 7, validation requise** | En-têtes, menus et enregistrement local des albums / playlists / artistes sont sur `main` via PR #65 et #66 ; compilation et recette device requises. |
| Durées des collections et Humeurs/genres | **Bloqué — fixtures R4** | Une réponse réelle avec `fixedColumns` et durées, puis une avec `gridRenderer`, sont requises avant tout nouveau parseur. |
| File et bibliothèque Music | **Mergé — LOT 7, validation requise** | File persistée, favoris, playlists locales, menus et rails Albums / Playlists / Artistes enregistrés sur `main` ; tests Swift et recette requis. |
| Mini-lecteur et « En lecture » | **Mergé — LOT 8, validation requise** | Transport groupé, menu Options et Legacy Now Playing ; propriété Play/Pause conditionnée à AetherEngine. Focus, arrière-plan et absence de double commande à recetter. |
| Accueil Music et menus | **Mergé — LOT 6, validation requise** | En-tête unique derrière un mode legacy et menus Play next / Add to queue / View artist sur `main` ; geste, focus et écritures à recetter. |
| Contrôles Music | **Mergé — LOT 8, validation requise** | Shuffle, repeat, vitesse et sleep timer déplacés dans Options ; ancien écran conservé derrière Legacy Now Playing. Focus et écritures à recetter. |
| Radio et prefetch Music | **Mergé — LOT 8, validation requise** | Radio explicite rechargée à 5 titres restants, déduplication de session et file de 100 ; prefetch opt-in inchangé. Plus de 50 titres et retry à recetter ; pas de gapless. |
| Paroles LrcLib | **Mergé / branche** | LRC/texte, recherche manuelle, cache borné et offset ±120 s dans `main` ; indicateur de chargement ajouté sur la branche. Mapping audio↔clip non activé. |
| Mode invité | **Mergé** | Aucun compte Google ni provider OAuth livré ; le protocole d’autorisation injectable ne constitue pas une connexion OAuth. |
| Socle 10A — renderers et SponsorBlock | **Partiel** | Politiques pures dans `main` ; sur la branche, client et saut limités à `sponsor`. Le filtrage des renderers reste non branché au parsing. |
| SponsorBlock / DeArrow intégrés | **Partiel — branche** | SponsorBlock `sponsor` est opt-in, off par défaut, avec cache borné et tests hermétiques ajoutés non exécutés. DeArrow, les autres catégories, le vote et la validation device restent absents. |
| Caches génériques, recovery qualité et prefetch coalescé 10C | **Non implémenté** | Le prefetch Music spécifique existant ne livre pas ce périmètre général. |
| Shorts vertical, onglets chaîne complets, commentaires, chapitres, chat et storyboards | **Bloqué / non livré** | US-4.1 attend une réponse réelle anonymisée avec `shortDescription` et au moins trois horodatages croissants dont le premier à `0:00`. US-5.2 attend des réponses réelles avec onglets Vidéos/Directs/Playlists et paramètres de tri. Les autres formes InnerTube et comportements device ne sont pas validés ; aucun faux contenu ne doit être simulé. |
| 4K / HDR | **Bloqué / non livré** | Plafond manuel visible de 1080p ; toute évolution exige mesures et arbitrage produit. |
| Radio rechargée, gapless et crossfade | **Radio mergée LOT 8, validation requise ; gapless/crossfade non implémentés** | La radio explicite recharge sa file sans persister les tokens. Gapless et crossfade requièrent une validation des routes audio-only et du moteur sur Apple TV. |
| Égaliseur, normalisation et skip-silence | **Bloqué** | Les préférences ou API moteur existantes ne prouvent pas ces comportements. |
| Téléchargements | **Exclu par décision produit** | Ne pas réintroduire dans les prochaines passes. |
| WebDAV, Navidrome, Last.fm, Party Mode, Jellyfin et connecteurs associés | **Exclu** | Aucun connecteur de ce type n’est livré. |

## Socle 10A présent dans le code

- `YouTubeRendererFilterPolicy` filtre récursivement des clés publicitaires/promotionnelles avec une profondeur bornée. La politique n’est pas branchée sur `YouTubeDiscoveryClient` ou les parseurs.
- `SponsorBlockPolicy` modélise catégories `Hashable`, modes off/manuel/automatique et décisions `.none`, `.showToast`, `.skip`, avec bornes, exclusions et gardes de seek.
- `SponsorBlockPolicyTests.swift` contient des tests hermétiques. Leur présence ne prouve ni leur exécution sur la révision courante ni un comportement device.
- Les volets 10B, 10C et caches/recovery de 10A restent des propositions dans [youtube-smarttube-optimizations.md](youtube-smarttube-optimizations.md). Aucune garantie « zéro pub », aucun contournement BotGuard/PO-token, proxy, VPN, tunnel ou telemetry.

## Priorités produit recommandées

1. **P0 — Valider avant d’étendre :** exécuter les six suites et le build sur le SHA courant, puis la recette Apple TV de [validation.md](validation.md).
2. **P1 — Mesurer les fondations :** endpoints InnerTube, expiration des URLs, qualité effective, migrations v1→v9, collections enregistrées, commandes Now Playing, continuation radio, focus, arrière-plan et consommation mémoire.
3. **P2 — Arbitrer les intégrations tierces :** valider le client SponsorBlock `sponsor` opt-in sur device avant toute autre catégorie ou DeArrow ; ne pas ajouter de mapping audio↔clip sans spike.
4. **P3 — Ne planifier les fonctions bloquées qu’après levée de leurs gates :** pas de promesse de date tant que les mesures moteur et device sont absentes.

## Vérification documentaire

Lors de la revue de la branche LOT 9, la parité YouTube réussit avec **345 clés dans 15 catalogues** et le JSON de traduction est valide. Les liens relatifs des documents modifiés sont contrôlés séparément ; ces résultats ne constituent pas une validation Swift ou device. Les commandes Swift/Xcode et les critères de livraison sont dans [validation.md](validation.md).
