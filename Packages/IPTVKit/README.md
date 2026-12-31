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
- Catalogue **indexé** : `IPTVIndexedCatalogStore` (SQLite) — pages `channelIds` / `channelCount` / `absoluteIndex` pour l’UI TV, bornées à `maximumPageChannels` (**200**), distinctes de la page de fenêtre `LiveTVChannelUIWindow` (**128**)
- **Ids** : le service / SQLite garde les ids **locaux** ; l’app préfixe via `namespaced(forProvider:)` → `providerId:local`. Pont UI : `IPTVNamespacedID` (`local` / `global` / `localCategory`)
- **Multi-provider** : le paging SQLite ne s’applique que si **un seul** provider est enabled ; sinon `IPTVStore` reste sur la mémoire fusionnée namespacée (pas de merge SQL cross-providers)
- EPG XMLTV à la demande, caches bornés (`maxCachedEPGChannels`, `maxProgrammesPerChannel`), backoff retry ; repli Xtream `get_short_epg` si index XMLTV pas prêt
- Anti-ban : `IPTVConnectionBarrier` (sélection confirmée, grâce après `close`, attente côté store), `IPTVPlaybackLease.Owner` monotone pour acquisition/transfert/libération idempotente, rate-limit hôte, gate EPG, circuit breaker
- Images : `ImageFetchPolicy` (paliers 64/128/256/512, négatif 10 min, max 4/hôte, disque 7 j) — appliqué par `ImageMemoryCache` (TV) ; `IPTVLogoURL` pour normaliser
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

Couvre parsers (dont flux M3U), index / fingerprint / cache SWR, catalogue SQLite indexé, `IPTVNamespacedID`, `ImageFetchPolicy`, URLs Xtream/M3U et invariants anti-ban (`AntiBanTests`). `IPTVPlaybackLeaseTests` ajoute 19 transitions owner/pending/open avec vrais appels barrière et dates injectées ; résultats et contrôles non exécutés consignés dans `docs/validation.md`.

Les résultats datés, les six suites requises et le gate Apple TV sont centralisés dans [docs/validation.md](../../docs/validation.md).
