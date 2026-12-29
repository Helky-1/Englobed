# Revue statique post-refactoring W4 et PlayFlow

- **Date** : 29 décembre 2026 (UTC).
- **Base inspectée** : `main` / HEAD / `origin/main` au commit `d8dfaf9eb305054e35fdec1ad429e505775e39c9` au démarrage.
- **Commits audités** : `8061e09` (fichiers de plus de 500 lignes), `d674f34` (découpage proactif W4), `d7c9675` (`PlayFlow.swift`).
- **État Git initial** : branche `main`, arbre de travail propre. Aucune branche créée, aucun commit, push ou merge effectué.
- **État des corrections** : présentes uniquement dans l’arbre de travail, non commitées. Le SHA de base ne contient donc pas les corrections ni ce rapport.
- **Nature de la validation** : **statique uniquement**. Aucun `xcodebuild`, `swift build`, `swift test`, `swiftc`, Makefile, script de build, test automatisé ou workflow CI n’a été lancé. Rien ici n’est présenté comme compilé, testé ou recetté sur Apple TV.

## 1. Périmètre examiné

### Fichiers prioritaires

- `TV/Sources/PlayerView+Lifecycle.swift`
- `TV/Sources/PlayerView+Load.swift`
- `TV/Sources/PlayerView+Recovery.swift`
- `TV/Sources/ImageCache.swift`
- `TV/Sources/ImageCache+Support.swift`
- `TV/Sources/IPTVStore+Playback.swift`
- `TV/Sources/IPTVStore+PlayRequest.swift`
- `TV/Sources/PlayerScreen+Lifecycle.swift`
- `TV/Sources/PlayerScreen+Zap.swift`
- `TV/Sources/PlayFlow.swift`
- `TV/Sources/PlayFlow+Types.swift`

### Dépendances et contexte lus

- Déclarations principales : `PlayerView.swift`, `PlayerScreen.swift`, `IPTVStore.swift`, `PlayRequest.swift`.
- Dépendances de lecture et de concurrence : `PlayerView+Live.swift`, `PlayerView+PlaybackPhase.swift`, `PlayerView+VOD.swift`, `PlayerSupport.swift`.
- Inclusion des sources : `project.yml` déclare tout le dossier `TV/Sources` comme source de la cible ; les nouveaux fichiers sont donc couverts par la configuration XcodeGen, sans génération de projet effectuée ici.
- Recette existante : `docs/recette-phase2.md`.
- Recherches de références et de collisions dans `TV/Sources`, `TV/Shared`, `TV/TopShelf` et `Packages` pour les types support déplacés.

## 2. Contrôles statiques réalisés

1. `git status`, branche courante, HEAD, `main`, `origin/main` et historique des trois commits.
2. Comparaison des diffs de chaque commit avec son parent, bloc par bloc.
3. Comparaison mécanique des multisets de lignes normalisées avant/après, en ignorant seulement les lignes vides, les `import` et les `// MARK:`. Cette comparaison détecte les suppressions, ajouts et modifications de lignes indépendamment de leur déplacement.
4. Inventaire lexical des déclarations et des blocs `///`, avec leur cible suivante, pour détecter les déclarations perdues, les doublons et les commentaires mal attachés.
5. Revue manuelle des imports, des niveaux `private` / `fileprivate` / interne / `public`, des extensions et des références croisées.
6. Recherche des helpers privés dont le nom est utilisé depuis les nouveaux fichiers, y compris les déclarations précédées d’attributs.
7. Revue des annotations `@MainActor`, `actor`, des tâches, continuations, captures `[weak self]`, générations et annulations.
8. Recherche de marqueurs de conflit, contrôle lexical des délimiteurs `()`, `[]`, `{}` hors commentaires et chaînes, et `git -c core.whitespace=cr-at-eol diff --check`.

Ces contrôles sont lexicaux et manuels : ils ne remplacent ni le type-checker Swift ni l’exécution.

### Résultat de la comparaison normalisée initiale

| Découpage | Lignes normalisées avant → après | Écart initial détecté |
| --- | ---: | --- |
| `PlayerModel` | 664 → 668 | 0 ligne retirée, 4 ajoutées : deux extensions `PlayerModel` et leurs deux accolades fermantes |
| `ImageCache` | 456 → 456 | 4 retraits / 4 ajouts limités au passage de `private` à interne pour quatre types support |
| `IPTVStore` | 459 → 461 | 0 ligne métier retirée, 2 ajoutées : extension `IPTVStore` et accolade fermante |
| `PlayerScreen` | 464 → 466 | 0 ligne métier retirée, 2 ajoutées : extension `PlayerScreen` et accolade fermante ; un commentaire reste orphelin |
| `PlayFlow` | 448 → 445 | 3 lignes `///` retirées, aucune ligne de code retirée |

L’inventaire lexical retrouve toutes les déclarations. Les seuls écarts sont les extensions supplémentaires attendues : `PlayerModel` 13 → 15, `IPTVStore` 22 → 23, `PlayerScreen` 16 → 17 ; `ImageCache` reste à 70 et `PlayFlow` à 100 en incluant `PlayRequest.swift` des deux côtés pour suivre le commentaire associé. Ces comptes sont des mesures lexicales, pas une validation Swift.

## 3. Revue par découpage

### 3.1 `PlayerModel` — commit `8061e09`

**Répartition vérifiée**

- `PlayerView+Lifecycle.swift` : `observe()`, `start()`, `stop()`.
- `PlayerView+Load.swift` : `makeLoadOptions()`, `reloadLive(url:)`, `beginLoad()`, `switchLiveURL()`.
- `PlayerView+Recovery.swift` : `armStartupTimeout()`, `failStartupTimeout()`, `retryPlayback()`, `retryYouTubePlayback()`, `retryLiveLoad()`.

**Constats**

- Les corps comparés sont identiques aux blocs du parent. Aucun appel de lecture, de recovery ou de retry n’a été réécrit.
- Les neuf imports du fichier source sont présents dans chacun des trois fichiers. Aucun import manquant n’est démontrable par cette comparaison.
- `PlayerModel` reste `@Observable` et `@MainActor` dans `PlayerView.swift`. Les propriétés et helpers appelés depuis les extensions sont internes ; aucune dépendance nouvellement cassée vers un membre `private` ou `fileprivate` n’a été trouvée.
- Les sinks Combine conservent `[weak self]` et `bag`. Les tâches de `beginLoad()`, `armStartupTimeout()` et `retryLiveLoad()` conservent leurs captures faibles, leurs gardes `Task.isCancelled`, `stopped` et leurs numéros de génération.
- `start()` conserve le garde `loadTask == nil` et enchaîne toujours `makeLoadOptions()` puis `beginLoad()`. `stop()` conserve les annulations, `bag.removeAll()`, la libération IPTV et le `engine.stop(...)` final.
- `retryYouTubePlayback()` conserve les gardes de génération avant et après les `await`, la réapplication du stream à la même `request` et les options de lecture. `armStartupTimeout()` conserve la sonde TS, le repli HLS et l’appel cross-file à `switchLiveURL()`.
- Les appels entrants depuis `PlayerView+Live.swift`, `PlayerView+YouTube.swift`, `PlayerScreen+Controls.swift` et `MusicPlaybackSession+Operations.swift` résolvent lexicalement vers les méthodes internes déplacées, sans doublon de signature détecté.

**Anomalie corrigée** : le commentaire de `switchLiveURL()` était resté attaché à `retryPlayback()` ; voir A1 ci-dessous. Aucune anomalie de logique démontrable n’a été trouvée dans ce découpage.

### 3.2 `ImageCache` — commit `8061e09`

**Répartition vérifiée**

- `ImageCache.swift` conserve `CachedImage` et `ImageMemoryCache`.
- `ImageCache+Support.swift` contient `InflightSlot`, `LeaveToken`, `ImageHostGate` et `ExpiringImageURLCache`.

**Imports et visibilité**

- `ImageCache+Support.swift` importe `Foundation` (UUID, Date, URLCache, continuations), `IPTVKit` (`ImageFetchPolicy`) et `UIKit` (`UIImage`).
- Les quatre types étaient `private` dans le parent (`ImageCache.swift` aux lignes 405, 411, 418 et 463) et sont internes par défaut dans le nouveau fichier (`ImageCache+Support.swift:5`, `:11`, `:18`, `:63`).
- Ce passage à interne est **nécessaire avec la structure choisie** : `ImageCache.swift` utilise ces types aux lignes 161, 177–179, 213, 224, 281, 298 et 309. Un niveau `private` ou `fileprivate` serait inaccessible depuis ce fichier.
- Aucun de ces types n’est `public` ou `open`. L’état et les helpers internes à `ImageHostGate` / `ExpiringImageURLCache` restent `private`. Aucune collision de nom n’a été trouvée dans le module.

**Concurrence et cycle de vie**

- `ImageHostGate` reste explicitement un `actor`. `acquire()` conserve `withTaskCancellationHandler` et `withCheckedThrowingContinuation` ; `onCancel` appelle toujours `cancelWait` sur l’acteur.
- `release()` conserve le transfert du créneau au premier waiter par `continuation.resume()` sans décrémenter le compteur dans cette branche, puis le décrément borné lorsqu’il n’y a plus de waiter.
- `cancelWait()` retire le waiter correspondant à l’UUID avant de reprendre la continuation avec `CancellationError`. L’ordre acteur et les gardes contre une double reprise n’ont pas changé.
- `ImageMemoryCache` conserve `NSLock` pour `slots`, `negativeUntil`, `LeaveToken.left`, les compteurs de waiters et `InflightSlot.finished`. Les annulations du dernier waiter et de `clear()` sont inchangées.
- `ExpiringImageURLCache` conserve l’estampillage `X-EnglobeD-Stored-At`, l’expiration et les capacités mémoire/disque. Aucune politique de cache, limite de téléchargement, palier ou TTL n’a été modifié.

**Limite** : la revue ne prouve pas l’absence de course ou de cycle de rétention à l’exécution, et ne produit aucun diagnostic Swift `Sendable` / actor-isolation. Les classes mutables et les closures doivent être compilées puis exercées sous concurrence.

### 3.3 `IPTVStore` — commit `d674f34`

**Répartition vérifiée**

- `IPTVStore+Playback.swift` conserve la barrière, `beginPlayback`, `endPlayback`, `reopenPlayback`, les reprises max-connections, le fallback HLS et la reconnexion.
- `IPTVStore+PlayRequest.swift` contient `playbackURL`, `resolvePlayRequest`, `makePlayRequest`, `buildPlayRequest`, `applyPlayURLError`, `applyPlayURLFailure` et `prepareLiveFormat`.

**Constats**

- Toutes les lignes métier comparées sont identiques ; seule une extension supplémentaire entoure le bloc déplacé.
- `IPTVStore` reste `@Observable` et `@MainActor` dans `IPTVStore.swift`. Les propriétés partagées (`services`, `lease`, `liveFormat`, `providerKinds`, `lastPlayError`, etc.) et les méthodes cross-file sont internes. Aucun helper privé de `Playback` n’est requis par `PlayRequest`.
- Les imports du fichier source sont repris dans `PlayRequest.swift` : `Combine`, `EnglobeDCore`, `Foundation`, `IPTVKit`, `SwiftUI`.
- `playbackURL` transmet toujours le channel et le format au service. `buildPlayRequest` conserve `url.absoluteString`, `isInfiniteStream: true`, les métadonnées EPG et la `PlayRequest` retournée.
- Les en-têtes HTTP ne sont pas reconstruits dans ce découpage : `PlayerModel.makeLoadOptions()` conserve `requiredHttpHeaders` et le `User-Agent` IPTV optionnel.
- Les décisions TS/HLS, `liveAllowsHLSFallback`, `beginPlayback` / `endPlayback`, `releaseLease`, les breakers et les reprises conservent leurs branches et leurs tâches.
- Les appels depuis `PlayerScreen+Zap.swift` et `PlayFlow.swift` restent vers des méthodes internes d’`IPTVStore`. Les autres `makePlayRequest` trouvés appartiennent à des types différents et ne constituent pas des doublons dans cette extension.

Aucune anomalie structurelle démontrable n’a été trouvée dans cette séparation. Les URLs réelles, en-têtes réseau, comportements HLS/TS et fuites éventuelles de créneau restent à recetter.

### 3.4 `PlayerScreen` — commit `d674f34`

**Répartition vérifiée**

- `PlayerScreen+Lifecycle.swift` conserve `start`, les sous-titres, `playOn`, `playOnStremio` et `finish`.
- `PlayerScreen+Zap.swift` contient `changeChannel`, `zapPreviousChannel`, `selectChannel`, `queueChannelChange`, `cancelZapWork`, `commitChannelChange`, `noteZapSlot`, `finishZapCommit`, `presentZapBanner` et `dismissZapBanner`.

**Constats**

- Les corps comparés sont identiques. Les propriétés d’état utilisées par le zapping sont internes dans `PlayerScreen.swift` ; le seul environnement privé principal, `scenePhase`, reste utilisé dans son fichier d’origine.
- `Lifecycle`, `PlayerScreen.swift` et les autres extensions peuvent toujours appeler `cancelZapWork()` et `dismissZapBanner()` car ces méthodes sont internes.
- Les imports du fichier source sont repris dans `PlayerScreen+Zap.swift`.
- Les tâches de prefetch et de debounce conservent les tokens `zapTurn`, les gardes `isCurrent`, l’attente de `zapPrefetchTask.value`, l’annulation EPG et les fermetures de flux. `noteZapSlot` conserve la libération du créneau sur token obsolète ; `commitChannelChange` conserve les deux chemins de zap doux et de nouveau modèle.
- Aucune capture, annotation de concurrence ou instruction de cycle de vie n’a été ajoutée ou retirée par le déplacement.

**Anomalie corrigée** : la documentation de debounce de `changeChannel()` était devenue orpheline en fin de `Lifecycle` ; voir A2. Aucune anomalie de logique démontrable n’a été trouvée.

### 3.5 `PlayFlow` — commit `d7c9675`

**Répartition vérifiée**

- `PlayFlow+Types.swift` contient `PlayMode`, `VersionChoice` et `LastVersions`.
- `PlayFlow.swift` conserve `PlayFlowError`, `PlayFlow`, les extensions `View` / `EnvironmentValues`, `playChoice` et `OpenPlaceKey`.

**Visibilité et dépendances**

- `PlayMode`, `VersionChoice` et `LastVersions` étaient déjà internes dans le parent et le restent. Ils sont utilisés depuis de nombreux autres fichiers ; les rendre `private` casserait ces références.
- `LastVersions.limit` et `LastVersions.store` restent `private`. `PlayFlowError` et `OpenPlaceKey` restent `private` dans `PlayFlow.swift`.
- Aucune déclaration `public` ou `open` n’a été introduite dans les deux fichiers.
- Les quatre imports du parent sont présents dans `PlayFlow+Types.swift`. `YouTubeMusicKit` couvre notamment `YouTubeMusicRadioState` ; les autres types métier sont dans le même module. Les imports copiés peuvent être plus larges que le strict nécessaire, mais aucun import manquant n’est démontrable et aucun retrait spéculatif n’a été fait.
- `playChoice` et `playStraight` conservent leur isolation `@MainActor`. Le déplacement de types ne crée pas de nouvelle frontière d’acteur ni de nouvelle exigence `Sendable` dans le code comparé.

**Anomalies documentaires** : les documentations de `VersionChoice` et `LastVersions` avaient été supprimées et sont restaurées (A3–A4). L’ancien commentaire orphelin décrivant `PlayRequest` avait aussi été supprimé ; A5 reste une recommandation non appliquée pour ne pas modifier de fichier modèle. Aucune modification des méthodes de lancement de lecture n’a été détectée.

## 4. Registre des anomalies et corrections

| ID | Fichier et symbole | Preuve précise | Impact potentiel | Correction réalisée | Validation encore nécessaire |
| --- | --- | --- | --- | --- | --- |
| A1 | `PlayerView+Recovery.swift` / `retryPlayback` ; `PlayerView+Load.swift` / `switchLiveURL` | Dans `8061e09^`, `PlayerView+Lifecycle.swift:504-505`, le commentaire précède `switchLiveURL`. Dans `8061e09`, `PlayerView+Recovery.swift:104-105`, il précède à tort `retryPlayback`. | Documentation fonctionnelle fausse sur le retry et le remplacement d’URL ; aucun effet runtime démontré. | Commentaire déplacé vers `switchLiveURL`, désormais `PlayerView+Load.swift:236-237` ; retiré de `retryPlayback` (`PlayerView+Recovery.swift:104`). | Revue documentaire statique faite ; compilation et recette live toujours requises pour le code lui-même. |
| A2 | `PlayerScreen+Lifecycle.swift` ; `PlayerScreen+Zap.swift` / `changeChannel` | Dans `d674f34^`, `PlayerScreen+Lifecycle.swift:286-289`, les trois lignes documentent `changeChannel`. Dans `d674f34`, elles restent aux lignes 286–288 avant l’accolade de l’extension, sans déclaration cible. | Documentation du debounce et de la fermeture du flux détachée du zapping. | Bloc restauré au-dessus de `changeChannel`, désormais `PlayerScreen+Zap.swift:12-15` ; retiré de `Lifecycle`. | Revue documentaire statique faite ; recette du debounce et des zaps rapides toujours requise. |
| A3 | `PlayFlow+Types.swift` / `VersionChoice` | `d7c9675^:TV/Sources/PlayFlow.swift:11-12` associe le commentaire `Something to play...` à `VersionChoice` ; le diff `d7c9675` supprime cette ligne sans l’ajouter ailleurs. | Perte de documentation du type partagé. | Commentaire original restauré à `PlayFlow+Types.swift:11-12`. | Compilation des consommateurs et recette PlayFlow toujours requises. |
| A4 | `PlayFlow+Types.swift` / `LastVersions` | `d7c9675^:TV/Sources/PlayFlow.swift:25-26` associe `The version each title...` à `LastVersions` ; cette ligne disparaît dans `d7c9675`. | Perte de documentation de la reprise de version. | Commentaire original restauré à `PlayFlow+Types.swift:25-26`. | Recette de reprise / dernière version toujours requise. |
| A5 | `PlayRequest.swift` / `PlayRequest` | `d7c9675^:TV/Sources/PlayFlow.swift:483` contient `What the player is asked to play...` déjà orphelin en fin de fichier ; `d7c9675` le supprime. | Perte du seul commentaire décrivant la `PlayRequest`. | **Recommandation non appliquée** : rattacher ce commentaire au-dessus de `PlayRequest` dans `PlayRequest.swift`. Cette retouche toucherait un fichier modèle, explicitement exclu des corrections autorisées. | Validation utilisateur requise avant toute modification du modèle ; recette PlayFlow toujours requise. |

### Constat de visibilité accepté, non corrigé — V1

- **Symboles** : `InflightSlot`, `LeaveToken`, `ImageHostGate`, `ExpiringImageURLCache`.
- **Preuve** : `private` dans `8061e09^:TV/Sources/ImageCache.swift:405,411,418,463` ; interne par défaut dans `ImageCache+Support.swift:5,11,18,63`, avec des consommateurs dans `ImageCache.swift`.
- **Impact potentiel** : surface de visibilité limitée au module plus large qu’auparavant et possibilité future de couplage par nom ; aucun comportement runtime démontré et aucun accès `public`.
- **Décision** : conservation de l’interne, rendu nécessaire par la séparation. Revenir à `private` exigerait de déplacer aussi les consommateurs ou de recombiner les fichiers, ce qui sort du correctif autorisé.
- **Validation restante** : compilation du module et revue d’API si une frontière de module plus stricte est souhaitée ultérieurement.

## 5. Corrections effectivement appliquées

Cinq fichiers Swift ont été modifiés, uniquement pour les commentaires A1 à A4 :

- `TV/Sources/PlayerView+Load.swift`
- `TV/Sources/PlayerView+Recovery.swift`
- `TV/Sources/PlayerScreen+Lifecycle.swift`
- `TV/Sources/PlayerScreen+Zap.swift`
- `TV/Sources/PlayFlow+Types.swift`

Le diff Swift de correction compte 6 insertions et 5 suppressions, toutes des lignes `///` ou une ligne vide associée. Aucune instruction, signature, visibilité, import, constante, URL, en-tête, politique de cache ou logique métier n’a été modifié. `PlayRequest.swift` est revenu à son état initial et A5 est documenté comme recommandation en attente de validation. Aucun problème fonctionnel nécessitant une décision produit n’a été rencontré.

## 6. Points non vérifiables sans compilation

- Type-checking complet des extensions, génériques, membres importés et appels inter-modules.
- Diagnostics Swift 5 / Swift 6 sur `@MainActor`, `actor`, `Sendable`, captures de classes mutables et continuations.
- Confirmation par Xcode que tous les nouveaux fichiers sont compilés dans la cible, malgré la couverture du dossier dans `project.yml`.
- Absence réelle de références cassées dans les branches conditionnelles ou les types dont la résolution nécessite le SDK tvOS.
- Ordonnancement runtime des annulations, reprises de continuations, transferts de créneaux, rétention des tâches et cycles de vie AetherEngine.
- Comportement réseau réel des URLs live, en-têtes HTTP, HLS/TS, retries et zapping.
- Aucun test automatisé, build IPA, workflow CI ou profilage Instruments n’a été exécuté.

## 7. Risques restant à recetter sur Apple TV

La checklist générale reste dans [Recette Apple TV — Phase 2](../recette-phase2.md). Pour ces découpages, elle doit notamment couvrir :

1. **Compilation préalable sur le SHA exact contenant ces corrections** : génération Xcode, cible tvOS 26.6, six suites et build IPA ; consigner les diagnostics de concurrence sans les assimiler à des preuves device.
2. **PlayerModel** : démarrage VOD/live, première frame, pause/reprise, stop/Back, timeout de démarrage, retry VOD, retry YouTube avec URL expirée, retry live, fallback HLS et rejet des anciennes générations après des appuis rapides.
3. **IPTV / PlayerScreen** : zaps Up/Down et chaîne précédente en rafale, prefetch pendant le debounce, navigateur de chaînes, échec avant création du modèle, max-connections, absence de double créneau, URLs et `User-Agent`, TS et HLS, retour arrière et arrière-plan.
4. **Images** : cache froid/chaud, plusieurs waiters sur la même URL, annulation du dernier waiter, plus de quatre requêtes par hôte, expiration disque, cache négatif, `clear()` pendant un téléchargement, paliers 512/256 et Mode Allégé.
5. **PlayFlow** : lecture directe, liste de versions, reprise de la dernière version, épisodes suivants, YouTube / Music et files radio, Picture in Picture et fermeture des covers.
6. **Concurrence et mémoire sur device** : observation des tâches obsolètes, continuations bloquées, créneaux non libérés, croissance mémoire et cycles de rétention avec Instruments.

## Conclusion

Les découpages ont été comparés statiquement à leurs parents. Aucune suppression ou réécriture de ligne métier n’a été détectée dans le périmètre comparé. Quatre défauts documentaires A1–A4 ont été corrigés sans changer le code exécutable ; A5 reste documenté comme recommandation non appliquée pour préserver le modèle `PlayRequest`. Le seul élargissement de visibilité est limité à quatre types `ImageCache` internes nécessaires aux références cross-file ; `PlayFlow` n’introduit aucune visibilité `public`.

**Statut final : revue statique terminée, corrections non commitées, A5 en attente de validation utilisateur, compilation et tests non exécutés, recette Apple TV toujours ouverte.**
