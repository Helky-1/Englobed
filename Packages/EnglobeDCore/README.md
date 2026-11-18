# EnglobeDCore

Logique **pure / testable** partagée par l’app TV — sans UI SwiftUI ni dépendances AetherEngine.

## Rôle

- **Shell** : `ShellMenuBehavior`, `ShellStateRestore`, `InteractionGate`, `DeepLinkParse`
- **Contenu** : `ContentPhase` / `ContentPhaseResolver` (SWR : offline / loading / error / ready)
- **Pairing local** : `PairingHTTP`, `PairingAttemptLimiter`, `PrivateLANAddress`, `ConstantTime`
- **IntroDB** : client HTTP `api.introdb.app`, cache, validation, skip logic (le pont player reste dans `TV/Sources/IntroDB.swift`)
- **Playback** : helpers de démarrage (`PlaybackStartup`) découplés du chrome TV

## Ne fait pas

- UI Settings / Shell / Live TV / Player
- Stremio / IPTV / Twitch réseau métier (`StremioKit`, `IPTVKit`, `TwitchKit`)
- Injection secrets / Keychain (app)

## Plateformes

tvOS 18+, macOS 14+ (tests locaux), iOS 18 (SPM).

## Tests

```bash
swift test --package-path Packages/EnglobeDCore
```
