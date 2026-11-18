# IPTVKit

Couche **IPTV** (Xtream + M3U + XMLTV) pour EnglobeD — catalogues volumineux sur Apple TV.

## Rôle

- Chargement multi-sources : client Xtream, `PlaylistLoader` / `M3UParser` (parse async hors MainActor)
- Snapshot catalogue indexé : `channelsById`, ids par catégorie (accès O(1))
- EPG XMLTV à la demande, caches bornés (`maxCachedEPGChannels`, `maxProgrammesPerChannel`)
- Anti-ban : `IPTVConnectionBarrier` (sélection confirmée, grâce ~3 s après `close`, attente côté store), rate-limit hôte, gate EPG, circuit breaker

## Ne fait pas

- UI Live TV / guide / zapping (dans `TV/Sources`)
- VOD / séries Xtream, catch-up, favoris IPTV, MultiView
- Stockage Keychain des credentials (app)

## Dépendances

Aucune dépendance SPM externe.

## Tests

```bash
swift test --package-path Packages/IPTVKit
```

Couvre parsers, URLs Xtream/M3U et invariants anti-ban (`AntiBanTests`).
