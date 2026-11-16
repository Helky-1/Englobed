# EnglobeD

App **Apple TV** (tvOS) native SwiftUI, branchée sur un compte **Stremio** (addons, catalogues, streams, sous-titres, bibliothèque). Lecteur [AetherEngine](https://github.com/superuser404notfound/AetherEngine).

Fork AGPL-3.0 de la partie `TV/` de [aiostreams-ios](https://github.com/wizaarddlabs/aiostreams-ios). Plus de dépendance à AIOStreams ni à Jellyfin (migration en cours).

## Prérequis

- macOS + Xcode 26+ (ou build CI)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

## Build local (IPA non signée)

```bash
scripts/make-ipa.sh
# → build/EnglobeD.ipa
```

Bundle identifier configurable (défaut `com.englobed.tv`) :

```bash
BUNDLE_ID=com.example.tv scripts/make-ipa.sh
```

Ouverture dans Xcode :

```bash
xcodegen generate
open EnglobeD.xcodeproj
```

## CI

- **GitHub Actions** : workflow `Build IPA` → artefact `EnglobeD-tvOS-ipa` (IPA non signée).
- **Codemagic** : `codemagic.yaml` (workflow `englobed-tvos`).

Aucun secret dans le dépôt. Signature ensuite avec **Signulous** (ou autre outil tvOS).

## Fonctionnalités

| Domaine | État |
| --- | --- |
| Connexion Stremio (QR) | en cours |
| Addons / catalogues / meta / streams | en cours |
| Player AetherEngine (HDR/DV, anime upscaling) | conservé |
| Top Shelf « Continuer à regarder » | conservé |
| Live TV IPTV (Xtream / M3U) | après validation Stremio |

Anime upscaling : Réglages → Vidéo → Anime upscaling (AetherEngine line-art / Anime4K).

## Licence

AGPL-3.0 (`LICENSE`). AetherEngine LGPL-3.0 (exception App Store), FFmpeg LGPL-2.1+, libdovi et Anime4K MIT, Inter SIL OFL. Voir l’écran Licences dans l’app.

Non affilié à Stremio, AIOStreams ou AetherEngine.
