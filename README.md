# EnglobeD

Client **Apple TV** (tvOS 18+) **natif SwiftUI** pour **Stremio + IPTV + Twitch + YouTube + YouTube Music**. Lecteur [AetherEngine](https://github.com/superuser404notfound/AetherEngine) 7.85.0. **Plus de Jellyfin.**

Fork AGPL-3.0 de la partie `TV/` de [aiostreams-ios](https://github.com/wizaarddlabs/aiostreams-ios) — sans serveur AIOStreams / Jellyfin.

Captures : [`docs/screenshots/`](docs/screenshots/) · détail packages : [`Packages/`](Packages/).

## Prérequis

- macOS + **Xcode 27+** (toolchain AetherEngine 7.70 ; CI Codemagic `27.2`)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- Pour Twitch / TMDB en local / CI : `TWITCH_CLIENT_ID` et `TMDB_BEARER_TOKEN` (jamais commités)

## Build local (IPA non signée)

**Build sideload uniquement** — `NSAllowsArbitraryLoads` est requis (hôtes IPTV / addons HTTP libres) ; pas destiné à l’App Store.

```bash
scripts/make-ipa.sh
# → build/EnglobeD.ipa
```

Bundle identifier (défaut `com.englobed.tv`) :

```bash
BUNDLE_ID=com.example.tv scripts/make-ipa.sh
```

Canaux hauteur TrueHD Atmos / DTS:X (licences brevet à la charge du distributeur) :

```bash
HEIGHT_CHANNELS=on scripts/make-ipa.sh
```

Ouvrir le projet Xcode :

```bash
xcodegen generate
open EnglobeD.xcodeproj
```

## Périmètre produit

### Inclus

| Domaine | Contenu |
| --- | --- |
| **Stremio** | Connexion QR, addons / manifests, catalogues, recherche, calendrier, bibliothèque, continuer à regarder, next up, streams HTTP, sous-titres addons, sync library |
| **IPTV** | Multi-providers **Xtream / M3U**, live, guide EPG fenêtré, zapping borné, anti-ban, SWR catalogue, reconnexion / stabilité live |
| **Twitch** | Device Flow (QR), Following / Recommended / Trending / Categories, lecture live, choix de qualité, chat IRC |
| **YouTube** | Navigateur invité : reprise et historique local unifié, abonnements locaux et nouveautés des chaînes, « À regarder plus tard », Explore, recherche paginée avec suggestions/filtres/historique, chaînes et playlists, URL / ID, deep links, streams Stremio `ytId` / `externalUrl`, bande-annonces ; plein écran AetherEngine. Lot 6 partiel : vitesse et pistes mémorisées, DVR YouTube optionnel, fiche enrichie — validation device requise |
| **YouTube Music** | Mode invité : accueil, explorer (humeurs/genres, nouveautés, charts), recherche filtrée, pages album/playlist/artiste, file d'attente « up next » + radio auto, paroles LrcLib ; lecture via le même player. Lot 7 partiel : file, mini-lecteur « Shell + destinations Music » et écran « En lecture » écrits statiquement, recette différée — radio infinie et gapless reportés ([docs](docs/youtube-music.md), [lot 7](docs/youtube-lot7-now-playing.md)) |
| **Lecteur** | AetherEngine (HTTP), contrôles tvOS, skip IntroDB + chapitres, anime upscaling optionnel |
| **Compte / réglages** | Prefs locales, Mode Allégé, aide Settings, TMDB (affichage FR via QR), ordre / off addons locaux, Top Shelf |

### Hors scope (non objectifs)

- **Jellyfin** et tout bridge / UI / settings associés
- Party / Watch together, playlists serveur, People serveur, DemoMode, Remote Control Jellyfin, rappels Live
- Torrents natifs (infoHash affiché grisé, non lisible)
- VOD / séries Xtream, catch-up / replay IPTV, favoris IPTV
- MultiView, scoring de streams, Trakt
- Clients iPhone / iPad (cible TV uniquement)

## Architecture

```
TV/Sources          → app SwiftUI (Shell, Stremio UI, Live TV, Twitch, Player, Settings, pairing)
Packages/StremioKit → API Stremio (auth, addons, catalog, streams, library, TMDB client)
Packages/IPTVKit    → Xtream / M3U, parsers, EPG XMLTV, anti-ban, catalogue indexé
Packages/TwitchKit  → Helix, Device Flow, HLS, chat IRC
Packages/YouTubeKit → parsing d’URLs / IDs et résolution InnerTube isolée, sans UI ni OAuth
Packages/YouTubeMusicKit → navigateur YouTube Music invité (InnerTube WEB_REMIX : browse / search / next),
                        paroles LrcLib ; réutilise YouTubeKit pour les flux, sans UI ni OAuth
Packages/EnglobeDCore → logique pure testable : Shell/menu, ContentPhase (SWR), pairing HTTP,
                        IntroDB (api.introdb.app), deep links, live reconnect / stabilité,
                        PerformanceProfile (Mode Allégé), aide Settings, ZapPhase, EPGRowState
Packages/AetherEngineFeatures  → re-export AetherEngine 7.85.0 (+ Dolby Vision FEL curves)
Packages/AetherEngineHeights   → même module + TrueHD / DTS:X height (HEIGHT_CHANNELS=on)
```

- **Modèle média découplé** : `MediaItem` / bridges Stremio·IPTV·Twitch·YouTube — plus de `JellyfinClient` ni de modèle serveur Jellyfin.
- **YouTube** : `YouTubeLinkView` → `YouTubeBrowserView` / `YouTubeStore` → `YouTubeKit` → `YouTubeItemBridge` → `PlayFlow` → `PlayerScreen` / AetherEngine. Le mode invité ne monte aucune page Stremio ; les détails et limites sont dans [`docs/youtube-link-player.md`](docs/youtube-link-player.md). Le transport InnerTube accepte un provider d’autorisation injectable pour une future connexion Google, sans OAuth dans ce changement.
- **YouTube Music** : onglet Music → `MusicStore` → `YouTubeMusicKit` → `MusicItemBridge` (id `youtube:video:`, type `MusicTrack`) → même `PlayFlow` / `SharedEngine`. `MusicPlaybackSession`, possédée par la racine de l’app, retient l’unique `PlayerModel` Music pour le mini-lecteur et `MusicNowPlayingView`. `PlayRequest.isMusicPlayback` n'active que le « up next » de la file (`LiveStartupPlan.loadExtras`) — pas d'IntroDB ni d'écriture bibliothèque. Détails et recette différée : [`docs/youtube-music.md`](docs/youtube-music.md), [`docs/youtube-lot7-now-playing.md`](docs/youtube-lot7-now-playing.md).
- **Données locales YouTube / Music** : snapshot schéma 3, repository acteur, migrations v1/v2 → v3 sans suppression des snapshots précédents, abonnements locaux, historique unifié, « À regarder plus tard », historique de recherche, préférences de lecture YouTube et persistance technique de la file. Stockage atomique relu hors `Caches` ; import téléphone/QR reporté par décision produit. Inventaire et limites : [`docs/youtube-local-data.md`](docs/youtube-local-data.md) ; périmètre partiel et recette du lot 6 : [`docs/youtube-lot6.md`](docs/youtube-lot6.md).
- **Shell / SWR** : onglets visités restent montés ; `ContentPhase` (`EnglobeDCore`) orchestre offline / loading / error / contenu déjà affiché (Home, Discover, Live, Detail).
- **Settings** : shell dans `Settings.swift` + pages `SettingsView+*.swift` (`SettingsPage`, chrome + panneau d’aide focus) ; prefs locales dans `Preferences.swift` (Mode Allégé, stabilité du direct IPTV).
- **IPTV** : plusieurs providers fusionnés (ids **`providerId:local`**), index O(1) + fingerprint (skip apply si inchangé), catalogue **SWR** disque (TTL 6 h, plist) + **SQLite indexé** (`IPTVIndexedCatalogStore`) pour pages UI, pont **`IPTVNamespacedID`** (SQL local ↔ store namespacé), fenêtre UI bornée (`LiveTVChannelUIWindow`, softCap 400), grille SwiftUI + **guide UIKit** (`GuideUIKitChannelList`), EPG à la demande (viewport + caches bornés), zapping borné, barrier, parse M3U **en flux** hors MainActor, reconnexion / stabilité live.
- **IntroDB** : client / cache / validation dans `EnglobeDCore` ; pont player + diagnostics dans `TV/Sources/IntroDB.swift`.

### Pairing (QR local)

`LocalPairingServer` (TV) + `PairingHTTP` / `PairingAttemptLimiter` (`EnglobeDCore`) :

1. Port TCP **éphémère** (OS) + jeton session `k` (6 car.) à usage unique dans le QR `http://host:port/?k=…`
2. GET formulaire servi seulement avec un `k` valide (jamais injecté depuis le serveur)
3. `POST /save` : `application/x-www-form-urlencoded`, `k` valide ; jeton consommé après succès
4. Fenêtre **3 min**, puis `stop` ; corps borné (8 KiB / requête ≤ 16 KiB) ; max 4 connexions ; idle 10 s
5. Après 5 jetons invalides cumulés → `stop` + erreur
6. Usages : **TMDB**, **IPTV** (credentials) ; Twitch utilise le **Device Flow** Helix (QR officiel Twitch), pas ce mini-serveur

### Anti-ban IPTV

Implémenté dans `Packages/IPTVKit` (`AntiBan.swift`) + orchestration `IPTVStore` / `PlayerScreen`, verrouillé par tests CI :

- **Barrière** : plafond de flux (`max_connections` Xtream, sinon 1) ; `close()` / `endPlayback()` laisse une **grâce** (~3 s) car les panels gardent souvent la connexion
- **Attente** : `beginPlayback` attend jusqu’à ~8 s qu’un créneau en grâce se libère (sommeils annulables) plutôt que d’échouer tout de suite
- **Cycle de vie** : `makePlayRequest` appelle `beginPlayback` ; `PlayerModel.stop` / dismiss erreur / Back libèrent via `endPlayback` même si le moteur n’a jamais démarré
- **Triggers** : seule une sélection confirmée ouvre un flux (`focusOrHover` refusé)
- **Coupe-circuit** par provider : 429 / 509 / 403 ou « max connections » → cooldown (`Retry-After` ou 60 s)
- **Zapping** : debounce 400 ms + fermer le flux courant **avant** d’ouvrir le suivant
- Rate-limit hôte (~0,35 s), EPG gate (concurrence bornée), session Xtream réutilisée

## État fonctionnel

| Domaine | État |
| --- | --- |
| **Stremio** — QR / Keychain, addons, Accueil / Découvrir / recherche / Calendrier / fiche | OK |
| **Stremio** — catalogues paginés, bibliothèque, CW, next up, sync `libraryItem` | OK |
| **Stremio** — streams HTTP + sous-titres addons ; torrents grisés | OK |
| **Stremio** — fin d’épisode → retour fiche (auto-next optionnel, off par défaut) | OK |
| **IPTV** — multi-providers Xtream / M3U, grille now/next, guide EPG (UIKit), zapping | OK |
| **IPTV** — SWR disque + SQLite pages, fenêtre UI, ids namespacés, EPG viewport, barrier | OK |
| **IPTV** — reconnexion mid-stream, stabilité du direct, états rangée EPG | OK |
| **UI** — Mode Allégé (`PerformanceProfile`), aide Settings au focus | OK |
| **Twitch** — live, chat, qualités (dont 1440p si fourni) | OK |
| **Player** — AetherEngine, contrôles, anime upscaling (réglage) | OK |
| **Compte** — pairing TMDB / IPTV / Twitch (PIN session, timeout 3 min) | OK |
| **CI** — tests EnglobeDCore + YouTubeKit + StremioKit + IPTVKit + TwitchKit, IPA non signée | Configurée ; run CI requis |
| **YouTube** — navigateur invité Home / Explore / Recherche, collections paginées, deep links et streams Stremio | Implémenté ; validation Xcode / Apple TV requise |
| **YouTube** — lot 6 partiel : schéma 3, vitesse/pistes mémorisés, DVR optionnel et fiche enrichie | Code et tests ajoutés ; compilation, tests Swift et validation Apple TV non exécutés |
| **YouTube Music** — invité : accueil, explorer, recherche, collections, file + radio, paroles LrcLib | Implémenté ; tests package et validation Xcode / Apple TV requis |
| **YouTube Music** — lot 7 partiel : file `current` / `upNext` / `history`, mini-lecteur Shell + destinations Music et « En lecture » | **Implémenté statiquement, recette différée** ; compilation, tests Swift et validation Apple TV non exécutés ; autres covers/feuilles sans mini visible, radio infinie et gapless reportés |
| **UpdateCheck** — `Helky-1/Englobed` releases/latest | OK |

## IPTV — notes performance

Conçu pour des catalogues de **plusieurs milliers à dizaines de milliers** de chaînes sur Apple TV (mémoire limitée) :

- **Fenêtre UI** : `LiveTVChannelUIWindow` (softCap **400**, page max **128**) — au-delà, pages SQLite (`IPTVIndexedCatalogStore`) plutôt qu’un `ForEach` sur tout le catalogue
- **Ids** : snapshot SQLite / service = ids **locaux** ; store UI = **`providerId:local`** — toujours passer par `IPTVNamespacedID` (local ↔ global) dans `IPTVStore` paging / counts
- Grille Live : **LazyVGrid** + ids de la fenêtre ; guide : **UICollectionView** (`GuideUIKit*`) pour catalogues massifs
- Index **O(1)** `id → chaîne` et `catégorie → [id]` ; `IPTVCatalogContentFingerprint` évite de re-publier un snapshot identique
- Catalogue **SWR** : cache disque TTL **6 h** (codec plist) ; périmé → contenu servi + revalidation fond ; index SQLite aligné sur le fingerprint
- **Pas** d’EPG complet en mémoire ni au démarrage ; prefetch viewport (+ scroll) + backpressure ; caches bornés (ex. ≤ 400 chaînes EPG, ≤ 16 programmes / chaîne) ; concurrency EPG plafonnée en Mode Allégé
- Zapping sur **sous-ensembles bornés** (catégorie / récents / fenêtre), jamais « toutes les chaînes » non plafonnées
- **Barrier** de connexions (ouverture sur sélection confirmée seulement) + rate-limit hôte
- Parse **M3U en flux** (`parse(contentsOf:)`, chunks 64 KiB) hors MainActor ; download → fichier temp (pas de playlist entière en `String`)
- Images : `ImageFetchPolicy` — paliers 64/128/256/**512**, cache négatif, max 4 requêtes/hôte ; Mode Allégé → plafond **256** px ; logos via `IPTVLogoURL` + prefetch viewport
- Live : `LiveReconnectPolicy` (reprise sans `endPlayback` tant que retry) ; `LiveStabilityProfile` (`fast` / `balanced` / `stable`)

## Sécurité

- Voir **Pairing (QR local)** et **Anti-ban IPTV** ci-dessus
- Credentials **IPTV** : Keychain / store dédié ; pas de log des secrets en clair (`AppLog` redacte)
- **TMDB** : `TMDB_BEARER_TOKEN` injecté au build (Info.plist) ; override possible via QR / Keychain
- **Twitch** : `TWITCH_CLIENT_ID` injecté au build (Info.plist) ; tokens hors dépôt
- **UpdateCheck** pointe vers `https://github.com/Helky-1/Englobed/releases/latest`
- Aucun secret de signature dans le dépôt ; IPA **non signée** → Signulous / outil de sideload
- **ATS** : `NSAllowsArbitraryLoads` conservé volontairement (hôtes IPTV / addons / pairing LAN) — **build sideload uniquement** (voir `project.yml`)

## Build & CI

| Voie | Détail |
| --- | --- |
| Local | `xcodegen generate` · `scripts/make-ipa.sh` → `build/EnglobeD.ipa` |
| **GitHub Actions** | workflow `Build IPA` → artefact `EnglobeD-tvOS-ipa` ; `swift test` EnglobeDCore, YouTubeKit, YouTubeMusicKit, StremioKit, IPTVKit, TwitchKit |
| **Codemagic** | `codemagic.yaml` workflow `englobed-tvos` ; groupe secrets `englobed` (`TWITCH_CLIENT_ID`, `TMDB_BEARER_TOKEN`) |
| Signature | **Signulous** (ou équivalent) hors CI — pas de certificats dans le repo |

Tests packages sans Xcode app :

```bash
swift test --package-path Packages/EnglobeDCore
swift test --package-path Packages/YouTubeKit
swift test --package-path Packages/YouTubeMusicKit
swift test --package-path Packages/StremioKit
swift test --package-path Packages/IPTVKit
swift test --package-path Packages/TwitchKit
```

## Limites connues

- Pas de lecture **torrent** native sur Apple TV (`infoHash` affiché, non jouable)
- YouTube : abonnements, historique et « À regarder plus tard » uniquement locaux, sans compte Google ni synchronisation ; import téléphone/QR reporté ; Explore utilise des recherches catégorielles et le fallback Popular, pas les anciennes tendances `FEtrending` ; Shorts découverts via recherche sans player vertical dédié ; pas de commentaires, SponsorBlock, DeArrow, chapitres YouTube, chat des directs, onglets chaîne complets ou 4K/HDR. Le lot 6 livré est **partiel** : vitesse/pistes/DVR et fiche sont écrits mais non compilés ni validés sur Apple TV dans l’environnement de développement ; voir [`docs/youtube-lot6.md`](docs/youtube-lot6.md). « Up next » utilise les recommandations YouTube (endpoint `next` www.youtube.com) ; API InnerTube non officielle et URLs temporaires à valider sur Apple TV
- YouTube Music : mode invité uniquement (pas de bibliothèque perso / likés ou historique cloud) ; historique de lecture local unifié avec YouTube ; paroles synchronisées via LrcLib dans le player et « En lecture » ; pas de downloads, WebDAV/Navidrome, Party mode, Last.fm ni égaliseur ; API InnerTube non officielle à revalider sur device. Le lot 7 mini-lecteur/« En lecture » est **implémenté statiquement, recette différée** : mini visible dans le shell et les destinations Music, audio conservé sur les covers/feuilles sans nouvelle lecture mais mini masqué, Music ou non Music ; radio infinie et gapless reportés ([détail](docs/youtube-lot7-now-playing.md))
- IPTV : **live uniquement** — pas de replay / catch-up / VOD Xtream / favoris IPTV
- Un seul lecteur plein écran (pas de MultiView)
- TMDB : ids non-IMDb (`kitsu:`, `mal:`, …) restent sur les métadonnées addon
- Prefs lecteur / UI : **locales** à l’Apple TV (plus de sync « serveur » Jellyfin)
- Push GitHub / artefacts : `gh auth login` requis sur la machine de release

## Licence

AGPL-3.0 (`LICENSE`) — fork de la partie `TV/` de [aiostreams-ios](https://github.com/wizaarddlabs/aiostreams-ios) (crédit upstream conservé ; l’app **n’embarque plus** de serveur / client AIOStreams).

| Composant | Licence |
| --- | --- |
| EnglobeD (app TV) | AGPL-3.0 |
| AetherEngine | LGPL-3.0 |
| FFmpeg | LGPL-2.1+ |
| libdovi, Anime4K (Copyright (c) 2019-2021 bloc97) | MIT |
| Police Inter | SIL Open Font License (`TV/Fonts/OFL.txt`) |

**Non affilié** à Stremio, Twitch, YouTube / Google, AIOStreams ou AetherEngine.
