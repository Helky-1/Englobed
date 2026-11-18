# StremioKit

Couche réseau / modèles **Stremio** pour EnglobeD (tvOS 18+).

## Rôle

- Auth / session API Stremio, manifests d’addons, catalogues, meta, streams HTTP, sous-titres
- Bibliothèque / sync (`libraryItem`, watched bitfield)
- Client TMDB optionnel (métadonnées d’affichage ; ids Stremio restent la référence lecture)

## Ne fait pas

- UI SwiftUI, lecteur, IPTV, Twitch
- Torrents / magnet (les streams `infoHash` restent côté app, non lus)
- Jellyfin, Trakt, scoring de streams (IntroDB : `EnglobeDCore` + pont player TV)

## Dépendances

Aucune dépendance SPM externe (Foundation / URLSession).

## Tests

```bash
swift test --package-path Packages/StremioKit
```

Fixtures JSON sous `Tests/StremioKitTests/Fixtures/`.
