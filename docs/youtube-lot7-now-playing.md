# Archive — lot 7 historique, mini-lecteur Music et « En lecture »

> **Archive de la PR #42, mergée le 23 décembre 2026.** Cette fiche conserve le périmètre arbitré et les preuves de la première passe du mini-lecteur, avec le schéma 3 de l’époque. Elle ne décrit plus tout l’état courant : le schéma est désormais **7** et des overlays `PlayFlow`, playlists et contrôles Music ont été ajoutés ou corrigés. Pour le périmètre réel et les preuves actuelles, consulter [YouTube Music](youtube-music.md), [la roadmap](youtube-roadmap-status.md) et [la validation](validation.md).

## Statut de la passe historique

**Implémenté statiquement, recette différée à cette étape.** Le code Swift et les tests ont été écrits et relus statiquement, mais **rien n’a été compilé ni exécuté avec Swift, Xcode ou une Apple TV dans l’environnement Linux de développement de la passe**. Aucun comportement, focus, transition audio ou migration n’était alors déclaré validé sur device. La PR est restée **draft** pendant le développement. Sur décision explicite de l’utilisateur, son merge dans `main` a été autorisé sans recette préalable ; cette dérogation de livraison ne constituait pas une validation.

Point de départ vérifié : `origin/main` à `76df3ad`, arbre propre, PR #40 et #41 mergées. Branche : `vibe/music-now-playing-lot7-c446f2`. Les branches du gestionnaire de file précédent n’ont pas été réutilisées.

## Périmètre arbitré

L’utilisateur a retenu **« Shell + destinations Music »** :

- le mini-lecteur est visible dans tous les onglets du shell principal et les destinations `NavigationStack`, y compris la file Music ;
- « En lecture » plein écran masque le mini-lecteur pendant sa présentation, sans interrompre la session ;
- sur les autres `fullScreenCover` et feuilles **sans nouvelle lecture**, Music ou non Music (fiches, collections, menus, paroles, réglages), **l’audio continue mais le mini-lecteur est masqué** ; une présentation qui lance une lecture non Music arrête au contraire la session Music ;
- une visibilité du mini-lecteur sur toutes ces présentations n’est **pas livrée**. Elle demanderait soit un modifier partagé sur chaque présentation, avec des risques de focus et de non-régression Stremio/IPTV/Twitch, soit une refonte transverse de la navigation, hors de cette passe.

Cette limite est volontaire et explicite ; le scope n’a pas été réduit silencieusement à Music.

## Livré dans le code

### Propriété unique et transitions

- `EnglobeDTVApp` possède l’unique `MusicPlaybackSession` `@Observable @MainActor`. Celle-ci retient le `PlayerModel` Music et réutilise `SharedEngine` ; elle ne crée ni moteur ni `PlayerModel` concurrent.
- `PlayFlow` présente `MusicNowPlayingView` pour Music et conserve `PlayerScreen` pour les autres sources. Une nouvelle lecture non Music arrête la session Music avant d’utiliser le moteur partagé. Les bande-annonces directes de `DetailView` appliquent la même règle dans `playTrailer()`, avant l’affectation qui présente le `PlayerScreen`, sans dépendre d’un `onChange` ultérieur.
- Les previews inline `CardPreview`, qui utilisent un `AVPlayer` séparé, sont annulées et désactivées tant qu’une session Music est active. Elles ne reprennent pas automatiquement à la fin de celle-ci.
- Mini-lecteur ↔ « En lecture » réutilise le même `request.id` et le même modèle, sans `load()` : position, vitesse, pistes et file restent dans le modèle/moteur existants. La conservation effective reste à mesurer sur Apple TV.
- `videoID` identifie le titre, `request.id` identifie la présentation et une génération monotone identifie les opérations. Les réponses et commandes d’une ancienne génération sont rejetées.
- Un changement de titre annule l’opération précédente. L’ancien modèle n’est arrêté qu’après résolution du suivant ; les générations de `PlayerModel` continuent de filtrer les événements moteur tardifs.

### Mini-lecteur

- Pochette bornée via `ImageMemoryCache`, titre et artiste lus depuis `session.model`, jamais depuis un état parallèle.
- Lecture/pause, ouverture du plein écran, et précédent/suivant uniquement lorsqu’une cible réelle existe dans `queue` ou `youTubeQueueHistory`.
- Bouton central Réessayer si le titre courant est en échec ; Réessayer le titre suivant reste une action distincte du bandeau d’erreur.
- Aucun lancement de lecture au démarrage, au chargement du snapshot ou à la restauration de la file.
- `safeAreaInset` global au shell, anneau de focus visible, labels VoiceOver et restauration du focus sur le bouton d’ouverture après Retour.
- Si la cible précédent/suivant focalisée disparaît après une mutation de file, le focus revient explicitement au bouton d’ouverture.

### Écran « En lecture »

- Pochette, titre, artiste, album, progression et commandes réelles ; pas d’aléatoire, répétition ou commande simulée.
- Fond d’artwork statique et peu lumineux, sans boucle d’animation. Reduce Motion et Mode Allégé utilisent un dégradé statique sans image d’artwork en fond ; les paroles ne défilent plus animément avec Reduce Motion.
- Réutilisation de `LyricsPanelView` et des paroles LrcLib déjà chargées par `PlayerModel`. « No lyrics available » est affiché si la liste est vide ; aucune parole n’est inventée.
- Accès à la file existante par `Route.musicQueue`, sans dupliquer son état. Ouverture de la file sans voler son focus initial ; Retour simple vers le mini-lecteur.
- États chargement, vide, erreur/Réessayer et contenu. Les erreurs du modèle et de la session sont lues, mais seul un message générique localisé est affiché, jamais un diagnostic brut.
- Siri Remote : Retour, Play/Pause, boutons et zone de paroles focusables. VoiceOver : textes des boutons icône, valeur du titre sur le mini, label de progression et pochettes décoratives masquées.

### File, cycle de vie et données

- La notification `YouTubeLocalDataCenter.didChange`, reçue à la racine de l’app, synchronise la file active même si l’écran de file s’est fermé avant la fin d’une écriture. Les snapshots identiques sont ignorés.
- Réordonner ou retirer des titres à venir/historique met à jour le `PlayRequest` actif sans reload ni changement de position. Un `current` différent est ignoré pour éviter d’écraser une nouvelle session.
- Supprimer le courant ou vider la file arrête la session sans lire automatiquement le suivant. Rejouer reste une action explicite par `PlayFlow`.
- La politique d’arrière-plan existante est appliquée à la racine : si « Audio en arrière-plan » est off, Music est mise en pause ; si elle est on, le backend audio existant continue. Appels, interruptions, écran verrouillé et reprise système restent délégués à AetherEngine et doivent être recettés.
- L’expiration d’URL utilise `PlayerModel.retryPlayback()` et le résolveur YouTube existant. En cas d’échec simultané du courant et d’un suivant, la priorité de retry est au courant.
- Now Playing système, métadonnées, pochette et commandes next/previous existants sont réutilisés via `MusicNowPlaying`.

## Reporté ou non livré

- Mini-lecteur visible sur les autres covers/feuilles, Music ou non Music, comme détaillé dans le périmètre arbitré.
- Radio infinie, gapless/préchargement, aléatoire, répétition un/tout, bascule audio/clip, paroles manuelles/décalage, volume homogène et lot 8.
- Schéma 4, migration, compte Google/OAuth, backend, cloud automatique, télémétrie, nouvelle dépendance, package ou target.
- Validation de compilation, tests Swift exécutés, build IPA et validation Apple TV : **non effectués ici**.

## Données locales et confidentialité

Le schéma reste **3**. Aucun champ de session n’est ajouté au snapshot. Ne sont pas persistés : `PlayerModel`, `MusicPlaybackSession`, `PlayRequest`, `MediaSource`, position technique de session, génération, URL de flux ou signée, manifeste, en-tête, token, cookie, credential, `visitorData` ou diagnostic brut.

Les nouvelles vues n’écrivent aucun journal. Les métadonnées affichées ne sont ni journalisées ni ajoutées à une allowlist de persistance. Les images restent bornées par le cache existant, y compris en Mode Allégé.

## Fichiers principaux

- `TV/Sources/MusicPlaybackSession.swift` : propriété, génération, démarrage, retry, file et cycle de vie.
- `TV/Sources/MusicPlaybackEnvironment.swift` : action d’ouverture `@Entry` ; la session unique est injectée comme objet `@Environment(MusicPlaybackSession.self)`.
- `TV/Sources/MusicMiniPlayerView.swift`, `MusicMiniPlayerFocus.swift` : mini-lecteur et focus.
- `TV/Sources/MusicNowPlayingView.swift`, `MusicNowPlayingContentView.swift`, `MusicNowPlayingControlsView.swift` : écran et commandes.
- `TV/Sources/MusicNowPlayingArtworkView.swift`, `MusicNowPlayingBackground.swift`, `MusicNowPlayingLyricsView.swift`, `MusicNowPlayingStateView.swift` : contenu, fond, paroles et états.
- `TV/Sources/PlayFlow.swift`, `Shell.swift`, `TVApp.swift`, `CardPreview.swift`, `DetailView.swift`, `DetailView+Header.swift`, `DetailView+Sections.swift` : présentation, annulation et exclusion des players concurrents.
- `Packages/YouTubeMusicKit/Sources/YouTubeMusicKit/YouTubeMusicPlaybackSessionPolicy.swift` : politiques pures de transition, file, focus et retry.
- `Packages/YouTubeKit/Sources/YouTubeKit/YouTubeMusicPlaybackPolicy.swift` : politique de pause en arrière-plan.

## Tests écrits, sans réseau

Les doubles et fixtures couvrent :

- propriété unique, réutilisation mini ↔ plein écran sans reload demandé et arrêt lors d’un changement de source ;
- identité de requête, rejet des anciennes générations/commandes et annulation ;
- mises à jour de file correspondant au courant, conflit de `current` et suppression du courant ;
- visibilité du mini et restauration du focus, y compris ouverture de la file ;
- priorité de retry entre titre courant expiré, titre suivant indisponible et dernière requête ;
- pause en arrière-plan selon le réglage Music et absence d’effet hors Music/arrière-plan ;
- schéma 3, allowlist et absence de champs interdits, migrations v1/v2/v3, écritures atomiques sérialisées et absence de course dans les tests repository existants.

Ces tests prouvent uniquement les politiques pures. Ils ne prouvent ni la conservation audio réelle, ni le focus SwiftUI, ni les interruptions, ni les migrations sur device. Les tests UI et device restent dans la checklist ci-dessous.

## Revue statique `swiftui-pro`

Revue effectuée sur les API, vues, data flow, navigation, design, accessibilité, localisation, performance, concurrence et hygiène, avec la cible réelle **tvOS 18 / Swift 5 app, packages swift-tools 6.1**. Corrections intégrées : `@Entry`, anneaux de focus, zone de paroles focusable, labels VoiceOver, Reduce Motion, exclusion de `CardPreview`, synchronisation de file hors cycle de vie de la vue, priorité de retry, erreurs du modèle lues sans diagnostic brut et arrêt de Music dans `playTrailer()` avant la présentation de la bande-annonce, afin de ne pas dépendre de l’ordre d’un `onChange` par rapport au démarrage du `PlayerScreen`. La tâche de résolution de la bande-annonce est aussi annulée au changement de titre ou à la disparition de la fiche, et sa complétion vérifie `Task.isCancelled` avant de pouvoir arrêter Music ou présenter un player.

Aucun build ni analyseur Swift n’a été disponible : cette revue ne doit pas être transformée en preuve de compilation.

## Commandes réellement exécutées ici

Réussies :

```bash
python3 scripts/localization/build.py --sync-youtube
# 251 clés YouTube/Music synchronisées dans chacun des 15 catalogues.

python3 scripts/localization/build.py --check-youtube
# YouTube localization parity OK: 251 keys, 15 catalogues.

python3 -m json.tool scripts/localization/tv-strings.json
# JSON valide.

git -c core.whitespace=cr-at-eol diff --check
git -c core.whitespace=cr-at-eol diff --check origin/main...HEAD
# Aucune erreur de whitespace.
```

La première synchronisation a échoué sur les traductions manquantes, puis les neuf clés ont été ajoutées avant les réussites ci-dessus.

Échecs/outils absents, aucun test exécuté :

```bash
swift test --package-path Packages/YouTubeKit
swift test --package-path Packages/YouTubeMusicKit
swift test --package-path Packages/StremioKit
swift test --package-path Packages/IPTVKit
swift test --package-path Packages/TwitchKit
swift test --package-path Packages/EnglobeDCore
# Chacune : exit 127 — bash: line 1: swift: command not found.

xcodegen generate
# exit 127 — bash: line 1: xcodegen: command not found.

scripts/make-ipa.sh
# exit 126 — bash: line 1: scripts/make-ipa.sh: Permission denied (mode 644 inchangé).

bash scripts/make-ipa.sh
# exit 127 après les avertissements de secrets unset :
# scripts/make-ipa.sh: line 74: xcodegen: command not found.
# project.gen.yml et build/version.txt créés avant l’échec ont été retirés.
```

`xcodebuild` est également absent. Aucun workflow manuel, sonde réseau, test de charge ou service exposé n’a été lancé.

## Recette macOS obligatoire avant merge

Sur macOS avec la toolchain du projet :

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
git -c core.whitespace=cr-at-eol diff --check origin/main...HEAD
xcodegen generate
scripts/make-ipa.sh
```

Consigner les commandes et erreurs exactes. Ne pas modifier silencieusement les permissions du script IPA. Tant que ces commandes et la recette device ne sont pas réussies, le statut reste « implémenté statiquement, recette différée ».

## Checklist Apple TV obligatoire

1. **Installation et migrations**
   - [ ] Sur macOS, exécuter les six tests Swift, `xcodegen generate` et `scripts/make-ipa.sh` sans erreur.
   - [ ] Installer depuis une base contenant les données réelles des lots 4 à 7, puis effectuer deux redémarrages.
   - [ ] Vérifier la conservation de toutes les données et les migrations v1/v2/v3, leur idempotence, les limites et l’absence de schéma 4.
   - [ ] Vérifier qu’aucun `PlayRequest`, `MediaSource`, URL signée, token, diagnostic ou champ de session n’apparaît dans `snapshot-v3.json`.

2. **Player unique et scope de navigation**
   - [ ] Naviguer dans Music puis dans tous les onglets et `NavigationStack` avec le mini-lecteur, sans second player ni interruption involontaire.
   - [ ] Ouvrir fiches, collections, menus, feuilles de paroles Music, réglages et autres covers/feuilles sans lancer de nouvelle lecture : vérifier que l’audio continue, que le mini est masqué comme documenté, puis qu’il réapparaît au Retour.
   - [ ] Vérifier que les previews `CardPreview` ne démarrent pas pendant Music et ne reprennent pas automatiquement après.
   - [ ] Lancer Stremio, IPTV, Twitch, YouTube non Music et une bande-annonce : vérifier l’arrêt explicite de Music et l’absence de deux modèles moteurs actifs.
   - [ ] Quitter la fiche ou changer de titre pendant la résolution d’une bande-annonce, puis démarrer Music : vérifier que l’ancienne complétion n’ouvre aucun player et n’arrête pas cette nouvelle session.

3. **Transitions et focus**
   - [ ] Ouvrir/fermer « En lecture » par bouton et Menu/Retour, sans rupture audio ni reload ; vérifier position, vitesse, pistes et file.
   - [ ] Vérifier le focus initial, le Retour prévisible, la restauration sur le bouton du mini et la position de scroll des pages montées.
   - [ ] Ouvrir la file depuis « En lecture » : vérifier que la file reçoit le focus et que le mini ne le vole pas.
   - [ ] Retirer la cible précédent/suivant focalisée : vérifier le repli de focus documenté.

4. **Commandes réelles**
   - [ ] Tester play/pause, next/previous, réessai, fin de titre/replay et avance automatique uniquement si le réglage existant l’active.
   - [ ] Vérifier que next/previous sont absents sans cible réelle et que les commandes Now Playing système correspondent à la file.
   - [ ] Tester paroles synchronisées, texte simple, réglage Paroles off et absence de paroles, sans contenu simulé.

5. **Interruptions et indisponibilité**
   - [ ] Tester appel, Siri, interruption audio, arrière-plan avec le réglage on/off, écran verrouillé et retour au premier plan.
   - [ ] Laisser expirer une URL puis utiliser Réessayer ; vérifier nouvelle résolution, conservation de la file et rejet des anciennes réponses.
   - [ ] Rendre un titre suivant indisponible pendant que le courant joue : vérifier le bandeau, le retry du suivant et la possibilité de continuer à commander le courant.

6. **Mutations de file**
   - [ ] Réordonner, retirer et rejouer des titres pendant que le mini-lecteur est visible, y compris en fermant la file avant la fin d’une écriture.
   - [ ] Supprimer le courant et vider la file : vérifier l’arrêt sans avance automatique ; effacer l’historique séparément.
   - [ ] Vérifier les conflits de `current`, les doublons de `videoID` entre sections et une file proche de 1 000 titres.

7. **Accessibilité, charge et non-régression**
   - [ ] Parcourir tous les contrôles à la Siri Remote et avec VoiceOver ; vérifier labels, focus visible, paroles et progression.
   - [ ] Vérifier Reduce Motion, Mode Allégé, absence de marquage du fond, translations longues et les 15 catalogues (`en`, `ar`, `de`, `el`, `es`, `fr`, `id`, `it`, `ms`, `pl`, `pt-BR`, `pt-PT`, `ro`, `tr`, `zh-Hans`).
   - [ ] Exécuter les smoke tests YouTube, Music, Stremio, IPTV et Twitch, y compris arrière-plan et Now Playing.
   - [ ] Ne cocher la phase comme terminée qu’après réussite réelle sur Apple TV ; sinon corriger avant toute radio infinie, gapless ou lot 8.
