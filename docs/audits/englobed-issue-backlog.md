# EnglobeD — Backlog des problèmes

- **Date** : 29 décembre 2026
- **Commit** : `e8a64b482f2e2568569c0e9799d6c465befcf3ff` (branche `main`)
- **Niveaux de confiance** : **Confirmé** (démontrable par lecture du code) · **Probable** (forte suggestion, reproduction requise) · **À vérifier sur Apple TV** (impossible à conclure sans device) · **Amélioration UX** (pas un bug).
- **Gravité** : P0 bloquant · P1 critique · P2 important · P3 mineur.
- **Révision YouTube du 29 décembre 2026** : TVOS-01 et UX-01 sont réévalués dans la révision de convergence basée sur `7eca4f4`. Les autres entrées décrivent le commit historique ci-dessus. Résolution lexicale ne vaut ni compilation ni recette Apple TV.

---

## DS-01 — Trois design systems coexistent

- **Univers** : Transverse (tous)
- **Page/composant** : Tokens globaux
- **Description** : `EnglobedTheme` (Inter, CSS × 1.5, `fixedSize`), `MediaTheme` (extension aux valeurs propres) et `EnglobedTheme.Design` (système, Dynamic Type) coexistent. Les alias `Theme` et `MediaTheme` pointent tous deux vers `EnglobedTheme`, masquant la dualité. 35 appels `Theme.font` (Inter/fixedSize) et 332 appels `Design.font` (système) sont actifs simultanément.
- **Impact utilisateur** : typographie incohérente entre écrans (Inter vs SF Pro), Dynamic Type ignoré sur les écrans restés sur `Theme.font`, contraste et métriques divergents.
- **Gravité** : P2 · **Catégorie** : DS
- **Confiance** : Confirmé
- **Fichiers** : `TV/Sources/Theme.swift`, `TV/Sources/DesignSystem/EnglobedTheme.swift`, `TV/Sources/DesignSystem/MediaTheme.swift`, `TV/Sources/DesignSystem/RefonteTokens.swift`
- **Cause démontrée** : migration R13 partielle ; suppression des alias prévue en R11, non réalisée.
- **Recommandation** : achever la migration des 35 appels `Theme.font` restants vers `Design.font`, puis supprimer `MediaTheme.swift` et les alias. Lister au préalable chaque écran utilisant `Theme.font` (règle `design-regles.md` : « avant de modifier un composant partagé, lister les écrans qui l'utilisent »).
- **Dépendances** : DS-02 (focus), DS-05 (ContentState.swift)
- **Validation** : `grep -rn "Theme\.font" TV/Sources` → 0 occurrence ; compilation CI ; recette visuelle des écrans migrés.

## DS-02 — Trois systèmes de focus incompatibles, dont deux à anneau violet

- **Univers** : Transverse
- **Page/composant** : Focus de tous les composants
- **Description** : `EnglobedFocusStyle`/`focusLift` (anneau violet `Theme.ring` #9F92FF), `MediaFocusStyle`/`mediaFocus` (anneau violet hérité) et `RefonteCommandButtonStyle` (focus blanc `Design.focus`) coexistent. La cible T7 du prompt de refonte est « focus blanc avec texte sombre pour les commandes, agrandissement et ombre pour les images ».
- **Impact utilisateur** : le même type d'élément (carte, bouton) présente un focus violet sur certains écrans et blanc sur d'autres ; double langage visuel de focus.
- **Gravité** : P2 · **Catégorie** : DS / TVOS
- **Confiance** : Confirmé
- **Fichiers** : `DesignSystem/EnglobedFocusStyle.swift`, `DesignSystem/MediaFocusStyle.swift`, `DesignSystem/RefonteCommandButtonBody.swift`, `Motion.swift` (`FocusRing`), `Shell.swift:153,207` (`RailEntry`, `TopTab`), `DesignSystem/MediaTextFieldStyle.swift:20-21`, `DesignSystem/MediaCardStyle.swift`
- **Cause démontrée** : R13 tranche 2A a explicitement différé les 18 appels `MediaTheme` de focus ; R11 (suppression) non réalisée.
- **Recommandation** : migrer les focus restants vers le rendu `RefONTECommandButtonStyle` (blanc), supprimer `MediaFocusStyle` et `FocusRing` après vérification des usages. Traiter `Shell.swift` (code mort probable) en premier car le plus simple.
- **Dépendances** : DS-01
- **Validation** : `grep -rn "Theme\.ring\|MediaTheme\.focusRing\|mediaFocus\|focusLift" TV/Sources` → uniquement les fichiers du DS unifié ; recette focus sur Apple TV (un seul élément focalisé visuellement).

## DS-03 — Composants d'états dupliqués (3 vues de contenu, 4 skeletons, 4 états vide/erreur)

- **Univers** : Transverse
- **Page/composant** : États chargement/vide/erreur/hors ligne
- **Description** : `ContentStateView` (`ContentState.swift`), `EnglobedContentStateView` et `MediaContentStateView` remplissent le même rôle. Quatre systèmes de skeletons : `ContentSkeletonGrid`/`SkeletonRow`/`Shimmer`, `EnglobedSkeletonView`, `MediaLoadingView`, `RefonteSkeletonGrid`. Quatre vues d'état : `EnglobedMessageStateView`, `MediaEmptyStateView`, `MediaErrorView`, `MediaNoticeView`.
- **Impact utilisateur** : états de chargement et d'erreur visuellement incohérents selon les univers ; maintenance multipliée.
- **Gravité** : P2 · **Catégorie** : DS
- **Confiance** : Confirmé (existence des doublons) ; l'usage exact de chaque variante n'a pas été compté exhaustivement.
- **Fichiers** : `TV/Sources/ContentState.swift`, `DesignSystem/EnglobedContentStateView.swift`, `DesignSystem/MediaContentStateView.swift`, `DesignSystem/EnglobedSkeletonView.swift`, `DesignSystem/MediaLoadingView.swift`, `DesignSystem/RefonteSkeletonGrid.swift`, `DesignSystem/EnglobedMessageStateView.swift`, `DesignSystem/MediaEmptyStateView.swift`, `DesignSystem/MediaErrorView.swift`, `DesignSystem/MediaNoticeView.swift`
- **Cause probable** : empilement des lots R2 (composants `Englobed*`) et R5/R6 (composants `Media*`) sans convergence.
- **Recommandation** : désigner une implémentation cible par besoin (probablement les variantes `Englobed*`/`Design` les plus récentes), inventorier les usages de chaque variante, migrer écran par écran (règle W8 : un écran migré est migré en entier), supprimer les variantes morts.
- **Dépendances** : DS-01
- **Validation** : une seule vue d'état par besoin dans `DesignSystem/` ; recette des états sur chaque univers.

## DS-04 — Deux systèmes de verre ; contournements du point d'appel unique

- **Univers** : Transverse, Music
- **Page/composant** : Surfaces verre
- **Description** : `EnglobedGlassSurface` (ancien : remplissage translucide + bordure, sans `glassEffect`) coexiste avec `RefonteGlassModifier`/`englobedGlass` (cible : `glassEffect` tvOS 26, repli `.regularMaterial`, Reduce Transparency). De plus, `MusicNowPlayingTransportView.swift:78` et `MusicMiniPlayerView.swift:108` appliquent `.regularMaterial` directement, en contournement du point d'appel unique et sans gérer Reduce Transparency via le DS.
- **Impact utilisateur** : rendu de verre incohérent ; en Reduce Transparency, les deux contournements peuvent afficher une surface translucide là où la règle T23 exige de l'opaque.
- **Gravité** : P2 · **Catégorie** : DS
- **Confiance** : Confirmé pour l'existence et les contournements ; usages restants d'`EnglobedGlassSurface` non comptés.
- **Fichiers** : `DesignSystem/EnglobedGlassSurface.swift`, `DesignSystem/RefonteGlassModifier.swift`, `MusicNowPlayingTransportView.swift:78`, `MusicMiniPlayerView.swift:108`
- **Recommandation** : migrer les deux contournements `.regularMaterial` vers `englobedGlass(shape:)` ; inventorier puis supprimer `EnglobedGlassSurface`.
- **Dépendances** : aucune bloquante
- **Validation** : `grep -rn "regularMaterial\|ultraThinMaterial" TV/Sources` → uniquement dans `RefonteGlassModifier.swift` ; recette Reduce Transparency sur Apple TV.

## DS-05 — `ContentState.swift` mélange les deux design systems (violation W8)

- **Univers** : Transverse (états de contenu Stremio/IPTV/Twitch)
- **Page/composant** : `ContentStateView`, `ContentSkeletonGrid`, `SkeletonRow`
- **Description** : le fichier utilise `Theme.font(Theme.base)` et `Theme.px(...)` (Inter/fixedSize, ancien DS) dans `statusMessage` et `ContentSkeletonGrid`, et `EnglobedTheme.Design.font(...)` (nouveau DS) dans `SkeletonRow` et `HomeCatalogSkeletonList`. Le prompt de refonte W8 interdit de mélanger deux styles sur un même écran.
- **Impact utilisateur** : au sein d'un même écran de chargement ou d'erreur, les textes peuvent rendre dans deux polices différentes.
- **Gravité** : P2 · **Catégorie** : DS / UI
- **Confiance** : Confirmé
- **Fichiers** : `TV/Sources/ContentState.swift` (ex. `statusMessage` vs `SkeletonRow`)
- **Recommandation** : migrer l'intégralité du fichier vers `Design` en une passe (W8).
- **Dépendances** : DS-01, DS-03
- **Validation** : `grep -n "Theme\." TV/Sources/ContentState.swift` → 0 occurrence hors alias acceptés.

## TVOS-01 — `.sheet` dans le menu contextuel YouTube — résolu statiquement, recette ouverte

- **Univers** : YouTube
- **Page/composant** : Menu contextuel (appui long sur carte)
- **Description** : le constat historique sur `.sheet(item:)` n’est plus exact. Dans la révision de convergence, `YouTubeItemMenuModifier.swift` utilise `.fullScreenCover(item:onDismiss:)` et `YouTubeItemMenuView.swift` s’appuie sur `OptionsPanel`, dont `onExitCommand` ferme le panneau. Le second modifier Roadmap a été supprimé.
- **Impact utilisateur** : le risque initial de présentation non uniforme est retiré statiquement ; le focus potentiellement perdu ou piégé reste à recetter sur Apple TV.
- **Gravité** : P2 pour la recette restante · **Catégorie** : TVOS
- **Confiance** : présence de `fullScreenCover` confirmée statiquement ; impact device à vérifier
- **Fichiers** : `TV/Sources/YouTubeItemMenuModifier.swift`, `TV/Sources/YouTubeItemMenuView.swift`, `TV/Sources/DesignSystem/OptionsPanel.swift`
- **Recommandation** : conserver le cover et les actions différées ; recetter l’ouverture/fermeture, Menu et la restauration du focus avec TVOS-03 avant de clore.
- **Dépendances** : TVOS-03
- **Validation** : revue statique du cover et de `onExitCommand` effectuée ; recette device ouverture/fermeture, focus rendu à la carte d’origine et Retour toujours requise.

## TVOS-02 — Champ de recherche Music non système

- **Univers** : YouTube Music
- **Page/composant** : Recherche Music
- **Description** : `MusicView.swift` (`searchContent`) utilise un `TextField` avec `.textFieldStyle(.automatic)` et `@FocusState` manuel, alors que YouTube (`YouTubeBrowserView.swift`) et la recherche globale (`SearchView.swift`) utilisent `.searchable` système. La cible T6/T20 privilégie les composants système.
- **Impact utilisateur** : comportement clavier, focus et Retour différents entre la recherche Music et les autres recherches ; effort d'adaptation inutile pour l'utilisateur.
- **Gravité** : P3 · **Catégorie** : TVOS / UX
- **Confiance** : Confirmé (présence) ; impact réel à recetter.
- **Fichiers** : `TV/Sources/MusicView.swift` (`searchContent`)
- **Recommandation** : évaluer la migration vers `.searchable` à l'image de `YouTubeBrowserView.searchableContent` ; à défaut, documenter la raison fonctionnelle (filtres `SectionPills` associés).
- **Validation** : recette comparative des trois recherches à la Siri Remote.

## TVOS-03 — Comportements de focus à recetter sur device (non concluants statiquement)

- **Univers** : Tous
- **Page/composant** : Focus initial, restaurations, overlays
- **Description** : plusieurs points listés comme « à recetter » dans les audits R3–R10 restent sans preuve de recette documentée : contenance du focus dans les `fullScreenCover`, restauration après panneaux lecteur, coexistence `TabView` + mini-lecteur en `safeAreaInset`, défilement du chat Twitch et des paroles au pavé, stabilité du focus lors de rechargements asynchrones (listes IPTV fenêtrées, recherche).
- **Impact utilisateur** : perte de focus possible dans des parcours clés.
- **Gravité** : P1 (tant que non recetté) · **Catégorie** : TVOS
- **Confiance** : À vérifier sur Apple TV
- **Fichiers** : `MainViewContent.swift`, `PlayerScreen+Panels.swift`, `TwitchChatOverlay.swift`, `MusicRoadmapLyricsView.swift`, `LiveTV+Grid.swift`
- **Recommandation** : exécuter la checklist de recette de `docs/validation.md` sur Apple TV avant toute nouvelle migration visuelle.
- **Validation** : résultats de recette consignés dans `docs/validation.md`.

## TECH-01 — Fichiers dépassant ou approchant la limite de 500 lignes (W4)

- **Univers** : Lecteur, Transverse
- **Page/composant** : Fichiers source
- **Description** : `PlayerView+Lifecycle.swift` = 690 lignes et `ImageCache.swift` = 507 lignes dépassent la limite W4. `IPTVStore+Playback.swift` (491), `PlayerScreen+Panels.swift` (490), `PlayerScreen+Lifecycle.swift` (488), `PlayFlow.swift` (483), `GuideUIKitRowCell.swift` (480), `Preferences.swift` (469), `PlayerView.swift` (469) en approchent.
- **Impact utilisateur** : indirect — maintenabilité, risque de régression, revue difficile.
- **Gravité** : P3 · **Catégorie** : TECH
- **Confiance** : Confirmé (comptage `wc -l`)
- **Fichiers** : listés ci-dessus
- **Recommandation** : découper `PlayerView+Lifecycle.swift` et `ImageCache.swift` en extensions `Type+*.swift` selon la convention du dépôt ; traiter les fichiers proches de la limite au premier lot qui les touche (règle R1 existante).
- **Validation** : `find TV/Sources -name "*.swift" -exec wc -l {} + | sort -rn | head` → max < 500.

## TECH-02 — Code mort de navigation non supprimé

- **Univers** : Shell
- **Page/composant** : `RailEntry`, `TopTab`, `ComingSoonView`
- **Description** : `Shell.swift` conserve les composants de l'ancienne navigation maison (rail latéral / barre du haut) avec leurs styles violets (`Theme.ring`), alors que `MainViewContent` utilise la sidebar système. La suppression était prévue en R11 (non réalisé). Le réglage Rail/Top bar est documenté comme « visible sans effet » depuis R3.
- **Impact utilisateur** : aucun direct si le code est mort ; confusion pour les contributeurs ; réglage Interface sans effet = dette produit visible.
- **Gravité** : P3 · **Catégorie** : TECH / DS
- **Confiance** : Confirmé pour la présence ; « mort » à confirmer par compilateur (aucune instanciation trouvée dans `MainViewContent.swift`).
- **Fichiers** : `TV/Sources/Shell.swift:122-231`, `TV/Sources/SettingsView+Interface.swift` (réglage associé)
- **Recommandation** : confirmer l'absence d'instanciation, supprimer les composants et arbitrer le sort du réglage Rail/Top bar avec le décideur produit.
- **Validation** : compilation après suppression ; réglage retiré ou réactivé documenté.

## TECH-03 — `.task` sans `id` et closures `Task { }` à trier

- **Univers** : Transverse
- **Page/composant** : Cycle de vie des vues
- **Description** : 1 `.task` sans `id` (`Places.swift:149`) viole W4. 220 closures `Task { ... }` existent dans `TV/Sources` ; toutes ne sont pas des violations (actions ponctuelles légitimes), mais celles liées au cycle de vie devraient utiliser `.task(id:)` pour l'annulation.
- **Impact utilisateur** : travail asynchrone potentiellement non annulé lors de la disparition d'une vue (chargements fantômes, écritures tardives).
- **Gravité** : P3 · **Catégorie** : TECH
- **Confiance** : Confirmé pour le `.task` sans id ; à trier pour les 220 closures.
- **Fichiers** : `TV/Sources/Places.swift:149`, multiple
- **Recommandation** : corriger `Places.swift:149` ; trier les closures `Task { }` liées au cycle de vie.
- **Validation** : `grep -rn "\.task\s*{" TV/Sources | grep -v "\.task(id:"` → 0.

## UX-01 — Double chemin Legacy/Roadmap YouTube — convergé statiquement, validation ouverte

- **Univers** : YouTube
- **Page/composant** : Navigateur, cartes, layouts, Detail, Collection, History et menus
- **Description** : dans la révision de convergence, `YouTubePresentationMode` et ses deux valeurs ne sont plus référencés par les sources Swift. Les paramètres `presentation:`, l’environnement et les branches Legacy de présentation sont retirés ; les composants utilisent une implémentation dérivée de Roadmap. Les anciens réglages de navigation/player documentés n’existaient déjà plus sur le HEAD de référence. Les réglages Legacy Music et les migrations locales sont des sujets distincts, hors de cette convergence.
- **Impact utilisateur** : la dette de deux présentations YouTube est retirée statiquement ; les différences visuelles et les risques de focus ou de parcours externe ne sont pas validés sur device.
- **Gravité** : P2 tant que compilation et recette sont ouvertes · **Catégorie** : UX / TECH
- **Confiance** : convergence lexicale confirmée ; compilation et comportement device non vérifiés
- **Fichiers** : `TV/Sources/YouTubeLayout.swift`, `TV/Sources/YouTubeCard.swift`, `TV/Sources/YouTubeBrowserView.swift`, `TV/Sources/YouTubeCollectionView.swift`, `TV/Sources/YouTubeDetailView.swift`, `TV/Sources/YouTubeItemMenuModifier.swift`
- **Recommandation** : compiler toutes les cibles, exécuter les suites puis recetter la matrice de convergence avant de clore. Ne pas supprimer les réglages Legacy Music ou les migrations locales avec cette entrée.
- **Dépendances** : TVOS-03 (recette préalable)
- **Validation** : zéro référence Swift à `YouTubePresentationMode` et aux helpers supprimés ; `git diff --check` propre. Compilation, suites et recette de non-régression toujours requises.

## UX-02 — Réglage « Prevent accidental exit » toujours activé par défaut

- **Univers** : Shell
- **Page/composant** : Retour à l'accueil
- **Description** : le second Retour pour quitter l'application est actif par défaut. Le prompt R3 (T11) proposait de le passer à désactivé par défaut ; validation.md R3 confirme que ce n'est pas appliqué.
- **Impact utilisateur** : friction pour quitter l'app ; comportement contraire à la cible HIG documentée (T11 : « au premier niveau, Retour mène à l'écran d'accueil d'Apple TV »).
- **Gravité** : P3 · **Catégorie** : UX
- **Confiance** : Confirmé (code + documentation)
- **Fichiers** : `TV/Sources/Shell.swift` (`exitAction`), `TV/Sources/Preferences.swift`
- **Recommandation** : soumettre l'arbitrage au décideur produit ; si validé, passer le défaut à `false` sans changer le réglage existant des utilisateurs.
- **Validation** : recette Retour sur Apple TV.

## UX-03 — `pagePadding()` no-op et helpers au nom trompeur

- **Univers** : Transverse
- **Page/composant** : Mise en page de toutes les pages
- **Description** : `pagePadding()` ne fait rien (`NavigationRoutes.swift:107`) en supposant que la safe area tvOS fournit les marges 80/60 ; `edgeToEdge()` et `mediaEdgeToEdge()` se réduisent à `scrollClipDisabled()`. La conformité T1 repose donc entièrement sur un comportement système non vérifié statiquement, et les noms de helpers ne reflètent plus leur fonction.
- **Impact utilisateur** : marges potentiellement incorrectes si la safe area ne suffit pas (écrans avec `ignoresSafeArea`) ; maintenance trompée par les noms.
- **Gravité** : P3 · **Catégorie** : UX / TECH
- **Confiance** : Confirmé (code) ; impact visuel à recetter.
- **Fichiers** : `TV/Sources/NavigationRoutes.swift:103-115`
- **Recommandation** : recetter les marges réelles sur Apple TV (T1) ; renommer ou documenter les helpers.
- **Validation** : mesures de marges sur captures device.

## PERF-01 — Validation de performance non documentée pour le commit courant

- **Univers** : Tous
- **Page/composant** : Global
- **Description** : aucune preuve CI ou device ne couvre le commit `e8a64b4` ni les commits récents (`3705e9b`–`e8a64b4`). La documentation indique que la quasi-totalité des lots R2–R13 sont « non compilés, non testés, non recettés » ; seule R13 tranche 1 a une CI verte sur son SHA exact (`cc90a57`).
- **Impact utilisateur** : inconnu — possibilité de régression non détectée sur l'ensemble de l'application.
- **Gravité** : P1 · **Catégorie** : PERF / TECH
- **Confiance** : Confirmé (absence de preuve documentée)
- **Fichiers** : `docs/validation.md`
- **Recommandation** : exécuter le workflow « Build IPA » (six suites de tests + build) sur `e8a64b4` et consigner le résultat dans `docs/validation.md` avant toute nouvelle évolution.
- **Validation** : run CI vert sur le SHA exact, consigné.

## À vérifier sur Apple TV (registre consolidé)

| Sujet | Origine | Bloquant pour |
| --- | --- | --- |
| Compilation + six suites de tests sur `e8a64b4` | PERF-01 | Toute evolution |
| Recette focus (blanc/violet, contenance, restaurations) | TVOS-03, DS-02 | DS-02, UX-01 |
| Coexistence TabView + mini-lecteur | R3 | DS-02 |
| Verre tvOS 26 / repli tvOS 18 / Reduce Transparency | R2, DS-04 | DS-04 |
| Catalogue IPTV massif (fluidité, mémoire) | R8 | — |
| Lecture AetherEngine (URLs InnerTube, qualité, live, DVR) | Roadmap | — |
| Dynamic Type extrême, VoiceOver, contraste, Mode Allégé | T4/T5/T23/T25 | DS-01 |
| Chat Twitch et paroles Music au pavé | R1 T8 | — |
| Marge réelles T1 (80/60) sur tous les écrans | UX-03 | — |
| Seuil 2 s du spinner de chargement lecteur (T16) | R1/R7 | — |

## Fonctionnalités bloquées documentées (hors scope de correction UX)

Ces éléments sont bloqués en attente de fixtures InnerTube réelles anonymisées ou d'arbitrages produit — ils ne doivent pas être « résolus » par invention de parseurs :

- US-4.1 : chapitres YouTube (description + horodatages).
- US-5.2 : onglets Vidéos/Directs/Playlists et tri de chaîne.
- US-7.2 : page artiste Music complète.
- US-10.2 : DeArrow (fixture réelle + revue confidentialité).
- Durées des collections et Humeurs/genres Music (fixtures `fixedColumns`/`gridRenderer`).
- 4K/HDR YouTube, gapless/crossfade Music, égaliseur/normalisation.
