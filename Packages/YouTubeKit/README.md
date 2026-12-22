# YouTubeKit

Socle YouTube d’EnglobeD pour le MVP « link player ».

## Rôle

- Validation d’un ID YouTube et parsing des URLs `watch`, `youtu.be`, `shorts`, `embed`, `live` et `youtube-nocookie`.
- Classification d’un lien pour distinguer une vidéo YouTube d’une URL média directe.
- Résolution asynchrone d’un stream HLS ou progressif avec fallback borné et retry `visitorData`.
- Boundary HTTP injectable pour des tests sans réseau.

## Ne fait pas

- UI SwiftUI, navigation ou lecteur.
- Authentification Google / OAuth.
- Recherche, feeds, abonnements, historique ou playlists.
- SponsorBlock, DeArrow, Shorts ou commentaires.
- Réutilisation du player AVKit de SmartTube.

## Tests

```bash
swift test --package-path Packages/YouTubeKit
```

Le résolveur utilise les profils clients déjà présents dans le résolveur de bandes-annonces d’EnglobeD. Les URLs résolues sont temporaires et ne doivent pas être journalisées.

## Intégration

- Le package reste aligné sur la cible tvOS 18 du projet dans le MVP ; la migration globale vers tvOS 26.6 est un chantier séparé.
- `StremioKit` dépend de YouTubeKit pour classifier `ytId`, `externalUrl` et les liens YouTube dans `url` sans dupliquer la validation des hôtes.
- L’app passe par `TV/Sources/Shared/YouTube.swift` pour partager une même instance de résolveur entre le player, les trailers et les previews.
- La lecture HLS, les en-têtes de segments, le fallback progressif et l’expiration des URLs doivent être validés sur Apple TV ; les tests mockés ne prouvent pas la compatibilité du réseau ou d’AetherEngine.

Architecture et spike device : [`docs/youtube-link-player.md`](../../docs/youtube-link-player.md).
