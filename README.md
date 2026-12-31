# EnglobeD

Client **Apple TV** (tvOS 26.6+) **natif SwiftUI** pour **Stremio + IPTV + Twitch + YouTube + YouTube Music**. Lecteur [AetherEngine](https://github.com/superuser404notfound/AetherEngine) **7.87.0**. **Plus de Jellyfin.**

Fork AGPL-3.0 de la partie `TV/` de [aiostreams-ios](https://github.com/wizaarddlabs/aiostreams-ios), sans serveur AIOStreams / Jellyfin.

**Documentation :** [index et guides](docs/README.md) · [Design System — fondations](docs/design-system-foundation.md) · [composants et cartographie](docs/design-system-components.md) · [état des validations](docs/validation.md) · [roadmap YouTube / Music](docs/youtube-roadmap-status.md) · captures [`docs/screenshots/`](docs/screenshots/).

> **État de référence de cette revue :** `main` au commit `c2d2045` et branche LOT 11 `vibe/lot-11-local-statistics-eeba1b`, le 27 décembre 2026. Les fonctionnalités ci-dessous décrivent ces révisions, pas une recette Apple TV. Les preuves datées, les commandes et les gates de livraison sont dans [docs/validation.md](docs/validation.md).
>
> **Convergence YouTube du 29 décembre 2026 :** la présentation Legacy/Roadmap est convergée statiquement sur la base `7eca4f4`, sans validation Swift/device acquise. Voir [le plan de convergence](docs/audits/youtube-convergence-plan.md) et [les limites de validation](docs/validation.md).

## Prérequis

- macOS + **Xcode 27+ avec un SDK permettant de cibler tvOS 26.6**, requis par `scripts/make-ipa.sh` ; Codemagic utilise Xcode `27.2`.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
- Pour Twitch / TMDB en local ou en CI : `TWITCH_CLIENT_ID` et `TMDB_BEARER_TOKEN`, jamais commités.
- Un clone avec l’historique Git complet pour calculer le build number, ou `BUILD_NUMBER` fourni explicitement.

## Build local — IPA pour sideload

**Build sideload uniquement** : `NSAllowsArbitraryLoads` est requis pour les hôtes IPTV / addons HTTP choisis par l’utilisateur ; cette configuration n’est pas destinée à l’App Store.

```bash
bash scripts/make-ipa.sh
# → build/EnglobeD.ipa
```

Le préfixe `bash` est intentionnel : le script versionné n’a pas le bit exécutable.

Bundle identifier (défaut `com.englobed.tv`) :

```bash
BUNDLE_ID=com.example.tv bash scripts/make-ipa.sh
```

Canaux hauteur TrueHD Atmos / DTS:X — licences brevet à la charge du distributeur :

```bash
HEIGHT_CHANNELS=on bash scripts/make-ipa.sh
```

Ouvrir le projet Xcode :

```bash
xcodegen generate
open EnglobeD.xcodeproj
```

Versions : tag `v0.1.0` → version `0.1.0`, build number = nombre de commits. `APP_VERSION`, `BUILD_NUMBER` et `RELEASE_TAG` permettent de piloter ce calcul en release.

## Périmètre produit

### Inclus

| Domaine | Contenu présent dans le code |
| --- | --- |
| **Stremio** | Connexion QR, addons / manifests, catalogues, recherche, calendrier, bibliothèque, continuer à regarder, next up, streams HTTP, sous-titres addons et sync library |
| **IPTV** | Multi-providers **Xtream / M3U**, live, guide EPG fenêtré, zapping borné, anti-ban, SWR catalogue, reconnexion et stabilité live |
| **Twitch** | Device Flow (QR), Following / Recommended / Trending / Categories, lecture live, choix de qualité et chat IRC |
| **YouTube** | Navigateur invité avec navigation Accueil / Abonnements / Explorer / Bibliothèque / Recherche, reprise et historique local unifié, recommandations liées à l’historique, « À regarder plus tard », recherche paginée avec suggestions/filtres/historique, chaînes et playlists, URL / ID, deep links, streams Stremio `ytId` / `externalUrl`, bande-annonces ; vitesse et pistes mémorisées, DVR optionnel et diagnostic ; rail Up next horizontal avec file prioritaire, Play next/Add to queue et compte à rebours annulable ; filtres « Not interested », chaînes et Shorts réversibles dans Settings ; plein écran AetherEngine |
| **YouTube Music** | Mode invité : accueil à en-tête unique (ancien en-tête derrière un réglage), Explorer, recherche filtrée, albums / playlists / artistes / mixes avec auteur, nombre de titres, durée totale, pochette de repli et pistes numérotées, favoris et playlists locales, albums / playlists / artistes enregistrés avec un rail dédié dans la Bibliothèque, statistiques locales Top titles / Top artists et mixes History / Favorites / artiste calculés à la demande, menu titre Play next / Add to queue / View artist, file persistée avec identité par occurrence accessible depuis l’en-tête, le mini-lecteur et « En lecture », transport groupé avec options dans un menu et ancien écran derrière « Legacy Now Playing », radio explicite rechargée à 5 titres restants avec file plafonnée à 100, prefetch opt-in, paroles LrcLib avec recherche manuelle et offset, mini-lecteur et « En lecture » |
| **Lecteur** | AetherEngine (HTTP), contrôles tvOS, skip IntroDB + chapitres, anime upscaling optionnel |
| **Compte / réglages** | Préférences locales, Mode Allégé, aide Settings, TMDB via QR, ordre / off des addons locaux et Top Shelf |

Guides détaillés : [YouTube](docs/youtube-link-player.md), [YouTube Music](docs/youtube-music.md), [données locales schéma 9](docs/youtube-local-data.md) et [clients de lecture](docs/youtube-playback-clients.md).

### Hors scope — non objectifs

- **Jellyfin** et tout bridge / UI / réglages associés.
- Party / Watch together, playlists serveur, People serveur, DemoMode, Remote Control Jellyfin et rappels Live.
- Torrents natifs (`infoHash` affiché grisé, non lisible), MultiView, scoring de streams et Trakt.
- VOD / séries Xtream, catch-up / replay IPTV et favoris IPTV.
- Clients iPhone / iPad : la cible produit est l’Apple TV.
- Téléchargements YouTube / Music, WebDAV, Navidrome, Last.fm et connecteurs associés : exclus par décision produit.

## Architecture

```text
TV/Sources              → app SwiftUI : Shell, sources, Player, Settings, pairing
Packages/StremioKit     → API Stremio, library, TMDB et classification YouTube
Packages/IPTVKit        → Xtream / M3U, XMLTV, anti-ban et catalogue indexé
Packages/TwitchKit      → Helix, Device Flow, HLS et chat IRC
Packages/YouTubeKit     → discovery InnerTube, URLs / IDs et résolution de flux
Packages/YouTubeMusicKit→ navigation Music, file, playlists, snapshot local et LrcLib
Packages/EnglobeDCore   → logique pure : Shell/ContentPhase, pairing, IntroDB,
                          deep links, live, PerformanceProfile, aide et helpers EPG
Packages/AetherEngineFeatures → AetherEngine 7.87.0 + Dolby Vision FEL curves
Packages/AetherEngineHeights  → même module + TrueHD / DTS:X si HEIGHT_CHANNELS=on
```

- **Modèle média découplé** : `MediaItem` et bridges Stremio / IPTV / Twitch / YouTube / Music, sans modèle serveur Jellyfin.
- **YouTube** : `YouTubeLinkView` / `YouTubeBrowserView` → `YouTubeStore` → `YouTubeKit` → `YouTubeItemBridge` → `PlayFlow` → `PlayerScreen` / AetherEngine. Le mode invité ne monte aucune page Stremio. Le transport InnerTube accepte un provider d’autorisation injectable, sans provider OAuth livré.
- **YouTube Music** : onglet Music → `MusicStore` → `YouTubeMusicKit` → `MusicItemBridge` (`youtube:video:`, type `MusicTrack`) → même `PlayFlow` / `SharedEngine`. `MusicPlaybackSession`, possédée par la racine, retient l’unique `PlayerModel` Music pour le mini-lecteur et `MusicNowPlayingView`.
- **Identité Music** : `videoID` identifie la vidéo, `queueEntryID` identifie une occurrence dans une file ou playlist. Les doublons ne sont donc pas confondus dans les listes, égalités, hashages et mutations.
- **Données locales YouTube / Music** : snapshot **schéma 9**, repository acteur, migrations v1→v9 avec conservation des snapshots précédents, stockage atomique relu dans `Caches` sur tvOS, lecture de secours des anciens snapshots `Application Support` et copie UserDefaults v2 bornée à 200 Kio pour les collections enregistrées, abonnements, playlists, favoris et Watch Later, avec repli de lecture de la v1. Les filtres « Not interested », chaînes et Shorts masqués sont réversibles dans Settings et persistés dans le snapshot, mais exclus de cette copie après purge. Le LOT 9 ajoute sur `main` un export/import JSON complet par QR sur le LAN, borné à 1 Mio, avec validation stricte et confirmation avant remplacement ; aucune synchronisation cloud. Sur la branche LOT 11, les statistiques sont dérivées à la demande sans nouveau champ ni migration ; leur effacement confirmé supprime uniquement l’historique Music et les favoris qui les alimentent.
- **Shell / SWR** : les onglets visités restent montés ; `ContentPhase` orchestre offline / loading / error / contenu déjà affiché.
- **Settings** : `Settings.swift` + pages `SettingsView+*.swift` ; préférences locales dans `Preferences.swift`.
- **IPTV** : providers fusionnés avec ids **`providerId:local`**, index O(1) + fingerprint, SWR disque TTL 6 h + pages SQLite, pont `IPTVNamespacedID`, fenêtre UI bornée, guide UIKit, EPG à la demande, zapping borné et parse M3U en flux hors MainActor.
- **IntroDB** : client / cache / validation dans `EnglobeDCore` ; pont player et diagnostics dans `TV/Sources/IntroDB.swift`.

### Pairing QR local

`LocalPairingServer` (TV) + `PairingHTTP` / `PairingAttemptLimiter` (`EnglobeDCore`) :

1. Port TCP éphémère et jeton session `k` à usage unique dans le QR `http://host:port/?k=…`.
2. GET du formulaire servi seulement avec un `k` valide.
3. `POST /save` en `application/x-www-form-urlencoded` ; jeton consommé après succès.
4. Fenêtre de **3 min**, max 4 connexions et idle 10 s. TMDB/IPTV conservent un corps de 8 KiB (requête ≤ 16 KiB) ; la route d’import YouTube dédiée accepte au maximum **1 Mio** de JSON, hors en-têtes multipart bornés.
5. Après 5 jetons invalides cumulés : `stop` + erreur.
6. Usages : **TMDB**, **IPTV** et, depuis le LOT 9 sur `main`, **export/import YouTube local**. Twitch utilise le **Device Flow** Helix, pas ce mini-serveur.
7. Le transfert YouTube utilise deux sessions à jeton unique : `GET /youtube-local-data/export` télécharge le snapshot schéma 9, puis `POST /youtube-local-data/import` reçoit un multipart strict. L’import est validé avant une confirmation sur l’Apple TV ; un fichier invalide n’écrit rien.

### Anti-ban IPTV

Implémenté dans `Packages/IPTVKit` et orchestré par `IPTVStore` / `PlayerScreen` :

- barrière de flux (`max_connections` Xtream, sinon 1), grâce de 1 s par défaut après fermeture, reprise max-connections après 3 s et attente bornée à l’ouverture ;
- appariement `beginPlayback(owner:)` / `endPlayback(owner:)` avec owner monotone, y compris si le moteur n’a jamais démarré ; transfert explicite sans double open pour fallback/reconnexion ;
- ouverture sur sélection confirmée seulement, jamais sur simple focus ;
- coupe-circuit provider sur 429 / 509 / 403 ou « max connections », avec `Retry-After` ou cooldown de 60 s ;
- zapping avec debounce de 400 ms et fermeture du flux courant avant le suivant ;
- rate-limit hôte, concurrence EPG bornée et session Xtream réutilisée.

## IPTV — notes de performance

Conçu pour des catalogues de plusieurs milliers à dizaines de milliers de chaînes sur Apple TV :

- **Fenêtre UI** : `LiveTVChannelUIWindow` (softCap **400**, page max **128**) ; au-delà, pages SQLite bornées plutôt qu’un `ForEach` sur tout le catalogue.
- **Ids** : SQLite / service = ids locaux ; store UI = **`providerId:local`**, avec `IPTVNamespacedID` dans les pages et compteurs.
- **Multi-provider** : les pages SQLite ne sont utilisées que pour un provider activé ; sinon, mémoire fusionnée namespacée, sans merge SQL cross-providers.
- Grille **LazyVGrid** et guide **UICollectionView** (`GuideUIKit*`) pour les catalogues massifs.
- Index **O(1)** et `IPTVCatalogContentFingerprint` pour éviter de republier un snapshot identique.
- Catalogue **SWR** : cache disque TTL **6 h**, contenu périmé servi pendant la revalidation, index SQLite aligné sur le fingerprint.
- Pas d’EPG complet en mémoire ou au démarrage : viewport, prefetch borné, backpressure et caches limités ; concurrence réduite en Mode Allégé.
- Zapping sur sous-ensembles bornés uniquement.
- Parse **M3U en flux** (`parse(contentsOf:)`, chunks 64 KiB), download vers fichier temporaire.
- Images : `ImageFetchPolicy`, paliers 64/128/256/**512**, cache négatif, max 4 requêtes/hôte ; Mode Allégé → **256 px**.
- Live : `LiveReconnectPolicy` et `LiveStabilityProfile` (`fast` / `balanced` / `stable`).

Détail contributeur : [règle IPTV](.cursor/rules/englobed-iptv-perf.mdc).

## Sécurité et confidentialité

- Credentials **IPTV** : Keychain / store dédié ; pas de log des secrets en clair (`AppLog` redacte).
- **TMDB** : `TMDB_BEARER_TOKEN` injecté au build, override possible via QR / Keychain.
- **Twitch** : `TWITCH_CLIENT_ID` injecté au build ; tokens hors dépôt.
- **YouTube / Music** : pas de cookie, token OAuth ou credential dans les snapshots ; URLs de flux, en-têtes, `visitorData` et diagnostics bruts exclus des données persistées documentées.
- **UpdateCheck** : `https://github.com/Helky-1/Englobed/releases/latest`.
- Aucun secret de signature dans le dépôt ; IPA à signer avec Signulous ou un outil de sideload équivalent.
- **ATS** : `NSAllowsArbitraryLoads` conservé volontairement pour IPTV / addons / pairing LAN — **sideload uniquement**.

## Build, tests et CI

### Tests locaux

```bash
swift test --package-path Packages/EnglobeDCore
swift test --package-path Packages/YouTubeKit
swift test --package-path Packages/YouTubeMusicKit
swift test --package-path Packages/StremioKit
swift test --package-path Packages/IPTVKit
swift test --package-path Packages/TwitchKit

# Mêmes six suites que les trois CI, avec logs dans build/test-reports/
bash scripts/test-packages.sh

python3 scripts/localization/build.py --check-youtube
python3 -m json.tool scripts/localization/tv-strings.json >/dev/null
git -c core.whitespace=cr-at-eol diff --check
```

### Voies de build

| Voie | Couverture réelle |
| --- | --- |
| Local | `xcodegen generate` puis `bash scripts/make-ipa.sh` → `build/EnglobeD.ipa` |
| **GitHub Actions** | Workflow manuel `Build IPA` (`workflow_dispatch`) sur runner `xcode-27` : parité de localisation, **six suites Swift**, IPA, SHA-256, manifeste toolchain et rapports de tests ; attachement à une release sur tag `v*` |
| **Bitrise** | Workflow manuel `build_ipa` : parité de localisation, **six suites Swift**, puis ZIP `EnglobeD-unsigned.zip` contenant l’IPA, son SHA-256, le manifeste toolchain et les rapports de tests |
| **Codemagic** | Workflow manuel `englobed-tvos`, Xcode 27.2, groupe de secrets `englobed` : parité de localisation, **six suites Swift**, puis IPA, SHA-256, manifeste toolchain et rapports de tests |
| Signature | Signulous ou équivalent hors CI ; compilation sans certificat Apple et signature ad hoc technique conservée pour les entitlements ; aucun certificat ou provisioning profile dans le dépôt |

Le dernier succès CI et sa portée exacte sont consignés dans [docs/validation.md](docs/validation.md). Un succès sur un ancien SHA ne valide pas les commits postérieurs.

## Limites connues

- Pas de lecture **torrent** native sur Apple TV.
- **YouTube** : mode invité, données locales sans compte Google ni synchronisation ; export/import QR local sur `main` au LOT 9, limité au schéma 9 courant et à 1 Mio. Explore utilise des recherches catégorielles et le fallback Popular, pas l’ancien `FEtrending`. Pas de commentaires, chapitres YouTube, player Shorts vertical, chat des directs, onglets chaîne complets ou 4K/HDR validée. SponsorBlock est **partiel sur `main` depuis le LOT 10** : modes par catégorie pour les huit catégories modélisées, manuel ou automatique, désactivé par défaut ; DeArrow reste **bloqué R4** sans fixture réelle anonymisée. API InnerTube non officielle et URLs temporaires à revalider sur device.
- **YouTube Music** : pas de likés / historique cloud, téléchargements, WebDAV / Navidrome, Party mode ou Last.fm. Radio explicite rechargée avec file de 100 titres et déduplication de session ; pas de gapless / crossfade. Égaliseur, normalisation et skip-silence non validés. Lecture `audioOnly`, y compris au premier plan.
- **Données locales YouTube / Music** : tvOS peut purger `Caches` lorsque l’espace manque. Les collections enregistrées, abonnements, playlists, favoris et Watch Later sont recopiés dans UserDefaults (200 Kio maximum, éviction par priorité documentée) ; l’historique, la file et les autres données présentes uniquement dans ce cache peuvent alors être perdus, sans synchronisation cloud.
- **Mini-lecteur Music** : intégré au shell et aux couvertures `PlayFlow` qui appliquent `musicMiniPlayerOverlay(openQueue:)` (choix de version, player et collection YouTube), avec visibilité conditionnée par `YouTubeMusicPlaybackSessionPolicy`. La file est aussi accessible depuis le mini-lecteur, avec retour du focus à la fermeture. Il n’est pas garanti sur toutes les autres feuilles / covers ; « En lecture » le masque pendant sa présentation.
- **Twitch** : lecture live uniquement via les proxys community ou personnalisés ; aucun fallback direct VOD-delay / Usher. Les anciennes préférences anti-pub sont conservées pour compatibilité mais ne sélectionnent plus de chemin direct.
- **IPTV** : live uniquement — pas de replay / catch-up / VOD Xtream / favoris IPTV.
- Un seul lecteur plein écran, pas de MultiView.
- **TMDB** : les ids non-IMDb (`kitsu:`, `mal:`, …) restent sur les métadonnées addon.
- Préférences lecteur / UI locales à l’Apple TV, sans sync « serveur » Jellyfin.

La roadmap et les priorités associées sont dans [docs/youtube-roadmap-status.md](docs/youtube-roadmap-status.md).

## Licence

AGPL-3.0 (`LICENSE`) — fork de la partie `TV/` de [aiostreams-ios](https://github.com/wizaarddlabs/aiostreams-ios), crédit upstream conservé ; l’app n’embarque plus de serveur / client AIOStreams.

| Composant | Licence |
| --- | --- |
| EnglobeD (app TV) | AGPL-3.0 |
| AetherEngine | LGPL-3.0 |
| FFmpeg | LGPL-2.1+ |
| libdovi, Anime4K (Copyright (c) 2019-2021 bloc97) | MIT |
| Police Inter | SIL Open Font License (`TV/Fonts/OFL.txt`) |

**Non affilié** à Stremio, Twitch, YouTube / Google, AIOStreams ou AetherEngine.
