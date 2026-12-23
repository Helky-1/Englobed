# Données locales YouTube / YouTube Music — schéma 7

**État courant — lots 3 à 5 :** le schéma 5 ajoute le shuffle persistant, le repeat Off/All/One, la vitesse Music indépendante et la qualité vidéo Music indépendante. `musicQueue.originalQueueIDs` conserve l’ordre d’origine par occurrence `queueEntryID`, y compris pour les doublons de `videoID`. Le schéma 6 ajoute `musicPlaylists` : jusqu’à **50 playlists locales**, **500 titres par playlist**, titres de **120 caractères** maximum et métadonnées `MusicSong` disponibles hors ligne. Le schéma 7 ajoute `youtubeMusicPrefetchNext`, **false par défaut**, pour le prefetch opt-in d’un seul titre en mémoire. Aucune URL signée n’est persistée dans ce réglage ou dans les snapshots. Les sections ci-dessous décrivent aussi l’historique des lots précédents ; leurs numéros de schéma historiques ne sont pas la version courante.

## Périmètre et décisions

Le lot 5 étend le socle du lot 4 avec les abonnements locaux, l’historique YouTube / Music unifié, « À regarder plus tard » et l’historique local des recherches. Le lot 6 partiel ajoute au schéma 3 les préférences locales de vitesse, de pistes audio/sous-titres et de DVR YouTube. Tout reste sur l’Apple TV : aucun compte Google, OAuth, backend applicatif, cloud ou synchronisation automatique.

**L’import téléphone/QR est reporté par décision produit dans la conversation du lot 5.** Aucun format d’import, serveur, tunnel, relais, QR de transfert ou faux bouton de succès n’est livré. `fileImporter` et `ShareLink` ne sont pas disponibles sur tvOS et l’Apple TV ne peut pas scanner le QR d’un téléphone. Un éventuel appairage LAN devra faire l’objet d’une nouvelle décision produit et sécurité.

La dictée utilise uniquement la dictée système du `TextField` tvOS (appui long sur le bouton Siri). `SFSpeechRecognizer` ne liste pas tvOS ; aucun moteur ou bouton de dictée custom n’est ajouté. Le comportement réel selon l’appareil et la région reste à valider.

Point de départ vérifié : `origin/main` était à `48bb006`, qui contient `0a04dc0` et la PR #37 mergée. L’arbre était propre. `swift`, `xcodebuild` et `xcodegen` sont absents de l’environnement : la compilation et les tests Swift du lot 4 comme du lot 5 ne sont pas présumés fonctionner.

## Inventaire et limites

| Section | Contenu | Ordre / conflit | Limite et éviction |
| --- | --- | --- | --- |
| `settings` | Treize réglages allowlistés, dont shuffle, repeat, vitesse, qualité et prefetch Music | Défauts de migration documentés ci-dessus | Bornes et listes de valeurs validées ; prefetch off |
| `playbackPreferences` | Vitesse YouTube, pistes audio/sous-titres stables et fenêtre DVR optionnelle — schéma 3 | Défaut 1×, aucun choix explicite, DVR off ; écritures sérialisées avec le snapshot | Vitesses 0,25–2× ; DVR nil/300/900 s ; textes et identifiants bornés |
| `recents` | IDs YouTube du rail legacy | Plus récent d’abord | Réglage `youtubeMaxRecents`, distinct de l’historique |
| `progress` | Positions de reprise par `videoID` | Éviction par `updatedAt`, ID à égalité | **50**, distinct des 500 entrées d’historique |
| `favorites` | Favoris Music du lot 4 | Première métadonnée conservée | Inchangé |
| `musicQueue` | `current`, `upNext`, `history`, `originalQueueIDs` optionnel | Ordre d’origine réconcilié par `queueEntryID` | 1000 titres à venir ; historique selon réglage |
| `musicPlaylists` | Playlists locales, titres et occurrences `MusicSong` | Ordre de création puis ordre des titres ; IDs UUID et `queueEntryID` uniques | **50 playlists**, **500 titres/playlist**, titre **120 caractères** ; snapshot total **2 Mio** |
| `subscriptions` | ID de chaîne stable, titre, vignette éventuelle, `addedAt` | Ordre initial ; premier exemplaire gagnant | **500** ; un nouvel abonnement est refusé à capacité |
| `history` | Métadonnée vidéo, origine YouTube/Music, `firstPlayedAt`, `lastPlayedAt`, progression valide éventuelle | `lastPlayedAt` décroissant, ID croissant à égalité ; entrée la plus récente gagnante, existant prioritaire à égalité | **500** ; les plus anciennes activités sont évincées |
| `watchLater` | Métadonnée vidéo et `addedAt` | Ordre existant puis nouveautés ; métadonnée existante prioritaire | **500** ; `addedAt` le plus ancien évincé, ID décroissant à égalité |
| `searchHistory` | Requêtes normalisées | Plus récente d’abord, dédoublonnage insensible à la casse | **50** ; les plus anciennes sortent en premier |
| Snapshot complet | JSON trié | Écriture acteur sérialisée | **2 Mio** |

Les identifiants sont `YouTubeVideoID` (11 caractères validés), `YouTubeChannelID` (`UC` + 22 caractères validés) et, pour la file Music existante, les browse IDs déjà portés par `MusicSong`. Les textes sont bornés à 500 caractères et les requêtes à 200. Les vignettes persistées sont limitées à 2048 caractères, en HTTPS, sans utilisateur, mot de passe, query ou fragment.

Sont exclus des nouveaux modèles : URLs de flux ou manifestes, HLS, sous-titres signés, en-têtes HTTP, tokens, cookies, credentials, `visitorData`, `PlayRequest`, `MediaSource`, diagnostics et données Stremio/IPTV/Twitch. Aucun titre, ID, requête de recherche ou contenu personnel n’est journalisé.

## Relation entre récents, progression et historique

- `recents` conserve l’ancien rail d’IDs et son réglage ; il n’est pas utilisé comme historique descriptif.
- `progress` conserve les positions utilisées par le player pour la reprise. Le minimum de 5 s, le ratio de fin de 95 %, les valeurs finies et l’éviction existante restent appliqués.
- `history` décrit les lectures explicites YouTube et YouTube Music de l’app. Il ne concerne pas les lectures Stremio, IPTV ou Twitch et ne lance aucune lecture au démarrage. Une entrée reste présente même si sa progression devient invalide ou terminée ; dans ce cas, seule la progression est retirée.
- Lors d’une nouvelle lecture du même `videoID`, les métadonnées les plus récentes sont conservées et `firstPlayedAt` reste la plus ancienne date connue. Si la migration avait laissé cette date à `0`, la première nouvelle lecture datée fournit la première date connue ; aucune date legacy n’est inventée. La progression est mise à jour sans changer `lastPlayedAt`.

La migration 1 → 2 construit l’historique depuis l’union des récents, des progressions et de `musicQueue.current` / `musicQueue.history`, dédoublonnée par `videoID`. Les favoris ne sont pas des lectures et ne sont pas copiés. Une date absente dans le schéma 1 vaut **0 = date inconnue** : aucune date n’est inventée. Les progressions fournissent leurs vraies dates. Les sections du lot 4 sont conservées sans double comptage. La migration 2 → 3 conserve toutes les sections et initialise uniquement `playbackPreferences` avec les valeurs par défaut ; une éventuelle clé de préférence présente dans un fichier v2 est ignorée à la lecture et n’est donc pas reprise. La migration 3 → 4 ajoute l’identité stable des occurrences de file ; la migration 4 → 5 conserve la file et ajoute les réglages Music avec leurs valeurs par défaut. La migration 5 → 6 conserve toutes les sections et initialise `musicPlaylists` à `[]`. La migration 6 → 7 conserve les playlists et force `youtubeMusicPrefetchNext` à `false`.

## Abonnements et flux distant

Suivre ou ne plus suivre une chaîne est une écriture locale sur sa page chaîne, sans requête supplémentaire pour connaître l’état. Les IDs invalides ne peuvent pas être suivis. Les doublons conservent l’ordre et la métadonnée initiaux.

L’accueil affiche les chaînes locales même hors ligne. Les nouvelles vidéos sont chargées depuis les pages publiques des chaînes, par groupes de **6 requêtes**, avec au maximum **5 vidéos par chaîne**, puis dédoublonnées par `videoID` dans l’ordre des abonnements. Une génération invalide les réponses d’une ancienne liste. Les états chargement, vide, erreur, erreur partielle et contenu sont distingués ; l’erreur et l’erreur partielle ont une action Réessayer. Une erreur InnerTube ne modifie jamais les abonnements locaux.

Ce flux n’est pas un flux de compte Google : il agrège les pages publiques des chaînes suivies localement.

## « À regarder plus tard » et recherche

L’ajout est disponible sur la fiche vidéo et dans le menu Music. L’accueil local porte les états chargement et erreur/Réessayer ; après chargement, la section « À regarder plus tard » de l’onglet YouTube affiche ses états vide ou contenu. Les retraits demandent une confirmation localisée. À capacité, l’ajout évince l’entrée au `addedAt` le plus ancien ; à date égale, les ID lexicographiquement plus grands sont évincés en premier. L’ordre relatif des entrées conservées ne change pas.

La recherche réutilise `YouTubeDiscoveryClient` et ses transports injectables : filtres vidéo/chaîne/playlist par `params`, continuations avec dédoublonnage stable et identité `(requête, filtre)`. Les filtres date/durée sont explicitement expliqués comme indisponibles, car leurs paramètres ne sont pas validés. Les suggestions utilisent un client HTTP injectable, une réponse bornée à 64 Kio et des fixtures JSON/JSONP. Elles sont annulées par `.task(id:)` et leurs erreurs ne bloquent pas la recherche.

L’historique de recherche est écrit uniquement lors d’une soumission explicite. Les espaces sont normalisés, les doublons insensibles à la casse supprimés et les 50 requêtes les plus récentes conservées.

## Fichiers, migration et atomicité

Emplacement : `Application Support/EnglobeD/YouTubeLocalData/`, jamais `Caches`.

- Les `snapshot-v1.json` à `snapshot-v6.json` et leurs marqueurs `youtube.localData.migrated.v1` à `.v6` sont conservés pour la migration et le retour arrière.
- `snapshot-v7.json` et `youtube.localData.migrated.v7` sont ajoutés pour le prefetch Music opt-in.
- Le repository lit la v7 puis, si absente, migre la v6, v5, v4, v3, v2 ou v1. Un fichier courant corrompu n’est jamais remplacé silencieusement par une version plus ancienne ou les clés legacy. La plus haute version de fichier est inspectée : un `snapshot-v8.json` futur est refusé avec `unsupportedSchemaVersion`, sans écriture.
- Si aucun fichier n’existe, les clés legacy allowlistées sont migrées directement vers la v7. Si un marqueur v1 à v7 existe sans aucun fichier, `snapshotMissing` est signalé au lieu de remigrer des données potentiellement obsolètes.
- Chaque écriture est validée et encodée, écrite dans un fichier temporaire du même répertoire, déplacée/remplacée atomiquement puis **relue et comparée**. Le marqueur ne change qu’après ce contrôle.
- En cas d’échec après remplacement, le repository tente de restaurer le fichier précédent ; sans précédent, il retire le nouveau fichier partiel. Les anciennes clés, la v1 et la v2 ne sont jamais supprimées.

Pour revenir à l’IPA du lot 5 après une migration v2 → v3, l’ancien `snapshot-v2.json` reste disponible. Les changements effectués ensuite dans la v3, y compris les préférences de lecture, ne sont pas réinjectés dans la v2 ou `UserDefaults`. Pour revenir plus loin à l’IPA du lot 4, `snapshot-v1.json` reste également disponible selon le même principe. Sur une nouvelle installation sans snapshot, l’ancien IPA remigrera les clés legacy conservées. La suppression de l’app supprime tout le conteneur.

Pour revenir à un IPA antérieur au lot 3, `snapshot-v4.json` reste disponible ; les réglages et l’ordre original ajoutés dans la v5 ne sont pas réinjectés dans la v4. Pour revenir à un IPA antérieur au lot 4, `snapshot-v5.json` reste disponible ; les playlists ajoutées dans la v6 ne sont pas réinjectées dans la v5. Pour revenir à un IPA antérieur au lot 5, `snapshot-v6.json` reste disponible ; le réglage de prefetch de la v7 n’y est pas réinjecté.

La normalisation applique les limites documentées et écarte les entrées invalides. Elle ne s’effectue sur disque qu’après une écriture validée ; le fichier précédent reste en place en cas d’échec. La restauration après un défaut matériel simultané de l’écriture et de la restauration reste à valider sur Apple TV.

## File Music et gestionnaire partiel du lot 7

La persistance `current` / `upNext` / `history` est conservée dans le schéma 6. Le champ optionnel `originalQueueIDs` permet de désactiver le shuffle et de restaurer les titres à venir dans leur ordre d’origine sans confondre deux occurrences du même `videoID`. Les playlists locales utilisent la même identité d’occurrence pour ajouter ou retirer un doublon sans toucher à l’autre occurrence. Le gestionnaire partiel du lot 7 permet des actions explicites de réordonnancement, retrait, vidage et rejeu ; il ne lance aucune lecture à la restauration et ne résout aucune URL au lancement. « Vider la file » conserve l’historique, qui possède sa propre action d’effacement. La passe mini-lecteur/« En lecture » synchronise la session active via `YouTubeLocalDataCenter.didChange`, y compris après fermeture de l’écran de file, sans persister de session technique. Les règles de conflit et les limites sont documentées dans [`youtube-lot7.md`](youtube-lot7.md) et [`youtube-lot7-now-playing.md`](youtube-lot7-now-playing.md). Radio infinie et gapless restent reportés ; le mini-lecteur et « En lecture » sont **implémentés statiquement, recette différée**.

## Vérification

Des tests hermétiques sont ajoutés pour les round-trips v1/v2/v3, les migrations et leur idempotence, la conservation des sections des lots 4 et 5, les préférences de lecture et leur allowlist, les échecs d’écriture/relecture avec restauration, les écritures concurrentes, les abonnements, les conflits d’historique, « À regarder plus tard », les recherches, les suggestions/filtres/pages avec doubles HTTP et fixtures, ainsi que les URL interdites. Leur exécution reste obligatoire sur un poste Swift : les ajouter ne prouve pas qu’ils passent.

Commandes tentées dans l’environnement du lot 5 :

```bash
swift test --package-path Packages/YouTubeKit       # exit 127 : swift absent
swift test --package-path Packages/YouTubeMusicKit  # exit 127 : swift absent
swift test --package-path Packages/StremioKit       # exit 127 : swift absent
swift test --package-path Packages/IPTVKit          # exit 127 : swift absent
swift test --package-path Packages/TwitchKit        # exit 127 : swift absent
swift test --package-path Packages/EnglobeDCore     # exit 127 : swift absent
python3 scripts/localization/build.py --sync-youtube
python3 scripts/localization/build.py --check-youtube
git -c core.whitespace=cr-at-eol diff --check
```

Les tests Swift sont donc **ajoutés mais non exécutés**. Sur macOS, exécuter réellement les six commandes, `xcodegen generate` et `scripts/make-ipa.sh`, puis la recette Apple TV : deux redémarrages après migration, conservation du lot 4, suivi hors ligne, historique YouTube/Music sans doublon, reprise et « From the start », limites, recherche/pagination/suggestions/dictée, focus/Retour/VoiceOver, 15 catalogues et smoke tests Stremio/IPTV/Twitch/AetherEngine. Les scénarios d’import réel sont reportés avec le mécanisme.

Pour le lot 6 partiel, les six commandes `swift test` ont de nouveau retourné exit 127 (`swift: command not found`) ; la localisation et `git -c core.whitespace=cr-at-eol diff --check` ont réussi. Le périmètre livré/reporté et la checklist de migration v3, vitesse, pistes, DVR et fiche sont dans [`youtube-lot6.md`](youtube-lot6.md). Aucun test Swift, build IPA ou comportement device n’est présumé validé.

Pour le lot 3, des tests hermétiques couvrent la migration 4 → 5, les nouveaux réglages Codable, le shuffle avec doublons, la restauration/réconciliation de l’ordre original, le repeat et le minuteur. Ils sont **ajoutés mais non exécutés** dans cet environnement sans Swift. La parité de localisation réussit avec **258 clés et 15 catalogues** ; la compilation, les tests Swift et la recette Siri Remote/Apple TV restent à exécuter sur macOS et Apple TV.

Pour le lot 4, des tests hermétiques couvrent la migration 5 → 6, le round-trip des playlists, les doublons, les limites, la validation et la suppression par occurrence. Ils sont également **ajoutés mais non exécutés** ici. La parité de localisation atteint **266 clés et 15 catalogues**. La création, le focus des feuilles, la lecture d’une playlist et la persistance après redémarrage restent à recette sur Apple TV.

Pour le lot 5, les tests mockés couvrent les continuations radio, les tokens imbriqués, les doublons entre pages, les boucles de tokens, les limites et la politique de prefetch. La migration 6 → 7 et le défaut opt-in sont couverts séparément. Ces tests sont **ajoutés mais non exécutés** sans Swift. La parité de localisation atteint **268 clés et 15 catalogues** ; le réseau réel, l’annulation et la consommation mémoire restent à valider sur Apple TV.
