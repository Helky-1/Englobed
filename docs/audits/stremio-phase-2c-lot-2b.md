# EnglobeD — Phase 2C / Lot 2B — Corrections ST-009, ST-026

- **Date :** 29 décembre 2026
- **Base :** `main` à `4bd9483aa690f66c9c09e4aed5b3864639856788` (« fix stremio : phase 2c lot 2a (ST-004, ST-005) »), arbre de travail initial propre, aucune modification locale à préserver.
- **Vérification des prérequis :** branche `main`, HEAD identique à `origin/main`, Lot 1 présent dans `70eba93` et Lot 2A présent dans `4bd9483`.
- **Méthode :** analyse et correction statiques uniquement. **Aucune compilation, aucun type-checking, aucun test automatisé, aucune CI et aucune recette Apple TV n’ont été exécutés**, conformément à la mission. Rien n’est déclaré compilé, testé ou validé sur appareil.
- **Git :** travail direct sur `main` ; aucune branche créée, aucun commit, aucun push, aucun merge, aucune réinitialisation.
- **Documents parents :** [audit Phase 2C](stremio-phase-2c-audit.md), [roadmap Phase 2C](stremio-phase-2c-roadmap.md), [Lot 1](stremio-phase-2c-lot-1.md), [Lot 2A](stremio-phase-2c-lot-2a.md).

## 1. Périmètre arbitré

Les parcours locaux Versions, Home principal et Detail, ainsi que le fallback Home de `playChoice`, sont corrigés dans ce lot.

L’audit a également trouvé que les menus contextuels Home/Detail passent par la closure Shell `playItem` de `MainViewContent.swift`. Cette closure possède elle aussi une résolution asynchrone sans génération. Comme la mission interdit les modifications du Shell, un arbitrage explicite a été demandé. La décision « Rester local » a été retenue : **MainViewContent, ItemMenu et Places n’ont pas été modifiés**. Le risque résiduel de ce chemin est documenté en section 7 au lieu d’être silencieusement réécrit dans le Shell.

Aucun changement d’interface visuelle, de navigation, de sidebar, de Design System, de focus global, de lecteur, de contrat réseau ou de règle de reprise/file n’est inclus.

## 2. Fichiers modifiés

| Fichier | Modification | Justification |
|---|---|---|
| `TV/Sources/Versions.swift` | Générations distinctes `loadGeneration` / `openGeneration`, identité `loadedChoiceID`, invalidation à chaque chargement et à la disparition, gardes après les suspensions, capture de l’identité dans `requestOpen`, nettoyage `opening` propriétaire | ST-009 : publications obsolètes, refresh, ouvertures tardives et concurrence de nettoyage |
| `TV/Sources/VersionsView+UI.swift` | Les actions des lignes et de Retry appellent `requestOpen` au lieu de créer directement une Task sans identité | ST-009 : capturer la génération dès l’activation utilisateur ; aucun changement visuel |
| `TV/Sources/Home.swift` | `play` déplacé ici avec état privé `playGeneration`, `playTask`, `playItemID` ; déduplication du même item, annulation latest-wins, gardes de publication et invalidation de cycle de vie | ST-009 et fallback ST-026 local à Home |
| `TV/Sources/Home+Load.swift` | Retrait de l’ancienne fonction `play` non protégée, déplacée dans `Home.swift` | Éviter deux implémentations concurrentes et garder l’état privé avec son cycle de vie |
| `TV/Sources/DetailView.swift` | Helper local `openPlayback` réutilisant `InteractionGate` et `lastPlayAt` | Factoriser la garde existante sans créer un second système |
| `TV/Sources/DetailView+Header.swift` | Play principal et Restart utilisent `openPlayback` | ST-009 : même garde locale pour les actions équivalentes |
| `TV/Sources/DetailView+Sections.swift` | Les épisodes utilisent `openPlayback` | ST-009 : protéger le rail avec le gate Detail existant |
| `TV/Sources/PlayFlow.swift` | En échec de meta série, `playChoice` retourne `nil` au lieu d’un `VersionChoice` sur la série ; garde d’annulation après la meta | ST-026 : permettre le fallback Detail existant |
| `docs/audits/stremio-phase-2c-lot-2b.md` | Présent document | Diagnostic, revue et recette |
| `docs/validation.md` | Entrée additive pour le Lot 2B | Source de vérité datée des validations et limites |

## 3. Diagnostic ST-009 avant correction

### 3.1 Cartographie des ouvertures et appelants

**Versions**

- Construction unique trouvée : `PlayFlow.swift`, dans le `fullScreenCover(item: listed)`.
- `load(refresh: false)` : `.task(id: choice.id)` dans `VersionsView`.
- `load(refresh: true)` : « Search again » dans l’en-tête, « Try again » de l’état d’erreur et « Search again » de l’état vide dans `VersionsView+UI.swift`.
- Ouverture avant correction : Task de la ligne, Task du bouton Retry et auto-ouverture de `load` lorsqu’une seule version playable existe.
- Transmission au lecteur : `open` appelle la closure `play(request)` ; PlayFlow conserve `pendingPlay`, ferme la liste puis présente le player.

**Home**

- Continue Watching et Next Up : `HomeRowsStack` → `WideRow` → `WideCard` → `HomeView.play`.
- Upcoming : `openShow`, pas une résolution `playChoice`.
- Catalogues : `PosterLink` ouvre Detail ; ce chemin n’est pas une ouverture directe du player.
- Menus contextuels : `ItemMenu` utilise la closure Shell `playItem`, explicitement hors périmètre arbitré.

**Detail et épisodes**

- Play principal : `PrimaryPlayButton` avec `InteractionGate` déjà présent.
- Restart : affectation directe de `choice`, sans le gate partagé.
- Rail d’épisodes : `EpisodeRail` → `EpisodeCard` → affectation directe et synchrone de `choice` ; la Task historique décrite par l’audit n’existe plus sur ce HEAD.
- Menus contextuels : même réserve Shell/ItemMenu que Home.

### 3.2 Protections déjà présentes et conservées

- `VersionsView.open` vérifiait `option.isPlayableOnTV` et `opening == nil`, puis affectait `opening` avant le premier `await`.
- Une garde `Task.isCancelled` existait après `makePlayRequest`.
- `failedOption`, le message d’erreur et le bouton Retry du Lot 1 sont conservés.
- Les lignes et le bouton Retry conservent leurs `.disabled(opening != nil)`.
- PlayFlow possède déjà `playGeneration` et `playTask` pour les lectures directes ; ce mécanisme n’a pas été dupliqué.
- Detail Play utilisait déjà `InteractionGate` avec `lastPlayAt`.
- Les générations de chargement Home/Detail, les files, `startMs`, `mode`, `requireReleased` et les historiques YouTube sont inchangés.

### 3.3 Défauts certains, risques et hypothèses

- **D — Publications Versions obsolètes :** `load(refresh:)` ne capturait aucune génération. Après un refresh, l’ancien `for await` pouvait continuer à modifier `rows`, puis `finished`, `selectedAddonID` et déclencher l’auto-ouverture.
- **D — Ouverture non liée au chargement :** ni les Tasks de lignes/Retry ni l’auto-ouverture ne portaient l’identité du chargement et du `VersionChoice`.
- **D — Réponses Home dans le désordre :** chaque activation créait une Task indépendante ; toute réponse pouvait affecter `choice` ou ouvrir le fallback Detail après une action plus récente.
- **D — Fallback série ST-026 :** la branche d’échec de meta retournait explicitement un choix playable sur la série.
- **R — Tasks commençant tard :** une Task créée avant un refresh pouvait commencer après celui-ci ; une garde lue seulement dans son corps ne suffisait pas à prouver son identité à l’activation.
- **R — Nettoyage concurrent :** le `defer { opening = nil }` initial n’avait pas de propriétaire. La garde `opening == nil` empêchait déjà une seconde ouverture pendant que l’état était posé ; aucun double player n’est déclaré observé. Le token devient nécessaire parce que refresh/disparition invalident maintenant une ouverture et peuvent laisser une opération plus récente posséder `opening`.
- **H — Rendu et double player réel :** les doubles ouvertures, le focus Siri Remote et les transitions restent à recetter sur Apple TV. Les constats ci-dessus sont statiques, pas une reproduction device.

## 4. Corrections ST-009

### 4.1 Identité des chargements Versions

Chaque `load` appelle `invalidateOperations`, qui incrémente `loadGeneration` et `openGeneration` et réinitialise `opening`. La méthode capture ensuite :

- `generation = loadGeneration` ;
- `choiceID = choice.id` ;
- `isNewChoice = loadedChoiceID != choiceID`.

`isCurrentLoad` exige l’absence d’annulation, la même génération et le même choix. Cette garde est appliquée :

1. après `YouTubeItemBridge.makePlayRequest` ;
2. après `session.refreshAddons()` ;
3. à chaque réception dans `for await option in service.streams(...)` ;
4. après la boucle, avant les publications finales et l’auto-ouverture.

Ainsi, une ancienne opération ne peut plus modifier `rows`, `finished`, `error`, `failedOption` ou `selectedAddonID`, ni appeler `play(request)`.

`finished` est réinitialisé au départ de chaque chargement. `rows` et `selectedAddonID` sont réinitialisés pour un refresh ou un nouveau choix. Un chargement non-refresh sur le même choix conserve les lignes existantes pour préserver la déduplication/SWR actuelle. Une opération supplantée n’a pas de `defer` capable de terminer l’état de la nouvelle.

### 4.2 Refresh, annulation et cycle de vie

- Le `.task(id: choice.id)` initial reste structuré et conserve son comportement normal.
- Les Tasks des boutons restent locales, mais toute nouvelle génération les invalide logiquement même si leur annulation coopérative n’est pas immédiate.
- `.onDisappear` incrémente les deux générations et réinitialise `opening`.
- Une annulation ou une génération obsolète retourne silencieusement ; elle ne crée pas de faux message d’erreur.
- Un refresh invalide à la fois l’ancien chargement et l’ancienne ouverture. Les lignes sont vidées comme dans le comportement de refresh existant.

### 4.3 Identité des ouvertures Versions

`requestOpen` est appelé de manière synchrone par une ligne ou Retry. Il capture **à l’activation** `loadGeneration` et `choice.id`, puis transmet ces deux valeurs à la Task. Cela couvre aussi une Task qui ne commencerait qu’après un refresh.

La fonction asynchrone privée `open` :

1. refuse une Task annulée, une option non playable ou une ouverture déjà active ;
2. refuse les identités de chargement/choix qui ne sont plus courantes ;
3. incrémente `openGeneration`, capture ce token et le choix, puis pose `opening` avant le premier `await` ;
4. après `makePlayRequest`, exige l’absence d’annulation, le même `openGeneration` et le même choix avant toute erreur, écriture `LastVersions` ou appel `play` ;
5. dans `defer`, ne réinitialise `opening` que si le token et le choix sont encore les siens.

L’auto-ouverture transmet également la génération et le choix du chargement qui l’a produite. Une ancienne génération ne peut donc pas ouvrir automatiquement une version.

Le garde-fou synchrone `opening == nil`, la vérification `isPlayableOnTV`, le comportement Retry et les messages du Lot 1 sont conservés, sans seconde garde concurrente.

### 4.4 Home

`HomeView.play` possède maintenant une identité locale privée :

- même item déjà en cours : nouvelle activation ignorée ;
- item différent : génération incrémentée et Task précédente annulée, avec sémantique latest-wins ;
- après `playChoice`, `Task.isCancelled` et la génération sont revérifiés avant `choice = next` ou `openRoute(.item(item))` ;
- le `defer` n’efface `playTask`/`playItemID` que si sa génération est encore courante ;
- `cancelPlay` invalide et annule l’opération quand Home devient inactif, passe en arrière-plan ou disparaît.

La fonction a été déplacée de `Home+Load.swift` vers `Home.swift` pour garder cet état `@State private` avec son propriétaire et son cycle de vie. `startMs`, `mode`, `requireReleased`, les files et les reprises ne changent pas. Aucune ouverture d’un autre univers n’est bloquée par ce compteur local.

### 4.5 Detail et épisodes

`openPlayback` réutilise le `InteractionGate` et le `lastPlayAt` existants. Play principal, Restart et les épisodes passent par ce helper. Les valeurs précédentes sont préservées :

- Play : `0` pour rewatch, sinon `target.resumeMs` ;
- Restart : `0` ;
- épisode : `episode.resumeMs`.

Les affectations restent synchrones et la génération PlayFlow existante demeure responsable des résolutions directes asynchrones. Aucun délai ou `asyncAfter` nouveau n’a été introduit.

## 5. Diagnostic et correction ST-026

### 5.1 Comportement avant correction

Pour une série, `playChoice` utilisait `try? await session.services.metas.meta(...)`. En cas d’échec, il retournait `VersionChoice(item: item, startMs: nil, mode: mode)` sur la série elle-même. Home voyait donc un choix non nil et ne prenait pas sa branche de secours Detail.

### 5.2 Comportement après correction

L’échec de récupération retourne `nil`, comme l’absence de prochain épisode. Une garde `Task.isCancelled` suit la récupération avant toute sélection d’épisode. Le type de retour `VersionChoice?` et la politique `StremioLibraryBridge.nextUpEpisode` sont inchangés.

| Cas | Résultat |
|---|---|
| Film | `VersionChoice` normal avec `item.resumeMs`, inchangé |
| Épisode | Logique existante inchangée |
| Série avec prochain épisode | Choix de cet épisode avec `episode.resumeMs`, inchangé |
| Série sans prochain épisode | `nil`, fallback Detail existant |
| Métadonnées absentes ou erreur réseau | `nil`, plus aucun choix direct sur la série ; fallback Detail existant |
| Annulation | `nil` et aucun prochain épisode sélectionné ; Home revérifie l’annulation/la génération avant tout fallback |

### 5.3 Tous les appelants de `playChoice` vérifiés

| Appelant | Revue et conséquence |
|---|---|
| `Home.swift` | Protégé par `playGeneration` et `Task.isCancelled` ; échec meta série → Detail seulement si l’opération est encore courante |
| `MainViewContent.swift` — closure Shell `playItem` | Inchangé par arbitrage ; le `nil` active son fallback Detail existant, mais sa concurrence et son annulation restent un risque résiduel hors lot |
| `MainViewContent+Navigation.swift` — deep link Top Shelf | Tâche structurée ; les gardes `Task.isCancelled` existantes après `playChoice` et avant le fallback sont conservées ; échec meta → Detail |
| `Places.swift` — Activity | Inchangé ; écran dormant sans montage actif trouvé. Ses fallbacks existants reçoivent désormais `nil` en échec meta ; toute exposition future devra revoir l’annulation et la génération |

## 6. Revue statique et non-régression

- Relecture intégrale de tous les fichiers Swift modifiés après édition.
- Recherche de tous les appelants de `playChoice`, `load(refresh:)`, `requestOpen` et de l’ancien `open`.
- Vérification des gardes avant/après chaque `await`, de chaque réception `for await`, des `defer`, des publications `rows`/`finished`/`error`/`failedOption`/`selectedAddonID`, des affectations `choice` et des appels `play(request)`.
- Revue des chemins Retry, auto-ouverture, refresh, changement de choix, fermeture, Home, Detail et épisodes.
- Aucun `Task.detached`, `DispatchQueue`, `asyncAfter`, nouveau `@MainActor` transverse ou marqueur de conflit ajouté.
- Tous les fichiers Swift modifiés restent sous 500 lignes.
- `git -c core.whitespace=cr-at-eol diff --check` propre après les corrections de code.

**Préservé statiquement :** films, épisodes, sélection du prochain épisode, `requireReleased`, contenus vus, reprises, `startMs`, files, historiques YouTube, modes de lecture et autres univers. `playStraight`, AetherEngine, `PlayerModel`, StremioKit, `StremioLibraryBridge.nextUpEpisode`, les services réseau et les contrats de lecture ne sont pas modifiés.

**Non exécuté :** compilation, type-checking Swift, tests automatisés, CI, build IPA, Instruments et recette Apple TV.

## 7. Risques résiduels et limites

1. **Shell/ItemMenu :** la closure `MainViewContent.playItem` conserve sa Task sans génération. Les menus contextuels Home/Detail ne sont donc pas couverts par les protections locales de ce lot. Toute correction nécessitera une autorisation explicite du périmètre Shell.
2. **Annulation hors Home/deep link :** le type optionnel de `playChoice` ne distingue pas à lui seul « pas de prochain épisode », « échec meta » et « annulation ». Home et le deep link vérifient `Task.isCancelled` ; la closure Shell et Activity ne le font pas. Leurs Tasks non structurées ne sont pas annulées par le cycle de vie actuel, mais toute évolution de ces chemins devra ajouter cette distinction.
3. **Activity :** écran dormant ; aucun comportement device actif n’est affirmé.
4. **ST-010/G1 :** les erreurs de streams qui deviennent des tableaux vides ne sont pas traitées ici.
5. **Validation device :** les courses réelles, le nombre de players, le focus, les covers et les transitions restent à observer sur Apple TV.
6. **Compilation :** l’isolation `MainActor`, les captures `@State`, les signatures et le typage `UInt64`/`UUID` doivent être confirmés par Xcode.

## 8. Scénarios de recette manuelle à exécuter par l’utilisateur

| ID | Scénario | Résultat attendu |
|---|---|---|
| 2B-01 | Ouvrir Versions et activer rapidement deux fois la même ligne | Une seule construction de `PlayRequest` et une seule ouverture |
| 2B-02 | Activer une version puis immédiatement une autre | Aucune deuxième ouverture concurrente |
| 2B-03 | Déclencher « Search again » avant la fin du chargement initial | Les anciennes lignes ne contaminent pas le nouveau résultat |
| 2B-04 | Déclencher plusieurs refresh rapprochés | Seule la dernière génération publie |
| 2B-05 | Remplacer le `VersionChoice` pendant une résolution | Aucune ancienne réponse n’ouvre le lecteur |
| 2B-06 | Fermer Versions pendant `makePlayRequest` | Pas d’ouverture tardive ni d’erreur parasite |
| 2B-07 | Faire échouer `makePlayRequest`, puis utiliser « Try again » | Un seul Retry actif, même version et contexte courant |
| 2B-08 | Charger un contenu avec exactement une version playable | Auto-ouverture unique seulement si le chargement est encore courant |
| 2B-09 | Activer rapidement deux fois Play/Resume sur la même carte Home | Une seule résolution active et une seule affectation de choix |
| 2B-10 | Lancer deux items Home différents et faire répondre le plus ancien en dernier | Aucune opération obsolète ne remplace le choix ou le fallback courant |
| 2B-11 | Activer Play depuis Detail | Garde existante conservée, aucune régression de reprise |
| 2B-12 | Lancer un épisode depuis le rail | File et choix de lecture cohérents, reprise de l’épisode conservée |
| 2B-13 | Ouvrir une série avec meta et prochain épisode | L’épisode prévu est lancé |
| 2B-14 | Ouvrir une série sans prochain épisode disponible | Fallback Detail selon le comportement produit actuel |
| 2B-15 | Simuler un échec de récupération des métadonnées série depuis Home | Ouverture de Detail, pas de recherche de versions pour la série elle-même |
| 2B-16 | Lancer un film depuis Home | Comportement strictement identique à l’existant |
| 2B-17 | Lancer une série avec progression et file d’épisodes | Reprise, ordre de lecture et métadonnées conservés |

Ces scénarios sont préparés, **pas exécutés**.
