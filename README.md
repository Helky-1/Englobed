# EnglobeD

Client **Apple TV** (tvOS 18+) **natif SwiftUI** pour **Stremio + IPTV + Twitch**. Lecteur [AetherEngine](https://github.com/superuser404notfound/AetherEngine) 7.70.0. **Plus de Jellyfin.**

Fork AGPL-3.0 de la partie `TV/` de [aiostreams-ios](https://github.com/wizaarddlabs/aiostreams-ios) — sans serveur AIOStreams / Jellyfin.

Captures : [`docs/screenshots/`](docs/screenshots/) · détail packages : [`Packages/`](Packages/).

## Prérequis

- macOS + **Xcode 27+** (toolchain AetherEngine 7.70 ; CI Codemagic `27.2`)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- Pour Twitch en local / CI : variable d’environnement `TWITCH_CLIENT_ID` (jamais commitée)

## Build local (IPA non signée)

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
| **IPTV** | Multi-providers **Xtream / M3U**, live, guide EPG fenêtré, zapping borné, anti-ban (barrier + rate limit) |
| **Twitch** | Device Flow (QR), Following / Recommended / Trending / Categories, lecture live, choix de qualité, chat IRC |
| **Lecteur** | AetherEngine (HTTP), contrôles tvOS, skip chapitres / segments optionnels, anime upscaling optionnel |
| **Compte / réglages** | Prefs locales, TMDB (affichage FR via QR), ordre / off addons locaux, Top Shelf |

### Hors scope (non objectifs)

- **Jellyfin** et tout bridge / UI / settings associés
- Party / Watch together, playlists serveur, People serveur, DemoMode, Remote Control Jellyfin, rappels Live
- Torrents natifs (infoHash affiché grisé, non lisible)
- VOD / séries Xtream, catch-up / replay IPTV, favoris IPTV
- MultiView, IntroDB, scoring de streams, Trakt
- Clients iPhone / iPad (cible TV uniquement)

## Architecture

```
TV/Sources          → app SwiftUI (Shell, Stremio UI, Live TV, Twitch, Player, Settings, pairing)
Packages/StremioKit → API Stremio (auth, addons, catalog, streams, library, TMDB client)
Packages/IPTVKit    → Xtream / M3U, parsers, EPG XMLTV, anti-ban, catalogue indexé
Packages/TwitchKit  → Helix, Device Flow, HLS, chat IRC
Packages/AetherEngineFeatures  → re-export AetherEngine 7.70.0 (+ Dolby Vision FEL curves)
Packages/AetherEngineHeights   → même module + TrueHD / DTS:X height (HEIGHT_CHANNELS=on)
```

- **Modèle média découplé** : `MediaItem` / bridges Stremio·IPTV·Twitch — plus de `JellyfinClient` ni de modèle serveur Jellyfin.
- **IPTV** : plusieurs providers fusionnés (ids préfixés), index O(1) par id / catégorie, UI virtualisée (`LazyVStack`), EPG à la demande (viewport + caches bornés), zapping sur workspace ≤ 400 ids, barrier de connexions réelle, parse M3U hors MainActor.

## État fonctionnel

| Domaine | État |
| --- | --- |
| **Stremio** — QR / Keychain, addons, Accueil / Découvrir / recherche / Calendrier / fiche | OK |
| **Stremio** — catalogues paginés, bibliothèque, CW, next up, sync `libraryItem` | OK |
| **Stremio** — streams HTTP + sous-titres addons ; torrents grisés | OK |
| **Stremio** — fin d’épisode → retour fiche (auto-next optionnel, off par défaut) | OK |
| **IPTV** — multi-providers Xtream / M3U, grille now/next, guide EPG, zapping | OK |
| **IPTV** — indexation, virtualisation, EPG viewport, barrier, parser M3U async | OK |
| **Twitch** — live, chat, qualités (dont 1440p si fourni) | OK |
| **Player** — AetherEngine, contrôles, anime upscaling (réglage) | OK |
| **Compte** — pairing TMDB / IPTV / Twitch (PIN session, timeout 3 min) | OK |
| **CI** — tests StremioKit + IPTVKit (+ TwitchKit sur GHA), IPA non signée | OK |
| **UpdateCheck** — `Helky-1/Englobed` releases/latest | OK |

## IPTV — notes performance

Conçu pour des catalogues de **plusieurs milliers à dizaines de milliers** de chaînes sur Apple TV (mémoire limitée) :

- Listes / guide : **LazyVStack** + ids uniquement au rendu (pas de copie d’objets chaîne à chaque body)
- Index **O(1)** `id → chaîne` et `catégorie → [id]`
- **Pas** d’EPG complet en mémoire ni au démarrage ; prefetch viewport + backpressure ; caches bornés (ex. ≤ 400 chaînes EPG, ≤ 16 programmes / chaîne)
- Zapping sur **sous-ensembles bornés** (catégorie / récents / fenêtre), jamais « toutes les chaînes » non plafonnées
- **Barrier** de connexions (ouverture sur sélection confirmée seulement) + rate-limit hôte
- Parse **M3U** via `parseAsync` (`Task.detached`), hors MainActor

## Sécurité

- **Pairing local** (`LocalPairingServer`) : port éphémère, jeton session (`k`) à usage unique dans le QR, `POST /save` refusé sans jeton valide, fenêtre **3 min**, corps borné — pas d’écoute ouverte sans validation
- Credentials **IPTV / TMDB** : Keychain / store dédié ; pas de log des secrets en clair
- **Twitch** : `TWITCH_CLIENT_ID` injecté au build (Info.plist) ; tokens hors dépôt
- **UpdateCheck** pointe vers `https://github.com/Helky-1/Englobed/releases/latest`
- Aucun secret de signature dans le dépôt ; IPA **non signée** → Signulous / outil de sideload

## Build & CI

| Voie | Détail |
| --- | --- |
| Local | `xcodegen generate` · `scripts/make-ipa.sh` → `build/EnglobeD.ipa` |
| **GitHub Actions** | workflow `Build IPA` → artefact `EnglobeD-tvOS-ipa` ; `swift test` StremioKit, IPTVKit, TwitchKit |
| **Codemagic** | `codemagic.yaml` workflow `englobed-tvos` ; groupe secrets `englobed` (`TWITCH_CLIENT_ID`) |
| Signature | **Signulous** (ou équivalent) hors CI — pas de certificats dans le repo |

Tests packages sans Xcode app :

```bash
swift test --package-path Packages/StremioKit
swift test --package-path Packages/IPTVKit
swift test --package-path Packages/TwitchKit
```

## Limites connues

- Pas de lecture **torrent** native sur Apple TV (`infoHash` affiché, non jouable)
- `externalUrl` / `ytId` ignorés pour la lecture principale
- IPTV : **live uniquement** — pas de replay / catch-up / VOD Xtream / favoris IPTV
- Un seul lecteur plein écran (pas de MultiView)
- TMDB : ids non-IMDb (`kitsu:`, `mal:`, …) restent sur les métadonnées addon
- Prefs lecteur / UI : **locales** à l’Apple TV (plus de sync « serveur » Jellyfin)
- Push GitHub / artefacts : `gh auth login` requis sur la machine de release

## Licence

AGPL-3.0 (`LICENSE`). AetherEngine LGPL-3.0, FFmpeg LGPL-2.1+, libdovi / Anime4K MIT, police Inter SIL OFL (`TV/Fonts/OFL.txt`).

**Non affilié** à Stremio, Twitch, AetherEngine ou AIOStreams.
