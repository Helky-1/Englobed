# AetherEngineHeights

Même module `AetherEngineFeatures` que le package Features, avec **canaux hauteur** en plus. Choisi uniquement si `HEIGHT_CHANNELS=on` (`scripts/make-ipa.sh`).

## Rôle

- Traits : `TrueHDObjectAudio`, `DTSXObjectAudio`, `DolbyVisionFelCurves`
- Même nom de produit / cible que Features → code app inchangé

## Ne fait pas

- Remplacer le build release par défaut (Features reste le défaut)
- Garantir les licences brevet : à la charge du distributeur

## Dépendances

- AetherEngine `exact: 7.85.0` (mêmes contraintes que Features)

## Tests

Pas de tests locaux. Build : `HEIGHT_CHANNELS=on bash scripts/make-ipa.sh`. Les résultats datés et le gate device sont dans [docs/validation.md](../../docs/validation.md).
