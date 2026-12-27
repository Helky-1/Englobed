# Proposition 10 — optimisations SmartTubeIOS et réduction des publicités

## Statut et cadre

**Socle 10A partiel mergé ; 10B est partiel sur la branche LOT 10 ; le reste est une proposition non implémentée.** Les politiques pures de filtrage des renderers et de décision SponsorBlock sont présentes dans `main` depuis la PR #49 mergée. Le filtrage des renderers n’est toujours pas intégré au parsing. Sur la branche LOT 10, SponsorBlock possède des réglages par catégorie, un client borné et une intégration player avec modes manuel/automatique et gardes anti-répétition. DeArrow reste **bloqué R4** sans réponse réelle anonymisée. Les caches TTL/LRU génériques, le prefetch coalescé et la recovery qualité restent à faire.

Les preuves de compilation et de device sur la révision courante sont dans [validation.md](validation.md) ; l’état par capacité est dans [youtube-roadmap-status.md](youtube-roadmap-status.md).

Cette proposition fait suite à l’analyse en lecture seule de [milika/SmartTubeIOS](https://github.com/milika/SmartTubeIOS), au commit `3eb8063` (`chore: build 5.9 (2) on TestFlight`). Le dépôt de référence est **GPL-3.0** : les comportements sont comparés et réimplémentés proprement dans EnglobeD, sans copier son code, ses secrets, son player ou sa configuration.

Le mode invité livré ne fournit **aucun OAuth YouTube**. Une future connexion Google, tout comme WebDAV, Navidrome ou Last.fm, nécessiterait une décision produit séparée. SponsorBlock et DeArrow sont des services publics optionnels traités dans cette proposition, pas des comptes ni des sources de bibliothèque.

L’expression « no ads » est volontairement remplacée par **réduction des publicités et des segments sponsorisés**. EnglobeD ne doit pas promettre « zéro publicité » : une publicité insérée par le player officiel, un flux HLS ou une régie serveur peut rester présente. Aucun VPN, DNS filtrant, proxy, tunnel, contournement BotGuard/PO-token ou modification du player officiel n’est prévu.

## Constats SmartTubeIOS à transposer

| Constat de référence | Emplacement consulté | Transposition proposée |
| --- | --- | --- |
| Les slots `adSlotRenderer`, `adRenderer`, `promotedSparklesVideoRenderer`, `promotedVideoRenderer`, `adBreakServiceRenderer` et `movingThumbnailRenderer` sont ignorés ; les tuiles non vidéo/reel sont rejetées. | `SmartTubeIOSCore/InnerTubeAPI+VideoRenderers.swift`, `adRendererKeys`, `parseTileRenderer` | Conserver une politique de filtrage allowlistée dans YouTubeKit, avec fixtures prouvant que les vraies vidéos et continuations sont conservées. Ne pas filtrer sur le seul titre ou une liste de mots. |
| SponsorBlock possède une décision pure `skip`, `showToast`, `nothing`, un garde contre les seeks concurrents et un cas particulier pour un segment proche de la fin. | `SponsorBlockDecisionEngine.swift`, `SponsorBlockSkipManager.swift` | Réutiliser la politique pure présente, puis ajouter un adaptateur AetherEngine distinct. Prévoir skip automatique, proposition manuelle et désactivation par catégorie. |
| Les segments et le branding sont récupérés par des services séparés ; DeArrow est désactivé par défaut dans les réglages de référence. | `SponsorBlockService.swift`, `AppSettings.swift` | SponsorBlock et DeArrow doivent être **opt-in**, avec réglages indépendants, cache borné et échec non bloquant pour la lecture. Pas de vote, identifiant publicitaire ou télémétrie par défaut. |
| Le prefetch est actor-isolé, coalescé, priorisé, borné et adapté au réseau ; les données cosmétiques sont réduites sur connexion contrainte/coûteuse. | `VideoPreloadCache.swift` | Reprendre les principes, pas les valeurs aveuglément : files et workers bornés, une requête en vol par vidéo, annulation à la navigation et prefetch limité aux prochains éléments probables. |
| Les caches distinguent TTL, capacité et données sensibles. Le cache disque exclut `playerInfo` et les URLs de tracking ; le cache HLS est invalidé après une erreur 403. | `VideoPreloadCache.swift`, `VideoDiskCache.swift`, `HLSManifestCache.swift` | Ne jamais persister d’URL signée, token, cookie ou `playerInfo` dans les snapshots. Utiliser un cache mémoire court pour les manifestes et un cache disque allowlisté pour les métadonnées stables. |
| La récupération qualité distingue 403, échec d’une qualité manuelle et erreur de décodage H.264 ; le master HLS préserve les renditions audio. | `QualityRecoveryPolicy.swift`, `PlaybackQualityManager.swift` | Ajouter une politique de recovery pure et un spike Apple TV avant tout quality switching. Conserver le master HLS et les pistes audio ; ne pas promettre un switch sans image noire sans mesure. |
| Le mode audio-only et la préférence H.264 sont des options explicites ; le sleep timer est un contrôleur partagé. | `AppSettings.swift`, `PlaybackViewModel+AudioOnly.swift`, `SleepTimerController.swift` | Étudier audio-only VOD et H.264 opt-in après validation. Réutiliser le sleep timer Music existant plutôt que d’en créer un second. |

## Découpe de la proposition

### 10A — Socle pur et fixtures, sans réseau — partiel

**Présent dans le code :**

1. **Filtrage des renderers** — `YouTubeRendererFilterPolicy.swift` centralise des clés bloquées et filtre récursivement avec une profondeur maximale de 32. La politique n’est pas encore branchée sur `YouTubeDiscoveryClient` ou les parseurs, et le filtrage allowlisté par type de tuile reste à compléter.
2. **Politique SponsorBlock pure** — `SponsorBlockPolicy.swift` modélise des catégories `Hashable`, les modes off/manuel/automatique et les décisions `.none`, `.showToast`, `.skip`, avec bornes, durée minimale, exclusions et gardes de seek.
3. **Fixtures** — `SponsorBlockPolicyTests.swift` contient des tests hermétiques. Ils ne constituent ni une preuve d’exécution sur la révision courante ni une validation device.

**Reste à implémenter dans 10A :**

- intégrer le filtrage aux parseurs avec fixtures de faux positifs et conservation des continuations ;
- journaliser seulement une clé de renderer et un compte agrégé, jamais le JSON brut ni une URL signée ;
- ajouter un cache TTL/LRU générique avec horloge injectée, capacité et invalidation ciblée ;
- ajouter les politiques de prefetch — priorité, coalescing, annulation, profondeur et workers — et de recovery qualité ;
- couvrir les segments chevauchants ou invalides, durées inconnues et absence de segments.

**Livrable de cette phase :** policies et tests hermétiques uniquement. Aucun appel réseau réel et aucun changement de player sans gate séparé.

### 10B — SponsorBlock et DeArrow optionnels — partiel sur la branche LOT 10

1. **Présent sur la branche :** les huit catégories modélisées ont un réglage local Off / Manual / Automatic, localisé dans les 15 catalogues et désactivé par défaut pour un nouvel utilisateur. L’ancien booléen `sponsor` est conservé comme migration vers `sponsor = Automatic`. La durée minimale et les channels exclus restent des politiques pures, pas de nouveaux réglages dans ce lot.
2. **Présent :** le client HTTP injectable pour `sponsor.ajay.app` conserve son timeout de 10 s, sa réponse de 64 Kio, son cache de 50 entrées / 6 h et son 404 mis en cache. Seules les catégories actives sont demandées ; les erreurs réseau laissent la lecture normale.
3. **Présent :** les segments utilisent la session existante, avec garde `isScrubbing`, identité de requête/video ID, bouton manuel accessible et consommation anti-répétition. Le spike Apple TV reste à exécuter.
4. **Bloqué R4 :** DeArrow ne doit modifier que les métadonnées affichées après choix explicite, avec cache borné et titres originaux conservés. Aucune réponse réelle anonymisée n’est disponible ; aucun client, parseur ou réglage factice n’est ajouté.
5. **Toujours ouvert :** revue des conditions d’utilisation et de confidentialité avant activation réelle. Pas de vote, soumission, identifiant persistant ou rapport automatique sans décision produit séparée.

**Gate :** spike sur Apple TV avec un segment fictif injecté, puis un segment public réel uniquement si l’utilisateur l’autorise. Vérifier seek, fin de vidéo, pause, retry, arrière-plan, focus et absence de boucle. Ce gate et la revue produit/confidentialité ne sont pas déclarés satisfaits par les contrôles statiques du LOT 10.

### 10C — Prefetch, caches et qualité mesurés — non implémenté

1. **Prefetch borné** — les valeurs initiales de 20 requêtes, 30 vidéos et 2 workers sont des **hypothèses de spike**, pas des mesures EnglobeD. Prioriser le focus et le prochain élément probable, coalescer prefetch et lecture, annuler les tâches obsolètes et réduire les fetchs cosmétiques sur connexion contrainte.
2. **Caches à données séparées** — métadonnées stables en disque allowlisté avec écritures atomiques et taille bornée ; manifestes et URLs temporaires en mémoire seulement, avec invalidation sur 403 ou changement de session. Ne jamais écrire `playerInfo`, URL CDN/signée, en-têtes, cookies, tokens, tracking URLs ou `visitorData`.
3. **Qualité et énergie** — évaluer un cache de variantes HLS de 30 minutes / 30 entrées, conserver le master HLS pour préserver l’audio et traiter les caps comme hints ABR tant que le moteur ne prouve pas le contraire. Spike séparé pour audio-only VOD, H.264 et cap à la résolution native.
4. **Mesures** — comparer latency de démarrage, requêtes, mémoire, énergie et hitches avec Instruments sur Apple TV. Ne pas reprendre les chiffres de SmartTubeIOS comme des mesures EnglobeD.

Le prefetch Music existant est spécifique à un titre suivant et ne satisfait pas ce périmètre général.

## Hors scope explicite

- VPN, DNS filtrant, proxy public/privé, tunnel, reverse proxy ou contournement de restrictions YouTube.
- BotGuard, PO-token, n-descrambling, extraction de flux non autorisée ou nouvelle cascade de clients.
- Blocage des publicités du player officiel et garantie « zéro pub ».
- Telemetry, analytics, vote SponsorBlock, soumission de segments et identifiant publicitaire persistant.
- WebDAV, Navidrome, Last.fm, Party Mode, Jellyfin et connecteurs exclus.
- Téléchargements, exclus par décision produit.
- Égaliseur, normalisation et skip-silence tant que les gates moteur ne sont pas levés.
- Copie de code SmartTubeIOS ou ajout d’une dépendance GPL sans revue de licence.

## Ordre d’intégration recommandé

1. **Valider d’abord `main`** selon [validation.md](validation.md), avant toute nouvelle fonctionnalité.
2. Réutiliser les fondations existantes : `queueEntryID`, checkpoints de progression, réglages Music indépendants et sleep timer.
3. Coordonner 10C avec `MusicNextItemPrefetcher` et la radio bornée pour ne pas dupliquer le prefetch.
4. Traiter 10B seulement après spike AetherEngine/Apple TV et revue produit/confidentialité des tiers.
5. Livrer toute nouvelle passe sur une nouvelle branche et une nouvelle PR depuis `main` ; la PR #49 est mergée et n’est plus une branche d’intégration active.
6. Exécuter les checks sur le SHA exact et consigner les résultats dans `docs/validation.md`. Le workflow GitHub Actions est manuel.

## Critères d’acceptation de la proposition

- [ ] Les fixtures prouvent le rejet des slots publicitaires connus et la conservation des vidéos/continuations légitimes après intégration.
- [ ] SponsorBlock et DeArrow sont off par défaut ; chaque catégorie et channel exclu est respecté.
- [ ] Aucun double seek, aucune boucle de skip et aucune réaction d’une ancienne génération de lecture.
- [ ] Les erreurs des services tiers ne bloquent jamais la lecture et n’exposent aucun identifiant, secret ou URL signée.
- [ ] Les tests déterministes couvrent TTL, LRU, coalescing, annulation, limites de files/workers et recovery qualité.
- [ ] Aucun token, cookie, `playerInfo`, tracking URL ou flux signé n’est persisté dans les snapshots ou logs.
- [ ] Les mesures Instruments sont enregistrées avant de retenir des valeurs de cache/workers plus agressives.
- [ ] Focus Siri Remote, VoiceOver, Reduce Motion, arrière-plan, retry et migrations sont recettés sur Apple TV.
- [ ] Localisation validée dans les 15 catalogues ; six suites Swift et build exécutés sur le SHA à livrer.

## Vérification de cette fiche

- Référence consultée en lecture seule : `milika/SmartTubeIOS`, commit `3eb8063`, licence GPL-3.0.
- Aucun code SmartTubeIOS importé et aucun test réseau lancé pour cette revue documentaire.
- Le socle pur 10A est mergé ; l’intégration SponsorBlock 10B est seulement présente sur la branche LOT 10 et ne déclare ni validation Swift courante, ni validation Apple TV, ni revue confidentialité.
- Les critères d’acceptation restent décochés tant que les tests, mesures, fixtures DeArrow et recette device n’ont pas été exécutés.
