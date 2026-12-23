# Lot 10 partiel — SmartTubeIOS : optimisations et réduction des publicités

## Statut et cadre

**Socle 10A partiel implémenté statiquement ; le reste du lot est une roadmap non implémentée.** Le commit `0fa7b6c` ajoute uniquement les politiques pures de filtrage des renderers et de décision SponsorBlock, avec des fixtures hermétiques. Ces politiques ne sont pas intégrées au parsing ou au player et leurs tests Swift n’ont pas été exécutés, car la toolchain Swift/Xcode est absente de l’environnement Linux. Les caches TTL/LRU, le prefetch coalescé, la recovery qualité, les réglages et les clients SponsorBlock/DeArrow restent à faire.

Ce lot est ajouté après l’analyse en lecture seule de [milika/SmartTubeIOS](https://github.com/milika/SmartTubeIOS), au commit `3eb8063` (`chore: build 5.9 (2) on TestFlight`). Le dépôt de référence est **GPL-3.0** : les comportements sont comparés et réimplémentés proprement dans EnglobeD, sans copier son code, ses secrets, son player ou sa configuration.

Le lot 8 reste limité au **mode invité et à OAuth YouTube**. Ce lot 10 n’ajoute ni WebDAV, ni Navidrome, ni Last.fm, ni aucun autre fournisseur ou connecteur. SponsorBlock et DeArrow sont des services publics optionnels traités dans ce lot séparé, pas des comptes ni des sources de bibliothèque.

L’expression « no ads » est volontairement remplacée par **réduction des publicités et des segments sponsorisés**. EnglobeD ne doit pas promettre « zéro publicité » : une publicité insérée par le player officiel, un flux HLS ou une régie serveur peut rester présente. Aucun VPN, DNS filtrant, proxy, tunnel, contournement BotGuard/PO-token ou modification du player officiel n’est prévu.

## Constats SmartTubeIOS à transposer

| Constat de référence | Emplacement consulté | Transposition proposée |
| --- | --- | --- |
| Les slots `adSlotRenderer`, `adRenderer`, `promotedSparklesVideoRenderer`, `promotedVideoRenderer`, `adBreakServiceRenderer` et `movingThumbnailRenderer` sont ignorés ; les tuiles dont le `contentType` n’est pas vidéo/reel sont rejetées. | `SmartTubeIOSCore/InnerTubeAPI+VideoRenderers.swift`, `adRendererKeys`, `parseTileRenderer` | Ajouter une politique de filtrage allowlistée dans YouTubeKit, avec fixtures qui prouvent que les vraies vidéos et les continuations sont conservées. Ne pas filtrer sur le seul titre ou sur une liste de mots. |
| SponsorBlock possède une décision pure `skip`, `showToast`, `nothing`, un garde contre les seeks concurrents et un cas particulier pour un segment proche de la fin. | `SponsorBlockDecisionEngine.swift`, `SponsorBlockSkipManager.swift` | Réimplémenter une politique pure testable, puis un adaptateur AetherEngine distinct. Prévoir skip automatique, proposition manuelle et désactivation par catégorie. |
| Les segments et le branding sont récupérés par des services séparés ; DeArrow est désactivé par défaut dans les réglages de référence. | `SponsorBlockService.swift`, `AppSettings.swift` | SponsorBlock et DeArrow doivent être **opt-in**, avec réglages indépendants, cache borné et échec silencieux non bloquant pour la lecture. Ne pas ajouter de vote, d’identifiant publicitaire ou de télémétrie par défaut. |
| Le prefetch est actor-isolé, coalescé, priorisé, borné et adapté au réseau ; les données cosmétiques sont réduites sur connexion contrainte/coûteuse. | `VideoPreloadCache.swift` | Reprendre les principes, pas les valeurs aveuglément : file et workers bornés, une seule requête en vol par vidéo, annulation à la navigation et prefetch limité aux prochains éléments réellement probables. |
| Les caches distinguent TTL, capacité et données sensibles. Le cache disque exclut `playerInfo` et les URLs de tracking ; le cache HLS est invalidé après une erreur 403. | `VideoPreloadCache.swift`, `VideoDiskCache.swift`, `HLSManifestCache.swift` | Ne jamais persister d’URL signée, de token, de cookie ou de `playerInfo` dans les snapshots. Utiliser un cache mémoire court pour les manifestes et un cache disque allowlisté pour les métadonnées stables. |
| La récupération qualité distingue 403, échec d’une qualité manuelle et erreur de décodage H.264 ; le master HLS préserve les renditions audio. | `QualityRecoveryPolicy.swift`, `PlaybackQualityManager.swift` | Ajouter une politique de recovery pure et un spike Apple TV avant tout changement de quality switching. Conserver le master HLS et les pistes audio ; ne pas prétendre à un switch sans image noire sans mesure. |
| Le mode audio-only et la préférence H.264 sont des options explicites ; le sleep timer est un contrôleur partagé. | `AppSettings.swift`, `PlaybackViewModel+AudioOnly.swift`, `SleepTimerController.swift` | Étudier audio-only VOD et H.264 opt-in après le lot 3. Réutiliser le sleep timer du lot 3 plutôt que d’en créer un second. |

## Découpe du lot

### 10A — Socle pur et fixtures, sans réseau (partiel)

**État réel :** les points 1 et 2 ont un socle dans `YouTubeRendererFilterPolicy.swift`, `SponsorBlockPolicy.swift` et `SponsorBlockPolicyTests.swift` (commit `0fa7b6c`). Le point 3 (caches et recovery purs) n’est pas implémenté. Le filtrage n’est pas encore allowlisté par type de tuile ni branché sur les parseurs ; les fixtures actuelles ne constituent pas une validation device.

1. **Filtrage des renderers**
   - Centraliser les clés publicitaires/promotionnelles dans une politique YouTubeKit allowlistée.
   - Conserver les renderers vidéo, reel, Shorts, lockup et continuation valides.
   - Ajouter des fixtures pour les slots connus, les conteneurs `richItemRenderer` / `richSectionRenderer`, les tuiles non vidéo et les faux positifs.
   - Journaliser seulement une clé de renderer et un compte agrégé, jamais le JSON brut ni une URL signée.

2. **Politique SponsorBlock pure**
   - Modéliser les catégories, les actions `.skip`, `.showToast`, `.nothing`, la durée minimale et les channels exclus.
   - Définir le comportement aux bornes `start <= time < end`, pendant un seek déjà en vol, après un seek manuel et pour `end >= duration - 2 s` lorsque la durée est connue.
   - Tester les segments chevauchants, invalides, les durées inconnues et l’absence de segments.

3. **Caches et recovery purs**
   - Ajouter un cache TTL/LRU générique avec horloge injectée, capacité maximale et invalidation ciblée.
   - Ajouter une politique de prefetch : priorité, coalescing, annulation, profondeur maximale et nombre de workers.
   - Ajouter la politique de recovery qualité : 403 → nouvelle résolution ; qualité manuelle en échec → Auto ; erreur H.264 → une seule tentative avec cap, puis erreur explicite.

**Livrable :** policies et tests hermétiques uniquement. Aucun appel réseau réel et aucun changement de player dans cette phase.

### 10B — SponsorBlock et DeArrow optionnels

1. Ajouter des réglages locaux allowlistés, désactivés par défaut, avec localisation `L()` dans les 15 catalogues :
   - activation générale SponsorBlock ;
   - action par catégorie et durée minimale ;
   - channels exclus ;
   - activation DeArrow séparée.
2. Implémenter un client HTTP injectable pour `sponsor.ajay.app` avec timeout, taille de réponse bornée, parsing strict et cache TTL. Les erreurs réseau laissent la lecture normale.
3. Intégrer les segments à la session de lecture existante, sans créer un second player :
   - un seul adaptateur de seek pour AetherEngine ;
   - garde `isSkipInProgress` et génération de lecture ;
   - toast manuel accessible au Siri Remote, avec action Skip et Dismiss ;
   - réinitialisation des segments et des gardes à chaque nouveau video ID.
4. DeArrow ne modifie que les métadonnées affichées après un choix explicite. Conserver le titre original dans les données locales et ne jamais utiliser de paramètre de tracking dans les liens.
5. Faire une revue des conditions d’utilisation et de confidentialité des services tiers avant activation. Ne pas ajouter de vote, de soumission, d’identifiant persistant ou de rapport automatique sans une décision produit séparée.

**Gate :** spike sur Apple TV avec un segment fictif injecté, puis un segment public réel uniquement si l’utilisateur l’autorise. Vérifier seek, fin de vidéo, pause, retry, arrière-plan, focus et absence de boucle.

### 10C — Prefetch, caches et qualité mesurés

1. **Prefetch borné**
   - Commencer avec une file de 20 requêtes, 30 vidéos en mémoire et au plus 2 workers simultanés ; ne monter à 5 workers que si une mesure le justifie.
   - Prioriser l’élément ayant le focus ou choisi par l’utilisateur, puis le prochain élément probable ; ne pas prefetcher toute une grille.
   - Coalescer prefetch et lecture, annuler les tâches devenues inutiles et rejeter les réponses d’une ancienne génération.
   - Sur connexion contrainte/coûteuse ou hors ligne, désactiver les fetchs cosmétiques et limiter le prefetch aux données nécessaires.

2. **Caches à données séparées**
   - Métadonnées stables : TTL et disque allowlisté, écritures atomiques, taille totale bornée et éviction LRU.
   - Manifestes/URLs temporaires : mémoire seulement, TTL court, invalidation immédiate sur 403 ou changement de session.
   - Ne jamais écrire `playerInfo`, URL CDN/signée, en-têtes, cookies, tokens OAuth, tracking URLs ou `visitorData` dans un snapshot ou un log.
   - Conserver une estimation de taille pour éviter un scan du répertoire à chaque écriture, comme le souligne `VideoDiskCache.swift`.

3. **Qualité et énergie**
   - Évaluer un cache de variantes HLS de 30 minutes / 30 entrées, avec invalidation sur 403.
   - Conserver le master HLS pour préserver l’audio ; appliquer les caps comme hints ABR tant que le moteur ne prouve pas le contraire.
   - Spike séparé pour audio-only VOD, préférence H.264 et cap à la résolution native d’affichage. Le direct, la 4K/HDR et le gapless ne sont pas inclus par défaut.
   - Mesurer latency de démarrage, nombre de requêtes, mémoire, énergie et hitches avant/après avec Instruments sur Apple TV. Ne pas reprendre les chiffres marketing de SmartTubeIOS comme des mesures EnglobeD.

## Hors scope explicite

- VPN, DNS filtrant, proxy public/privé, tunnel, reverse proxy ou contournement de restrictions YouTube.
- BotGuard, PO-token, n-descrambling, extraction de flux non autorisée ou nouvelle cascade de clients.
- Blocage des publicités du player officiel et garantie « zéro pub ».
- Télémetry, analytics, vote SponsorBlock, soumission de segments et identifiant publicitaire persistant.
- WebDAV, Navidrome, Last.fm, Party Mode, Jellyfin et tout connecteur exclu du lot 8.
- Téléchargements, exclus par décision produit.
- Égaliseur, normalisation et skip-silence tant que les gates moteur du lot 9 ne sont pas levés.
- Copie de code SmartTubeIOS ou ajout d’une dépendance GPL sans revue de licence.

## Ordre d’intégration

1. Réutiliser les fondations des lots 2 et 3 : identités d’occurence, checkpoint de progression et réglages Music indépendants.
2. Coordonner 10C avec le lot 5 pour ne pas dupliquer le prefetch radio/next-item.
3. Intégrer 10B seulement après le spike AetherEngine/Apple TV et la revue tiers.
4. Ne pas modifier les branches des PR #2 ou #48. Livrer sur la branche d’intégration et la PR #49 existante.
5. À la fin de tous les lots, exécuter les checks locaux possibles et laisser **à l’utilisateur** le déclenchement manuel de la CI et la recette Apple TV. Ne jamais lancer ou surveiller la CI pendant le développement.

## Critères d’acceptation

- [ ] Les fixtures prouvent le rejet des slots publicitaires connus et la conservation des vidéos/continuations légitimes.
- [ ] SponsorBlock et DeArrow sont off par défaut ; chaque catégorie et chaque channel exclu est respecté.
- [ ] Aucun double seek, aucune boucle de skip et aucune réaction d’une ancienne génération de lecture.
- [ ] Les erreurs des services tiers ne bloquent jamais la lecture et n’exposent aucun identifiant, secret ou URL signée.
- [ ] Les tests déterministes couvrent TTL, LRU, coalescing, annulation, limites de file/workers et recovery qualité.
- [ ] Aucun token, cookie, `playerInfo`, tracking URL ou flux signé n’est persisté dans les snapshots ou les logs.
- [ ] Les mesures Instruments sont enregistrées avant de retenir des valeurs de cache/workers plus agressives.
- [ ] Focus Siri Remote, VoiceOver, Reduce Motion, arrière-plan, retry et migration sont recettés sur Apple TV.
- [ ] Localisation validée dans les 15 catalogues ; tests Swift et build exécutés manuellement par l’utilisateur à la fin.

## Vérification de cette fiche

- Référence clonée en lecture seule : `milika/SmartTubeIOS`, commit `3eb8063`.
- Licence référence vérifiée : GPL-3.0.
- Aucun code SmartTubeIOS importé et aucun test réseau lancé.
- Le commit `0fa7b6c` ajoute seulement le socle pur 10A décrit ci-dessus ; il ne déclare ni intégration player, ni validation Swift, ni validation Apple TV.
- Les critères d’acceptation restent décochés tant que les tests, les mesures et la recette device n’ont pas été exécutés. L’état consolidé est dans [`youtube-roadmap-status.md`](youtube-roadmap-status.md).
