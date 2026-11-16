# EnglobeD

App **Apple TV** (tvOS) native SwiftUI, branchée sur un compte **Stremio** (addons, catalogues, streams, sous-titres, bibliothèque). Lecteur [AetherEngine](https://github.com/superuser404notfound/AetherEngine) 7.69.0.

Fork AGPL-3.0 de la partie `TV/` de [aiostreams-ios](https://github.com/wizaarddlabs/aiostreams-ios).

## Prérequis

- macOS + Xcode 26+ (ou build CI)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

## Build local (IPA non signée)

```bash
scripts/make-ipa.sh
# → build/EnglobeD.ipa
```

Bundle identifier (défaut `com.englobed.tv`) :

```bash
BUNDLE_ID=com.example.tv scripts/make-ipa.sh
```

```bash
xcodegen generate
open EnglobeD.xcodeproj
```

## CI

- **GitHub Actions** : `Build IPA` → artefact `EnglobeD-tvOS-ipa` + tests `StremioKit`
- **Codemagic** : `codemagic.yaml` (`englobed-tvos`)

Signature ensuite avec **Signulous**. Aucun secret dans le dépôt.

## État fonctionnel

| Domaine | État |
| --- | --- |
| Connexion Stremio (QR, Keychain) | OK |
| Import addons + manifests | OK |
| Accueil / Découvrir / recherche / Calendrier / fiche | OK |
| Voir tout (catalogue paginé `skip`) | OK |
| Bibliothèque Stremio (rangée Accueil) | OK |
| Streams HTTP + AetherEngine | OK |
| Fin d’épisode → retour fiche (pas d’auto-next) | OK (auto-next optionnel, off par défaut) |
| bingeGroup si auto-next activé | OK |
| Auto-play première version (Stremio) | OK |
| Addons : ordre / désactivation locaux | OK |
| Torrents (infoHash) | Affichés grisés, non lisibles |
| Sous-titres addons (post-start) | OK |
| Audio FR préféré, pas de sous-titres par défaut | OK |
| Continuer à regarder + sync `libraryItem` | OK |
| Fiche : vu / bibliothèque (cœur) via sync | OK |
| Top Shelf | OK |
| Anime upscaling (réglages) | OK |
| TMDB FR (affichage, jeton via QR) | OK |
| Live TV IPTV | OK — Xtream / M3U, grille, guide EPG, zapping, anti-ban |

## Limites connues

- Pas de lecture torrent native sur Apple TV
- `externalUrl` / `ytId` ignorés
- Live TV : pas de replay ni de pause du direct ; un seul fournisseur IPTV
- TMDB : ids non-IMDb (`kitsu:`, `mal:`, …) restent sur les données addon
- Push GitHub / IPA : `gh auth login` requis sur cette machine

## Licence

AGPL-3.0 (`LICENSE`). AetherEngine LGPL-3.0, FFmpeg LGPL-2.1+, libdovi / Anime4K MIT, Inter SIL OFL.

Non affilié à Stremio, AIOStreams ou AetherEngine.
