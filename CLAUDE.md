# CLAUDE.md — EnglobeD

Guide pour Claude Code (et tout agent). Aligné avec `.cursor/rules/`.

Lis docs/design-regles.md avant toute modification d'interface.

## Périmètre

- App **Apple TV** native SwiftUI, **tvOS 26.6+**, Swift 5 (packages swift-tools 6.1)
- Produit : **Stremio + IPTV + Twitch + YouTube + YouTube Music**
- Packages locaux : `StremioKit`, `IPTVKit`, `TwitchKit`, `YouTubeKit`, `YouTubeMusicKit`, `AetherEngineFeatures` / `AetherEngineHeights`, `EnglobeDCore`
- `EnglobeDCore` : Shell/ContentPhase, pairing HTTP, IntroDB, live reconnect/stabilité, `PerformanceProfile`, aide Settings, Zap/EPG helpers — **pas** d’UI TV
- Settings UI : `Settings.swift` + `SettingsView+*.swift` ; ne pas regonfler un monolithe Settings
- Lecteur : AetherEngine ; skip IntroDB (`api.introdb.app`) si activé ; stabilité live via `LiveStabilityProfile`
- Strings UI via `L()` ; **ne pas** modifier `TV/Localization` / `scripts/localization` hors demande explicite

## Interdits

- Jellyfin (code, modèles, UI, settings, bridges, commentaires)
- Features non demandées : scoring streams, MultiView, VOD/séries Xtream, catch-up, favoris IPTV, rappels, Trakt
- Nouvelles dépendances inutiles
- Toucher Twitch (`TwitchKit`, `TwitchLiveView`, `TwitchChatOverlay`, `TwitchLinkView`, `TwitchItemBridge`) sauf compilation / crash demandé
- Logger des secrets (utiliser `AppLog`, qui redacte)

## Conventions code

- Taille cible des fichiers : **< ~500 lignes** (découper en `Type+*.swift` / helpers plutôt que monolithes)
- Dans les vues SwiftUI : **`.task(id:)` plutôt que `Task {}`** pour le travail lié au cycle de vie / identité
- **Pas de `UserDefaults` dans un `body`** (lire via cache / `Preferences` / invalidation hors rendu)

## Un prompt à la fois

- Exécuter **uniquement** le prompt demandé, puis **arrêter** et résumer
- 2 prompts max si suite directe (ex. 1.1→1.2) ; ne pas anticiper les phases suivantes
- Nouveau chat pour chaque phase majeure
- Après un gros diff ou dérive : nouveau chat
- Ne pas enchaîner le prompt suivant sans OK utilisateur

## Tests (sans Mac / sans Xcode app)

```bash
swift test --package-path Packages/EnglobeDCore
swift test --package-path Packages/YouTubeKit
swift test --package-path Packages/YouTubeMusicKit
swift test --package-path Packages/StremioKit
swift test --package-path Packages/IPTVKit
swift test --package-path Packages/TwitchKit
```

Build IPA (Mac) : `bash scripts/make-ipa.sh` (XcodeGen → `project.yml`). CI : GitHub Actions / Codemagic. Les preuves et gates de livraison sont dans `docs/validation.md`.

## Documentation

- `README.md` : vision produit et périmètre ; `docs/README.md` : index.
- `docs/validation.md` : seule source de vérité datée pour CI, commandes et recette device.
- `docs/youtube-roadmap-status.md` : état YouTube / Music **par capacité**, pas par numéro de lot.
- Les fiches `docs/youtube-lot*.md` sont des **archives historiques** ; ne pas les utiliser comme état courant.
- Toute évolution produit met à jour les documents concernés et vérifie les liens relatifs.

## Perf IPTV (critique)

Détail : `.cursor/rules/englobed-iptv-perf.mdc`.

- Pas d’EPG complet en mémoire UI ; listes fenêtrées (`LiveTVChannelUIWindow`) ; guide UIKit si catalogue massif
- Index O(1) + fingerprint ; SWR disque (TTL 6 h, plist) + **SQLite pages** (`IPTVIndexedCatalogStore`)
- **Ids** : SQL / service = locaux ; UI store = `providerId:local` — pont obligatoire `IPTVNamespacedID` (jamais servir des ids locaux à la grille)
- Zapping sur sous-ensembles bornés seulement
- Barrier connexions + rate-limit hôte ; parse M3U **en flux** hors MainActor
- Prefetch EPG viewport + backpressure ; concurrency bornée en Mode Allégé
- Images : `ImageFetchPolicy` (paliers ≤ 512 ; Allégé → 256)

## Fin de prompt

1. Fichiers modifiés/créés  
2. Tests ajoutés + résultat attendu `swift test`  
3. Non vérifié faute de compilation tvOS  
4. Risques restants  
