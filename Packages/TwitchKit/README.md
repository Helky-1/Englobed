# TwitchKit

API **Twitch** pour EnglobeD : Helix, Device Flow, HLS, chat IRC (tvOS 26.6+).

## Rôle

- Auth Device Flow + stockage token
- Helix : Following, trending, categories, streams live
- Résolution playlist HLS / qualités exclusivement via proxys community ou personnalisés
- Client chat IRC (modèles + connexion)

## Contrainte proxy-only

- Les proxys community, les templates personnalisés et leur enrichissement de requête existants sont conservés.
- Le chemin applicatif ne bascule jamais vers VOD-delay ou Usher : `proxyUnavailable` et `proxyPassthrough` sont propagés explicitement.
- Les signatures publiques `oauthToken` / `adProtection` et les valeurs `delay` / `mute` / `off` restent compatibles. `TwitchService` ne récupère plus d’OAuth pour la résolution de playback et les headers des proxys ne contiennent pas d’OAuth.
- Les types historiques Usher / VOD-delay restent dans le package pour compatibilité, mais n’ont plus d’appelant dans les sources de production.
- Les réglages stockés sont conservés et présentés comme hérités ; l’interface indique `Proxy only` sans modifier la préférence.

## Ne fait pas

- UI Twitch / overlay chat / lecteur (app `TV/Sources`)
- Injection du `TWITCH_CLIENT_ID` (build / Info.plist)
- Fallback de lecture direct VOD-delay / Usher dans le chemin applicatif
- VOD Twitch hors live, clips, MultiView

## Dépendances

Aucune dépendance SPM externe. Le Client ID est fourni par l’hôte au runtime / build.

## Tests

```bash
swift test --package-path Packages/TwitchKit
```

Les résultats datés, les six suites requises et le gate Apple TV sont centralisés dans [docs/validation.md](../../docs/validation.md).
