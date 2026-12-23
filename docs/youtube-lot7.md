# Archive — lot 7 historique, gestionnaire de file Music

> **Archive de la PR #41, mergée le 23 décembre 2026.** Cette fiche décrit la première passe du gestionnaire de file et le schéma 3 de l’époque. Elle ne décrit plus `main` : le schéma courant est **7**, les playlists, contrôles Music et correctifs d’occurrences ont été ajoutés depuis. Pour l’état actuel, consulter [YouTube Music](youtube-music.md), [les données locales](youtube-local-data.md), [la roadmap](youtube-roadmap-status.md) et [la validation](validation.md).

## Statut de la passe historique

Périmètre partiel explicitement autorisé après un gate du lot 6 non levé à cette étape. Cette passe a ajouté uniquement le gestionnaire de file Music. **Le code Swift et les tests étaient écrits mais n’étaient pas compilés ni exécutés dans l’environnement Linux de développement de la passe.** Aucun comportement n’était alors déclaré validé sur Apple TV.

Point de départ : `origin/main` à `4a0b035`, arbre propre. Branche : `vibe/music-queue-lot7-203fb8`.

## Suite — mini-lecteur et « En lecture »

La passe suivante, sur `vibe/music-now-playing-lot7-c446f2`, ajoute statiquement le mini-lecteur et l’écran « En lecture » avec le périmètre arbitré **Shell + destinations Music**. Son statut est **implémenté statiquement, recette différée** ; le présent document conserve le périmètre historique du gestionnaire de file. Voir [`youtube-lot7-now-playing.md`](youtube-lot7-now-playing.md) pour le code livré, les limites de covers, les commandes exécutées et la checklist Apple TV obligatoire.

## Livré dans le code

- Nouvelle destination Music `musicQueue`, ouverte uniquement par le bouton **File d’attente**. Retour par bouton ou Menu, avec restauration du focus sur le bouton d’ouverture.
- Affichage de la vraie persistance schéma 3 `current` / `upNext` / `history`, avec états chargement, vide, erreur/Réessayer et contenu.
- Réordonnancement de `upNext` par actions explicites Monter/Descendre ; aucune action aux bornes.
- Retrait explicite dans la section choisie, sans avance automatique. Suppression du titre courant sans lire automatiquement le suivant.
- **Vider la file** avec confirmation : retire `current` et `upNext`, conserve `history`. **Effacer l’historique** est une action séparée avec confirmation.
- Rejeu explicite d’un titre par le `PlayFlow` et le moteur partagés, avec transmission de `current`, `upNext` et `history`. Aucun second player et aucune lecture au chargement de l’app ou de l’écran.
- Identité du titre et dédoublonnage par `videoID`, pas par `listItemID` ou par index. L’identité SwiftUI et la cible de scroll sont préfixées par la section afin de distinguer un même `videoID` présent dans deux sections. Focus déplacé avec la ligne après réordonnancement et vers une ligne adjacente après suppression. Une requête `.task(id:)` ramène la ligne cible dans le scroll et respecte Reduce Motion.
- Générations de mutation : une ancienne complétion ne peut plus changer le focus ou l’état d’erreur d’une action plus récente. Les mutations sont invalidées au-dismiss. Les écritures restent sérialisées et atomiques ; une écriture déjà engagée n’est pas interrompue.
- Dix nouvelles clés localisées via `L()` dans les 15 catalogues. Les pochettes décoratives sont masquées à VoiceOver et les boutons icône ont un libellé contenant le titre.

## Reporté ou non livré

- Mini-lecteur persistant et écran « En lecture » plein écran : reportés **dans cette passe historique**. Ils sont écrits statiquement dans la passe suivante documentée ci-dessus, sans validation device ; aucune architecture parallèle n’est simulée.
- Radio infinie : reportée. Le client `next`/`RDAMVM` existant ne suit pas de continuation de radio. La radio finie existante n’est pas modifiée dans ce périmètre.
- Gapless/préchargement : reporté. Les API AetherEngine 7.85.0 existent, mais les routes YouTube audio-only, les formats et les fallbacks ne sont pas validés sur Apple TV.
- Aléatoire et répétition un/tout, bascule audio/clip, paroles manuelles et volume homogène : non livrés.
- Lot 8, compte Google/OAuth, cloud, télémétrie, nouvelle dépendance et schéma 4 : aucun ajout.

## Règles de conflit et identité

- `videoID` est l’identité stable entre file, player et snapshot. En cas de doublon, la première métadonnée rencontrée est conservée.
- Un déplacement ne change que `upNext` ; `current` et `history` sont inchangés.
- Un retrait ne change que la section visée. Il ne dédoublonne pas silencieusement les autres sections et ne déclenche aucune lecture.
- Rejouer le titre courant conserve sa file, puis dédoublonne `upNext` et exclut du historique les titres désormais actifs.
- Rejouer un titre de `upNext` conserve uniquement les titres qui le suivent. Les titres sautés avant lui sont retirés de la file active et le précédent `current` est ajouté à `history`, comme dans le comportement de lecture existant.
- Rejouer un titre de `history` le retire de l’historique et replace le précédent `current` au début de `upNext`. Les identifiants actifs sont exclus de l’historique et la limite de historique Music existante est appliquée.
- Une résolution qui échoue avant la présentation du player ne réécrit pas la file depuis la vue. Le retry et l’expiration d’URL restent ceux du link player existant ; leur comportement device reste à valider.
- Aucune URL de flux, URL signée, manifeste, en-tête, token, cookie, credential, `visitorData`, `PlayRequest`, `MediaSource` ou diagnostic brut n’est ajouté au snapshot. Aucun nouveau journal n’est écrit.

## Fichiers principaux

- `Packages/YouTubeMusicKit/Sources/YouTubeMusicKit/YouTubeMusicQueueEditor.swift` : opérations pures et règles de conflit.
- `Packages/YouTubeMusicKit/Sources/YouTubeMusicKit/YouTubeMusicQueueGeneration.swift` : acceptation des complétions par génération et annulation.
- `TV/Sources/MusicQueueStore.swift` : état `@MainActor`, mutations sérialisées via `YouTubeLocalDataCenter`.
- `TV/Sources/MusicQueueView.swift`, `MusicQueueContentView.swift`, `MusicQueueSectionView.swift`, `MusicQueueRowView.swift` : écran et focus Siri Remote.
- `TV/Sources/MusicView.swift`, `NavigationRoutes.swift`, `Shell.swift`, `PlayFlow.swift` : entrée, navigation et rejeu par le flux existant.
- `scripts/localization/tv-strings.json` et `TV/Localization/*/Localizable.strings` : 242 clés YouTube/Music dans chaque catalogue après cette passe.

Le schéma reste **3**. Aucune migration n’est ajoutée et les snapshots v1/v2/v3 ne sont pas modifiés par ce changement de modèle.

## Tests écrits

- Réordonnancement, bornes, conservation des autres sections et identité.
- Retraits par section, vidages indépendants et focus adjacent.
- Rejeu depuis `current`, `upNext` et `history`, titres sautés, dédoublonnage stable et limite d’historique.
- Persistance d’une file éditée dans le schéma 3 après recréation du repository.
- Rejet des complétions obsolètes ou annulées par `YouTubeMusicQueueGeneration`.

Les tests utilisent les doubles et fixtures existants, sans réseau. Leur présence ne prouve pas leur exécution.

## Vérifications réellement exécutées

```bash
python3 scripts/localization/build.py --sync-youtube
# Réussi : 242 clés synchronisées dans chacun des 15 catalogues.

python3 scripts/localization/build.py --check-youtube
# Réussi : parité de 242 clés dans les 15 catalogues.

python3 -m json.tool scripts/localization/tv-strings.json
# Réussi.

git -c core.whitespace=cr-at-eol diff --check
# Réussi.

swift test --package-path Packages/YouTubeKit
swift test --package-path Packages/YouTubeMusicKit
swift test --package-path Packages/StremioKit
swift test --package-path Packages/IPTVKit
swift test --package-path Packages/TwitchKit
swift test --package-path Packages/EnglobeDCore
# Chacune retourne exit 127 : /usr/bin/bash: line 1: swift: command not found.
# Aucun test n’a été exécuté.
```

`xcodebuild` et `xcodegen` sont absents ; `xcodegen generate` et `scripts/make-ipa.sh` n’ont pas été exécutés. Les permissions du script IPA sont inchangées (`644`).

## Recette macOS requise

```bash
swift test --package-path Packages/YouTubeKit
swift test --package-path Packages/YouTubeMusicKit
swift test --package-path Packages/StremioKit
swift test --package-path Packages/IPTVKit
swift test --package-path Packages/TwitchKit
swift test --package-path Packages/EnglobeDCore
python3 scripts/localization/build.py --sync-youtube
python3 scripts/localization/build.py --check-youtube
python3 -m json.tool scripts/localization/tv-strings.json
git -c core.whitespace=cr-at-eol diff --check
xcodegen generate
scripts/make-ipa.sh
```

## Checklist Apple TV

1. **Migration et redémarrages** : partir de `main`/`4a0b035` avec des données réelles des lots 4 à 6, installer l’IPA, effectuer deux redémarrages et vérifier la conservation de tous les réglages, récents, progressions, favoris, files, abonnements, historiques, Watch Later et recherches.
2. **File persistée** : réordonner, retirer dans chaque section, vider la file, effacer séparément l’historique et rejouer ; vérifier l’ordre et les métadonnées après redémarrage, sans doublon dans une même section, y compris avec le même `videoID` dans deux sections différentes.
3. **Focus et Retour** : vérifier Monter/Descendre aux bornes, focus adjacent après suppression, position de scroll y compris pour deux lignes partageant un `videoID` dans des sections différentes, bouton Retour et Menu, puis restauration du focus sur le bouton File d’attente.
4. **Player unique** : rejouer depuis chaque section, ouvrir/fermer le plein écran et confirmer l’absence de second player, de lecture au lancement et de lecture automatique à l’ouverture de la file.
5. **Indisponibilité** : retirer une autorisation ou laisser expirer une URL sur un titre de test, utiliser le retry existant et vérifier qu’aucun faux succès ni changement silencieux de file n’est présenté.
6. **Radio** : confirmer que la radio infinie est marquée non livrée et qu’aucun indicateur ou rechargement automatique n’est montré.
7. **Gapless** : confirmer qu’aucun indicateur gapless n’est montré et qu’aucune transition n’est simulée.
8. **Non-régression lot 6** : rejouer vitesse VOD, absence de vitesse sur direct, pistes audio/sous-titres, routes sans `selectAudioTrack`, DVR basé sur la vraie `seekableLiveRange` et fiche vidéo.
9. **Accessibilité et charge** : parcourir toute la file à la Siri Remote et avec VoiceOver, vérifier les 15 catalogues, le Mode Allégé, les translations longues et une file approchant la limite de 1 000 titres sans saturation mémoire observable.
10. **Smoke tests** : YouTube, Music, Stremio, IPTV et Twitch ; confirmer que les fonctions reportées ci-dessus restent explicitement marquées comme non livrées.
