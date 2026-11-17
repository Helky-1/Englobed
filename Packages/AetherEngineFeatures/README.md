# AetherEngineFeatures

Re-export **AetherEngine 7.70.0** avec traits SPM pour EnglobeD. XcodeGen ne peut pas fixer les traits d’un package distant : l’app dépend de ce wrapper.

## Rôle

- Produit `AetherEngineFeatures` → `AetherEngine`
- Trait activé : `DolbyVisionFelCurves` (fold Profile 7 FEL → 8.1 RPU côté décodeur Apple)
- Build **par défaut** des releases publiques (`HEIGHT_CHANNELS` off)

## Ne fait pas

- UI, Stremio, IPTV, Twitch
- `DualLayerDolbyVision` (volontairement off — brevets)
- Canaux hauteur TrueHD / DTS:X → voir `Packages/AetherEngineHeights`

## Dépendances

- [AetherEngine](https://github.com/superuser404notfound/AetherEngine) `exact: 7.70.0`

## Tests

Pas de tests locaux. Vérifier via build app / `scripts/make-ipa.sh`.
