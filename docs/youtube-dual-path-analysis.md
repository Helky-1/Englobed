# YouTube Dual-Path Analysis — historique Legacy/Roadmap et convergence

- **Date** : 29 décembre 2026
- **HEAD de référence analysé** : `7eca4f47477fd511936c1fd3f9d961812e5413b2` (`main`, identique à `origin/main` au moment de l’inspection)
- **Document initial** : commit `c533b71`, qui analysait `d674f34`
- **Méthode** : analyse statique des déclarations, appels, environnements, routes et consommateurs dans `TV/Sources`, `TV/TopShelf` et les packages. Aucune compilation, aucun test automatisé, aucun build, aucune CI et aucune recette Apple TV.
- **Statut courant** : étapes A à C terminées, puis lots 1 à 5 implémentés statiquement après « GO ». Trente-quatre fichiers Swift modifiés et deux supprimés. Aucun build ou test lors des contrôles statiques.
- **Plan et recette** : [YouTube Convergence Plan](audits/youtube-convergence-plan.md).

> **Lecture du document** : les sections 1 à 8 conservent l’analyse du HEAD `7eca4f4`, **avant migration**. La section 9 décrit l’état statique de la révision de convergence. « Actif » signifie atteignable depuis les appelants trouvés statiquement ; cela ne prouve ni l’absence de code mort au compilateur ni le rendu sur Apple TV.

---

## 1. Synthèse sur le HEAD `7eca4f4`, avant migration

1. **Le navigateur YouTube principal est déjà Roadmap de bout en bout** : `YouTubeBrowserView` passe `.roadmap` explicitement à ses filtres, contenus et couvertures, puis pose aussi l’environnement `.roadmap` (`TV/Sources/YouTubeBrowserView.swift:18-109`).
2. **Un chemin Legacy reste actif hors de ce navigateur** : une chaîne ouverte depuis le lecteur via le `PlayFlow` racine aboutit à `YouTubeCollectionView` sans surcharge d’environnement (`TV/Sources/PlayFlow.swift:203-215`). La collection, ses rows, son menu et le détail ouvert depuis celle-ci héritent donc du défaut `.legacy`.
3. **Le réglage Legacy annoncé dans le README n’existe plus dans le code courant** : aucun `PrefKey`, commande Settings ou type `YouTubeLegacyBrowserView` ne le pilote. Les phrases correspondantes du README et de plusieurs audits sont obsolètes.
4. **`YouTubeLocalHomeView` et `YouTubeRoadmapHomeView` ne sont pas deux implémentations interchangeables du même écran**. La première fournit les rails locaux de la bibliothèque ; la seconde compose l’accueil complet, distant et local. L’appel `YouTubeLocalHomeView` de la branche `.home` de `YouTubeBrowserContentView` n’est pas atteint depuis son unique appelant courant, qui traite `.home` séparément.
5. **Aucun chemin de production actif n’a été trouvé pour le badge `kindLabel` ou le bouton direct `onRemove` de `YouTubeCard` Legacy**. Toutes les instanciations directes de `YouTubeCard` passent un `presentation:` explicite et leurs parents actifs sont Roadmap. Cette conclusion statique ne dispense ni d’un arbitrage produit ni d’une recette avant suppression.
6. **`.roadmap` peut être la cible unique de présentation, mais pas par une inversion globale des défauts**. Il faut d’abord migrer les racines `PlayFlow`, préserver les fonctions propres aux deux accueils et à Watch Later, puis retirer les branches devenues inactives. Supprimer maintenant `YouTubePresentationMode` casserait les chemins Legacy encore atteints.

---

## 2. Vérification des documents obligatoires sur le HEAD de référence

### 2.1 Ancien document d’analyse

| Affirmation initiale | État sur `7eca4f4` | Preuve / correction |
| --- | --- | --- |
| 22 fichiers référencent `YouTubePresentationMode` | **Toujours exact lexicalement** | 22 fichiers, 33 occurrences du nom de type. |
| 22 valeurs par défaut `.legacy` dans 22 fichiers | **Inexact** | 21 défauts typés `presentation: YouTubePresentationMode = .legacy` dans 19 fichiers : 14 propriétés `var` et 7 paramètres d’initialiseur. S’y ajoutent le défaut d’environnement et `youTubePagePadding()` qui choisit `.legacy`, soit 23 sites de défaut dans 21 fichiers. |
| Deux surcharges d’environnement `.roadmap` | **Toujours exact** | `YouTubeBrowserView.swift:109` et `PlayerScreen+YouTubeInfo.swift:67`. |
| Sept lecteurs d’environnement | **Toujours exact** | Collection, Detail, Description, FollowButton, History, Row et AdaptiveItemMenu. |
| Trois branches Legacy contre cinquante Roadmap | **Non reproductible et peu significatif** | Le HEAD contient 99 occurrences lexicales `.roadmap` et 28 `.legacy`, dont deux sans rapport avec la présentation (`YouTubeLocalDataLiveStorage.swift:20,25`). Surtout, de nombreuses branches Legacy sont des `else` de `if presentation == .roadmap`, non comptées par l’ancienne méthode. |
| Les deux vues d’accueil sont activement instanciées | **Exact lexicalement, à nuancer fonctionnellement** | `YouTubeRoadmapHomeView` est actif pour `.home`. `YouTubeLocalHomeView` a deux appelants lexicaux, mais seul celui de `.library` est atteint depuis l’unique appelant de `YouTubeBrowserContentView`, et il reçoit `.roadmap`. |
| Les défauts Legacy changeraient silencieusement tous les écrans | **Trop général** | Les appelants du navigateur principal passent déjà `.roadmap` explicitement. Le risque actif principal est l’héritage d’environnement hors navigateur, notamment `PlayFlow.swift:214`. |
| Aucun réglage ne contrôle le mode | **Confirmé et renforcé** | Aucun réglage de présentation, aucun ancien navigateur et aucune clé Legacy dans `PrefKey.swift`. |

Le diff entre `d674f34` et le HEAD ne change pas les références de `YouTubePresentationMode` dans les composants YouTube. En revanche, le Design System, le Shell et `PlayFlow` ont évolué : les conclusions de rendu et de navigation doivent donc être réétablies sur `7eca4f4`, ce que fait le présent document.

### 2.2 Autres documents lus intégralement

- `docs/audits/englobed-screen-inventory.md` :
  - **Y15 est obsolète** : `YouTubeLegacyBrowserView.swift` et le réglage « Legacy YouTube navigation » ne sont plus présents.
  - **Y10 est obsolète** pour le `.sheet` : les menus YouTube utilisent `.fullScreenCover`, notamment `YouTubeItemMenuModifier.swift:50` et `YouTubeRoadmapItemMenuModifier.swift:42`.
  - **R8 est obsolète** pour le réglage Legacy : `SettingsView+YouTube.swift` ne contient plus cette commande.
  - **Y3 et Y7 sont à nuancer** : la navigation active utilise `YouTubeBrowserSection`/`YouTubeHomeNavigationView` et la recherche active `.searchable` ; aucun chemin actif n’a été trouvé pour `YouTubeTab`, `YouTubeSectionPicker` ou `YouTubeSearchBar` ; `YouTubeTab` n’est référencé que par le picker orphelin.
  - Y1 à Y9 restent une base d’inventaire utile, mais leurs nombres d’occurrences et leur état « inventorié » ne sont pas une preuve sur le HEAD.
- `docs/audits/englobed-issue-backlog.md` :
  - **UX-01 est partiellement obsolète** : le double chemin de présentation existe toujours, mais les « quatre réglages legacy » et `YouTubeLegacyBrowserView` ne sont plus présents dans les sources courantes.
  - TVOS-01 ne décrit plus l’état courant du menu YouTube, désormais en `fullScreenCover`.
  - Les statuts de validation historiques ne valent pas validation du HEAD.
- `docs/validation.md` :
  - Les lots 3 et 4 décrivent utilement l’intention historique des cartes et de Watch Later, mais ce sont des archives.
  - Aucune section ne fournit une compilation, une CI ou une recette Apple TV sur `7eca4f4`. Aucune validation nouvelle n’est revendiquée ici.
- `README.md` et `docs/youtube-link-player.md:55` :
  - Les mentions d’un ancien écran YouTube « derrière un réglage » sont **fausses sur le HEAD courant** et doivent être corrigées dans le lot documentaire.

---

## 3. Inventaire de `YouTubePresentationMode`

### 3.1 Déclaration et défauts typés

Déclaration unique : `TV/Sources/YouTubePresentationMode.swift:1-4`.

Les **19 fichiers** suivants contiennent **21 défauts typés** `.legacy`. « Propriété » désigne une valeur par défaut de propriété stockée ; « init » désigne un paramètre d’initialiseur.

| Fichier | Défaut(s) | Conditionnels / effets du mode | Appelants courants |
| --- | --- | --- | --- |
| `YouTubeBrowserContentView.swift` | propriété `:10` | espacement `:16`, taille de prefetch `:112` | unique appel `YouTubeBrowserView.swift:57-62`, explicite `.roadmap` |
| `YouTubeCard.swift` | 2 init `:151,207` | corps `:32`, badge `:67`, subtitle `:89`, removal `:108`, progression `:122`, métadonnées `:170,180,213,222` | tous les appels directs passent `presentation:` ; parents actifs Roadmap |
| `YouTubeDiscoveryGrid.swift` | init `:29` | colonnes `:15`, espacements `:20,40`, padding/focus `:57-60` | `YouTubePageContentView.swift:60,125`, avec le mode du parent |
| `YouTubeEmptyState.swift` | propriété `:7` | `EnglobedMessageStateView` vs `MediaEmptyStateView` `:10` | appels actifs explicites Roadmap ; appels omis dans des branches Legacy |
| `YouTubeExplorePicker.swift` | propriété `:8`, init `:14` | `SectionPills` vs boutons `:23` | unique appel `YouTubeBrowserView.swift:27-32`, `.roadmap` |
| `YouTubeHeroView.swift` | propriété `:7` | `HeroHeader` vs hero custom `:18` | `YouTubeBrowserContentView.swift:18-23` et `YouTubePageContentView.swift:49,115`, explicites |
| `YouTubeInlineErrorView.swift` | propriété `:7` | `ListRow` vs `MediaErrorView` `:20` | appels principaux explicites Roadmap ; appels omis dans le détail/page Legacy |
| `YouTubeItemMenuView.swift` | propriété `:11` | `OptionsPanel` vs panneau custom `:53` | menu Roadmap explicite `:58` du modifier ; menu Legacy omet le paramètre dans `YouTubeItemMenuModifier.swift:51-65` |
| `YouTubeLocalHomeView.swift` | init `:20` | espacement `:31`, skeleton `:85` | `YouTubeBrowserContentView.swift:26,58`, avec le mode du parent ; seul `.library` est atteint |
| `YouTubeLocalSubscriptionCardView.swift` | propriété `:6` | `MediaCard` circulaire vs carte custom `:10` | `YouTubeSubscriptionsSectionView.swift:40,86`, explicites |
| `YouTubePageContentView.swift` | propriété `:18` | deux contenus complets `:24`, états/pagination/héro/grid/shelves | `YouTubeBrowserContentView.swift:31,74` et `YouTubeRoadmapHomeView.swift:136,154`, explicites |
| `YouTubeResumeSectionView.swift` | init `:22` | `Shelf` vs rail custom `:36`, focus `:110` | unique appel `YouTubeLocalHomeView.swift:42-48`, avec le mode du parent |
| `YouTubeSearchAuxiliaryView.swift` | propriété `:9` | rows/pilule vs boutons `:12` | unique appel `YouTubeBrowserView.swift:37-44`, `.roadmap` |
| `YouTubeSearchFiltersView.swift` | propriété `:7` | `SectionPills` vs boutons `:10` | unique appel `YouTubeBrowserView.swift:21-25`, `.roadmap` |
| `YouTubeShelfRow.swift` | init `:19` | `Shelf` vs rail custom `:31` | `YouTubePageContentView.swift:69,134` et `YouTubeSubscriptionsRemoteView.swift:43,76`, explicites |
| `YouTubeSubscriptionsPageView.swift` | propriété `:8` | espacement `:15`, skeleton `:48` | unique appel `YouTubeBrowserContentView.swift:52-55`, avec le mode du parent |
| `YouTubeSubscriptionsRemoteView.swift` | propriété `:7` | deux contenus `:10`, états et shelves | appels dans `YouTubeSubscriptionsSectionView.swift:54,99`, avec le mode du parent |
| `YouTubeSubscriptionsSectionView.swift` | propriété `:10` | deux contenus `:15`, cartes chaîne `:40,86`, titre `:67` | `YouTubeLocalHomeView.swift:53`, `YouTubeRoadmapHomeView.swift:43`, `YouTubeSubscriptionsPageView.swift:26`, explicites |
| `YouTubeWatchLaterSectionView.swift` | propriété `:12` | `Shelf` vs rail custom `:25`, notification/focus `:48,94,113` | `YouTubeLocalHomeView.swift:63` et `YouTubeRoadmapHomeView.swift:67`, explicites |

**Conséquence** : ces défauts sont surtout latents dans le navigateur courant. Les inverser ne migrerait pas la collection `PlayFlow`, qui n’utilise aucun de ces paramètres mais lit l’environnement.

### 3.2 Environnement

- Déclaration : `TV/Sources/YouTubeItemMenuModifier.swift:10` — `@Entry var youTubePresentationMode: YouTubePresentationMode = .legacy`.
- Surcharges `.roadmap` :
  - `TV/Sources/YouTubeBrowserView.swift:109` ;
  - `TV/Sources/PlayerScreen+YouTubeInfo.swift:67`.
- Sept lecteurs :
  - `YouTubeCollectionView.swift:10` ;
  - `YouTubeDetailView.swift:10` ;
  - `YouTubeDescriptionView.swift:6` ;
  - `YouTubeFollowButtonView.swift:11` ;
  - `YouTubeHistoryView.swift:9` ;
  - `YouTubeRow.swift:21` ;
  - `YouTubeRoadmapItemMenuModifier.swift:79` pour `YouTubeAdaptiveItemMenuModifier`.

Un paramètre `presentation:` et une valeur d’environnement sont deux canaux distincts : poser l’environnement Roadmap ne change pas un défaut de paramètre Legacy, et passer un paramètre Roadmap ne change pas les lecteurs d’environnement descendants.

### 3.3 Valeurs `.roadmap` explicites sans déclaration du type

Ces fichiers doivent aussi entrer dans la cartographie, bien qu’ils ne contiennent pas le nom `YouTubePresentationMode` :

- `YouTubeRoadmapHomeView.swift` : contenu local, distant, Watch Later et états explicitement Roadmap (`:48,67,98,125,148,165,289`).
- `YouTubeRoadmapDetailContent.swift` : erreur, padding et contenu Roadmap (`:77,89`).
- `YouTubeRelatedHistorySectionView.swift` : cartes et erreurs Roadmap (`:40,66`).
- `MusicLibraryView.swift:27-32` : unique consommateur Music trouvé de `YouTubeInlineErrorView`, explicitement Roadmap.
- `PlayerScreen+YouTubeInfo.swift:38-45,67` : erreur et description Roadmap dans le panneau d’informations, quelle que soit l’origine de la lecture.

Aucune occurrence de `YouTubePresentationMode` n’a été trouvée dans les sources des packages. Les occurrences `kindLabel` / `onRemove` dans plusieurs fichiers Music concernent d’autres types et ne sont pas des consommateurs de ce mode.

---

## 4. `YouTubeLayout` et conditionnels

### 4.1 Métriques actives

`TV/Sources/YouTubeLayout.swift:3-39` :

| Métrique | Roadmap | Legacy |
| --- | ---: | ---: |
| `sectionSpacing(for:)` | 40 | 48 |
| `railSpacing(for:)` | 40 | 32 |
| `cardSpacing(for:)` | 40 | 24 |
| `gridSpacing(for:)` | 64 | 24 |
| padding bottom de page | 24 | 96 |

Consommateurs avec mode : Collection `:44,92`, BrowserContent `:16`, BrowserView `:18,35`, Card `:116`, DiscoveryGrid `:20,40`, LocalHome `:31`, SubscriptionsPage `:15`, RoadmapDetail `:89`, History `:70,106`, Detail `:220`.

Consommateurs statiques qui ne dépendent pas du mode : Collection `:136`, ResumeSection `:82`, ShelfRow `:60`, PageContent `:109`. Le helper sans argument `youTubePagePadding()` choisit Legacy (`YouTubeLayout.swift:28-29`) et reste utilisé dans les branches Legacy de Detail `:220` et History `:106`.

### 4.2 Branches par famille

- **Cartes / grilles / rails** : `YouTubeCard`, `YouTubeHeroView`, `YouTubeShelfRow`, `YouTubeDiscoveryGrid`, `YouTubeResumeSectionView`, `YouTubeLocalSubscriptionCardView`.
- **Pages / recherche / abonnements** : `YouTubePageContentView`, `YouTubeBrowserContentView`, `YouTubeSubscriptionsPageView`, `YouTubeSubscriptionsSectionView`, `YouTubeSubscriptionsRemoteView`, `YouTubeExplorePicker`, `YouTubeSearchFiltersView`, `YouTubeSearchAuxiliaryView`.
- **États** : `YouTubeEmptyState`, `YouTubeInlineErrorView`, `YouTubeLocalHomeView`.
- **Detail / collection / history** : `YouTubeDetailView`, `YouTubeCollectionView`, `YouTubeHistoryView`, `YouTubeDescriptionView`, `YouTubeFollowButtonView`, `YouTubeRow`.
- **Menus** : `YouTubeItemMenuView` et `YouTubeAdaptiveItemMenuModifier` dans `YouTubeRoadmapItemMenuModifier.swift:79-101`.
- **Watch Later** : présentation, focus, notification et bouton direct dans `YouTubeWatchLaterSectionView` et `YouTubeCard`.

Le conditionnel de `YouTubeCollectionView.swift:68-70` est particulièrement inutile : les deux côtés de son ternaire valent `EnglobedDesign.space24`. Celui de `YouTubeSubscriptionsSectionView.swift:67` teste `presentation == .roadmap` à l’intérieur de `legacyContent`, branche dans laquelle cette condition est structurellement fausse.

---

## 5. Cartographie complète des chemins actifs et latents

### 5.1 Chemins actifs trouvés

| Entrée / parcours | Chaîne statique | Mode résultant |
| --- | --- | --- |
| Sidebar → Vidéos ; shell invité | `MainViewContent+Navigation.swift:80` ou `GuestMainView.swift:31` → `YouTubeLinkView.swift:7` → `YouTubeBrowserView` | **Roadmap**, paramètre et environnement |
| Accueil | `YouTubeBrowserView.swift:46-55` → `YouTubeRoadmapHomeView` | **Roadmap** explicite |
| Abonnements | BrowserView → `YouTubeBrowserContentView(roadmap)` `:57-62` → SubscriptionsPage → Section → Remote → Shelf/Card | **Roadmap** propagé par paramètres |
| Explorer | BrowserView → ExplorePicker Roadmap + BrowserContent → PageContent → DiscoveryGrid → Card | **Roadmap** |
| Bibliothèque | BrowserView → BrowserContent Roadmap → `YouTubeLocalHomeView` `:58-65` → Resume/Subscriptions/WatchLater/History | **Roadmap** |
| Recherche YouTube | BrowserView → SearchFilters/SearchAuxiliary Roadmap → BrowserContent → EmptyState ou PageContent/Grid | **Roadmap** ; la recherche globale Stremio/IPTV/Twitch ne référence pas YouTube |
| Info / collection depuis le navigateur | BrowserView `:95-100` → Detail/Collection ; menu Roadmap `:101-106` | **Roadmap** hérité |
| Panneau d’informations du lecteur | `PlayerScreen+Panels.swift:177` → `YouTubePlayerInfoPanel` | **Roadmap** explicite, quelle que soit la source |
| Lecture puis « Open channel » hors navigateur Roadmap | PlayerScreen `:57-59` → callback `PlayFlow.swift:203-205` → cover `PlayFlow.swift:213-217` → Collection sans environnement | **Legacy par défaut** lorsque le présentateur n’a pas de surcharge ; cascade possible vers Row, menu Legacy, Detail Legacy, Description Legacy et collections récursives |
| Deep link vidéo `englobed://youtube/...` | `TVApp.swift:50` → DeepLink → `MainViewContent+Navigation.swift:124-131` ou `GuestMainView.swift:82-96` → `openYouTube` → `PlayFlow` | **Lecture directe**, sans carte ni détail ; l’éventuelle chaîne secondaire suit le chemin Legacy ci-dessus hors navigateur |
| Stream Stremio `ytId` / `externalUrl` / `url` YouTube | `StremioStream.swift:110-128` → `StremioStreamBridge.swift:48-67` → `YouTubeItemBridge` → `PlayRequest` | **Lecture indépendante du mode** ; chaîne secondaire identique à « Open channel » |
| Bibliothèque Music | `MusicLibraryView.swift:27-32` → `YouTubeInlineErrorView` | **Roadmap** explicite ; aucun autre consommateur Music du mode trouvé |

Les autres racines `.playFlow` inventoriées sont `Home.swift:151`, `SearchView.swift:38`, `DetailView.swift:171`, `Places.swift:161`, `LiveTV.swift:124`, `MainViewContent.swift:142`, `GuestMainView.swift:34`, ainsi que les flux locaux YouTube. Elles ne surchargent pas elles-mêmes le mode ; le mode de leur éventuelle collection dépend donc de l’environnement ancêtre. Seule la chaîne YouTube avec environnement Roadmap est explicitement couverte par `YouTubeBrowserView.swift:109`.

**Navigation et recherche actives** : `YouTubeBrowserSection.swift:3-20` définit les cinq sections courantes et `YouTubeHomeNavigationView.swift:4-32` les présente en `SectionPills` depuis `YouTubeBrowserView.swift:19`. Le champ actif est le `.searchable` système de `YouTubeBrowserView.swift:113-121`. Le store ne lit aucun mode de présentation : filtre `:99-103`, recherche et historique `:158-187`, suggestions `:189-208`, effacement `:210-220`, pagination `:231-289` et exécution protégée par génération `:292-320`. Le parsing des deep links est indépendant du mode dans `Packages/EnglobeDCore/Sources/EnglobeDCore/DeepLinkParse.swift:32-77`.

### 5.2 Branches pour lesquelles aucun chemin actif n’a été trouvé

| Branche | Résultat du tracé |
| --- | --- |
| Branche `.home` de `YouTubeBrowserContentView` et son premier `YouTubeLocalHomeView` (`:15-49`) | L’unique appelant, `YouTubeBrowserView.swift:46-62`, instancie `YouTubeRoadmapHomeView` pour `.home` et BrowserContent seulement dans le `else`. Branche candidate au retrait après confirmation compilateur/device. |
| `YouTubeCard.legacyContent`, badge `kindLabel` et bouton `onRemove` | Tous les appels directs de Card passent un mode ; les parents actifs sont Roadmap. Le chemin Legacy résiduel de PlayFlow utilise `YouTubeRow`, pas `YouTubeCard`. Aucun appel omettant le défaut de Card n’a été trouvé. |
| `YouTubePageContentView.legacyContent` et ses enfants Legacy | Tous les appelants trouvés passent Roadmap ou le mode Roadmap de BrowserContent. |
| Chaînes Legacy de LocalHome, Subscriptions, ResumeSection, ShelfRow, DiscoveryGrid et LocalSubscriptionCard | Leurs appelants actifs passent Roadmap ; l’autre appel LocalHome est dans la branche `.home` non atteinte ci-dessus. |
| `YouTubeHistoryView.legacyContent` | History n’est instancié que par LocalHome et RoadmapHome (`:78-80` et `:86-88`), sous le navigateur Roadmap. |
| Pickers Legacy Explorer/Recherche et SearchAuxiliary Legacy | Leurs uniques appelants sont dans BrowserView avec `.roadmap`. |
| `YouTubeSearchBar` | Aucune instanciation trouvée hors de sa déclaration. La recherche active utilise `.searchable`. L’aide Dictation et le bouton Clear de cette vue orpheline nécessitent un arbitrage séparé avant toute suppression. |
| `YouTubeSectionPicker` et `YouTubeTab` | Aucune instanciation du picker trouvée ; `YouTubeTab` n’est consommé que par ce picker orphelin et sa propre déclaration. La navigation active utilise `YouTubeBrowserSection` et `YouTubeHomeNavigationView`. Candidats à un audit de code mort séparé, pas à une suppression automatique dans ce chantier. |
| Bouton direct de retrait Watch Later de Card | WatchLaterSection passe bien `onRemove` (`YouTubeWatchLaterSectionView.swift:110-118`), mais Card ne l’affiche qu’en Legacy (`:108-111`) et aucun parent Card Legacy actif n’a été trouvé. Le retrait Roadmap passe par le menu. |

Ces branches ne doivent être supprimées qu’après arbitrage, revue des cibles de compilation et recette. L’analyse statique ne prétend pas que leur rendu est identique ou validé.

---

## 6. Réponses aux six questions avant suppression

### 6.1 Le réglage Legacy du README existe-t-il ?

**Non, sur le HEAD courant.**

- `PrefKey.swift:29-45` ne contient aucune clé de navigation/présentation Legacy.
- `SettingsView+YouTube.swift` ne contient aucune commande Legacy.
- Aucun fichier ou référence Swift à `YouTubeLegacyBrowserView` ne subsiste.
- `YouTubeLegacySettingsReader.swift` ne lit que des préférences de lecture/migration locale ; son unique consommateur est `YouTubeLocalDataLiveStorage.swift:180-186`. Il ne pilote aucune présentation et ne doit pas être supprimé dans ce chantier.
- Le paramètre `legacyPlayer` de `YouTubePlaybackPolicy` est une règle de lecture distincte. Sa seule valeur de production est `false` (`PlayerScreen+Skip.swift:297-302`) ; le package et les règles de lecture sont hors scope.

Le README et le guide `youtube-link-player.md` sont donc en retard sur le code.

### 6.2 Le badge `kindLabel` des cartes Legacy est-il encore attendu ?

**Fait code** : le badge spécifique à `YouTubeCard` n’a aucun chemin actif trouvé. Il est calculé dans l’init Discovery (`YouTubeCard.swift:163-197`) mais affiché seulement à `:67-70`. Le chemin Legacy résiduel utilise `YouTubeRow`.

**Fonction toujours présente ailleurs** : le type Video/Channel/Playlist reste affiché par `YouTubeRow` dans les deux modes (`:8,41,68-71`) et par l’en-tête de Collection (`:157,271,318-324`). Il ne faut donc pas supprimer les symboles `kindLabel` globaux.

**Attente produit** : le code ne peut pas déterminer si un badge de type sur les cartes doit être réintroduit dans la cible. C’est l’arbitrage D2 du plan ; aucune suppression du badge Card avant cet arbitrage et la recette des parcours concernés.

### 6.3 Le bouton `onRemove` des cartes Legacy est-il encore nécessaire ?

**Fait code** : aucun chemin actif du bouton direct n’a été trouvé. L’action de retrait existe néanmoins dans plusieurs parcours :

- menu Roadmap : `YouTubeRoadmapItemMenuModifier.swift:58-62` → `YouTubeItemMenuView.swift:253-268` → callback de focus de `YouTubeBrowserView.swift:166-200` ;
- détail : `YouTubeDetailView.swift:347-358` ;
- hero de reprise : `YouTubeResumeHeroView.swift:118-127` ;
- ancienne chaîne Card → alerte de section → callback : `YouTubeWatchLaterSectionView.swift:110-139`.

**Nécessité produit** : seule la visibilité d’un bouton direct sur chaque carte est propre au Legacy ; la fonctionnalité « retirer de Watch Later » ne l’est pas. Le plan impose de choisir et recetter un flux unique de suppression avec confirmation Cancel-first et restauration du focus avant de retirer `onRemove` de Card.

### 6.4 Les deux vues d’accueil représentent-elles deux fonctions distinctes ?

**Oui.**

- `YouTubeRoadmapHomeView` compose l’état local, le hero de reprise avec Info/Watch Later, l’accès History, les abonnements sans cartes chaîne, Related to your history, le contenu distant For You, les états vides/erreur avec actions Explorer/Recherche et Watch Later (`YouTubeRoadmapHomeView.swift:20-181`).
- `YouTubeLocalHomeView` compose les rails locaux génériques, accepte `additionalContent`, gère `hidesEmptySections`, affiche les cartes chaîne et ouvre History (`YouTubeLocalHomeView.swift:27-80`). Son rôle actif courant est la **bibliothèque**, pas l’accueil distant.
- Dans RoadmapHome, le bouton View history est dans le bloc conditionné par `heroEntry` (`:29-40`). Si l’historique existe mais qu’aucune entrée n’est resumable, aucun hero n’est créé ; LocalHome peut encore exposer History via ResumeSection. Ce cas doit être arbitré/recetté, pas perdu dans une fusion.

La bonne convergence est donc de conserver les responsabilités, éventuellement en renommant LocalHome en vue de bibliothèque Roadmap-only, et non de remplacer ses deux appels par RoadmapHome.

### 6.5 Des deep links ou parcours secondaires utilisent-ils encore des composants Legacy ?

**Oui, pour la chaîne secondaire « Open channel ».** Un deep link vidéo ouvre directement le lecteur, sans composant Legacy. Mais après la lecture, `PlayerScreen+YouTubePreferences.swift:4-12` peut ouvrir une chaîne ; `PlayerScreen.swift:57-59` ferme le lecteur et `PlayFlow.swift:203-215` présente la collection. Hors environnement Roadmap ancêtre, cette collection et ses descendants sont Legacy.

Le navigateur, la recherche, l’accueil, la bibliothèque et le panneau Info du lecteur sont Roadmap. Aucun chemin actif vers `YouTubeHistoryView.legacyContent` n’a été trouvé.

### 6.6 Les appels Stremio vers YouTube dépendent-ils d’une présentation particulière ?

**Non pour la résolution et la lecture ; oui pour la présentation de la chaîne ouverte ensuite.**

- `StremioStream.swift:110-128` classe `ytId`, `externalUrl` et `url` sans choix Legacy/Roadmap.
- `StremioStreamBridge.swift:48-67` résout ces références via `YouTubeItemBridge.makePlayRequest`.
- `PlayFlow.swift:346-355` transforme l’option Stremio en requête puis la présente ; les deep links YouTube directs empruntent la branche distincte `:278-292`.
- `PlayerScreen+YouTubeInfo.swift:67` force Roadmap pour le panneau Info.
- En revanche, « Open channel » revient à `PlayFlow.swift:213-217`, dont la collection hérite du mode du présentateur. Sur les racines sans surcharge, c’est Legacy.

Aucune modification des services InnerTube, modèles réseau, règles de lecture ou snapshots n’est nécessaire ou proposée.

---

## 7. Différences fonctionnelles synthétiques

| Famille | Roadmap | Legacy | Point à préserver / arbitrer |
| --- | --- | --- | --- |
| Cartes | `MediaCard` 410 pt, badge durée/Live/Short, métadonnées chaîne/vues/date, progression locale dérivée | carte custom avec référence `size` 384 × 216 et `containerRelativeFrame`, badge de type/origine, subtitle plus pauvre, bouton Remove direct | données, progression, accessibilité, focus ; arbitrage badges et removal |
| Accueil | ResumeHero, Related, actions vides, contenu distant et local ordonné | LocalHome + hero distant séparé dans BrowserContent | ordre des rails, absence de double hero, accès History sans reprise, Related et actions Explorer/Search |
| Bibliothèque | rails Roadmap avec états vides si `hidesEmptySections == false` | mêmes responsabilités avec anciens composants | ne pas remplacer la bibliothèque par RoadmapHome |
| Detail | `HeroHeader`, progression/temps restant, actions circulaires, rows Up next | backdrop custom, boutons Media, rows custom, bouton Back | Play/Resume/Restart/Channel/Watch Later/details/recommendations et focus |
| Description | texte masqué quand replié, `SectionPills` Show more/less | quatre lignes visibles quand replié, bouton Media | comportement d’expansion visible à arbitrer/recetter |
| Collection | `HeroHeader` avec Play all/Follow, banner offline, états Design System | header custom, Back et Play all séparés, états Media | Play all, Follow, pagination, offline, menus et navigation récursive |
| Menus | `OptionsPanel` / `ListRow`, callback de removal pour le focus | panneau et boutons Media, suppression locale directe | mêmes actions ; `fullScreenCover`, actions différées, Cancel et focus |
| Recherche / Explorer | `SectionPills`, `ListRow`, pilule Clear/Load more | boutons Media et états Media | requêtes, suggestions, historique, filtres, pagination et focus |
| Layout | espacements 40/40/40/64, bottom 24, grille fixe 4 colonnes | 48/32/24/24, bottom 96, colonnes dynamiques | recette visuelle et focus, pas seulement suppression de variables |

Le plan détaillé, les arbitrages D1–D6, les lots, les fichiers et la recette Apple TV sont dans [audits/youtube-convergence-plan.md](audits/youtube-convergence-plan.md).

---

## 8. Recommandation historique et interdits, avant « GO »

**Recommandation** : viser conditionnellement un unique parcours de présentation Roadmap, en commençant par les racines `PlayFlow` et en conservant les responsabilités fonctionnelles. **Ne pas commencer par changer les 21 défauts typés ni supprimer l’enum.**

Ne pas supprimer :

- `YouTubePresentationMode` avant migration de tous les lecteurs d’environnement ;
- `YouTubeLocalHomeView` sans déplacer ses fonctions de bibliothèque ;
- `kindLabel` de Row/Collection ou les `onRemove` sans rapport avec YouTubeCard ;
- `YouTubeLegacySettingsReader`, qui sert à la migration des données locales ;
- le paramètre `legacyPlayer` de `YouTubePlaybackPolicy` dans ce chantier de présentation.

Ne pas modifier les services InnerTube, modèles réseau, règles de recherche/lecture, deep links fonctionnels ou snapshots. Toute implémentation future devra être compilée et recettée sur le SHA exact selon `docs/validation.md` ; rien de tel n’a été exécuté pour cette analyse.

---

## 9. État de la révision de convergence après « GO »

### 9.1 Décision et périmètre réellement appliqués

« GO » a été interprété comme l’approbation des recommandations D1–D6 et du plan de migration. Les lots 1 à 5 sont maintenant **implémentés statiquement**. Les parties de D2, D3 et D5 qui dépendent du device restent des critères de recette, pas des résultats validés.

- `YouTubePresentationMode.swift` et `YouTubeRoadmapItemMenuModifier.swift` sont supprimés. L’entrée d’environnement `youTubePresentationMode`, tous les paramètres `presentation:` YouTube et les branches `legacyContent`/`legacyHeaderContent` ont été retirés.
- Les composants conservent une implémentation unique dérivée de Roadmap. `YouTubeLayout` fixe les espacements à 40/40/40/64 et le padding bas à 24 ; `YouTubeCard.size` vaut 410 × 230,625.
- `PlayFlow.swift` n’a **aucun diff final**. Les collections externes convergent parce que `YouTubeCollectionView` n’a plus de variante Legacy ; le player, les callbacks et les deep links n’ont pas été modifiés.
- `YouTubeRoadmapHomeView` reste responsable de Home et `YouTubeLocalHomeView` de Library. La branche Home inatteignable de BrowserContent est retirée. RoadmapHome expose aussi **View history** lorsque l’historique existe sans reprise.
- Card ne possède plus `kindLabel`, `onRemove`, `badgeAlignment` ni `presentation`. Durée, Live, Short, métadonnées, progression explicite/dérivée, accessibilité et focus sont conservés. Les anciens badges de type/origine et le bouton direct ne sont pas réintroduits, conformément à D2/D3.
- Watch Later conserve le retrait par menu, Detail et ResumeHero, avec confirmation Cancel-first. Le cache de focus, le callback de BrowserView et la notification sont conservés ; leurs identifiants historiques contenant `roadmap` sont volontairement inchangés pour limiter le risque.
- Le menu unifié est porté par `YouTubeItemMenuModifier.swift` et `YouTubeItemMenuView.swift`. Il conserve `PressHold`, l’action d’accessibilité, `fullScreenCover`, `pendingAction`, `onDismiss` et le callback de retrait. `OptionsPanel.swift:39` assure la fermeture par `onExitCommand`.
- Les boutons Back explicites des variantes Legacy de Collection, Detail et History sont retirés selon D5 ; leurs `onExitCommand` restent présents.
- `YouTubeSearchBar.swift`, `YouTubeSectionPicker.swift` et `YouTubeTab.swift` sont inchangés. Leur sort exige un audit de code mort séparé.

### 9.2 Cartographie statique des chemins après migration

| Entrée / parcours | État dans la révision de convergence |
| --- | --- |
| Sidebar → Vidéos, Accueil, Abonnements, Explorer, Bibliothèque et Recherche | Un seul parcours de présentation, dérivé de Roadmap ; store, requêtes, filtres et `.searchable` inchangés |
| Home | `YouTubeBrowserView` → `YouTubeRoadmapHomeView` ; ResumeHero, History même sans reprise, abonnements, Related, For You et Watch Later |
| Library | `YouTubeBrowserView` → `YouTubeBrowserContentView` → `YouTubeLocalHomeView` ; ResumeSection, abonnements avec cartes chaîne, Watch Later et History |
| Info / collection depuis le navigateur | Detail, Collection et menu unifié, sans héritage de mode |
| Lecture → Open channel, y compris après deep link ou Stremio | `PlayFlow.swift` inchangé → `YouTubeCollectionView` désormais sans branche Legacy ; navigation récursive et menus conservés statiquement |
| Deep link vidéo | Lecture directe inchangée, sans paramètre de présentation |
| Stream Stremio `ytId` / `externalUrl` / `url` | Résolution et lecture inchangées ; seule la présentation de la chaîne secondaire suit le composant unifié |
| Panneau Info du lecteur et erreur de Bibliothèque Music | Composants partagés unifiés ; surcharge d’environnement Roadmap supprimée |

### 9.3 Contrôles statiques effectivement exécutés

- Recherches Swift dans `TV` et `Packages` : zéro référence à `YouTubePresentationMode`, `youTubePresentationMode`, `YouTubeRoadmapItemMenuModifier`, `YouTubeAdaptiveItemMenuModifier`, `youTubeRoadmapItemMenu`, `youTubeAdaptiveItemMenu`, `youTubeRoadmapRailFocus`, `roadmapSize`, `legacyContent` et `legacyHeaderContent`.
- Zéro ancien helper `YouTubeLayout.*(for:)` ou `youTubePagePadding(for:)`. Les seuls `presentation:` restants appartiennent à Settings ; les occurrences `legacy` restantes sont des identifiants de stockage/migration locale ou de tests de données, pas des valeurs de présentation. Les occurrences `roadmap` restantes sont des identifiants Watch Later, pas un mode.
- Revue des diffs fonctionnels, des initialiseurs et des trois appels `.youTubeItemMenu` (Browser, Collection, History). Les fermetures Menu/onExitCommand et les `fullScreenCover` ont été relus.
- Scanner de délimiteurs sur **34 fichiers Swift modifiés** : aucune erreur. Aucun marqueur de conflit, aucun fichier Swift modifié de plus de 500 lignes et `git -c core.whitespace=cr-at-eol diff --check` propre.
- Diff vide pour `PlayFlow.swift`, les packages, `StremioStreamBridge.swift`, `YouTubeItemBridge.swift`, `YouTubeLocalDataLiveStorage.swift`, `YouTubeLegacySettingsReader.swift`, `YouTubePlaybackPolicy.swift` et les trois fichiers orphelins.
- Liens relatifs vérifiés sur les neuf documents modifiés : aucun lien cassé.

### 9.4 Preuves absentes et risques ouverts

**Aucune compilation, aucun type-checking Swift, aucun test automatisé, aucun build, aucune CI et aucune recette Apple TV n’ont été exécutés.** Les initialiseurs memberwise, l’inclusion Xcode après suppressions, le rendu, la contenance/restauration du focus, VoiceOver et les différences visuelles restent non vérifiés. Les gates de compilation et de recette du lot 5 ne sont donc pas levées. La matrice de recette demeure dans [youtube-convergence-plan.md](audits/youtube-convergence-plan.md#6-recette-apple-tv-requise) et le journal dans [validation.md](validation.md).
