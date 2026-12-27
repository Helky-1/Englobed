# Roadmap YouTube / YouTube Music

## Cadre courant

- Référentiel de l’audit : `main` au commit `cd5cfa1`, le **23 décembre 2026**.
- La PR d’intégration [#49](https://github.com/Helky-1/Englobed/pull/49) est **mergée** ; elle n’est plus une draft et sa branche n’est plus une branche d’intégration active.
- Les derniers correctifs inspectés incluent l’identité des occurrences Music et l’attente des écritures asynchrones (`59a5ece`), ainsi que le typage `Hashable` des catégories SponsorBlock (`cd5cfa1`).
- Les preuves de compilation, de CI et de recette device sont centralisées dans [validation.md](validation.md). Le dernier succès CI consulté porte sur un SHA antérieur à cette roadmap.

## Travail en cours — 27 décembre 2026, LOT 5

La branche `vibe/lot-05-filters-eeba1b`, basée sur `main` `8bdc5af`, implémente US-5.1 et fait passer le snapshot au **schéma 8** : « Not interested », masquage d’une chaîne ou des Shorts, listes réversibles dans Settings → Content filters, filtrage de l’accueil/recherche/collections/rails/Up next et conservation des pages brutes pour réafficher sans refetch. Les masquages persistent après redémarrage, mais restent exclus de la copie de secours v1 après purge. Les liens directs et les occurrences explicitement mises en file restent lisibles. Sept tests sont ajoutés, **non exécutés** car Swift est absent ; la parité de localisation réussit avec **300 clés / 15 catalogues**. US-5.2 est **bloquée R4** : aucune réponse InnerTube réelle anonymisée avec onglets Vidéos/Directs/Playlists et paramètres de tri n’est disponible, donc aucun parseur n’est inventé. Les suites Swift, l’IPA et la recette Apple TV restent à exécuter.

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
| Navigateur YouTube invité et link player | **Partiel — branche LOT 5** | Navigation roadmap et mode legacy, accueil ordonné, cartes enrichies et filtres de contenu implémentés. Onglets/tri de chaîne US-5.2 bloqués R4 ; API InnerTube, compilation et parcours device à revalider. |
| Lecture YouTube avancée | **Mergé** | Vitesse 0,25–2× hors direct, préférences stables de pistes, DVR optionnel basé sur la plage publiée et fiche enrichie ; comportement AetherEngine à recetter. |
| File et autoplay YouTube | **Mergé — LOT 4, partiel** | Rail horizontal, file prioritaire, Play next/Add to queue et annulation du compte à rebours ; ancienne carte derrière un réglage. Chapitres US-4.1 bloqués R4, suites et recette device requises. |
| Données locales YouTube / Music | **Partiel — branche LOT 5, schéma 8** | Migrations v1 à v8, historique unifié, abonnements, Watch Later, recherches, file, favoris, playlists, réglages allowlistés et filtres de contenu ; import téléphone/QR reporté. Tests et recette requis. |
| Filtres de contenu YouTube | **Partiel — branche LOT 5** | Vidéos, chaînes et Shorts masqués sur accueil/recherche/collections/suggestions, liste réversible et persistance schéma 8 après redémarrage. Liens directs/file explicite inchangés ; filtres exclus de la copie après purge. |
| Copie de secours après purge | **Mergé — enveloppe v1** | Enveloppe UserDefaults v1 pour abonnements, playlists, favoris et Watch Later, bornée à 200 Kio avec priorité documentée ; filtres exclus et recette de purge requise. |
| Albums et playlists Music | **Mergé** | `fa50ea1` lit `secondaryContents` et `musicPlaylistShelfRenderer`, pagine les titres et couvre 81/171 titres par fixtures réelles ; recette device toujours requise. |
| Durées des collections et Humeurs/genres | **Bloqué — fixtures R4** | Une réponse réelle avec `fixedColumns` et durées, puis une avec `gridRenderer`, sont requises avant tout nouveau parseur. |
| File et bibliothèque Music | **Mergé** | File persistée, gestionnaire, favoris et playlists locales bornées ; identité des occurrences par `queueEntryID`, y compris pour les doublons de `videoID`. |
| Mini-lecteur et « En lecture » | **Mergé** | Session et moteur uniques, shell et couvertures `PlayFlow` équipées du modifier dédié ; toutes les feuilles ne sont pas couvertes. |
| Accueil Music et menus | **Partiel — branche** | Reprise locale bornée, titres rapides dédupliqués sur quatre lignes, carrousels et menu par appui long avec action VoiceOver ; geste et focus à recetter. |
| Contrôles Music | **Mergé** | Shuffle, repeat Off/All/One, sleep timer, vitesse et qualité indépendantes ; écriture asynchrone attendue avant le résultat des mutations de playlists. |
| Radio et prefetch Music | **Mergé — borné** | Radio finie avec continuations et titres plafonnés ; prefetch du titre suivant opt-in, off par défaut. Ni radio infinie ni gapless. |
| Paroles LrcLib | **Mergé / branche** | LRC/texte, recherche manuelle, cache borné et offset ±120 s dans `main` ; indicateur de chargement ajouté sur la branche. Mapping audio↔clip non activé. |
| Mode invité | **Mergé** | Aucun compte Google ni provider OAuth livré ; le protocole d’autorisation injectable ne constitue pas une connexion OAuth. |
| Socle 10A — renderers et SponsorBlock | **Partiel** | Politiques pures dans `main` ; sur la branche, client et saut limités à `sponsor`. Le filtrage des renderers reste non branché au parsing. |
| SponsorBlock / DeArrow intégrés | **Partiel — branche** | SponsorBlock `sponsor` est opt-in, off par défaut, avec cache borné et tests hermétiques ajoutés non exécutés. DeArrow, les autres catégories, le vote et la validation device restent absents. |
| Caches génériques, recovery qualité et prefetch coalescé 10C | **Non implémenté** | Le prefetch Music spécifique existant ne livre pas ce périmètre général. |
| Shorts vertical, onglets chaîne complets, commentaires, chapitres, chat et storyboards | **Bloqué / non livré** | US-4.1 attend une réponse réelle anonymisée avec `shortDescription` et au moins trois horodatages croissants dont le premier à `0:00`. US-5.2 attend des réponses réelles avec onglets Vidéos/Directs/Playlists et paramètres de tri. Les autres formes InnerTube et comportements device ne sont pas validés ; aucun faux contenu ne doit être simulé. |
| 4K / HDR | **Bloqué / non livré** | Plafond manuel visible de 1080p ; toute évolution exige mesures et arbitrage produit. |
| Radio infinie, gapless et crossfade | **Non implémenté** | Requiert une validation des routes audio-only et du moteur sur Apple TV. |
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
2. **P1 — Mesurer les fondations :** endpoints InnerTube, expiration des URLs, qualité effective, migrations v1→v8, filtres de contenu, focus, arrière-plan et consommation mémoire.
3. **P2 — Arbitrer les intégrations tierces :** valider le client SponsorBlock `sponsor` opt-in sur device avant toute autre catégorie ou DeArrow ; ne pas ajouter de mapping audio↔clip sans spike.
4. **P3 — Ne planifier les fonctions bloquées qu’après levée de leurs gates :** pas de promesse de date tant que les mesures moteur et device sont absentes.

## Vérification documentaire

Lors de la revue de la branche LOT 5, la parité YouTube a réussi avec **300 clés dans 15 catalogues** et le JSON de traduction est valide. Les liens relatifs des documents modifiés sont contrôlés séparément ; ces résultats ne constituent pas une validation Swift ou device. Les commandes Swift/Xcode et les critères de livraison sont dans [validation.md](validation.md).
