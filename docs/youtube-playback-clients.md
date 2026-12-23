# Lecture YouTube — clients, secours et qualité

> **Document à deux temporalités :** la configuration ci-dessous décrit le code courant inspecté ; les sondes réseau sont des **preuves datées**, pas une validation de tous les profils ni d’AetherEngine. Le statut CI/device de la révision courante est dans [validation.md](validation.md).

## Configuration courante — version 2

`Configuration/youtube-playback-clients.json` et `YouTubeClientProfile.defaultClients` contiennent **quatre profils**, dans cet ordre :

| Ordre | Client | ID / version | Préférence de flux |
| --- | --- | --- | --- |
| 1 | `VISIONOS` | `101` / `1.02` | HLS |
| 2 | `ANDROID` | `3` / `20.10.41` | Progressif |
| 3 | `ANDROID_VR` | `28` / `1.60.19` | Progressif |
| 4 | `IOS` | `5` / `20.10.4` | HLS |

Le profil `IOS` est bien présent dans la configuration courante. Il ne faut pas reprendre l’ancienne affirmation « trois clients » ni lui attribuer un résultat de sonde non mesuré.

En cas d’échec `engine.load` ou de timeout AetherEngine, le client courant est également exclu des retries automatiques jusqu’à épuiser les profils configurés ; un retry manuel peut ensuite réinitialiser la chaîne. Cette bascule moteur et la chaîne complète restent à exécuter dans l’application sur Apple TV.

## Preuves réseau historiques du 23 décembre 2026

Les sondes ont été exécutées depuis l’environnement de développement avec Python `urllib`, directement contre `https://www.youtube.com/youtubei/v1/player`. Elles ne sont pas des exécutions de l’application Swift ni d’AetherEngine. Aucun OAuth, cookie, PO token ou credential n’a été fourni. Les URLs média et les éventuelles signatures n’ont pas été journalisées.

Trois vidéos publiques ont été sondées : `dQw4w9WgXcQ`, `jNQXAC9IVRw` et `aqz-KE-bpKQ`. Le premier résultat ci-dessous concerne `dQw4w9WgXcQ`. Les deux autres ont renvoyé `LOGIN_REQUIRED` avec « Sign in to confirm you’re not a bot » pour **tous les clients testés à cette passe**.

| Client sondé | Résultat réellement observé | PO token observé | Limite rencontrée |
| --- | --- | --- | --- |
| `VISIONOS` | HTTP 200, `OK`, manifest HLS et 27 formats adaptatifs ; master HLS lu avec 17 renditions de 144p à 2160p et des groupes audio | Non requis pour cette réponse | Anti-bot sur les deux autres vidéos ; lecture HLS/AetherEngine non validée sur Apple TV |
| `ANDROID` | HTTP 200, `OK`, un format progressif 360p (itag 18) et 29 formats adaptatifs | Non requis pour cette réponse | Anti-bot sur les deux autres ; progressif limité à 360p et itags adaptatifs vidéo seule non autonomes A/V |
| `ANDROID_VR` | HTTP 200, `OK`, un format progressif 360p (itag 18) et 26 formats adaptatifs | Non requis pour cette réponse | Anti-bot sur les deux autres ; même limite progressive que Android |
| `WEB` | HTTP 200, `UNPLAYABLE` (« The page needs to be reloaded ») sur la première vidéo | Non déterminé | Échec sur la première vidéo et anti-bot sur les deux autres |
| `TVHTML5` | HTTP 200, `UNPLAYABLE` sur la première vidéo ; profil `7` / `7.20241205.18.00` | Non déterminé | Échec sur la première vidéo et anti-bot sur les deux autres ; version ancienne pouvant contribuer |
| `IOS` | **Aucun résultat consigné dans cette série de sondes** | Non déterminé | Ne pas déduire un succès ou un échec des autres profils |

« Non requis pour cette réponse » est volontairement plus précis que « ne demande jamais de PO token ». L’exigence éventuelle d’un PO token peut rester vraie pour d’autres vidéos, versions ou contextes.

## Objectif de 98 %

L’objectif de plus de 98 % de lancements réussis sur 50 vidéos **n’a pas été mesuré**. Seules trois vidéos ont été sondées pendant cette passe et deux ont été bloquées par l’anti-bot pour tous les clients alors testés. Aucun pourcentage de réussite n’est déduit de cet échantillon et aucune télémétrie n’a été ajoutée.

## Configuration sans nouvelle IPA

L’application lit l’URL GitHub Raw du fichier dans `Helky-1/Englobed/main`, sans backend applicatif :

- réponse HTTPS limitée à 64 Kio, schéma et contenu validés ;
- version distante nécessairement supérieure ou égale à la version courante ;
- cache local pendant six heures, puis revalidation en arrière-plan ;
- profils embarqués conservés si le réseau, le JSON ou le cache est invalide ;
- bouton « Actualiser la configuration » dans le diagnostic YouTube ;
- aucun token, cookie, credential ou donnée de visualisation dans ce fichier ou son cache.

Le fichier est désormais présent sur `main`. Toute version ultérieure du JSON doit incrémenter `version` pour être acceptée par les installations ayant déjà une version plus récente. Le repli embarqué reste attendu si le refresh distant échoue.

## Qualité demandée et qualité résolue

- La préférence locale stocke un itag, converti en hauteur maximale : 137 → 1080, 136 → 720, 135 → 480, 134 → 360, 133 → 240, 160 → 144.
- YouTube et YouTube Music ont des préférences de qualité **indépendantes**. Music reste en Auto par défaut et sa lecture est `audioOnly` ; l’effet réel d’un cap sur les renditions et le son reste à mesurer, sans le présenter comme un réglage de bitrate audio.
- En manuel HLS, le résolveur lit le master, choisit la rendition la plus élevée dans la limite demandée, puis écrit un master local ne contenant que cette rendition. Les groupes audio et sous-titres sont conservés et leurs URLs relatives absolutisées. Les anciens masters locaux sont purgés après douze heures.
- Si le master ou la rendition demandée échoue, le résolveur essaie le progressif du même client puis les clients suivants. Il ne dépasse jamais le plafond manuel.
- En progressif, le format réellement choisi porte sa propre hauteur. Si 1080p est demandé mais que seul 360p est disponible, l’interface affiche 360p comme qualité sélectionnée et conserve 1080p comme qualité demandée dans le diagnostic.
- En Auto HLS, le master adaptatif reste celui du moteur. L’interface affiche « Auto » ou « Adaptative », pas une hauteur prétendument imposée. En Auto progressif, elle affiche « Auto » avec la hauteur effectivement résolue.
- Les choix manuels visibles sont limités à 1080p. La 4K/HDR n’est pas livrée comme fonctionnalité validée.

La correspondance entre la rendition résolue, le son, l’image et la qualité effective reste à mesurer sur Apple TV. Les tests mockés ne prouvent ni la compatibilité du master local avec AetherEngine ni la qualité effectivement présentée par AVFoundation.

## Diagnostic et confidentialité

Réglages → YouTube → Diagnostic YouTube affiche la configuration, le client, l’endpoint sans query string, les tentatives, les qualités demandée/sélectionnée, le type de flux et l’erreur localisée. Le QR code est généré localement avec CoreImage et limité aux 700 premiers octets du rapport redacté.

Le journal ne doit contenir ni video ID, titre, URL média, query string, cookie, header, `visitorData` ou credential. `AppLog.redact` supprime les query strings d’URL dans les messages. Le mode Auto ne prétend pas connaître la rendition effective choisie ensuite par AetherEngine.

## Lecture avancée — vitesse, pistes et DVR

- Le code inspecté d’AetherEngine 7.85.0 expose `setRate`, avec un maximum fiable documenté de 2× pour la vidéo et conservation du pitch par `audioTimePitchAlgorithm = TimeDomain`. L’interface YouTube propose 0,25× à 2× hors direct, avec 1× par défaut ; Music possède un réglage de vitesse indépendant. Le taux, le pitch et la persistance réelle restent à valider sur Apple TV.
- Les préférences audio utilisent des composants stables de langue/codec/canaux/dispositions. Les préférences de sous-titres dérivent leur ID de la langue, du type et de la traduction : ni ID brut InnerTube, ni URL signée, ni index de session du moteur n’est persisté. Une piste absente utilise un repli localisé non bloquant.
- Comme `selectAudioTrack` est ignoré en `remoteBypass` et sur certains flux VOD séquentiels, le choix audio YouTube est masqué sur ces routes et la préférence n’y est ni appliquée ni réécrite.
- `LoadOptions.dvrWindowSeconds` reste `nil` par défaut et hors YouTube avancé. Les choix YouTube sont Désactivé/5 min/15 min. La timeline utilise uniquement la `seekableLiveRange` réellement publiée, avec seeks bornés et `seekToLiveEdge`.
- La 4K/HDR reste hors périmètre validé. Aucun libellé ne doit prétendre une qualité effective ou un HDR non mesuré.

Les politiques ont des tests hermétiques, mais les commandes et résultats applicables à la révision courante sont dans [validation.md](validation.md). L’ancienne checklist de passe est conservée comme [archive](youtube-lot6.md), pas comme preuve actuelle.
