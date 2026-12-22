# YouTube Link Player — MVP

## Objectif et limites

Ouvrir et lire une vidéo YouTube dans EnglobeD **sans compte Google et sans compte Stremio**. SmartTube sert uniquement de référence architecturale : aucun code, credential OAuth ou player SmartTube n’est importé.

Le MVP ne comprend pas la recherche, le browse, les abonnements, les playlists, les commentaires, Shorts, SponsorBlock, DeArrow ou la 4K/HDR. L’API InnerTube utilisée par `YouTubeKit` est non officielle : les profils clients et les URLs résolues peuvent cesser de fonctionner sans préavis.

## Architecture

```text
Saisie / deep link / stream Stremio / trailer
                  │
                  ▼
             YouTubeKit
       parsing + résolution bornée
                  │
                  ▼
         YouTubeItemBridge
    item `youtube:video:<id>` + source
                  │
                  ▼
               PlayFlow
                  │
                  ▼
       PlayerScreen / AetherEngine
```

- `Packages/YouTubeKit` ne contient ni SwiftUI, ni player, ni OAuth. Son HTTP est injectable et ses tests n’utilisent pas le réseau.
- `StremioKit` partage le parseur YouTubeKit pour classifier `ytId`, `externalUrl` et les liens YouTube placés dans `url`.
- `TV/Sources/Shared/YouTube.swift` est le point d’accès commun au résolveur pour le plein écran, les bandes-annonces et les previews.
- Le plein écran utilise AetherEngine. **Exception explicite** : `CardPreview` conserve son `AVPlayer` inline pour la preview de bande-annonce.

## Points d’entrée

| Entrée | Comportement |
| --- | --- |
| Onglet YouTube | URL ou ID à 11 caractères, lecture et 8 récents locaux validés et dédoublonnés |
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

## Invariants player

- Une référence YouTube n’est jamais ouverte comme URL média directe ; une référence malformée est non jouable plutôt que de charger une page HTML.
- Une lecture issue de Stremio reçoit un **item YouTube dédié**. L’item Stremio d’origine ne reste pas dans `PlayRequest`.
- `LiveStartupPlan` désactive pour YouTube ShowPicks, la bibliothèque, les sous-titres addons, l’anime upscaling et les extras IntroDB / épisode suivant.
- La file d’épisodes Stremio n’est pas transmise à une lecture YouTube.
- Les identifiants de versions YouTube incluent le video ID pour éviter les collisions de déduplication.
- Les URLs YouTube sont temporaires. Le retry du link player, des streams Stremio et des trailers YouTube résout à nouveau la vidéo en conservant la requête (item, source, position, drapeau trailer et choix audio) ; son comportement reste à valider sur device.
- Un `PlayRequest` porte l’ID YouTube même quand un trailer conserve l’item Stremio pour ses métadonnées.
- Une résolution de trailer échouée ou une référence YouTube malformée passe au trailer suivant : elle ne recharge jamais la page `watch` comme média, dans le player comme dans la preview. Les trailers HTTP non YouTube restent inchangés.

## Validation et spike restant

Sur le poste Windows de développement :

- `swift test --package-path Packages/YouTubeKit` : 7 tests mockés passent.
- `swift build --package-path Packages/StremioKit` : le package et sa nouvelle dépendance compilent.
- Harnais isolés hors repo : 4 tests Stremio et 9 tests deep link / startup passent, soit **20 tests verts au total** avec YouTubeKit. Les fichiers app modifiés passent aussi `swiftc -parse` (validation syntaxique seulement).
- Les suites complètes EnglobeDCore / StremioKit restent bloquées par des problèmes Windows préexistants (`FoundationNetworking`, `waitsForConnectivity`, concurrence du stub HTTP de tests). Ils ne sont pas attribués au code YouTube.
- Xcode, XcodeGen, le SDK tvOS et une Apple TV ne sont pas disponibles ici : **aucun build app ni test device n’a été exécuté**.

À valider sur macOS / Apple TV :

1. `xcodegen generate` puis build de l’app avec le graphe local YouTubeKit ↔ StremioKit.
2. Lecture HLS et fallback progressif, y compris les en-têtes sur les playlists et segments.
3. Ouverture à froid et à chaud des deep links, en mode invité et connecté.
4. Streams Stremio `ytId` / `externalUrl`, sélecteur de versions et épisode suivant.
5. Absence d’écriture bibliothèque et d’appels IntroDB / sous-titres addons pendant YouTube.
6. Bandes-annonces, previews et choix de la langue audio.
7. Expiration des URLs et bouton « Réessayer », y compris le cas des trailers.

## Migration tvOS 26.6 — chantier séparé

La cible souhaitée à terme est tvOS 26.6+, mais elle n’est **pas appliquée par ce MVP**. L’état statique audité reste `project.yml` en tvOS 18.0 et tous les packages locaux en tvOS 18. La migration transverse devra aligner l’app, le Top Shelf, tous les packages, le SDK Xcode de la CI et les devices de test, puis rejouer les tests de non-régression. Elle ne doit pas être déclarée terminée sans ce build et ces devices.

## Localisation

Les nouvelles clés sont dans `scripts/localization/tv-strings.json` et dans le catalogue FR. Les langues sans traduction dédiée utilisent temporairement le texte anglais via le fallback de `L(...)`. Le générateur complet nécessite le checkout upstream AIOStreams, absent du poste Windows.
