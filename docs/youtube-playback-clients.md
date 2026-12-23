# Lecture YouTube — clients, secours et qualité

## Preuves réseau du 23 décembre 2026

Les sondes ont été exécutées depuis l’environnement de développement avec Python `urllib`, directement contre `https://www.youtube.com/youtubei/v1/player`. Elles ne sont pas des exécutions de l’application Swift ni d’AetherEngine. Aucun OAuth, cookie, PO token ou credential n’a été fourni. Les URLs média et les éventuelles signatures n’ont pas été journalisées.

Trois vidéos publiques ont été sondées : `dQw4w9WgXcQ`, `jNQXAC9IVRw` et `aqz-KE-bpKQ`. Le premier résultat ci-dessous concerne `dQw4w9WgXcQ`. Les deux autres ont renvoyé `LOGIN_REQUIRED` avec « Sign in to confirm you’re not a bot » pour **tous** les clients testés.

| Client | Endpoint et profil | Résultat réellement observé | PO token observé | Limite rencontrée | Chaîne par défaut |
| --- | --- | --- | --- | --- | --- |
| `VISIONOS` | Endpoint commun ; id `101`, version `1.02`, sans clé API | HTTP 200, `OK`, manifest HLS et 27 formats adaptatifs ; le master HLS a également été lu avec 17 renditions de 144p à 2160p et des groupes audio | Non requis pour cette réponse, qui a réussi sans token | Anti-bot sur les deux autres vidéos ; lecture HLS/AetherEngine non validée sur Apple TV | Oui, premier |
| `ANDROID` | Endpoint commun ; id `3`, version `20.10.41`, sans clé API lors de la seconde sonde | HTTP 200, `OK`, un format progressif 360p (itag 18) et 29 formats adaptatifs | Non requis pour cette réponse, qui a réussi sans token | Anti-bot sur les deux autres vidéos ; le progressif est limité à 360p et les itags adaptatifs vidéo seule ne sont pas des URLs A/V autonomes | Oui, deuxième |
| `ANDROID_VR` | Endpoint commun ; id `28`, version `1.60.19`, sans clé API | HTTP 200, `OK`, un format progressif 360p (itag 18) et 26 formats adaptatifs | Non requis pour cette réponse, qui a réussi sans token | Anti-bot sur les deux autres vidéos ; même limite progressive que Android | Oui, troisième |
| `WEB` | Endpoint commun ; version extraite de la coquille WEB le jour du test | HTTP 200, `UNPLAYABLE` (« The page needs to be reloaded ») sur la première vidéo | Non déterminé | Échec sur la première vidéo et anti-bot sur les deux autres | Non |
| `TVHTML5` | Endpoint commun ; id `7`, version `7.20241205.18.00` | HTTP 200, `UNPLAYABLE` (« The page needs to be reloaded ») sur la première vidéo | Non déterminé | Échec sur la première vidéo et anti-bot sur les deux autres ; la version ancienne peut contribuer à l’échec | Non |

« Non requis pour cette réponse » est volontairement plus précis que « ne demande jamais de PO token ». Le constat de la roadmap « le secours Android exige désormais un PO token » est donc **non confirmé pour le profil et la vidéo testés**, mais il peut rester vrai pour d’autres vidéos, versions ou contextes.

Cinq clients ont été exécutés et trois sont retenus dans la chaîne. Des tests package avec doubles HTTP ont été écrits pour la bascule InnerTube, mais ils n’ont pas pu être exécutés dans l’environnement de développement (`swift` absent). En cas d’échec `engine.load` ou de timeout AetherEngine, le client courant est également exclu des retries automatiques jusqu’à épuiser les profils configurés ; un retry manuel peut ensuite réinitialiser la chaîne. Ni cette bascule moteur ni la chaîne complète n’ont été exécutées dans l’application sur Apple TV.

## Objectif de 98 %

L’objectif de plus de 98 % de lancements réussis sur 50 vidéos **n’a pas été mesuré**. Seules trois vidéos ont été sondées pendant cette passe et deux ont été bloquées par l’anti-bot pour tous les clients. Aucun pourcentage de réussite n’est déduit de cet échantillon et aucune télémétrie n’a été ajoutée.

## Configuration sans nouvelle IPA

`Configuration/youtube-playback-clients.json` est le fichier statique versionné. L’application lit son URL GitHub Raw dans `Helky-1/Englobed/main`, sans backend applicatif :

- réponse HTTPS limitée à 64 Kio, schéma et contenu validés ;
- version distante nécessairement supérieure ou égale à la version courante ;
- cache local pendant six heures, puis revalidation en arrière-plan ;
- profils embarqués conservés si le réseau, le JSON ou le cache est invalide ;
- bouton « Actualiser la configuration » dans le diagnostic YouTube ;
- aucun token, cookie, credential ou donnée de visualisation dans ce fichier ou son cache.

Tant que la PR n’est pas fusionnée, l’URL `main` peut ne pas encore contenir le fichier : le repli embarqué est alors attendu. Après fusion, une version ultérieure du JSON devra incrémenter `version` pour être acceptée par les installations ayant déjà une version plus récente.

## Qualité demandée et qualité résolue

- L’ancienne préférence locale, qui stockait un itag, est relue à chaque création de `PlayRequest` vidéo et convertie en hauteur maximale : 137 → 1080, 136 → 720, 135 → 480, 134 → 360, 133 → 240, 160 → 144. Les titres Music restent en Auto, leur lecture étant `audioOnly`.
- En manuel HLS, le résolveur lit le master, choisit la rendition la plus élevée dans la limite demandée, puis écrit un master local ne contenant que cette rendition. Les groupes audio et sous-titres sont conservés et leurs URLs relatives sont absolutisées. Les anciens masters locaux sont purgés après douze heures.
- Si le master ou la rendition demandée échoue, le résolveur essaie le progressif du même client puis les clients suivants. Il ne dépasse jamais le plafond manuel.
- En progressif, le format réellement choisi porte sa propre hauteur. Si 1080p est demandé mais que seul 360p est disponible, l’interface affiche 360p comme qualité sélectionnée et conserve 1080p comme qualité demandée dans le diagnostic.
- En Auto HLS, le master adaptatif reste celui du moteur. L’interface affiche « Auto » ou « Adaptative », pas une hauteur prétendument imposée. En Auto progressif, elle affiche « Auto » avec la hauteur effectivement résolue.
- Les choix manuels visibles sont limités à 1080p. La 4K/HDR adaptative reste hors lot 2.

La correspondance entre la rendition résolue, le son, l’image et la qualité effective reste à mesurer sur Apple TV. Les tests mockés ne prouvent ni la compatibilité du master local avec AetherEngine ni la qualité effectivement présentée par AVFoundation.

## Diagnostic et confidentialité

Réglages → YouTube → Diagnostic YouTube affiche la configuration, le client, l’endpoint sans query string, les tentatives, les qualités demandée/sélectionnée, le type de flux et l’erreur localisée. Le QR code est généré localement avec CoreImage et limité aux 700 premiers octets du rapport redacté.

Le journal ne contient ni video ID, titre, URL média, query string, cookie, header, visitorData ou credential. `AppLog.redact` supprime désormais toute query string d’URL dans les messages. Le mode Auto ne prétend pas connaître la rendition effective choisie ensuite par AetherEngine.

## Lot 6 partiel — vitesse, pistes et DVR

- Le code inspecté d’AetherEngine 7.85.0 expose `setRate`, avec un maximum fiable de 2× pour la vidéo et conservation du pitch par `audioTimePitchAlgorithm = TimeDomain`. L’interface écrite propose 0,25× à 2× uniquement pour YouTube avancé hors direct, avec 1× par défaut. Le taux, le pitch et la persistance réelle restent à valider sur Apple TV.
- Les préférences audio utilisent des composants stables de langue/codec/canaux/dispositions. Les préférences de sous-titres dérivent leur ID de la langue, du type et de la traduction : ni l’ID brut InnerTube, ni l’URL signée, ni l’index de session du moteur ne sont persistés. Une piste absente utilise un repli localisé et non bloquant. Comme `selectAudioTrack` est ignoré en `remoteBypass` et sur certains flux VOD séquentiels, le choix audio YouTube est masqué sur ces routes et la préférence n’y est ni appliquée ni réécrite.
- `LoadOptions.dvrWindowSeconds` reste `nil` par défaut et hors YouTube avancé. Les choix YouTube sont Désactivé/5 min/15 min. La documentation du moteur impose une rétention bornée par le stockage : la timeline utilise uniquement la `seekableLiveRange` réellement publiée, avec seeks bornés et `seekToLiveEdge`.
- La 4K/HDR est **reportée par décision produit dans cette passe**. Le plafond visible reste 1080p ; aucun libellé de format n’est utilisé pour prétendre une qualité effective ou un HDR non mesuré.

Aucune sonde YouTube réelle n’a été autorisée ou exécutée pour ce lot. Les nouvelles politiques ont des tests hermétiques ajoutés, mais les commandes Swift ont retourné exit 127 (`swift: command not found`). Le détail et la recette device sont dans [`youtube-lot6.md`](youtube-lot6.md).
