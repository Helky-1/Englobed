# StremioKit

Couche réseau / modèles **Stremio** pour EnglobeD (tvOS 26.6+).

## Rôle

- Auth / session API Stremio, manifests d’addons, catalogues, meta, streams HTTP et sous-titres.
- Bibliothèque / sync (`libraryItem`, watched bitfield).
- Client TMDB optionnel pour les métadonnées d’affichage ; les ids Stremio restent la référence de lecture. Le détail film enrichit crédits, classification FR/US et recommandations ; les identifiants IMDb des recommandations sont résolus séparément, par lots de 4, sans retarder le premier affichage.
- Classification des streams et liens YouTube (`ytId`, `externalUrl` et URL placée dans `url`) via la dépendance locale **YouTubeKit**, sans dupliquer la validation des hôtes.
- `StreamTriage` extrait résolution, HDR, source, codec, audio, canaux, langues, taille et groupe depuis `filename`, `title`, `name` et `description`. `behaviorHints.videoSize` est décodé et prioritaire sur la taille textuelle ; les métadonnées absentes restent absentes et le cache exige une indication explicite.

## Ne fait pas

- UI SwiftUI, lecteur ou logique réseau des autres sources (IPTV, Twitch, YouTube / Music).
- Torrents / magnet : les streams `infoHash` restent côté app, non lus.
- Jellyfin, Trakt ou scoring de streams. IntroDB reste dans `EnglobeDCore` avec son pont player dans `TV/Sources`.

## Dépendances

Aucune dépendance SPM externe (Foundation / URLSession). Dépendance locale : `../YouTubeKit`.

## Tests

```bash
swift test --package-path Packages/StremioKit
```

Fixtures JSON sous `Tests/StremioKitTests/Fixtures/`. `StreamTriageTests.swift` couvre 20 noms de release variés, les métadonnées absentes, les pièges « DV » et « 7.1.4 », `videoSize` et le cache explicite. Les résultats datés, les six suites requises et le gate Apple TV sont centralisés dans [docs/validation.md](../../docs/validation.md).
