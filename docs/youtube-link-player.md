# YouTube — navigateur invité et link player

## Objectif et périmètre courant

Ouvrir, découvrir et lire des vidéos YouTube dans EnglobeD **sans compte Google et sans compte Stremio**. SmartTube sert uniquement de référence architecturale : aucun code, credential OAuth ou player SmartTube n’est importé.

Le navigateur invité propose Accueil, Abonnements, Explorer, Bibliothèque et un bouton Recherche ; Musique, Gaming et Infos sont des filtres d’Explorer. Dans la révision de convergence, l’accueil unifié organise Reprendre, les nouveautés des abonnements, les recommandations proches de l’historique puis Pour vous, avec rayons vides masqués et actions Explorer/Recherche si aucune donnée n’est disponible. Aucun ancien navigateur à sept onglets ni réglage « Legacy YouTube navigation » n’existe dans le code courant. Le navigateur conserve « À regarder plus tard », l’historique YouTube / Music unifié, la recherche avec suggestions/filtres/historique local, les chaînes, les playlists et les continuations. Un clic sur une vidéo lance le lecteur ; un appui long ouvre Watch Later, la chaîne, Recommencer et les informations. La lecture avancée comprend la vitesse persistée, les préférences stables de pistes, un DVR YouTube optionnel basé sur la plage réelle du moteur et un panneau d’informations. Le rail « Up next » horizontal présente la file avant les suggestions, avec clic direct et actions long-press « Play next » / « Add to queue ». Le compte à rebours est annulable. Les menus permettent « Not interested », de masquer une chaîne ou les Shorts ; Settings → Content filters rend ces masquages réversibles sur l’accueil, la recherche, les collections et les suggestions. Un lien direct ou une occurrence explicitement mise en file reste lisible. La convergence de présentation reste à compiler et recetter sur Apple TV.

Sont absents : connexion Google, abonnements/historique synchronisés, likes, commentaires, DeArrow — **US-10.2 est bloquée R4** sans réponse réelle anonymisée —, catégories SponsorBlock non modélisées, chapitres YouTube — US-4.1 est bloquée R4 en attendant une description réelle anonymisée —, onglets Vidéos/Directs/Playlists et tri de chaîne — US-5.2 est bloquée R4 sans réponses réelles anonymisées avec leurs paramètres —, player Shorts vertical, chat des directs, bannières chaîne non fournies par l’API et 4K/HDR validée. Explore utilise des recherches **Popular / catégories**, pas l’ancien endpoint `FEtrending`.

L’API InnerTube reste non officielle : profils clients, renderers et URLs résolues peuvent changer sans préavis. L’état par capacité est dans [la roadmap](youtube-roadmap-status.md) ; les preuves de validation sont dans [validation.md](validation.md).

## Travail en cours — 24 décembre 2026

La branche `vibe/youtube-tv-lots-2860cc` intègre la refonte `main` `913baca`, puis ajoute diagnostic persistant redacté, lecture directe et erreurs avec Réessayer, safe areas et focus partagés, navigation à sept onglets, accueil compact et SponsorBlock `sponsor` opt-in. Le lot 1 reste bloqué sans journal réel. La compilation tvOS, les suites et les parcours Siri Remote/overscan restent à valider sur le SHA final.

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
- `YouTubeDiscoveryClient` relit la configuration InnerTube de la coquille YouTube, conserve `visitorData` et réessaie une fois après certains HTTP 400/403 avec une configuration rafraîchie.
- `YouTubeInnerTubeAuthorizationProviding` permet d’injecter plus tard une autorisation sans changer les feeds ou les vues. **Aucun provider OAuth n’est livré.**
- `StremioKit` partage le parseur YouTubeKit pour classifier `ytId`, `externalUrl` et les liens YouTube placés dans `url`.
- `TV/Sources/Shared/YouTube.swift` est le point d’accès commun au résolveur pour le plein écran, les bandes-annonces et les previews. Il applique la configuration statique versionnée, son cache local et le repli embarqué documentés dans [youtube-playback-clients.md](youtube-playback-clients.md).
- La chaîne de lecture courante contient **quatre profils** : `VISIONOS`, `ANDROID`, `ANDROID_VR` et `IOS`. Les résultats des sondes historiques et leurs limites sont consignés dans le document dédié ; ils ne couvrent pas uniformément ces quatre profils.
- La préférence de qualité est convertie en hauteur maximale. Le diagnostic distingue la hauteur demandée de celle réellement résolue ; le mode Auto HLS reste adaptatif.
- Le plein écran utilise AetherEngine. **Exception explicite** : `CardPreview` conserve son `AVPlayer` inline pour la preview de bande-annonce.
- Les préférences YouTube de vitesse/pistes/DVR sont distinctes de celles de Music et hors bande-annonce. Music possède ses propres réglages de vitesse et de qualité, sans reprendre les préférences de pistes/DVR YouTube. Leur persistance et leur isolation sont locales ; leur fonctionnement réel reste à valider sur Apple TV.

## Points d’entrée

| Entrée | Comportement |
| --- | --- |
| Onglet YouTube | Présentation unifiée dans la révision de convergence : Accueil, Abonnements, Explorer, Bibliothèque et Recherche dans `YouTubeBrowserView` ; aucun `YouTubeLegacyBrowserView` ni réglage de présentation Legacy. Compilation et recette restent requises |
| Home | Ordre unifié : Reprendre, nouveautés des abonnements, recommandations proches de l’historique puis Pour vous ; Watch Later après ces rails. View history reste accessible même sans reprise. Rayons vides masqués, actions Explorer/Recherche si tout est vide et préchargement borné des premières vignettes |
| Explore | Filtres Popular, Live, Sports, Shorts, Musique, Gaming et Infos via des recherches catégorielles paginées |
| Search | Suggestions bornées, 50 recherches locales, filtres vidéo/chaîne/playlist, résultats en grille tvOS et continuations dédoublonnées ; date/durée désactivés et expliqués |
| Collection | Page chaîne/playlist, « Tout lire », file des vidéos et pagination |
| Mode invité | Shell limité à YouTube et au retour vers la connexion Stremio ; aucune page Stremio montée |
| Deep link | ID, paramètre `id` ou URL encodée dans `url`, ouvert directement dans le lecteur par `Shell.openYouTube` |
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
- Les vignettes sont dimensionnées pour tvOS. Dans la révision de convergence, `YouTubeDiscoveryGrid` utilise une `LazyVGrid` à quatre colonnes et mémorise l’identifiant focalisé par rayon afin de conserver une navigation Siri Remote prévisible. `YouTubeCard` affiche la durée, la progression locale et les métadonnées chaîne/vues/date disponibles, sans badges « Video » ou « YouTube » ; l’ancienne présentation et ses boutons directs sont retirés selon D2/D3, sous réserve de recette.
- `YouTubeRendererFilterPolicy` sait filtrer défensivement certains renderers publicitaires, mais **cette politique pure n’est pas intégrée aux parseurs**. Elle ne doit pas être présentée comme un blocage de publicités livré.

## Invariants player

- Une référence YouTube n’est jamais ouverte comme URL média directe ; une référence malformée est non jouable plutôt que de charger une page HTML.
- Une lecture issue de Stremio reçoit un **item YouTube dédié**. L’item Stremio d’origine ne reste pas dans `PlayRequest`.
- `LiveStartupPlan` désactive pour YouTube ShowPicks, la bibliothèque, les sous-titres addons, l’anime upscaling et les extras IntroDB / épisode suivant.
- La file YouTube explicite passe avant les recommandations, y compris pendant leur chargement. « Play next » déplace l’élément en tête et « Add to queue » en fin sans dupliquer son identifiant ; le rail est borné à cinq cartes.
- Les recommandations masquées par vidéo, chaîne ou Shorts sont retirées du rail et de l’autoplay. Les pages brutes et continuations sont conservées pour restaurer les éléments sans refetch ; un clic direct ou une file explicite n’est pas filtré.
- Cancel et Menu inhibent l’autoplay YouTube non live après annulation. La fin de vidéo attend le compte à rebours au lieu de le court-circuiter. Les directs, trailers, Music et autres domaines ne passent pas par cette politique et aucun nouveau remote command n’est enregistré.
- La file d’épisodes Stremio n’est pas transmise à une lecture YouTube.
- Les identifiants de versions YouTube incluent le video ID pour éviter les collisions de déduplication.
- Les URLs YouTube sont temporaires. Le retry du link player, des streams Stremio et des trailers YouTube résout à nouveau la vidéo en conservant la requête.
- Un `PlayRequest` porte l’ID YouTube même quand un trailer conserve l’item Stremio pour ses métadonnées.
- Une résolution de trailer échouée ou une référence YouTube malformée passe au trailer suivant : elle ne recharge jamais la page `watch` comme média.
- La vitesse est restaurée après le chargement validé de la génération courante. Les pistes sont retrouvées par des préférences stables, avec repli localisé si elles ont disparu ; les index AetherEngine ne sont jamais persistés.
- Le DVR est désactivé par défaut. Une timeline n’est montrée que pour une `seekableLiveRange` finie et non vide publiée pour la génération courante ; les seeks sont bornés et le retour au direct utilise l’API du moteur.
- Les publishers live antérieurs à la génération validée ne peuvent pas alimenter la nouvelle timeline. Cette protection statique ne remplace pas les tests de concurrence sur device.
- Sur la branche LOT 10, `SponsorBlockClient` appelle `GET https://sponsor.ajay.app/api/skipSegments` avec `videoID` et uniquement les catégories dont le mode n’est pas Off. Les huit catégories modélisées ont un choix **Off / Manual / Automatic** dans Settings → SponsorBlock ; l’ancien interrupteur est migré en `sponsor = Automatic`, et tout est Off par défaut pour un nouvel utilisateur. Manual affiche un bouton de saut fokussable pendant le segment ; Automatic seek après avoir consommé son identifiant. Le player exclut Music, le direct et les trailers, lie les réponses à la requête/video ID, borne les seeks et réarme un segment seulement après un retour avant son début. Timeout 10 s, réponse 64 Kio, cache 50 entrées / 6 h, 404 caché comme vide, aucun vote ni identifiant utilisateur persistant. Une catégorie inattendue est ignorée et une indisponibilité du service laisse la lecture normale. Ce comportement n’est pas validé sur Apple TV ; DeArrow n’est pas implémenté.

## Diagnostic de lecture

`YouTubeDiagnosticsStore` conserve sur disque au maximum **200 événements**, du plus récent au plus ancien, dans `Caches/EnglobeD/YouTubeDiagnostics/journal.json`, avec bouton **Effacer**. Le journal reste consultable sans tentative de lecture et après redémarrage, sauf si tvOS purge le cache lorsque l’espace manque. Les étapes clic, données locales, clients, réponses `/player`, manifeste, format, moteur et erreurs sont horodatées ; les URLs, jetons, cookies et `visitorData` sont redactés avant persistance. Le panneau et le QR code ne prouvent pas l’absence de défaut de l’API InnerTube : le lot 1 attend un journal réel.

## Données locales

Le **schéma 9** unifie 13 réglages allowlistés, récents, 50 positions de reprise, favoris, playlists Music locales, albums / playlists / artistes enregistrés, file Music, 500 abonnements, 500 entrées d’historique YouTube / Music, 500 titres « À regarder plus tard », 50 recherches, les préférences de lecture YouTube et les filtres de contenu. Les migrations conservent les snapshots v1 à v8, écrivent et relisent `snapshot-v9.json` avant de poser son marqueur. Les filtres conservent au maximum 500 vidéos et 500 chaînes masquées, plus l’option Shorts ; ils survivent au redémarrage mais ne font pas partie de la copie de secours v2 après purge.

L’inventaire, les conflits, les limites et l’atomicité sont documentés dans [youtube-local-data.md](youtube-local-data.md). Au LOT 9 sur `main`, l’export/import QR local transfère le snapshot schéma 9 complet avec une limite de 1 Mio, deux jetons à usage unique et une confirmation avant remplacement ; aucun tunnel ni cloud n’est ajouté. La dictée reste celle du `TextField` système tvOS.

## Langue, région et localisation

`YouTubeInnerTubeLocalePolicy` produit `hl` et `gl` dans YouTubeKit. Le provider injecté depuis `TV/Sources` est relu à chaque requête player, browse, search, collection, up next et YouTube Music : il utilise la langue de l’app, `Locale.autoupdatingCurrent` pour la région et les langues système en repli. `hl` conserve le script BCP 47 éventuel (`zh-Hans`, par exemple) ; `gl` prend la région ISO de l’appareil, puis celle de la langue de l’app, puis celle du système. Une valeur absente, indéterminée ou invalide est ignorée. `en` / `US` n’est utilisé que si aucune langue ou région exploitable ne subsiste.

Un changement de langue ou de région s’applique aux prochaines requêtes sans nouvelle IPA. Il ne modifie pas le flux déjà en cours. La pertinence réelle des charts et recommandations reste à valider sur Apple TV.

Tous les libellés du périmètre YouTube / YouTube Music passent par `L()` et sont présents dans les 15 catalogues supportés :

```bash
python3 scripts/localization/build.py --sync-youtube
python3 scripts/localization/build.py --check-youtube
```

La première commande modifie les catalogues ; la seconde est le contrôle à utiliser en vérification. Ne pas lancer la synchronisation pour un simple contrôle en lecture seule.

## Validation

Les tests YouTubeKit et YouTubeMusicKit utilisent des fixtures et doubles HTTP sans réseau. Ils couvrent notamment les renderers, rayons, Shorts, continuations, fallback Popular, configuration dynamique, autorisation injectée, pistes, DVR, migrations jusqu’à v9, filtres de contenu, politiques pures 10A et client SponsorBlock avec modes par catégorie et consommation anti-répétition. Des tests de composition de l’accueil Music ont aussi été ajoutés. **Leur présence ne prouve ni leur exécution sur la révision courante, ni la compatibilité du réseau réel ou d’AetherEngine ; les sept tests du LOT 5, les quatre du LOT 6, les neuf du LOT 7, les quatre du LOT 8, les sept du LOT 9 et les cinq nouveaux tests du LOT 10 n’ont pas été exécutés.**

Commandes et état daté : [validation.md](validation.md). La recette Apple TV doit notamment couvrir la configuration InnerTube réelle et son refresh GitHub Raw, le focus, la pagination, les chaînes/playlists, les quatre clients, le master HLS local et le fallback progressif, les groupes audio, la qualité effective, les en-têtes HTTP, les deep links, l’expiration des URLs, le diagnostic persistant et le QR code, la navigation unifiée, Home/Library et les routes externes de convergence, le clic/appui long, le rail Up next avec file prioritaire et annulation du compte à rebours, le retrait Watch Later par menu, Detail et ResumeHero avec restauration du focus, les filtres vidéo/chaîne/Shorts avec réaffichage et persistance après redémarrage, les liens directs masqués toujours lisibles, l’état où tous les abonnements sont masqués, puis SponsorBlock Off/Manual/Automatic par catégorie, absence de requête lorsque tout est Off, focus/Menu/VoiceOver du bouton manuel, indisponibilité du service et absence de boucle de seek.

## Migration tvOS — cible transverse

La cible minimale du projet est **tvOS 26.6+**. `project.yml`, le Top Shelf et les packages locaux sont alignés sur cette cible, sans fallback visuel pour les versions antérieures. Le navigateur YouTube ne introduit pas de chemin de compatibilité propre. La compilation et les non-régressions sur Apple TV restent à consigner dans [validation.md](validation.md).
