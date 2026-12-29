# EnglobeDCore

Logique **pure / testable** partagée par l’app TV — sans UI SwiftUI ni dépendances AetherEngine.

## Rôle

- **Shell** : `ShellMenuBehavior`, `ShellStateRestore`, `InteractionGate`, `DeepLinkParse`
- **Contenu** : `ContentPhase` / `ContentPhaseResolver` (SWR : offline / loading / error / ready)
- **Pairing local** : `PairingHTTP` (formulaires, multipart strict et limites distinctes de 8 Kio/1 Mio), `PairingAttemptLimiter`, `PrivateLANAddress`, `ConstantTime`
- **IntroDB** : client HTTP `api.introdb.app`, cache, validation, skip logic (le pont player reste dans `TV/Sources/IntroDB.swift`)
- **Playback** : helpers de démarrage (`PlaybackStartup`, `LiveStartupPlan`, `IPTVFormatFallback`) découplés du chrome TV
- **Stockage tvOS** : `EnglobeDStorageLocation` sélectionne `Caches/EnglobeD`, conserve le chemin legacy en lecture de secours et ne bascule jamais vers `Application Support` pour écrire
- **Live IPTV** :
  - `LiveReconnectPolicy` — reprise mid-stream (4 essais 1/2/4/8 s, reset après 30 s stables, ban → abandon)
  - `LiveStabilityProfile` / `LiveEngineValues` — profils `fast` / `balanced` / `stable` → options moteur
  - `ZapProgress` / `ZapPhase` (dont `.reconnecting`) / `ZapNeighbors`
  - `EPGRowState` — états rangée guide (loading / unavailable / loaded)
  - `LiveTVChannelUIWindow` — fenêtre d’ids UI (softCap 400, page max 128) pour catalogues massifs (grille / browser)
  - `LiveTVViewportPrefetch` — bornes offset/limit autour d’un index absolu (EPG / logos sans copie catalogue)
- **UI coût / accessibilité** :
  - `PerformanceProfile` — Mode Allégé / thermique / reduceMotion (blur, héros, previews, stagger, `imageMaxPixel` 512→256, concurrency EPG)
  - `SettingsHelpCatalog` — textes d’aide réglages (`iptv.*`, `interface.lightMode`, `app.cache`)
  - `VersionHeadline`, `ChannelLogoTint`, `ContrastRatio` (WCAG)

## Ne fait pas

- UI Settings / Shell / Live TV / Player
- Réseau métier des sources : `StremioKit`, `IPTVKit`, `TwitchKit`, `YouTubeKit` et `YouTubeMusicKit`
- Injection secrets / Keychain (app)

## Plateformes

tvOS 26.6+, macOS 14+ (tests locaux), iOS 18 (SPM).

## Tests

```bash
swift test --package-path Packages/EnglobeDCore
```

Les résultats datés, les six suites requises et le gate Apple TV sont centralisés dans [docs/validation.md](../../docs/validation.md).
