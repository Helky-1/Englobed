# Roadmap YouTube / YouTube Music

## Cadre courant

- Référentiel de l’audit : `main` au commit `cd5cfa1`, le **23 décembre 2026**.
- La PR d’intégration [#49](https://github.com/Helky-1/Englobed/pull/49) est **mergée** ; elle n’est plus une draft et sa branche n’est plus une branche d’intégration active.
- Les derniers correctifs inspectés incluent l’identité des occurrences Music et l’attente des écritures asynchrones (`59a5ece`), ainsi que le typage `Hashable` des catégories SponsorBlock (`cd5cfa1`).
- Les preuves de compilation, de CI et de recette device sont centralisées dans [validation.md](validation.md). Le dernier succès CI consulté porte sur un SHA antérieur à cette roadmap.

## Travail en cours — 24 décembre 2026

La branche `vibe/tvos-dark-glass-focus-00d561` contient un lot **non mergé** de Design System et de corrections de focus YouTube/Music : tokens partagés, surfaces glass avec fallback Reduce Transparency, libellé YouTube Music, safe areas, exclusion des onglets inactifs et restauration du focus après suppression. Les politiques pures ont reçu des tests, mais la CI et la recette Apple TV restent à exécuter sur le SHA final. Aucun fichier Twitch ou Stremio n’est modifié dans ce lot.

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
| Navigateur YouTube invité et link player | **Mergé** | Accueil, Explore, recherche, chaînes, playlists, deep links, streams Stremio, trailers et previews ; API InnerTube non officielle à revalider sur device. |
| Lecture YouTube avancée | **Mergé** | Vitesse 0,25–2× hors direct, préférences stables de pistes, DVR optionnel basé sur la plage publiée et fiche enrichie ; comportement AetherEngine à recetter. |
| Données locales YouTube / Music | **Mergé — schéma 7** | Migrations v1 à v7, historique unifié, abonnements, Watch Later, recherches, file, favoris, playlists et réglages allowlistés ; import téléphone/QR reporté. |
| File et bibliothèque Music | **Mergé** | File persistée, gestionnaire, favoris et playlists locales bornées ; identité des occurrences par `queueEntryID`, y compris pour les doublons de `videoID`. |
| Mini-lecteur et « En lecture » | **Mergé** | Session et moteur uniques, shell et couvertures `PlayFlow` équipées du modifier dédié ; toutes les feuilles ne sont pas couvertes. |
| Contrôles Music | **Mergé** | Shuffle, repeat Off/All/One, sleep timer, vitesse et qualité indépendantes ; écriture asynchrone attendue avant le résultat des mutations de playlists. |
| Radio et prefetch Music | **Mergé — borné** | Radio finie avec continuations et titres plafonnés ; prefetch du titre suivant opt-in, off par défaut. Ni radio infinie ni gapless. |
| Paroles LrcLib | **Mergé** | LRC/texte, recherche manuelle, cache mémoire borné et offset de session ±120 s ; mapping audio↔clip non activé sans spike device. |
| Mode invité | **Mergé** | Aucun compte Google ni provider OAuth livré ; le protocole d’autorisation injectable ne constitue pas une connexion OAuth. |
| Socle 10A — renderers et SponsorBlock | **Partiel, mergé** | Politiques pures et fixtures présentes ; aucune intégration au parsing/player, aucun client réseau, réglage ou saut SponsorBlock. |
| SponsorBlock / DeArrow intégrés | **Non implémenté** | Clients, réglages opt-in, cache, adaptation AetherEngine et revue confidentialité restent à faire. |
| Caches génériques, recovery qualité et prefetch coalescé 10C | **Non implémenté** | Le prefetch Music spécifique existant ne livre pas ce périmètre général. |
| Shorts vertical, onglets chaîne complets, commentaires, chapitres, chat et storyboards | **Bloqué / non livré** | Formes InnerTube et comportements device non validés ; aucun faux contenu ne doit être simulé. |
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
2. **P1 — Mesurer les fondations :** endpoints InnerTube, expiration des URLs, qualité effective, migrations v1→v7, focus, arrière-plan et consommation mémoire.
3. **P2 — Arbitrer les intégrations tierces :** revue produit, confidentialité et conditions d’utilisation avant tout client SponsorBlock/DeArrow ou mapping audio↔clip.
4. **P3 — Ne planifier les fonctions bloquées qu’après levée de leurs gates :** pas de promesse de date tant que les mesures moteur et device sont absentes.

## Vérification documentaire

Lors de l’audit, la parité YouTube a réussi avec **272 clés dans 15 catalogues**, le JSON de traduction est valide et les liens relatifs ont été contrôlés. Les commandes Swift/Xcode et les critères de livraison sont dans [validation.md](validation.md).
