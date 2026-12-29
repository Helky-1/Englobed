# TwitchKit

API **Twitch** pour EnglobeD : Helix, Device Flow, HLS, chat IRC (tvOS 26.6+).

## Rôle

- Auth Device Flow + stockage token
- Helix : Following, trending, categories, streams live
- Résolution playlist HLS / qualités (proxies selon config)
- Client chat IRC (modèles + connexion)

## Ne fait pas

- UI Twitch / overlay chat / lecteur (app `TV/Sources`)
- Injection du `TWITCH_CLIENT_ID` (build / Info.plist)
- VOD Twitch hors live, clips, MultiView

## Dépendances

Aucune dépendance SPM externe. Le Client ID est fourni par l’hôte au runtime / build.

## Tests

```bash
swift test --package-path Packages/TwitchKit
```

Les résultats datés, les six suites requises et le gate Apple TV sont centralisés dans [docs/validation.md](../../docs/validation.md).
