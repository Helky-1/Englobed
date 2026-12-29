# Phase 2A — Stabilisation UX/UI du Shell et de la navigation tvOS

- **Date** : 29 décembre 2026.
- **Base inspectée** : `main` à `e0e9df4`, arbre initial propre.
- **Branche de travail** : `vibe/phase-2a-shell-stabilization-4be794`.
- **Commits de code** : `4cd504f`, `88925ab`, `450c471`, `1a40dbe`, `9bdbcc6`.
- **Méthode** : revue statique du code et des documents, recherches de consommateurs, comparaison des diffs et contrôles de cohérence lexicale.
- **Statut** : corrections préparées statiquement, **non compilées, non testées et non recettées sur Apple TV**.
- **Références** : [validation](../validation.md), [fondations du Design System](../design-system-foundation.md), [composants](../design-system-components.md), [règles graphiques](../design-regles.md).

## 1. Objectif et limites

Cette phase vise une navigation Shell plus prévisible à la Siri Remote : sidebar stable, distinction entre sélection et focus, restaurations de focus cohérentes, overlays lisibles, mini-lecteur accessible et retours Back/deep link sans navigation parasite.

Les contraintes produit sont conservées :

- sidebar système permanente, sans nouveau rail maison ;
- pas de profils locaux, de Hero principal ou de nouvel accueil transversal ;
- pas de fusion des univers Stremio, IPTV, Twitch, YouTube et YouTube Music ;
- pages et règles de lecture inchangées ;
- aucun store, modèle métier, service, appel réseau, snapshot ou migration modifié ;
- aucun singleton global de focus ajouté et aucune réécriture générale des `FocusState` ;
- aucune modification ergonomique structurante appliquée sans validation.

Les anciens audits décrivent une base `e8a64b4` et plusieurs problèmes déjà corrigés. Ils ont servi de piste de lecture, pas de preuve d’état courant. Les noms et responsabilités ci-dessous viennent du code à `e0e9df4` et des diffs de cette phase.

## 2. État initial vérifié

### 2.1 Point d’entrée et Shell

- `TV/Sources/TVApp.swift` choisit `StremioSignInView`, `GuestMainView` ou `MainView` selon `session.stage`, puis injecte les environnements partagés.
- `MainView` dans `TV/Sources/Shell.swift` possède la sélection `Place`, les pages montées, les `NavigationPath`, le choix de lecture, le focus du mini-lecteur et l’état du double-Back.
- `MainViewContent` dans `TV/Sources/MainViewContent.swift:55-63` utilise `TabView(selection:)`, `.tabViewStyle(.sidebarAdaptable)` et un `NavigationStack` par entrée de `Place.sidebar`.
- `MainViewContent+Sidebar.swift` ne monte une page que si elle a déjà été visitée ou si elle est sélectionnée ; le placeholder est `Color.clear`, sans contrôle focusable invisible.
- `Place` dans `Shell.swift` fournit neuf destinations, leurs libellés localisés et leurs SF Symbols. La sélection est une valeur `Place`, distincte du focus Siri Remote possédé par SwiftUI.

### 2.2 Navigation, overlays et lecture

- `MainViewContent+Navigation.swift` conserve un chemin par univers, le montage différé, les environnements de navigation/lecture et la restauration Shell.
- `NavigationRoutes.swift` déclare les destinations `item`, `catalog`, `musicCollection` et `musicQueue`.
- Les menus et panneaux inspectés utilisent `.fullScreenCover`, `OptionsPanel` ou `SettingsPanel` ; la recherche lexicale ne trouve aucun `.sheet` dans `TV/Sources`.
- Le mini-lecteur est inséré par `safeAreaInset(edge: .bottom)` dans `MainViewContent.swift:124-136` et par `MusicMiniPlayerOverlay` dans les couvertures qui le requièrent.
- `PlayFlow` possède plusieurs présentations plein écran et des overlays de recherche/erreur. Les pages enfants peuvent également avoir leur propre `.playFlow`.
- Les deep links arrivent par `DeepLink.open` dans `TVApp.swift`, avec une seule URL statique en attente, puis sont consommés par `MainViewContent` ou `GuestMainView`.

### 2.3 Design System courant

- La cible reste tvOS 26.6 et le namespace privilégié `EnglobedDesign`.
- La sidebar reste native ; aucun effet verre ne lui a été ajouté.
- Les surfaces fonctionnelles existantes passent par `englobedGlass`, avec surface opaque en Reduce Transparency et bordure renforcée en Increase Contrast.
- Les styles de focus custom encore utilisés n’ont pas été migrés artificiellement vers un nouveau système.

## 3. Méthode de preuve

Trois niveaux sont distingués dans ce rapport :

1. **Défaut logique statique** : l’ordre des écritures, une action exposée ou une cible de focus contredit directement la hiérarchie du code.
2. **Risque device** : le code révèle une dépendance au cycle de vie ou au moteur de focus, mais son effet réel exige une Apple TV.
3. **Proposition** : le correctif changerait la structure ergonomique, le routage ou un composant partagé ; il est documenté sans être implémenté.

Aucune conclusion de cette phase ne vaut validation du rendu, du focus physique, de VoiceOver, des animations ou des performances.

## 4. Lot 1 — Sidebar et sélection

### Constats

- La sélection passe par `tabSelection` puis `selectPlace`, tandis que le focus reste géré par les contrôles natifs et les `@FocusState` locaux. Aucun code inspecté ne copie le focus dans `Place`.
- Une nouvelle sélection est persistée et monte la page correspondante. Sélectionner à nouveau l’univers courant vide son chemin, comportement existant conservé.
- Les pages non montées sont vides et non interactives. Les états de chargement sont portés par chaque page, pas par un faux contrôle de sidebar.
- Les neuf couples libellé/icône sont centralisés dans `Place.name` et `Place.icon` ; aucune duplication de sidebar n’a été trouvée.

### Modifications

**Aucune modification de code dans ce lot.** Une migration `.tabItem` vers l’API `Tab`, une modification de la présentation native ou une suppression du code mort seraient des changements séparés à recetter.

### Reports

- `openPlace` est injecté dans `MainViewContent.swift:67` et déclaré dans `PlayFlow.swift:422-431`, sans consommateur lexical trouvé. Sa suppression est un nettoyage possible après nouvelle recherche et compilation, pas un bug utilisateur démontré.
- `.tabItem` dans `MainViewContent.swift:61` peut faire l’objet d’une modernisation `Tab` ultérieure. Le rendu, le focus et le comportement Back de cette migration doivent être validés sur Apple TV.

## 5. Lot 2 — Navigation et restauration du focus

### 5.1 États Now Playing avec une action Retry indue — corrigé

**Preuve initiale.** `MusicRoadmapStateView` utilisait la même `ListRow(action: retry)` et le même `.focused(..., equals: .retry)` pour `.loading`, `.empty` et `.failed`. `MusicNowPlayingView.restoreFocus()` ciblait également `.retry` lorsque le modèle était absent. Un état de chargement ou vide exposait donc une action Retry et une cible de focus alors que seul l’échec doit en avoir une.

**Modification.**

- `MusicRoadmapStateView.swift:11-21` utilise maintenant `MusicLoadingNotice` pour le chargement et `EnglobedMessageStateView` pour l’état vide, sans action ni binding de focus.
- `MusicRoadmapStateView.swift:23-32` conserve la `ListRow` Retry et `.focused(..., equals: .retry)` uniquement pour `.failed`.
- `MusicNowPlayingView.swift:121-133` ne cible `.retry` sans modèle que lorsque `playback.phase == .failed` ; chargement et vide ciblent `nil`.

`MusicLoadingNotice` réutilise son composant et son rendu verre existants. Aucun nouveau modificateur verre n’a été écrit, mais cette présence de verre dans l’état de chargement doit être recettée.

### 5.2 Cible de focus disparue après changement de modèle — corrigé

**Preuve initiale.** Les changements de `playback.model`, de phase et d’erreur appelaient `restoreFocusIfNeeded()`, mais la politique qui ne restaure que si le focus était initial ou `nil` pouvait conserver une ancienne valeur `.play` ou `.retry` après disparition de la vue correspondante.

**Modification dans `9bdbcc6`.**

- `MusicNowPlayingView.swift:81-87` calcule `showsRetry` à partir de la hiérarchie réelle : avec un modèle, échec du modèle ou message d’erreur ; sans modèle, phase `.failed`.
- `MusicNowPlayingView.swift:101-108` invalide les cibles qui n’existent plus avant d’appliquer la politique de restauration.
- `MusicNowPlayingView.swift:121-133` conserve le comportement existant avec modèle : Retry pour échec courant ou message non `.next`, Play sinon. La réconciliation n’invalide pas une cible encore présente.

### 5.3 Points non réécrits

- `DetailArrival.focusNextEpisode` dans `NavigationRoutes.swift:16-18` est un drapeau global existant, écrit par `PlayerScreen+Skip.swift:196` et consommé par `DetailView+Load.swift:296-308`. Une navigation interrompue peut laisser une demande ancienne. Le remplacer par une demande identifiée et portée par la route est une proposition structurante, non appliquée.
- `EpisodeRail.swift:28-33` enchaîne `scrollTo` et l’écriture du focus dans le même `onChange`. Le comportement des vues paresseuses hors écran doit être mesuré avant de remplacer ce mécanisme par `defaultFocus` ou une position de scroll pilotée par identité.
- `YouTubeFocusCache`, `RailFocusMemory`, les namespaces et les `defaultFocus` existants sont conservés. Ils stockent des identités de restauration ; ils ne sont pas remplacés par un nouveau gestionnaire global.

## 6. Lot 3 — Overlays et transitions

### 6.1 Double restauration du focus après un chooser — corrigé

**Preuve initiale.** `MusicNowPlayingView` restaurait `focusAfterChooser` dans `closeChooser()` puis une seconde fois dans `fullScreenCover(onDismiss:)`.

**Modification.** `closeChooser()` dans `MusicNowPlayingView.swift:164-166` ne fait plus que `chooser = nil`. L’unique restauration est dans `onDismiss` à `MusicNowPlayingView.swift:64`, comme dans `MusicNowPlayingOptionsView`.

### 6.2 Notification de fermeture de file émise trop tôt — corrigé

**Preuve initiale.** `MusicQueueView.close()` appelait `MusicQueueNavigation.postDidClose()` avant `dismiss()`. Les destinataires écrivaient donc le focus de la vue origine alors que la file était encore en cours de fermeture.

**Modification.**

- `MusicQueueView.swift:6` ajoute un état local `isClosing`.
- `MusicQueueView.swift:84-87` marque la fermeture puis appelle `dismiss()`.
- `MusicQueueView.swift:75-82` émet la notification depuis `onDisappear`, une seule fois, uniquement pour une fermeture demandée. Une simple disparition due à une autre présentation ne poste pas de faux retour.

Le seul consommateur de `MusicQueueView` reste `NavigationRoutes.swift` ; les destinataires `MusicView` et `MusicMiniPlayerView` sont inchangés.

### 6.3 Revue des surfaces et reports

- Recherche statique : zéro `.sheet` dans `TV/Sources`.
- Les confirmations destructives inspectées dans les files et menus déclarent Cancel avant l’action destructive.
- Les boutons plain/prominent dans les transports verre n’ajoutent pas une seconde surface verre. Aucun container global, `glassEffectID`, `glassEffectUnion` ou `.interactive()` n’a été ajouté.
- `MainViewContent.swift:165-180` présente encore la notice deep link dans un overlay maison, sans contenance modale ni focus initial explicite. `GuestMainView.swift:39-60` utilise déjà un `fullScreenCover`. Harmoniser ces présentations avec un alert natif ou un cover item-driven est une **proposition en attente de validation**.
- `PlayFlow.swift:91-118` fait disparaître automatiquement une erreur qui peut contenir Retry, sans état de focus dédié. La politique de fermeture, le focus initial et la restauration doivent être conçus ensemble avant modification.
- `MusicNowPlayingView.swift:21-24` réinitialise `isFullScreenPresented` dans `onDisappear`, y compris potentiellement lorsqu’un chooser recouvre la vue. Ce point est un **risque device**, pas un dysfonctionnement déclaré ; il faut vérifier l’apparition du mini-lecteur sous les choosers avant de changer le cycle de vie.
- L’overlay de sortie et le mini-lecteur occupent tous deux le bord inférieur. Leur coexistence et l’éventuel chevauchement doivent être recettés avant de proposer un déplacement.

## 7. Lot 4 — Mini-lecteur

### 7.1 Disparition de la ligne Retry focalisée — corrigé

**Preuve initiale.** La ligne Retry de `MusicMiniPlayerView` est conditionnée par `failureKind == .next || .radio` et par un message. Les opérations de retry effacent ces valeurs, notamment `MusicPlaybackSession.swift:207-211` et `MusicPlaybackSession+Radio.swift:115-117`, sans réconcilier `controlFocus == .retry`.

**Modification.**

- `MusicMiniPlayerView.swift:133-136` centralise la condition dans `showsRetry`.
- `MusicMiniPlayerView.swift:16-25` utilise cette condition pour la ligne.
- `MusicMiniPlayerView.swift:112-115` déplace le focus vers `.play` uniquement lorsque la ligne disparaît alors qu’elle était focalisée et que le modèle existe encore.

### 7.2 Comportements conservés

- Previous/Next conservent leur restauration vers le bouton d’ouverture lorsque leur élément disparaît (`MusicMiniPlayerView.swift:116-121`, `158-161`).
- La file conserve ses origines `header`, `miniPlayer` et `nowPlaying`.
- Le `safeAreaInset`, les dimensions, les commandes, les callbacks audio et les règles Previous/Play/Next/Retry sont inchangés.
- La capsule utilise toujours le verre commun existant à `MusicMiniPlayerView.swift:107-108` ; aucun verre n’est ajouté aux pochettes ou aux pages.
- Les états de focus restent locaux au Shell, à chaque overlay et au mini-lecteur. Aucun singleton n’est introduit.

### 7.3 Risques restant à recetter

- Disparition complète du modèle pendant que le mini-lecteur est focalisé, puis arrivée d’une nouvelle session.
- Ouverture de Now Playing, de la file, des options et d’un chooser imbriqué, avec retour à chaque origine.
- Passage en arrière-plan, reprise audio et visibilité du mini-lecteur.
- Reduce Transparency, Increase Contrast, Reduce Motion, Dynamic Type et VoiceOver sur la capsule et la ligne Retry.

## 8. Lot 5 — Deep links et bouton Back

### 8.1 Double-Back encore armé après une navigation — corrigé pour les états observables du Shell

**Preuve initiale.** `exitArmed` et `exitHint` vivaient deux secondes sans réinitialisation explicite lors d’un changement de place, de chemin, de choix racine ou de phase de scène. Le hint pouvait donc survivre à une navigation et le second Back pouvait quitter après un parcours interrompu.

**Modification.**

- `MainViewContent+Navigation.swift:9-13` ajoute `disarmExit()`, qui annule la tâche, la libère et remet `exitArmed` à `false`.
- `selectPlace` l’appelle après acceptation de l’interaction (`MainViewContent+Navigation.swift:34-40`).
- `MainViewContent.swift:97-117` l’appelle sur changement de place, de nombre d’éléments dans le chemin courant, de choix racine non `nil`, et en arrière-plan/inactivité.
- La réception d’un deep link le désarme également (`MainViewContent.swift:145-148`).

**Limite.** Les `.playFlow` et overlays possédés directement par les pages enfants ne sont pas tous observables par ces modifiers. Une notification ou un état de présentation central serait nécessaire pour couvrir absolument toutes les interruptions ; cette structuration est reportée et doit être validée.

### 8.2 Deep link asynchrone non annulé — corrigé

**Preuve initiale.** Chaque notification lançait `Task { await followLink() }`, indépendant du cycle de vie de la vue. Une navigation interrompue pouvait donc laisser une ancienne tâche terminer et écrire le choix ou le chemin.

**Modification.**

- `MainViewContent.swift:9` ajoute une génération locale.
- `MainViewContent.swift:145-151` incrémente cette génération sur notification et utilise `.task(id: deepLinkGeneration)`, ce qui annule la tâche précédente et lie la tâche au cycle de vie SwiftUI.
- `MainViewContent+Navigation.swift:149-184` vérifie `Task.isCancelled` après les attentes de métadonnées/choix et avant les écritures de navigation.

Les appels réseau eux-mêmes sont inchangés ; seule leur orchestration de navigation est annulée.

### 8.3 Changement vers Home avant validation — corrigé pour échec et annulation

**Preuve initiale.** `openDeepLink` affectait `place = .home` avant la résolution Stremio. Un contenu introuvable ou une tâche annulée pouvait donc changer d’univers sans ouvrir de contenu.

**Modification.** Les affectations `place = .home` et `mountedPlaces.insert(.home)` sont déplacées après les gardes d’annulation, immédiatement avant la présentation dans `MainViewContent+Navigation.swift:173-187`.

- Lien valide : la destination Home existante est conservée.
- Lien introuvable : l’univers d’origine est conservé et la notice existante est utilisée.
- Tâche annulée : l’univers d’origine est conservé et aucune présentation n’est écrite.
- Lien YouTube : le parcours existant, qui ne change pas de place, est inchangé.

### 8.4 Reports de routage

- `TVApp.swift:114-124` ne conserve qu’une URL en attente. Des liens très rapprochés peuvent écraser ou consommer une URL précédente. Une file de deep links serait un changement de politique à arbitrer.
- Les liens Stremio aboutissant à un contenu ouvrent toujours Home, tandis que YouTube reste dans l’univers courant. L’origine de retour souhaitée doit être confirmée avant toute unification.
- Aucune route, aucun `NavigationPath` et aucun parseur n’a été réécrit.

## 9. Fichiers modifiés et isolation des lots

| Lot | Fichier | Changement | Commit |
| --- | --- | --- | --- |
| 1 | Aucun | Audit sidebar/sélection seulement | — |
| 2 | `TV/Sources/MusicRoadmapStateView.swift` | États chargement/vide non interactifs ; Retry réservé à l’échec | `4cd504f` |
| 2 | `TV/Sources/MusicNowPlayingView.swift` | Cible Retry conditionnée à la phase sans modèle | `4cd504f` |
| 3 | `TV/Sources/MusicNowPlayingView.swift` | Suppression de la seconde restauration du chooser | `88925ab` |
| 3 | `TV/Sources/MusicQueueView.swift` | Notification de fermeture après `onDisappear` | `88925ab` |
| 4 | `TV/Sources/MusicMiniPlayerView.swift` | Restauration Play après disparition de Retry | `450c471` |
| 5 | `TV/Sources/MainViewContent.swift` | Désarmement Back et tâche de deep link identifiée | `1a40dbe` |
| 5 | `TV/Sources/MainViewContent+Navigation.swift` | `disarmExit`, gardes d’annulation et Home différé | `1a40dbe` |
| Revue 2 | `TV/Sources/MusicNowPlayingView.swift` | Invalidation des cibles de focus disparues | `9bdbcc6` |

Total de code avant documentation : **6 fichiers, 81 insertions et 30 suppressions**. Tous les fichiers Swift modifiés restent sous 500 lignes.

## 10. Propositions reportées et dépendances

| Sujet | Proposition, non implémentée | Dépendance / raison du report |
| --- | --- | --- |
| Notice deep link | Alert natif ou `fullScreenCover(item:)` commun à Guest/Main, avec focus initial et restauration | Changement ergonomique structurant ; recette Menu, contenance et VoiceOver |
| Erreur `PlayFlow` | Présentation explicite, focus Retry, fermeture Menu et restauration | Ne pas laisser une temporisation décider seule de la disparition du contrôle focalisé |
| Double-Back | Signal central de toute présentation enfant | Couvrir les `.playFlow` et overlays locaux sans modifier chaque univers |
| Épisode suivant | Demande de focus identifiée, portée par la route et annulée si interrompue | Touche au routage et au cycle de vie ; ne pas conserver un Bool global |
| Rail d’épisodes | `defaultFocus` et scroll par identité après mesure du lazy loading | Comportement hors écran non concluant statiquement |
| Sidebar | Migration `Tab` et suppression d’`openPlace` mort | Revue des consommateurs, compilation et recette native |
| Now Playing | Lier `isFullScreenPresented` à la présentation réelle plutôt qu’à tout `onDisappear` | Confirmer d’abord le comportement des covers imbriquées sur device |
| Deep links | File d’URL et politique d’origine de retour | Arbitrage produit et tests de liens rapprochés |
| Focus custom | Convergence progressive vers les styles natifs | Recette écran par écran ; pas de réécriture artificielle |

## 11. Risques résiduels

1. **Compilation et SDK** : les signatures, l’inférence des vues conditionnelles, la concurrence et l’inclusion dans les cibles Xcode ne sont pas vérifiées.
2. **Focus physique** : les corrections d’écriture ne prouvent ni contenance, ni anneau, ni absence de saut sur Siri Remote.
3. **Cycle de vie des couvertures** : `onDisappear` peut avoir des effets différents selon la présentation ; les choosers imbriqués sont prioritaires dans la recette.
4. **Présentations locales** : le désarmement du double-Back ne couvre pas encore tous les overlays possédés par les pages.
5. **Chargement asynchrone** : les vues paresseuses, les listes qui se rechargent et la disparition d’une carte peuvent encore déplacer le focus.
6. **Verre** : l’état de chargement Now Playing réutilise une capsule verre ; superposition, contraste et coût ne sont pas mesurés.
7. **Deep links rapprochés** : la politique à URL unique reste en place et peut perdre un lien antérieur.
8. **Accessibilité** : Dynamic Type extrême, VoiceOver, contraste personnalisé et réduction des animations/transparences restent à exécuter sur appareil.

## 12. Vérifications statiques effectuées

- `git -c core.whitespace=cr-at-eol diff --check` après chaque lot et sur le diff final : aucune erreur.
- Recherche des consommateurs de `MusicRoadmapStateView`, `MusicQueueView`, `MusicMiniPlayerView`, des notifications de file/Now Playing et des routes avant modification.
- Recherche de `openPlace`, `DetailArrival`, `pendingEpisodeFocus`, `FocusState`, `defaultFocus`, `prefersDefaultFocus`, `fullScreenCover`, `onExitCommand` et `.sheet`.
- Résultat lexical : zéro `.sheet` et zéro marqueur de conflit dans les fichiers Swift modifiés.
- Revue des diffs par lot, des fichiers changés et des lignes ajoutées ; aucun fichier de store, modèle métier, service, package, snapshot, migration ou règle de lecture modifié.
- Aucune nouvelle clé de localisation ; les composants modifiés réutilisent les textes `L()` existants.
- **Aucune commande `xcodebuild`, `swift build`, `swift test`, `swiftc`, aucun script de build, aucune CI et aucun test automatisé n’a été lancé.**

## 13. Recette manuelle détaillée requise

### 13.1 Préconditions

1. Compiler hors de cette mission avec Xcode/SDK tvOS 26.6, puis installer sur une Apple TV physique avec Siri Remote.
2. Consigner SHA, versions Xcode/tvOS et résultats dans `docs/validation.md`.
3. Préparer un compte signé, le mode invité, des contenus Stremio/YouTube/Music, une file avec précédent/suivant et des liens valides/invalides.
4. Disposer d’un moyen de simuler chargement lent, échec, hors-ligne et annulation de navigation.
5. Exécuter chaque parcours au focus, puis avec VoiceOver, Dynamic Type extrême, Reduce Motion, Reduce Transparency et Increase Contrast.

### 13.2 Sidebar et sélection

1. Au lancement, identifier l’univers sélectionné et l’élément focalisé ; ils ne doivent pas être confondus.
2. Parcourir les neuf entrées à la Siri Remote, ouvrir chaque univers puis revenir à la sidebar.
3. Sélectionner l’univers courant depuis une sous-page et vérifier le retour racine attendu.
4. Revenir depuis une fiche, un lecteur et un overlay ; vérifier chemin, sélection, focus et position de scroll.
5. Recommencer pendant un chargement lent et après une erreur ; aucun placeholder invisible ne doit recevoir le focus.

### 13.3 Now Playing et états conditionnels

1. Ouvrir Now Playing pendant un chargement lent : aucune action Retry ni anneau Retry ne doit apparaître ; Menu doit fermer.
2. Afficher l’état vide : aucun Retry ne doit être focusable ; Menu doit fermer.
3. Provoquer un échec : Retry doit recevoir le focus, être activable et rester lisible.
4. Réussir le Retry : le focus doit passer sur une cible existante, sans ancien `.retry` résiduel.
5. Pendant la lecture, faire disparaître le modèle ou changer de titre alors que Play, Retry, Queue ou Options est focalisé ; vérifier qu’aucune cible disparue ne reste active et qu’un focus valide n’est pas volé.

### 13.4 Overlays et files

1. Ouvrir Speed et Sleep timer depuis Now Playing, sélectionner une valeur puis fermer avec Menu ; le focus doit revenir une seule fois à l’origine.
2. Ouvrir Options puis un chooser imbriqué ; appuyer au moins cinq fois sur droite dans chaque cover et vérifier la contenance.
3. Ouvrir la file depuis l’en-tête Music, le mini-lecteur et Now Playing ; fermer par Back et Menu et vérifier chacune des trois restaurations.
4. Pendant la file ouverte, présenter une confirmation ou un lecteur puis fermer ; vérifier qu’aucune notification de fermeture anticipée ne déplace le focus.
5. Supprimer/déplacer le titre focalisé dans la file et vérifier la cible voisine, y compris après échec de mutation.

### 13.5 Mini-lecteur

1. Avec Previous et Next disponibles, parcourir tous les contrôles et ouvrir Now Playing puis la file.
2. Faire disparaître Previous ou Next pendant que le contrôle est focalisé ; vérifier le retour au bouton d’ouverture.
3. Provoquer les erreurs `.next` et radio, avec Retry focalisé, puis réussir/échouer à nouveau ; vérifier la disparition de la ligne et le retour à Play.
4. Stopper toute la session pendant que le mini-lecteur est focalisé, puis démarrer une nouvelle session.
5. Vérifier que la capsule réserve son espace sans masquer les contenus et sans prendre le dessus sur un overlay.
6. Contrôler lecture/pause, arrière-plan et reprise audio sans changement de règle, ainsi que le verre en Reduce Transparency.

### 13.6 Back et interruptions

1. Sur Home racine, armer le double-Back puis changer d’univers avant deux secondes ; le hint doit disparaître et le Back suivant ne doit pas quitter.
2. Armer puis ouvrir/pop une fiche, un choix racine ou un deep link ; vérifier le désarmement.
3. Armer puis mettre l’app en arrière-plan et revenir ; le prochain Back doit repartir d’une séquence neuve.
4. Répéter avec les `.playFlow` et overlays locaux pour documenter les cas encore non couverts par le signal central.
5. Sur un onglet racine différent de Home, vérifier Back vers Home ; sur une pile non vide, vérifier le pop système ; dans un overlay, vérifier sa fermeture locale.

### 13.7 Deep links

1. À froid puis à chaud, ouvrir un lien Stremio valide en lecture et en fiche ; vérifier la destination Home conservée et le Back.
2. Ouvrir un lien YouTube valide depuis chaque univers et vérifier l’origine de retour.
3. Ouvrir un lien invalide, sans identifiant ou introuvable ; vérifier la notice, l’univers conservé et la fermeture par OK/Menu.
4. Interrompre la résolution par un changement d’univers ou un second lien ; vérifier qu’une ancienne tâche n’écrit plus le chemin ou le choix.
5. Envoyer plusieurs liens rapidement et consigner le comportement à URL unique avant de décider d’une file.

## 14. Scénarios qui devront être testés sur Apple TV

- [ ] Focus initial déterministe au lancement et dans chacun des neuf univers.
- [ ] Sélection sidebar distincte du focus, y compris après retour d’une sous-page.
- [ ] Sidebar stable pendant chargement, erreur, hors-ligne et rechargement asynchrone.
- [ ] Transitions sidebar ↔ contenu dans les deux sens, sans saut imprévisible.
- [ ] Retour depuis fiche, catalogue, collection, file et lecteur sur la même carte pertinente.
- [ ] Anneau blanc homogène, sans clipping ni double anneau sur les composants modifiés.
- [ ] Now Playing en chargement : aucun Retry focusable et Menu fonctionnel.
- [ ] Now Playing vide : aucun Retry focusable et Menu fonctionnel.
- [ ] Now Playing en échec : focus Retry initial, activation et restauration après succès/échec.
- [ ] Disparition du modèle ou changement de titre avec Play, Retry, Queue ou Options focalisé.
- [ ] Chooser Speed/Sleep timer : contenance, Menu et une seule restauration du focus.
- [ ] Options puis chooser imbriqué : absence de fuite de focus et de mini-lecteur parasite.
- [ ] File ouverte depuis header, mini-lecteur et Now Playing : retour à la bonne origine par Back et Menu.
- [ ] Suppression, déplacement, clear et mutation échouée dans la file avec focus sur une cible existante.
- [ ] Mini-lecteur Previous/Next désactivé pendant le focus : restauration correcte.
- [ ] Mini-lecteur Retry `.next` et radio : disparition de la ligne et retour à Play.
- [ ] Arrêt complet puis nouvelle session Music pendant que le mini-lecteur est focalisé.
- [ ] Mini-lecteur en `safeAreaInset` : aucun chevauchement avec contenu, hint de sortie ou overlay.
- [ ] Double-Back interrompu par changement d’univers, push/pop, choix racine, deep link et arrière-plan.
- [ ] Double-Back interrompu par chaque `.playFlow` et overlay local, pour délimiter le travail central restant.
- [ ] Deep link Stremio valide à froid/à chaud, en fiche et en lecture, avec Back vers la destination attendue.
- [ ] Deep link YouTube valide depuis chaque univers, avec retour à l’origine.
- [ ] Deep link invalide, incomplet, introuvable ou annulé : pas de changement d’univers parasite.
- [ ] Deux deep links rapprochés et navigation interrompue pendant la résolution.
- [ ] Notice deep link : focus initial, contenance, OK, Menu et restauration à l’origine.
- [ ] Erreur `PlayFlow` avec Retry : focus, fermeture automatique, Menu et restauration.
- [ ] Dynamic Type extrême et titres longs sur sidebar, états Music, file, mini-lecteur et notices.
- [ ] VoiceOver : ordre de traversal, libellés Retry/Play/Queue, états non interactifs et overlays.
- [ ] Reduce Motion : apparitions/disparitions sans animation non essentielle.
- [ ] Reduce Transparency et Increase Contrast : surfaces opaques, texte et focus lisibles.
- [ ] Verre du mini-lecteur et de `MusicLoadingNotice` : absence de glass-on-glass et de baisse de lisibilité.
- [ ] Lecture/pause, précédent/suivant, retry, radio, arrière-plan et reprise audio sans régression.
