# IPTVKit

Couche **IPTV** (Xtream + M3U + XMLTV) pour EnglobeD — catalogues volumineux sur Apple TV.

## Rôle

- Chargement multi-sources : client Xtream, `PlaylistLoader` / `M3UParser`
  - Parse M3U **en flux** (`parse(contentsOf:)`, chunks 64 KiB) → `M3UParseResult{channels, tvgURL}`
  - `PlaylistLoader.loadPlaylist` : `URLSession.download` + parse fichier temp (pas de `String` playlist entière)
  - `parse` / `parseAsync` (texte) conservés, délégués au parseur Data
- Snapshot + index : `IPTVCatalogSnapshot`, `IPTVIndex.build(snapshot:)` hors MainActor  
  (`channelsById`, `channelsByCategoryId`, `orderedIds`, `orderedIndexById`, `IPTVCatalogContentFingerprint`)
- Catalogue **SWR** (`IPTVCatalog`) : disque frais (TTL **6 h**) sans réseau ; périmé → sert le disque + revalidation fond ;  
  codec disque préféré **propertyListBinary** (`IPTVCatalogDiskCache`)
- EPG XMLTV à la demande, caches bornés (`maxCachedEPGChannels`, `maxProgrammesPerChannel`), backoff retry
- Anti-ban : `IPTVConnectionBarrier` (sélection confirmée, grâce ~3 s après `close`, attente côté store), rate-limit hôte, gate EPG, circuit breaker
- Images : `ImageFetchPolicy` (paliers 64/128/256/512, négatif 10 min, max 4/hôte, disque 7 j) — appliqué par `ImageMemoryCache` (TV)
- Observabilité : `IPTVSignpost` (Instruments `app.englobed.iptv` / `catalog` —
  `launch`, `catalog.load`/`apply`, `epg.firstProgramme`, `indexed.replace`/`page`, `ui.window`)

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

Couvre parsers (dont flux M3U), index / fingerprint / cache SWR, `ImageFetchPolicy`, URLs Xtream/M3U et invariants anti-ban (`AntiBanTests`).
