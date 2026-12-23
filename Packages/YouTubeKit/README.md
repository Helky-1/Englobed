# YouTubeKit

Socle YouTube d’EnglobeD pour la lecture par lien et le navigateur invité.

## Rôle

- Validation d’un ID YouTube et parsing des URLs `watch`, `youtu.be`, `shorts`, `embed`, `live` et `youtube-nocookie`.
- Classification d’un lien pour distinguer une vidéo YouTube d’une URL média directe.
- Résolution asynchrone d’un stream HLS ou progressif avec fallback borné et retry `visitorData`.
- Home, Explore, recherche avec filtres type et suggestions bornées, chaînes, playlists, rayons et continuations InnerTube.
- Validation des IDs de chaîne stables pour les abonnements locaux portés par YouTubeMusicKit.
- Fallback `popular` quand le Home invité est vide ou limité par `feedNudgeRenderer`.
- Parsing des anciens renderers et des formats `lockupViewModel`, `shortsLockupViewModel`, `reelItemRenderer` et `tileRenderer`.
- Configuration InnerTube dynamique et provider d’autorisation TVHTML5 injectable pour une future connexion.
- Boundary HTTP injectable pour des tests sans réseau.
- Politiques pures de sélection stable des pistes YouTube et de bornage DVR ; aucun index moteur, ID brut de sous-titre ou URL signée n’est persisté par ces préférences.
- Socle 10A de filtrage défensif de renderers et de décisions SponsorBlock pures, avec fixtures ; ces politiques ne sont pas encore intégrées au parsing ou au player.

## Ne fait pas

- UI SwiftUI, navigation ou lecteur.
- Authentification Google / OAuth, refresh de tokens ou stockage Keychain.
- Abonnements, historique, likes ou actions sociales synchronisés avec un compte Google.
- Vraies tendances YouTube Data API, intégration SponsorBlock/DeArrow, client réseau SponsorBlock ou commentaires.
- Réutilisation du player AVKit de SmartTube.

## Tests

```bash
swift test --package-path Packages/YouTubeKit
```

Les tests ajoutés couvrent les parseurs, les pages et rayons, les continuations, le fallback Popular, la configuration dynamique, l’autorisation injectée, les préférences de pistes, les politiques DVR et le socle pur 10A. Ils utilisent uniquement des fixtures et des doubles HTTP. Dans l’environnement Linux, `swift test` n’a pas pu être exécuté, car `swift` est absent ; toutes ces politiques restent donc à compiler et valider sur macOS/Apple TV.

## Intégration

- Le package reste aligné sur la cible tvOS 18 du projet ; la migration globale vers tvOS 26.6 est un chantier séparé.
- `StremioKit` dépend de YouTubeKit pour classifier `ytId`, `externalUrl` et les liens YouTube placés dans `url` sans dupliquer la validation des hôtes.
- L’app passe par `TV/Sources/Shared/YouTube.swift` pour partager une même instance de résolveur entre le player, les trailers et les previews.
- `YouTubeBrowserView` et `YouTubeStore` consomment les pages de `YouTubeDiscoveryClient` ; la lecture reste dans `YouTubeItemBridge` / `PlayFlow` / AetherEngine.
- La lecture HLS, les en-têtes de segments, le fallback progressif et l’expiration des URLs doivent être validés sur Apple TV ; les tests mockés ne prouvent pas la compatibilité du réseau ou d’AetherEngine.

Architecture et validation device : [`docs/youtube-link-player.md`](../../docs/youtube-link-player.md).
