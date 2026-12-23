# YouTube — navigateur invité et link player

## Objectif et limites

Ouvrir, découvrir et lire des vidéos YouTube dans EnglobeD **sans compte Google et sans compte Stremio**. SmartTube sert uniquement de référence architecturale : aucun code, credential OAuth ou player SmartTube n’est importé.

Le navigateur invité comprend l’accueil avec reprise, les abonnements locaux et leurs nouveautés, « À regarder plus tard », l’historique YouTube / Music unifié, Explore, la recherche avec suggestions/filtres/historique local, les chaînes, les playlists et les continuations. Le lot 6 **partiel** ajoute le code de vitesse persistée, les préférences stables de pistes, un DVR YouTube optionnel basé sur la plage réelle du moteur et des améliorations de la fiche existante. Il ne comprend ni connexion Google, ni abonnements/historique synchronisés, ni likes, commentaires, intégration SponsorBlock/DeArrow, chapitres YouTube, player Shorts vertical, chat des directs, onglets chaîne complets ou 4K/HDR. Les tendances affichées sont des recherches **Popular / catégories**, pas l’ancien endpoint `FEtrending`, qui n’est plus valide.

L’API InnerTube reste non officielle : les profils clients, renderers et URLs résolues peuvent changer sans préavis.

## Lot 10 partiel — optimisations SmartTubeIOS et réduction des publicités

L’analyse de [milika/SmartTubeIOS](https://github.com/milika/SmartTubeIOS) a ajouté un lot séparé pour le filtrage des renderers publicitaires, SponsorBlock/DeArrow optionnels, les caches TTL/LRU bornés, le prefetch coalescé et la récupération qualité. **Seuls les points 1–2 du socle 10A sont présents** dans le commit `0fa7b6c` : une politique défensive de filtrage de renderers, une politique SponsorBlock pure et leurs fixtures. Ces politiques ne sont ni intégrées au parsing ou au player, ni compilées dans l’environnement Linux. Les caches/recovery, le prefetch coalescé, les réglages et les clients SponsorBlock/DeArrow restent non implémentés. Le lot ne garantit pas « zéro pub » et n’ajoute aucun VPN, proxy, contournement ou connecteur WebDAV/Navidrome/Last.fm. Le périmètre, les gates Apple TV et les critères d’acceptation sont dans [`youtube-smarttube-optimizations.md`](youtube-smarttube-optimizations.md) ; l’état global est dans [`youtube-roadmap-status.md`](youtube-roadmap-status.md).

## Architecture

```text
URL / ID / deep link / stream Stremio / trailer
                  │
                  ▼
       YouTubeLinkView / YouTubeBrowserView
                  │
             YouTubeStore
                  │
                  ▼
             YouTubeKit
     transport + feeds + recherche + collections
                  │
                  ▼
         YouTubeItemBridge
                  │
                  ▼
               PlayFlow
                  │
                  ▼
       PlayerScreen / AetherEngine
```

- `Packages/YouTubeKit` ne contient ni SwiftUI, ni player, ni OAuth. Son HTTP est injectable et ses tests n’utilisent pas le réseau.
- `YouTubeDiscoveryClient` relit la configuration InnerTube de la coquille YouTube, conserve `visitorData` et réessaie une fois après certain HTTP 400/403 avec une configuration rafraîchie.
- `YouTubeInnerTubeAuthorizationProviding` permet d’injecter plus tard une autorisation TVHTML5 sans changer les feeds ou les vues. Aucun provider OAuth n’est fourni dans cette branche.
- `StremioKit` partage le parseur YouTubeKit pour classifier `ytId`, `externalUrl` et les liens YouTube placés dans `url`.
- `TV/Sources/Shared/YouTube.swift` reste le point d’accès commun au résolveur pour le plein écran, les bandes-annonces et les previews. Il applique la configuration statique versionnée, son cache local et le repli embarqué documentés dans [`youtube-playback-clients.md`](youtube-playback-clients.md).
- La chaîne de lecture contient `VISIONOS`, `ANDROID` et `ANDROID_VR`. Les résultats réseau réellement observés, leurs limites et les preuves de PO token sont consignés dans ce document dédié.
- La préférence de qualité est convertie en hauteur maximale. Le diagnostic distingue la hauteur demandée de celle réellement résolue ; le mode Auto HLS reste explicitement adaptatif.
- Le plein écran utilise AetherEngine. **Exception explicite** : `CardPreview` conserve son `AVPlayer` inline pour la preview de bande-annonce.
- Les préférences avancées de vitesse/pistes/DVR sont limitées à YouTube hors Music et hors bande-annonce. Leur persistance et leur isolation sont locales ; leur fonctionnement réel reste à valider sur Apple TV.

## Points d’entrée

| Entrée | Comportement |
| --- | --- |
| Onglet YouTube | Reprise/historique, abonnements, « À regarder plus tard » puis recommandations ; URL ou ID à 11 caractères dans une action secondaire repliée |
| Home | Sections locales puis `FEwhat_to_watch` ; réponse vide ou `feedNudgeRenderer` → recherche `popular` avec source `popularFallback` |
| Explore | Popular, Music, Gaming, News, Live, Sports et Shorts via des recherches catégorielles paginées |
| Search | Suggestions bornées, 50 recherches locales, filtres vidéo/chaîne/playlist, résultats en grille tvOS et continuations dédoublonnées ; date/durée désactivés et expliqués |
| Collection | Page chaîne/playlist, « Tout lire », file des vidéos et pagination |
| Mode invité | Shell limité à YouTube et au retour vers la connexion Stremio ; aucune page Stremio montée |
| Deep link | ID, paramètre `id` ou URL encodée dans `url` |
| Stream Stremio | `ytId`, `externalUrl` YouTube ou URL YouTube dans `url` résolus avant lecture |
| Bande-annonce | Même résolveur, langue audio d’origine et en-têtes HTTP conservés |
| Preview de carte | Même résolveur ; `AVPlayer` inline avec en-têtes HTTP et nettoyage si l’item échoue |

Exemples de deep links :

```text
englobed://youtube/dQw4w9WgXcQ
englobed://youtube?id=dQw4w9WgXcQ
englobed://youtube?url=https%3A%2F%2Fyoutu.be%2FdQw4w9WgXcQ
```

## Feeds et parsing

- Les tableaux JSON conservent l’ordre de l’API. Les conteneurs fréquents sont suivis par chemins explicites ; les autres clés sont triées pour un repli déterministe.
- Les parseurs acceptent les anciens `videoRenderer`, `gridVideoRenderer`, `compactVideoRenderer` et `playlistVideoRenderer`, ainsi que `richItemRenderer`, `lockupViewModel`, `shortsLockupViewModel`, `reelItemRenderer` et `tileRenderer`.
- `YouTubeDiscoveryPageParser` extrait les rayons `richShelfRenderer` / `reelShelfRenderer`, les tokens de continuation et les états de personnalisation limitée.
- Les parcours sont limités en profondeur, les identifiants sont dédoublonnés sans réordonner les éléments et les pages suivantes sont ajoutées sans faire sauter le focus.
- Les vignettes sont dimensionnées pour tvOS. La grille utilise des `LazyVStack` de quatre cartes plutôt qu’une grande `LazyVGrid`, pour conserver une navigation Siri Remote prévisible.

## Invariants player

- Une référence YouTube n’est jamais ouverte comme URL média directe ; une référence malformée est non jouable plutôt que de charger une page HTML.
- Une lecture issue de Stremio reçoit un **item YouTube dédié**. L’item Stremio d’origine ne reste pas dans `PlayRequest`.
- `LiveStartupPlan` désactive pour YouTube ShowPicks, la bibliothèque, les sous-titres addons, l’anime upscaling et les extras IntroDB / épisode suivant.
- La file d’épisodes Stremio n’est pas transmise à une lecture YouTube.
- Les identifiants de versions YouTube incluent le video ID pour éviter les collisions de déduplication.
- Les URLs YouTube sont temporaires. Le retry du link player, des streams Stremio et des trailers YouTube résout à nouveau la vidéo en conservant la requête.
- Un `PlayRequest` porte l’ID YouTube même quand un trailer conserve l’item Stremio pour ses métadonnées.
- Une résolution de trailer échouée ou une référence YouTube malformée passe au trailer suivant : elle ne recharge jamais la page `watch` comme média.
- La vitesse est restaurée après le chargement validé de la génération courante. Les pistes sont retrouvées par des préférences stables, avec repli localisé si elles ont disparu ; les index AetherEngine ne sont jamais persistés.
- Le DVR est désactivé par défaut. Une timeline n’est montrée que pour une `seekableLiveRange` finie et non vide publiée pour la génération courante ; les seeks sont bornés et le retour au direct utilise l’API du moteur.
- Les publishers live antérieurs à la génération validée ne peuvent pas alimenter la nouvelle timeline. Cette protection statique ne remplace pas les tests de concurrence sur device.

## Données locales

Le schéma 7 unifie les réglages allowlistés, récents, 50 positions de reprise, favoris, playlists Music locales, file Music, 500 abonnements, 500 entrées d’historique YouTube / Music, 500 titres « À regarder plus tard », 50 recherches et les préférences de lecture YouTube. La migration conserve les snapshots v1 à v6, écrit et relit `snapshot-v7.json` avant de poser son marqueur. Les schémas antérieurs ignorent les clés des versions futures et reçoivent les nouvelles sections avec leurs valeurs par défaut. L’inventaire, les conflits, les limites et l’atomicité sont documentés dans [`youtube-local-data.md`](youtube-local-data.md). **L’import téléphone/QR est reporté** : aucun serveur, tunnel ou QR de transfert n’est ajouté. La dictée reste celle du `TextField` système tvOS.

## Validation

Les tests YouTubeKit ajoutés couvrent les anciens et nouveaux renderers, les rayons, Shorts, les continuations, le fallback Popular, la configuration dynamique, l’autorisation TVHTML5 injectée, la sélection stable des pistes, les bornes DVR et les politiques pures 10A avec des doubles HTTP et fixtures sans réseau. YouTubeMusicKit ajoute les tests des préférences, playlists, radios bornées et migrations jusqu’à v7. **Aucun de ces tests n’a pu être exécuté dans l’environnement Linux : `swift`, `xcodebuild` et `xcodegen` sont absents.** Le périmètre exact, les commandes et leurs résultats, les fonctionnalités reportées et la checklist Apple TV sont consignés dans [`youtube-lot6.md`](youtube-lot6.md) et [`youtube-roadmap-status.md`](youtube-roadmap-status.md).

Commandes à exécuter sur un poste Swift / macOS :

```bash
swift test --package-path Packages/YouTubeKit
swift test --package-path Packages/YouTubeMusicKit
xcodegen generate
scripts/make-ipa.sh
```

Restent à valider sur Apple TV : configuration InnerTube réelle et refresh GitHub Raw, focus des carrousels et de la grille, pagination, ouverture des chaînes/playlists, bascule entre les trois clients, master HLS local filtré et fallback progressif, son des groupes audio, qualité effective, en-têtes HTTP, deep links, expiration des URLs, diagnostic et QR code. Les tests mockés ne prouvent ni la compatibilité du réseau ni celle d’AetherEngine. Les mesures et limites des sondes réelles sont dans [`youtube-playback-clients.md`](youtube-playback-clients.md).

## Langue et région InnerTube

`YouTubeInnerTubeLocalePolicy` produit `hl` et `gl` dans YouTubeKit. Le provider injecté depuis `TV/Sources` est relu à chaque requête player, browse, search, collection, up next et YouTube Music : il utilise la langue de l’app, `Locale.autoupdatingCurrent` pour la région et les langues système en repli. `hl` conserve le script BCP 47 éventuel (`zh-Hans`, par exemple) ; `gl` prend la région ISO de l’appareil, puis celle de la langue de l’app, puis celle du système. Une valeur absente, indéterminée ou invalide est ignorée. `en` / `US` n’est utilisé que si aucune langue ou région exploitable ne subsiste.

Un changement de langue ou de région s’applique aux prochaines requêtes sans nouvelle IPA. Il ne modifie pas le flux déjà en cours. La pertinence réelle des charts et recommandations reste à valider sur Apple TV.

## Localisation

Tous les libellés du périmètre YouTube / YouTube Music passent par `L()` et sont présents dans les 15 catalogues supportés. `python3 scripts/localization/build.py --sync-youtube` fusionne les traductions de `tv-strings.json` sans réordonner les entrées hors périmètre. `python3 scripts/localization/build.py --check-youtube` vérifie les clés, les placeholders et les pluriels de ce périmètre dans tous les catalogues.

## Migration tvOS 26.6 — chantier séparé

La cible souhaitée à terme est tvOS 26.6+, mais elle n’est **pas appliquée par ce navigateur**. L’état statique reste `project.yml` en tvOS 18.0 et tous les packages locaux en tvOS 18. La migration transverse devra aligner l’app, le Top Shelf, tous les packages, le SDK Xcode de la CI et les devices de test, puis rejouer les tests de non-régression.
