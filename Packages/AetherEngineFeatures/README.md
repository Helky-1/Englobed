# AetherEngineFeatures

Re-export **AetherEngine 7.87.0** avec traits SPM pour EnglobeD. XcodeGen ne peut pas fixer les traits d’un package distant : l’app dépend de ce wrapper.

## Rôle

- Produit `AetherEngineFeatures` → `AetherEngine`
- Trait activé : `DolbyVisionFelCurves` (fold Profile 7 FEL → 8.1 RPU côté décodeur Apple)
- Build **par défaut** des releases publiques (`HEIGHT_CHANNELS` off)

## Ne fait pas

- UI ou logique métier des sources Stremio, IPTV, Twitch, YouTube et YouTube Music
- `DualLayerDolbyVision` (volontairement off — brevets)
- Canaux hauteur TrueHD / DTS:X → voir `Packages/AetherEngineHeights`

## Dépendances

- [AetherEngine](https://github.com/superuser404notfound/AetherEngine) `exact: 7.87.0`

## Now Playing et commandes — vérification 7.87.0

- `ownsAudioNowPlaying` active la carte audio et les commandes système play / pause / toggle, avec réactivation de la session audio à la reprise distante.
- `setNowPlayingTrackCommands(next:previous:)` fournit next / previous sans empiler les cibles lors des changements de disponibilité ; l’arbitre Now Playing évite deux owners sur le centre partagé.
- L’app ne doit pas enregistrer une seconde cible `MPRemoteCommandCenter`. Le repli SwiftUI Play/Pause n’est actif que si le moteur ne possède pas `ownsAudioNowPlaying`. Cette inspection des sources taguées `7.87.0` (diff 7.85.0...7.87.0 : `NowPlayingArbiter` inchangé, grace Atmos étendue au bitstream, hors config EnglobeD) ne constitue pas une recette Apple TV.

## Tests

Pas de tests locaux. Vérifier via `xcodegen generate` puis `bash scripts/make-ipa.sh`. Les résultats datés et le gate device sont dans [docs/validation.md](../../docs/validation.md).
