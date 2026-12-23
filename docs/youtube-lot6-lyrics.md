# Archive — passe historique des paroles avancées et spike audio↔clip

> **Archive de la passe LrcLib mergée dans la PR #49.** Son titre « lot 6 » appartient à une numérotation distincte de [l’archive de lecture YouTube avancée](youtube-lot6.md). Les constats ci-dessous décrivent leur moment de rédaction, pas tout l’état courant. Pour les paroles et le schéma actuel, consulter [YouTube Music](youtube-music.md), [les données locales](youtube-local-data.md), [la roadmap](youtube-roadmap-status.md) et [la validation](validation.md).

## Constats de la passe historique

- Recherche LrcLib `/api/search` avec titre, artiste optionnel et limite bornée à 20 candidats.
- Feuille de paroles existante enrichie : champs Track/Artist, bouton Search, liste de candidats et sélection explicite.
- Offset local de **−120 à +120 secondes** dans la feuille Music et Now Playing, ajusté depuis les paroles originales à chaque action pour éviter les dérives cumulatives. L’offset est en mémoire et n’est pas persisté.
- Cache acteur en mémoire partagé par la feuille et le player pour les recherches exactes `/get` : clé titre/artiste/album/durée normalisée, **50 entrées**, TTL **6 h** (maximum 24 h), éviction de l’entrée la plus ancienne. Aucune requête ni parole n’est écrite dans les snapshots ou les logs.
- Réponses HTTP bornées à **1 Mio**. Les 404 ne sont pas mis en cache.
- Génération de requête pour empêcher une ancienne réponse d’écraser une recherche ou une sélection plus récente.

Les tests mockés couvrent la recherche, la limite de réponse, la normalisation des clés, le cache hit sans second appel HTTP, l’expiration, l’éviction et l’offset. Ils sont **ajoutés mais non exécutés** dans l’environnement sans Swift. La localisation passe avec **272 clés et 15 catalogues**.

## Providers supplémentaires

Aucun autre provider tiers, credential, telemetry ou soumission de paroles n’est ajouté dans ce lot. LrcLib reste le seul provider réseau. Une intégration supplémentaire devra faire l’objet d’une revue de licence, de confidentialité et de conditions d’utilisation, puis de fixtures propres à ce provider.

## Spike audio↔clip — bloqué sur Apple TV

La lecture Music utilise `LoadOptions.audioOnly`. Les timestamps LRC sont donc d’abord traités sur la timeline audio publiée par AetherEngine. Il ne faut pas supposer qu’ils correspondent à une timeline clip, à un début de stream ou à une autre génération de lecture.

Le spike devra mesurer, pour chaque route HLS/progressive et chaque génération :

1. `PlayerClock.position`, `duration`, `buffered`, `seekableLiveRange` et les timestamps effectivement publiés par le moteur.
2. Le décalage entre le début du programme, le début du segment et le premier timestamp média.
3. Le comportement après seek, retry, changement de titre, reprise et retour d’arrière-plan.
4. La différence entre paroles synchronisées audio et clip vidéo lorsque les deux routes existent.

Tant que ces mesures ne sont pas faites, **aucun mapping audio↔clip n’est activé**. L’offset manuel reste local à la session et ne prétend pas corriger une dérive moteur inconnue. Gapless, crossfade et synchronisation clip ne sont pas livrés par ce lot.

## Recette restante

Sur macOS, exécuter les tests des six packages puis `xcodegen generate`. Sur Apple TV, vérifier recherche réelle, choix d’un candidat, cache après relance de la requête, offset positif/négatif, focus Siri Remote, annulation et absence de fuite des requêtes dans les logs. Exécuter ensuite le spike ci-dessus avant toute synchronisation avancée.
