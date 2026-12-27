# YouTubeKit

Socle YouTube d’EnglobeD pour la lecture par lien et le navigateur invité.

## Rôle

- Validation d’un ID YouTube et parsing des URLs `watch`, `youtu.be`, `shorts`, `embed`, `live` et `youtube-nocookie`.
- Classification d’un lien pour distinguer une vidéo YouTube d’une URL média directe.
- Résolution asynchrone d’un stream HLS ou progressif avec fallback borné et retry `visitorData`.
- Chaîne courante de **quatre profils** : `VISIONOS`, `ANDROID`, `ANDROID_VR` et `IOS`, configurée en version 2 dans `Configuration/youtube-playback-clients.json`.
- Home, Explore, recherche avec filtres type et suggestions bornées, chaînes, playlists, rayons et continuations InnerTube.
- Politique pure `YouTubeRelatedHistoryPolicy` pour le rail roadmap « Related to your history » : source la plus récente, exclusion de la vidéo source, dédoublonnage stable et maximum 12 recommandations via le client `/next` existant, sans nouveau parseur.
- Politiques pures `YouTubeQueuePolicy` et `YouTubePlaybackPolicy` pour la file prioritaire, le rail borné et dédupliqué, Play next/Add to queue sans doublon, l’exclusion des directs et la décision de fin après compte à rebours ou annulation.
- Validation des IDs de chaîne stables pour les abonnements locaux portés par YouTubeMusicKit.
- Fallback `popular` quand le Home invité est vide ou limité par `feedNudgeRenderer`.
- Parsing des anciens renderers et des formats `lockupViewModel`, `shortsLockupViewModel`, `reelItemRenderer` et `tileRenderer`.
- Configuration InnerTube dynamique et provider d’autorisation TVHTML5 injectable pour une future connexion ; **aucun provider OAuth n’est livré**.
- Boundary HTTP injectable pour des tests sans réseau.
- Politiques pures de sélection stable des pistes YouTube et de bornage DVR ; aucun index moteur, ID brut de sous-titre ou URL signée n’est persisté par ces préférences.
- Socle 10A de filtrage défensif de renderers et de décisions SponsorBlock pures, avec catégories `Hashable` et fixtures ; le filtrage des renderers n’est **pas intégré** au parsing.
- `SponsorBlockSettings` conserve un mode off/manuel/automatique par catégorie et reprend l’ancien réglage `sponsor`. `SponsorBlockSkipPolicy` teste la consommation unique et le réarmement après rewind.
- Client SponsorBlock borné pour les catégories activées : timeout 10 s, réponse limitée à 64 Kio, cache mémoire de 50 entrées pendant 6 h et 404 mis en cache comme absence de segments. Les noms de fil `music_offtopic` et `poi_highlight` sont acceptés avec leurs anciens alias. L’intégration player est opt-in et désactivée par défaut.

## Ne fait pas

- UI SwiftUI, navigation ou lecteur.
- Authentification Google / OAuth, refresh de tokens ou stockage Keychain.
- Abonnements, historique, likes ou actions sociales synchronisés avec un compte Google.
- Vraies tendances YouTube Data API, DeArrow (bloqué R4 sans fixture réelle anonymisée), catégories SponsorBlock non modélisées, vote SponsorBlock ou commentaires.
- Réutilisation du player AVKit de SmartTube.
- Garantie « zéro pub » ou contournement BotGuard / PO-token.

## Tests

```bash
swift test --package-path Packages/YouTubeKit
```

Les tests couvrent les parseurs, pages et rayons, continuations, fallback Popular, configuration dynamique, autorisation injectée, préférences de pistes, politiques DVR, sélection des recommandations liées à l’historique, insertion/réordonnancement de file, composition du rail et décision de fin/autoplay, socle pur 10A et client SponsorBlock (modes par catégorie, noms de fil, consommation anti-répétition, requête, filtrage, cache et réponses invalides). Ils utilisent uniquement des fixtures et doubles HTTP. Leur présence ne prouve pas leur exécution sur la révision courante : résultats datés et gate Apple TV sont dans [docs/validation.md](../../docs/validation.md).

## Intégration

- Le package reste aligné sur la cible tvOS 18 du projet ; la migration globale vers tvOS 26.6 est un chantier séparé.
- `StremioKit` dépend de YouTubeKit pour classifier `ytId`, `externalUrl` et les liens YouTube placés dans `url` sans dupliquer la validation des hôtes.
- L’app passe par `TV/Sources/Shared/YouTube.swift` pour partager une même instance de résolveur entre le player, les trailers et les previews.
- `YouTubeBrowserView` et `YouTubeStore` consomment les pages de `YouTubeDiscoveryClient` ; la lecture reste dans `YouTubeItemBridge` / `PlayFlow` / AetherEngine.
- La lecture HLS, les en-têtes de segments, le fallback progressif et l’expiration des URLs doivent être validés sur Apple TV ; les tests mockés ne prouvent pas la compatibilité du réseau ou d’AetherEngine.

Guides : [architecture et validation device](../../docs/youtube-link-player.md), [clients et preuves réseau datées](../../docs/youtube-playback-clients.md), [roadmap](../../docs/youtube-roadmap-status.md).
