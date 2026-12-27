# Données locales YouTube / YouTube Music — schéma 9

**État courant inspecté :** `YouTubeLocalSnapshot.currentSchemaVersion = 9`. Le fichier courant est `snapshot-v9.json`, avec le marqueur `youtube.localData.migrated.v9`. Les numéros de lots des anciennes fiches ne définissent pas la version du schéma.

Les données restent locales : aucun compte Google, OAuth, backend applicatif, cloud, tunnel ou synchronisation automatique. Sur la branche **LOT 9**, un export/import JSON par QR utilise uniquement le réseau local et le `LocalPairingServer` existant ; ce transfert fait l’objet d’une validation produit/sécurité et device distincte de la copie UserDefaults.

La dictée utilise uniquement celle du `TextField` système tvOS. Aucun moteur ou bouton de dictée custom n’est ajouté ; le comportement selon l’appareil et la région reste à valider.

## Inventaire et limites

| Section | Contenu | Ordre / conflit | Limite et éviction |
| --- | --- | --- | --- |
| `settings` | 13 réglages allowlistés : lecture YouTube / Music, récents, qualité, sous-titres live, paroles, arrière-plan, historique, shuffle, repeat, vitesse et prefetch | Valeurs par défaut et bornes validées | Prefetch Music **off** par défaut ; listes de valeurs allowlistées |
| `playbackPreferences` | Vitesse YouTube, pistes audio/sous-titres stables et fenêtre DVR optionnelle — introduites en schéma 3 | Défaut 1×, aucun choix explicite, DVR off ; écritures sérialisées avec le snapshot | Vitesses 0,25–2× ; DVR nil/300/900 s ; textes et identifiants bornés |
| `contentFilters` | Vidéos et chaînes masquées, date d’ajout et option Shorts — ajoutés en schéma 8 | Ordre initial, dédoublonnage par ID ; validation et écritures sérialisées | **500 vidéos**, **500 chaînes** ; un ajout à capacité est refusé |
| `recents` | IDs YouTube du rail legacy | Plus récent d’abord | Réglage `youtubeMaxRecents`, 1 à 1 000, distinct de l’historique |
| `progress` | Positions de reprise par `videoID` | Éviction par `updatedAt`, ID à égalité | **50**, distinct des 500 entrées d’historique |
| `favorites` | Favoris Music | Première métadonnée conservée | Métadonnées `MusicSong` validées |
| `musicQueue` | `current`, `upNext`, `history`, `originalQueueIDs` optionnel | Ordre d’origine réconcilié par `queueEntryID` | **1 000 titres à venir** ; historique selon réglage, 50 par défaut et 1 000 maximum |
| `musicPlaylists` | Playlists locales, titres et occurrences `MusicSong` — ajoutées en schéma 6 | Ordre de création puis ordre des titres ; IDs UUID et `queueEntryID` uniques | **50 playlists**, **500 titres/playlist**, titre **120 caractères** |
| `savedCollections` | Albums, playlists et artistes enregistrés — ajoutés en schéma 9 | Plus récents d’abord ; première métadonnée conservée par `browseID` | **50 par type** ; `params` bornés à 2 048 caractères |
| `subscriptions` | ID de chaîne stable, titre, vignette éventuelle, `addedAt` | Ordre initial ; premier exemplaire gagnant | **500** ; un nouvel abonnement est refusé à capacité |
| `history` | Métadonnée vidéo, origine YouTube/Music, `firstPlayedAt`, `lastPlayedAt`, progression valide éventuelle | `lastPlayedAt` décroissant, ID croissant à égalité ; entrée la plus récente gagnante | **500** ; les plus anciennes activités sont évincées |
| `watchLater` | Métadonnée vidéo et `addedAt` | Ordre existant puis nouveautés ; métadonnée existante prioritaire | **500** ; `addedAt` le plus ancien évincé, ID décroissant à égalité |
| `searchHistory` | Requêtes normalisées | Plus récente d’abord, dédoublonnage insensible à la casse | **50** ; les plus anciennes sortent en premier |
| Snapshot complet | JSON trié | Écriture acteur sérialisée | **2 Mio** |
| Copie de secours | Collections enregistrées, abonnements, playlists locales, favoris et Watch Later dans `UserDefaults` | Enveloppe v2 indépendante du snapshot, migration/repli v1 ; snapshot courant prioritaire | **200 Kio** de JSON, avec éviction documentée ci-dessous |

### Statistiques dérivées — branche LOT 11

`YouTubeLocalStatisticsPolicy` ne persiste aucune statistique et ne change pas le **schéma 9**. À chaque affichage de la Bibliothèque Music, il filtre les entrées `history` sur `metadata.origin == .music`, les valide et les dédoublonne avec `YouTubeLocalHistoryPolicy`, puis combine jusqu’à 500 entrées d’historique et 500 favoris. Le score est une hypothèse produit **récence + boost favoris** : l’historique ne contient pas de nombre de lectures et les favoris n’ont pas de date. La politique limite les Top titles / Top artists à 10, chaque mix à 25 titres et le nombre de mixes artiste à 3 ; la vue Music affiche au maximum 6 titres et 3 artistes. Les métadonnées d’un favori enrichissent l’entrée d’historique correspondante sans créer de doublon ; les occurrences dérivées utilisent `statistics-<videoID>` comme `queueEntryID`.

**Settings → Music → History → Clear statistics data** affiche une confirmation Cancel-first. La mutation confirmée retire uniquement les entrées d’historique dont l’origine est Music et vide `favorites` ; elle conserve l’historique YouTube, `musicQueue`, `musicPlaylists` et les autres sections. Elle utilise le repository sérialisé habituel, donc la copie de secours est réécrite avec une liste de favoris vide et un échec d’écriture n’est pas confirmé. L’historique n’est pas ajouté à la copie v2 ; la non-resurrection des statistiques après redémarrage et purge fait partie de la recette device, sans prétendre qu’un contrôle statique la prouve.

### Transfert QR local — branche LOT 9

Le QR ne contient pas les données : il ouvre une page HTTP sur le LAN avec un jeton de session à usage unique et une fenêtre de **3 minutes**. L’export et l’import utilisent deux sessions distinctes. `GET /youtube-local-data/export` télécharge le snapshot complet encodé en JSON trié ; `POST /youtube-local-data/import` accepte uniquement un multipart contenant exactement le jeton et un fichier.

Le format de transfert est le **schéma 9 courant**, pas la copie compactée v2. Il est borné à **1 Mio (1 048 576 octets)** ; un snapshot plus grand est refusé plutôt que tronqué. Le décodage exige les clés de premier niveau exactes, refuse les versions anciennes/futures et les valeurs que `validated()` devrait normaliser ou supprimer, puis compare récursivement le JSON à son réencodage canonique pour rejeter aussi les champs inconnus imbriqués. Ainsi, un export suivi d’un import conserve toutes les sections et occurrences à l’identique. Les anciens snapshots restent conservés et le schéma reste **9** : aucune migration de persistance n’est ajoutée.

Le fichier est décodé et validé avant toute écriture. L’Apple TV affiche ensuite une confirmation avec **Cancel** en premier ; annuler ou fermer le panneau ne change rien. Le remplacement passe par le repository acteur, avec écriture/relecture atomique, copie de secours et restauration de l’ancien snapshot en cas d’échec. Un fichier invalide ou trop grand est refusé sans perte. Le jeton n’est ni journalisé ni persisté et le contenu du fichier n’est pas journalisé ; le fichier exporté contient des données personnelles et doit rester privé.

### Filtres de contenu — schéma 8

« Not interested » masque une vidéo, « Hide channel » masque ses vidéos et sa carte chaîne, et « Hide Shorts » masque les Shorts explicitement détectés par les parseurs existants. Les filtres s’appliquent aux pages Accueil/Explorer/Recherche, aux collections, abonnements, rails locaux et recommandations Up next. Les pages distantes brutes et leurs continuations sont conservées : masquer puis réafficher ne nécessite pas de nouveau réseau et la pagination reste disponible même si tous les éléments visibles sont filtrés.

La liste **Settings → Content filters** permet de réactiver chaque vidéo ou chaîne et de réafficher les Shorts. Si tous les abonnements sont masqués, la page l’indique au lieu d’afficher à tort « No subscriptions yet ». Un lien direct vers une vidéo masquée et une occurrence placée explicitement dans la file restent lisibles ; seule la sélection automatique parmi les recommandations visibles est filtrée.

`YouTubeLocalVideoMetadata.isShort` est optionnel : une ancienne valeur inconnue (`nil`) n’est pas reclassée et reste visible. Seule une valeur connue `true` est masquée par « Hide Shorts ». Les masquages survivent à un redémarrage dans `snapshot-v9.json`. Ils ne sont **pas inclus dans la copie de secours v2** et ne sont donc pas garantis après une purge du cache.

### Copie de secours après purge du cache

La clé `youtube.localData.backup.v2` contient une enveloppe JSON compactée de **version 2**, indépendante du schéma 9 du snapshot. La clé `youtube.localData.backup.v1` est relue en repli puis migrée, sans être réécrite. La copie conserve les `browseID`, titres, types, `params`, sous-titres et dates des collections enregistrées, ainsi que les identifiants, titres, dates, l’origine Watch Later et les `queueEntryID` des autres sections. Les pochettes, artistes, albums et durées des titres, `listItemID`, métadonnées secondaires et **`contentFilters`** ne sont pas copiés ; les vues utilisent leurs replis habituels après restauration et les masquages ne sont pas restaurés après purge.

Si le JSON dépasse **200 Kio** (204 800 octets), les suffixes sont évincés en conservant les préfixes dans l’ordre existant, selon la priorité **collections enregistrées > abonnements > playlists locales > favoris > Watch Later**. Watch Later est donc réduit en premier, puis les favoris, les playlists locales — toujours entières —, les abonnements et enfin les collections enregistrées. La copie peut ainsi être partielle au-delà de cette limite ; le snapshot complet reste la source prioritaire tant qu’il existe.

Au lancement, l’ordre est **snapshot courant → copie de secours → clés legacy**. Sans snapshot, les clés legacy sont d’abord migrées vers le schéma courant, puis les cinq sections de la copie remplacent exactement leurs homologues. Une section vide dans la copie ne laisse donc pas ressusciter une ancienne valeur legacy. Les autres sections ne sont garanties que par le snapshot ou les clés legacy, pas par cette copie de secours.

Les identifiants sont `YouTubeVideoID` (11 caractères validés), `YouTubeChannelID` (`UC` + 22 caractères validés), `browseID` non vide pour les collections et `queueEntryID` pour les occurrences Music. Les textes et `browseID` sont bornés à 500 caractères, les `params` de collection à 2 048, les titres de playlist à 120 et les requêtes à 200. Les vignettes persistées sont limitées à 2 048 caractères, en HTTPS, sans utilisateur, mot de passe, query ou fragment.

Sont exclus des modèles persistés : URLs de flux ou manifestes, HLS, sous-titres signés, en-têtes HTTP, tokens, cookies, credentials, `visitorData`, `PlayRequest`, `MediaSource`, diagnostics et données Stremio/IPTV/Twitch. Aucun titre, ID, requête de recherche ou contenu personnel ne doit être journalisé.

## Identité des occurrences Music

- `videoID` identifie la vidéo ; `queueEntryID` identifie une occurrence dans une file ou une playlist.
- `MusicSong` inclut `queueEntryID` dans `==` et `hash(into:)`. Les listes et mutations ne doivent pas utiliser seulement `videoID`, `listItemID` ou une position de tableau.
- À la validation, un `queueEntryID` vide ou dupliqué est régénéré. Les doublons de `videoID` restent ainsi distinguables.
- `originalQueueIDs` conserve l’ordre initial par occurrence pour désactiver le shuffle et restaurer les titres à venir sans confondre deux occurrences.
- Les playlists utilisent la même identité pour ajouter ou retirer un doublon sans toucher à l’autre occurrence.

## Relation entre récents, progression et historique

- `recents` conserve l’ancien rail d’IDs et son réglage ; il n’est pas l’historique descriptif.
- `progress` conserve les positions utilisées pour la reprise. Le minimum de 5 s, le ratio de fin de 95 %, les valeurs finies et l’éviction existante restent appliqués.
- `history` décrit les lectures explicites YouTube et YouTube Music de l’app. Il ne concerne pas Stremio, IPTV ou Twitch et ne lance aucune lecture au démarrage.
- Une entrée d’historique reste présente même si sa progression devient invalide ou terminée ; dans ce cas, seule la progression est retirée.
- Lors d’une nouvelle lecture du même `videoID`, les métadonnées les plus récentes sont conservées et `firstPlayedAt` reste la plus ancienne date connue. Si la migration avait laissé cette date à `0`, la première nouvelle lecture datée fournit la première date connue ; aucune date legacy n’est inventée.
- La progression peut être mise à jour sans changer `lastPlayedAt`.

## Migrations v1 → v9

| Migration | Effet principal |
| --- | --- |
| **1 → 2** | Construit l’historique depuis l’union des récents, progressions et `musicQueue.current` / `history`, dédoublonnée par `videoID`. Les favoris ne sont pas des lectures et ne sont pas copiés. Une date absente vaut **0 = inconnue**. |
| **2 → 3** | Conserve les sections et initialise `playbackPreferences` avec les valeurs par défaut. Une clé de préférence présente dans un fichier v2 n’est pas reprise. |
| **3 → 4** | Introduit le socle d’identité stable des occurrences de file et de l’ordre original. |
| **4 → 5** | Conserve la file et ajoute les réglages Music — shuffle, repeat, vitesse et qualité — avec leurs valeurs par défaut. |
| **5 → 6** | Conserve les sections et initialise `musicPlaylists` à `[]`. |
| **6 → 7** | Conserve les playlists et force `youtubeMusicPrefetchNext` à **false**. |
| **7 → 8** | Conserve toutes les sections et initialise `contentFilters` à vide. Les anciennes métadonnées sans `isShort` restent inconnues (`nil`). |
| **8 → 9** | Conserve toutes les sections et initialise `savedCollections` à vide. Tout champ `savedCollections` déjà présent dans un fichier v8 est ignoré. |

La copie de secours possède son propre numéro de version, actuellement **2**, indépendant du schéma 9. La migration **v1 → v2** conserve les quatre sections historiques et initialise `savedCollections` à vide, y compris si le champ est déjà présent dans une enveloppe v1. La clé v1 reste conservée et sert de repli de lecture ; une version future inconnue est refusée sans écriture. Ajouter les filtres à cette copie nécessiterait une nouvelle version d’enveloppe et ses migrations ; ils restent exclus.

Le repository lit la v9 puis, si absente, migre la v8, v7, v6, v5, v4, v3, v2 ou v1. Un fichier courant corrompu n’est jamais remplacé silencieusement par une version plus ancienne ou les clés legacy. La plus haute version de fichier est inspectée : un `snapshot-v10.json` futur est refusé avec `unsupportedSchemaVersion`, sans écriture.

Si aucun fichier n’existe, une copie de secours v2 ou v1 valide est restaurée avant toute remigration legacy. Sur un stockage non purgeable, un marqueur v1 à v9 sans aucun fichier provoque toujours `snapshotMissing` au lieu de remigrer des données potentiellement obsolètes. Sur tvOS, le stockage fichier est purgeable : si tvOS a supprimé les snapshots du cache alors que le marqueur subsiste, une nouvelle v9 est recréée depuis la copie de secours puis, pour les autres sections, depuis les clés legacy allowlistées. Une copie corrompue ou d’une version future est signalée sans écrire un snapshot vide ; en son absence, le comportement legacy existant s’applique. Les données présentes uniquement dans le cache purgé et hors des cinq sections sauvegardées restent perdues, y compris les filtres de contenu.

## Fichiers, atomicité et retour arrière

Emplacement courant : `Caches/EnglobeD/YouTubeLocalData/`. Sur Apple TV physique, `Application Support` n’est pas un emplacement d’écriture fiable et tvOS impose que les fichiers hors `UserDefaults` soient purgeables. Les anciens snapshots d’`Application Support/EnglobeD/YouTubeLocalData/` sont relus en secours quand le fichier correspondant est absent du cache ; les nouvelles écritures vont toujours dans `Caches`. Lorsque l’espace manque et que l’app n’est pas au premier plan, tvOS peut supprimer ce cache.

- Les `snapshot-v1.json` à `snapshot-v8.json` et leurs marqueurs correspondants sont conservés pour la migration et le retour arrière.
- `snapshot-v9.json` et `youtube.localData.migrated.v9` représentent l’état courant.
- Chaque écriture est validée et encodée, écrite dans un fichier temporaire du même répertoire, déplacée/remplacée atomiquement puis **relue et comparée**. Le marqueur ne change qu’après ce contrôle.
- La copie UserDefaults est également encodée, bornée puis **relue et décodée** après chaque écriture du snapshot et au chargement d’un snapshot existant. En cas d’échec, le repository tente de restaurer le couple snapshot/copie précédent ; une mutation n’est pas confirmée si sa copie de secours ne peut pas être écrite.
- En cas d’échec après remplacement, le repository tente de restaurer le fichier précédent ; sans précédent, il retire le nouveau fichier partiel. Les anciennes clés et snapshots ne sont jamais supprimés par la migration.
- La normalisation applique les limites documentées et écarte les entrées invalides. Elle ne s’effectue sur disque qu’après une écriture validée ; le fichier précédent reste en place en cas d’échec.

Pour revenir à une ancienne IPA, le snapshot de cette version reste disponible. Les champs ajoutés dans une version plus récente ne sont **pas réinjectés** dans l’ancien snapshot ou `UserDefaults`. Sur une nouvelle installation sans snapshot, l’ancien IPA peut remigrer les clés legacy conservées. La suppression de l’app supprime tout le conteneur.

La restauration après un défaut matériel simultané de l’écriture et de la restauration reste à valider sur Apple TV.

## Abonnements et flux distant

Suivre ou ne plus suivre une chaîne est une écriture locale sur sa page chaîne, sans requête supplémentaire pour connaître l’état. Les IDs invalides ne peuvent pas être suivis. Les doublons conservent l’ordre et la métadonnée initiaux.

L’accueil affiche les chaînes locales même hors ligne. Les nouvelles vidéos sont chargées depuis les pages publiques des chaînes, par groupes de **6 requêtes**, avec au maximum **5 vidéos par chaîne**, puis dédoublonnées par `videoID` dans l’ordre des abonnements. Une génération invalide les réponses d’une ancienne liste. Les états chargement, vide, erreur, erreur partielle et contenu sont distingués ; l’erreur et l’erreur partielle ont une action Réessayer. Une erreur InnerTube ne modifie jamais les abonnements locaux.

Ce flux agrège des pages publiques de chaînes suivies localement ; ce n’est pas un flux de compte Google.

## « À regarder plus tard » et recherche

L’ajout est disponible sur la fiche vidéo et dans le menu Music. Les retraits demandent une confirmation localisée avec « Cancel » en premier. Dans la navigation roadmap, l’appui long ouvre le menu plein écran et le retrait restaure le focus sur la carte voisine ; l’ancien bouton visible reste uniquement dans le mode legacy. À capacité, l’ajout évince l’entrée au `addedAt` le plus ancien ; à date égale, les ID lexicographiquement plus grands sont évincés en premier. L’ordre relatif des entrées conservées ne change pas.

La recherche réutilise `YouTubeDiscoveryClient` et ses transports injectables : filtres vidéo/chaîne/playlist par `params`, continuations avec dédoublonnage stable et identité `(requête, filtre)`. Les filtres date/durée sont expliqués comme indisponibles, car leurs paramètres ne sont pas validés. Les suggestions utilisent un client HTTP injectable, une réponse bornée à 64 Kio et des fixtures JSON/JSONP. Elles sont annulées par `.task(id:)` et leurs erreurs ne bloquent pas la recherche.

L’historique de recherche est écrit uniquement lors d’une soumission explicite. Les espaces sont normalisés, les doublons insensibles à la casse supprimés et les 50 requêtes les plus récentes conservées.

## File Music et session active

La persistance `current` / `upNext` / `history` et `originalQueueIDs` est portée par le schéma courant. Le gestionnaire permet réordonnancement, retrait, vidage et rejeu explicites ; il ne lance aucune lecture à la restauration et ne résout aucune URL au lancement.

« Vider la file » conserve l’historique, qui possède sa propre action d’effacement. Le mini-lecteur et « En lecture » synchronisent la session active via `YouTubeLocalDataCenter.didChange`, y compris après fermeture de l’écran de file, sans persister de session technique. Les mutations de playlists attendent la complétion de l’écriture avant de retourner leur résultat.

La continuation radio, les tokens et les IDs vus sont conservés uniquement dans l’état runtime de `PlayRequest`, jamais dans le snapshot. Seule la file radio plafonnée à **100 titres** est persistée avec le schéma 9 ; après relance, elle redevient une file finie sans rechargement automatique. Gapless reste hors périmètre. Le périmètre réel du mini-lecteur est décrit dans [youtube-music.md](youtube-music.md).

## Vérification

Les tests hermétiques couvrent les round-trips et migrations, leur idempotence, les réglages allowlistés, les échecs d’écriture/relecture avec restauration, les écritures concurrentes, les abonnements, les conflits d’historique, Watch Later, les recherches, les occurrences dupliquées, les collections enregistrées et les URLs interdites. Les tests du LOT 5 couvrent le masquage/réaffichage des vidéos, chaînes et Shorts connus, les métadonnées `isShort` inconnues, les limites de 500 vidéos/chaînes, la conservation des pages/continuations, le round-trip schéma 8 et la migration d’un fichier v7 avec persistance après rechargement. Les tests des copies v1/v2 couvrent leur migration, la restauration après purge, la non-resurrection des suppressions, les occurrences dupliquées, les versions futures/corrompues, la limite de 200 Kio, l’ordre de priorité et le rollback snapshot/copie. Le LOT 6 ajoute aussi un round-trip de persistance schéma 8 pour une occurrence ajoutée à la file, sans migration ni changement de schéma à cette étape. Le LOT 7 ajoute neuf tests pour les collections, les migrations v8→v9 et secours v1→v2, les limites et la purge. **Leur présence ne prouve pas leur exécution sur la révision courante : les sept tests ajoutés au LOT 5, les quatre du LOT 6, les neuf du LOT 7 et les quatre du LOT 8 n’ont pas été exécutés, Swift étant absent.**

Le LOT 9 ajoute **sept tests** : quatre pour le round-trip complet, les champs/versions/tailles invalides et le rollback du remplacement, et trois pour les limites et le parsing multipart. **Ils n’ont pas été exécutés**, Swift et Xcode étant absents.

La branche LOT 11 ajoute **cinq tests** pour le classement récence/favoris, les bornes et l’agrégation artiste, la fusion sans doublon, les entrées vides/invalides/YouTube et l’effacement préservant YouTube/files/playlists/schéma 9. **Ils n’ont pas été exécutés**, Swift et Xcode étant absents ; aucun résultat de calcul n’est donc déclaré validé par une exécution locale.

Exécuter les six suites, les contrôles de localisation, `xcodegen generate` et `bash scripts/make-ipa.sh` selon [validation.md](validation.md), puis recetter sur Apple TV :

- migrations v1→v9 et second redémarrage sans nouvelle migration ;
- suppression du snapshot puis relance : restauration des collections enregistrées, abonnements, playlists, favoris et Watch Later depuis UserDefaults, sans résurrection d’une section supprimée et avec message/Réessayer si la copie est invalide ; les filtres ne sont pas restaurés après cette purge ;
- conservation des réglages, récents, progressions, favoris, files, playlists locales, collections enregistrées, abonnements, historiques, Watch Later, recherches et filtres après un simple redémarrage ;
- masquage/réaffichage d’une vidéo, d’une chaîne et des Shorts sur Accueil, Recherche et Up next, pagination conservée, lien direct et file explicite toujours lisibles, focus voisin et état « All subscriptions are hidden » ;
- doublons de `videoID` avec `queueEntryID` distincts et résultat des écritures asynchrones ;
- suivi hors ligne, reprise, historique YouTube/Music, limites et éviction ;
- recherche/pagination/suggestions/dictée, focus/Retour/VoiceOver et 15 catalogues ;
- export QR puis import du même fichier : comparaison de toutes les sections, deux sessions à jeton unique, expiration de 3 minutes, refus d’un second usage, confirmation Cancel-first et retour du focus ;
- fichier JSON invalide, champ inconnu, schéma ancien/futur et fichier de plus de 1 Mio refusés sans modification ; annulation et échec d’écriture sans perte, puis nouvel export/import après Retry ;
- sur la branche LOT 11, Top titles / Top artists et mixes après lectures Music et favoris, état vide, lecture d’un mix avec la file attendue, focus/Menu/VoiceOver ; Cancel sans effet puis Clear limité à l’historique Music et aux favoris, sans résurrection après redémarrage/purge et avec conservation de YouTube/files/playlists ;
- smoke tests TMDB/IPTV après le découpage de `LocalPairingServer`, puis Stremio/IPTV/Twitch/AetherEngine et absence de secrets dans les snapshots et logs.
