# Refonte R7 — Lecteur vidéo

Base : `main` `c4dc03c328ee771208a0b459bd1c562fc7e1bb42`, 28/12/2026 à 11:29 UTC. Branche : `refonte/R7-player`.

## Cadre et statut

- R6 a été poussée sur `main` à `c4dc03c328ee771208a0b459bd1c562fc7e1bb42` ; `origin/main` a été revérifié à ce SHA avant de créer R7. Sa PR **#79 est MERGED** le 28/12/2026 à 11:14:03 UTC.
- R7 a ensuite été poussée sur `main` à `90a7a7fb64b6658b94f307176127fe1e77c318b8` ; `origin/main` a été revérifié à ce SHA. Sa PR **#80 est MERGED** le 28/12/2026 à 11:35:02 UTC.
- **R7 est présente dans `main`, écrite et contrôlée statiquement, non compilée, non testée et non recettée sur Apple TV.** `swift`, `swiftc`, `xcodebuild` et `xcodegen` sont absents du sandbox Linux.
- Périmètre : `PlayerScreen*`, habillage VOD, direct IPTV, DVR YouTube, commandes YouTube/Twitch, attente, erreurs, skip et Up next. R8 et R9 sont ensuite présentes dans `main`, respectivement à `28663e3d87f4364f994abb54662c759df93e6f4f` et `f33a3e6881529402649e393ba11e2c29f36d03dc` ; R10 est livrée séparément sur `refonte/R10-settings-annexes`.
- Aucune dépendance, fonction produit, requête, donnée ou logique métier n’est ajoutée. Les gestes personnalisés `PressHold`, `SwipeScrub` et `onMoveCommand` sont conservés sans arbitrage T13 silencieux.
- `VideoSurface` utilise déjà `scaleAspectFit` dans `TV/Sources/PlayerView.swift`. Aucun fichier `PlayerView*` ni `PlayerView+Lifecycle.swift` n’est modifié ; le ratio, le moteur et le cycle de vie de lecture restent hors du diff.

## Présentation roadmap

- Le titre passe en bas à gauche, avec métadonnées disponibles, dégradé bas de 520 pt, marges 80/60 pt et commandes rondes de 80 pt. Les pilules de panneaux et les actions Audio, Episodes, Chapters, Sync, Lyrics, Informations et Stats utilisent les composants du design system.
- `ProgressTrack` utilise une piste blanche de 12 pt, restant à 30 %, buffer à 35 % et partie lue blanche. Les chapitres déjà connus forment des segments proportionnels séparés de 6 pt ; sans chapitre, la barre reste continue. Les temps sont monospacés et l’aperçu de scrub conserve sa vignette et son titre de chapitre.
- Le direct conserve son badge rouge, sa progression EPG et son retour à la chaîne précédente. Le DVR YouTube conserve sa range, ses sauts, son temps de retard et Return to live. Aucune nouvelle donnée EPG ou YouTube n’est demandée.
- Les panneaux utilisent `OptionsPanel` de 800 pt et `ListRow`. Les chapitres ont une vignette 160 × 90 pt ; épisodes, pistes, langues, qualité, vitesse, synchronisation, Anime4K et informations gardent leurs contrôleurs et actions.
- Skip intro et SponsorBlock utilisent `CircleGlassButton`. Les cartes génériques Up next et Still watching sont opaques ; le rail YouTube utilise des `MediaCard` de 320 pt et son menu long un `OptionsPanel`/`ListRow` avec actions différées à la fermeture.
- `PlayerDelayedContent` retarde les indicateurs de 2 secondes avec `.task(id:)` et `Task.sleep`. L’attente utilise un fond noir et un indicateur centré ; le gate freeze-frame est conservé. Les erreurs partagent `PlayerFailureCard` avec Réessayer et Retour.
- Les paroles roadmap utilisent les styles Dynamic Type et le contraste renforcé. La branche Music `usesMediaStyle` et la carte YouTube derrière `prefs.youtubeLegacyPlayer` conservent volontairement leur présentation legacy.

## Logique métier comparée à R6

Les corps de **36 fonctions** ont été comparés mécaniquement à `c4dc03c` et sont **identiques**, notamment :

- déplacement/ scrub de `PlayerChrome`, skip, consommation des segments, autoplay, Up next et file YouTube ;
- chargement des épisodes, libellés audio/qualité, sélection de qualité/vitesse et chargement des informations ;
- actions différées du menu de file, snapshot live, évaluation du bandeau et libellé VoiceOver Anime4K.

Les corps de **28 propriétés calculées** sont également **identiques** : `canScrub`, `iptvLiveChrome`, `previousChannelID`, `skipAllowed`, `upNextShown`, `autoplayNext`, `automaticNextItem`, `counting`, `isUpNextFocused`, `skipShown`, `sponsorBlockSkipShown`, visibilité YouTube, sous-titres listés, ligne de paroles courante, détails YouTube, progression accessible, guide live et métadonnées Up next.

`toggleTwitchChat()` est un helper de présentation extrait de la closure existante avec les mêmes instructions de préférence, connexion et déconnexion. `liftShare` remplace seulement `Theme.px(8)` par `EnglobedTheme.Design.space8`. Les passages à `.task(id:)` utilisent des identifiants stables. Les changements de piste à 30 % et les paliers image 512 px sont visuels.

## Localisation

- Aucune clé n’est ajoutée ou retirée ; les nouveaux libellés réutilisent les clés existantes via `L()`.
- `python3 scripts/localization/build.py --check-youtube` : **réussi, 372 clés / 15 catalogues**.

## Contrôles statiques effectués

- `git diff --check` : réussi. Délimiteurs, marqueurs de conflit, espaces en fin de ligne et lignes `n` isolées contrôlés ; **28 fichiers Swift modifiés/ajoutés, tous sous 500 lignes**. Les maxima sont `PlayerScreen+Chrome.swift` à 490 lignes et `PlayFlow.swift` à 485.
- Ordre des arguments vérifié mécaniquement sur **36 appels** de composants player et design system. La revue a corrigé l’import `EnglobeDCore` nécessaire à `ChapterAtPosition` et rendu explicite l’initialiseur `@ViewBuilder` de `PlayerDelayedContent`.
- Aucun `.task` sans `id`, aucun `UserDefaults` dans les fichiers touchés, aucun `Text("...")` littéral ajouté et aucune petite fonte fixe ajoutée. Les cinq lignes de fontes legacy du scan appartiennent au fichier `PlayerLegacyControlStyles.swift`, conservé pour R11.
- Comparaison mécanique des fonctions et propriétés détaillés ci-dessus ; **53 liens relatifs** résolus dans les quatre documents modifiés ; scan des **32 fichiers changés** sans motif de secret, token, credential ou URL signée.
- Ces contrôles ne constituent **ni une compilation Swift, ni une exécution des tests, ni une validation du focus ou du rendu**.

## Acceptation et recette Apple TV requises

| Critère | État |
| --- | --- |
| Retour ferme le panneau, puis l’habillage, puis le lecteur | Chemin conservé ; device requis pour VOD, direct, DVR, YouTube et Twitch |
| Reprise, seek, chapitres, sous-titres et zapping inchangés | Fonctions et conditions comparées ; parcours device requis |
| Indicateur visible seulement après 2 s | Temporisation écrite ; mesure device requise |
| Focus restauré sur la commande quittée | `closePanel()` et IDs stables conservés ; contenance réelle à recetter |
| Réduire transparence/animations, contraste, VoiceOver | Replis et libellés écrits ; device requis |
| tvOS 18 et tvOS 26 | Non compilé ni recetté |
| CI verte et `main` compilable | **Non établi sur `90a7a7f`** ; workflow manuel requis sur ce SHA |

1. Lancer manuellement **Actions → Build IPA → Run workflow** sur `refonte/R7-player` ou `main` au SHA `90a7a7fb64b6658b94f307176127fe1e77c318b8`, exécuter les six suites, puis installer le build du SHA exact sur tvOS 26 et tvOS 18.
2. Sur une VOD avec chapitres, vérifier le focus initial, Lecture/Pause, les sauts, le scrub, les segments et les temps. Ouvrir chaque panneau : le premier Retour le ferme et rend le focus à sa pilule, le deuxième masque l’habillage, le troisième quitte le lecteur.
3. Sur une VOD sans chapitre, confirmer la barre continue et l’absence de pilule Chapters. Tester titre long, résumé, filename, grands corps Dynamic Type et sous-titres relevés au-dessus du chrome.
4. Mesurer l’attente à moins de 2 s puis au-delà : aucun indicateur prématuré, puis fond noir et indicateur centré. Vérifier freeze-frame, erreur de démarrage, erreur de flux, Réessayer, Retour et zapping depuis l’erreur live.
5. Sur IPTV, tester Haut/Bas, navigateur de chaînes, chaîne précédente, bandeau et reprise. Confirmer qu’aucun chargement EPG supplémentaire n’apparaît et que le catalogue massif reste aussi fluide ; la coexistence avec les overlays R8 doit être recettée.
6. Sur YouTube et son DVR, tester range, sauts, Return to live, qualité, vitesse, Informations, sous-titres/audio, Up next, appui long, Play next, Add to queue et Cancel. Vérifier le focus sur la même carte après retour.
7. Sur Twitch, tester qualité, chat, publicité et Retour sans changement de flux ou de blocage. Le chat et son overlay sont migrés par R9 ; leur lisibilité et leur coexistence avec le nouveau chrome restent à recetter sur `main`.
8. Tester Skip intro, SponsorBlock, Up next générique/YouTube et Still watching, y compris annulation, compte à rebours, autoplay unique et priorités du Retour.
9. Répéter avec Réduire la transparence, Réduire les animations, Augmenter le contraste, VoiceOver et Mode Allégé. Vérifier surfaces opaques, verre réservé aux commandes, images 256/512 px et absence de texte sous 23 pt ou coupé.
10. Consigner SHA, journaux CI et captures. Tant que ces étapes ne sont pas faites, R7 reste **partielle**, même après commit ou push de sa branche.

## Risques restants

- La compilation Swift, les types opaques de `ViewBuilder`, les initialiseurs et les previews ne sont pas prouvés sans Xcode. La géométrie verticale exacte de la maquette et le focus dans `OptionsPanel` demandent des captures device.
- W8 n’est pas déclaré validé pour tout le lecteur : la carte Up next legacy, les paroles `usesMediaStyle`, le padding du chat Twitch et les anciens styles conservés pour R11 subsistent derrière leurs gates ou dans des fichiers legacy.
- Sur `main` courant, `ZapBanner` et `PlayerChannelBrowser` sont migrés par R8 et `TwitchChatOverlay` par R9. Les scrims et écrans de pairing sont dans la branche R10 séparée. Ces coexistences sont des risques de recette explicites, pas des non-régressions démontrées.
- Les gestures personnalisés T13 sont préservés, non arbitrés. Les handlers Retour parent/enfant existants et la restauration du focus doivent être exercés sur la télécommande réelle.
- R0 à R6 conservent leurs gates CI/device ouverts. La fin tronquée du prompt R11 reste à fournir avant R11.
