# Refonte R10 — Réglages et écrans annexes

Base : `main` `f33a3e6881529402649e393ba11e2c29f36d03dc`, 28/12/2026 à 12:32 UTC. Branche : `refonte/R10-settings-annexes`.

## Cadre et statut

- R9 est présente dans `main` à `f33a3e6881529402649e393ba11e2c29f36d03dc` ; sa PR **#82 est MERGED** le 28/12/2026 à 12:23:17 UTC. `origin/main` a été revérifié à ce SHA avant de créer R10.
- **R10 est écrite et contrôlée statiquement, non compilée, non testée et non recettée sur Apple TV.** `swift`, `swiftc`, `xcodebuild`, `xcodegen` et `sourcekit-lsp` sont absents du sandbox Linux.
- Livraison par PR draft sur `refonte/R10-settings-annexes`, **sans push sur `main`** dans ce lot. R11 n’est pas démarré et sa fin de prompt reste tronquée.
- Périmètre : les 22 fichiers UI et 11 supports rattachés à R10 dans l’audit, les écrans invité/connexion associés, ainsi que les composants partagés directement nécessaires. **27 fichiers Swift sont modifiés ou ajoutés**, tous sous 500 lignes.
- Aucune dépendance, fonction produit, requête, donnée, clé de préférences ou logique de pairing/transfert/lecture n’est ajoutée. Les packages et les serveurs `LocalPairingServer*` sont inchangés.

## Présentation roadmap

### Réglages

- La page utilise deux `List` groupées : les sections Watching/App à gauche dans une colonne de 400 pt, puis le titre, les sections et l’aide à droite. Les marges centrales sont 80/60 pt et l’ancien `ignoresSafeArea` global est supprimé.
- Le changement de page se fait au clic, plus au simple focus. La page courante garde une coche et la sélection accentuée ; le focus initial reste déclaratif sur cette page. Les deux listes utilisent `scrollClipDisabled` pour réserver l’agrandissement et l’ombre.
- Les primitives communes `section`, `row`, `fact` et `note` sont migrées dans `SettingsView+Rows.swift`. Les pages conservent leurs titres, valeurs, descriptions, ordre et actions ; `ListRow` fournit le focus blanc à contenu sombre et les valeurs restent multilignes sans `minimumScaleFactor`.
- L’aide n’occupe plus une troisième colonne : elle est intégrée à la liste de droite lorsque la page la demande. Les textes utilisent Title3, Headline, Body et Caption1, avec un minimum de 25 pt dans les nouveaux contenus Settings.
- Le sélecteur de choix est un panneau centré opaque avec `ListRow`, coche sur la valeur courante et focus initial sur cette valeur. Les journaux restent opaques, en monospace Caption1 de 25 pt, avec des chunks focusables et sans réassertion différée du focus.

### Lignes addon et IPTV

- Les actions On/Off, monter, descendre et supprimer utilisent les commandes communes avec libellés VoiceOver. Les alertes destructives conservent **Annuler en premier**. Les identités `ForEach` des addons et providers utilisent leurs IDs stables, l’index restant seulement une donnée de ligne.
- Le format de flux IPTV utilise `SectionPills` et conserve l’écriture dans `IPTVStreamFormatPreference`. Le User-Agent, la stabilité du direct, les menus provider, les faits de compte et le coupe-circuit conservent leurs instructions et leurs tâches à identifiant stable.
- Les anciennes structures `SettingsCardShape`, `SettingsTabStyle` et `ChooserPanel` ne sont plus utilisées par les réglages migrés. Elles restent seulement pour le nettoyage R11 ou l’ancien parcours Music qui utilise encore `ChooserPanel`.

### Panneaux, QR et diagnostic

- `SettingsPanel` factorise le scrim, les marges 80/60 pt, le focus et le Retour. Les panneaux QR/commandes utilisent `Color.clear.englobedGlass(...)` dans un background séparé ; les listes, journaux et choix utilisent une surface opaque `#1C1F25`, jamais du verre.
- Les panneaux QR qui n’avaient aucun enfant focusable reçoivent un bouton **Fermer** qui appelle exactement la même closure que le Retour Menu existant. Ce n’est pas une nouvelle action métier. Il reçoit le focus initial pour éviter un focus laissé derrière la couverture.
- `SettingsQRCodeView` harmonise le QR à **360 × 360 pt**, fond blanc, rayon 20, étapes numérotées masquées à VoiceOver et code en **Title2 monospacé, 57 pt**. Les badges ont un repli accent opaque avec Réduire la transparence.
- Aucune URL de session supplémentaire n’est affichée : Stremio et le transfert YouTube passent `url: nil`. Les URL TMDB/IPTV/Twitch déjà visibles sont conservées ; aucune nouvelle URL n’est ajoutée pour Stremio ou le transfert YouTube.
- Le diagnostic YouTube répartit ses actions sur deux lignes pour éviter la compression. Refresh, QR, Clear, Close, le contenu tronqué, Retry et la priorité Retour **QR puis panneau** sont conservés.

### Connexion et invité

- Stremio utilise le panneau centré et le QR commun. `start()` et `poll(code:)` sont strictement identiques : création du lien, TTL de 10 minutes, polling toutes les 2 s, expiration et connexion sont inchangés. Seul un `retryToken` pilote le même `start()` depuis `.task(id:)`.
- Le parcours invité conserve `open()` et le parsing des deep links. Les notices utilisent une `fullScreenCover` avec OK focalisé et Retour Menu au lieu d’un overlay maison. `followLink()` est identique après normalisation du seul wrapper de présentation `GuestNotice`.
- `TVApp` conserve les instructions de bootstrap et de refresh des addons, avec des `.task(id:)` stables. Le tint système passe au blanc de focus ; les sélections des composants communs restent accentuées.

### Top Shelf

`TV/TopShelf/ContentProvider.swift` est **inchangé**. Les sections Continue watching/Next up, le format `.hdtv`, les mêmes URLs en 1x/2x, la progression, `displayAction` et `playAction` sont conservés. Aucun aperçu Top Shelf n’est déclaré vérifié sans Apple TV.

## Logique métier comparée à R9

La comparaison mécanique à `f33a3e6881529402649e393ba11e2c29f36d03dc` porte sur **43 déclarations** :

- **42 sont strictement identiques** : préférences et langages, logs bibliothèque, purge et réimport, `start()`/`poll()` Stremio, sauvegarde IPTV/TMDB, préparation/import/dismiss du transfert, rapport/reload/refresh/clear/QR/exit du diagnostic, `open()` invité, actions addon, helpers IPTV et libellés YouTube ;
- `refreshYouTubeRecentsCount()` ne change que de `private` à interne pour permettre son appel depuis la liste parente ; son corps est identique.

Autres preuves :

- les préfixes de stockage/auth `IPTVProviderStore`, `IPTVStreamFormatPreference`, `IPTVKeychain`, `TMDBAuth` et `TMDBKeychain` sont identiques ;
- `followLink()` est identique après normalisation du wrapper `GuestNotice` ;
- la scène `TVApp` ne change que par les IDs de tâches et le jeton de tint ;
- les multi-ensembles de libellés `L()` des 11 fichiers `SettingsView+*` comparés sont identiques, donc aucun réglage texte n’a été supprimé ;
- les occurrences des appels Stremio Auth, configuration YouTube, update, pairing, export/import, addons, providers et compte IPTV sont identiques ;
- `LocalPairingServer*`, `Preferences.swift`, `PrefKey.swift`, `SettingsPage.swift`, `Language.swift`, les stores/rapports de diagnostic, `TV/TopShelf/ContentProvider.swift` et tout `Packages/` sont **sans diff**.

Le chargement des récents YouTube est déplacé dans la `List` parente avec les mêmes gardes `page == .youtube`, le même ID fondé sur `youtubeMaxRecents` et la même notification. Ce déplacement préserve le montage conditionnel précédent ; il doit néanmoins être recetté sur appareil.

## Localisation et contrôles statiques

- Aucune clé `L()` ajoutée par rapport aux **916 littéraux** de `TV/Sources` dans la base. `python3 scripts/localization/build.py --check-youtube` : **réussi, 372 clés / 15 catalogues**.
- `git diff --check` : réussi. Délimiteurs, marqueurs de conflit, espaces finaux et lignes `n` isolées contrôlés ; **27 fichiers Swift, maximum 397 lignes** (`SettingsView+IPTV.swift`).
- Ordre des arguments vérifié mécaniquement sur **110 appels** : 71 `ListRow`, 25 `SectionPills`, 9 `SettingsPanel` et 5 `SettingsQRCodeView`, y compris les appels existants hors R10.
- Aucun `.task` sans `id`, aucun `UserDefaults`, aucun `.sheet` et aucun `.buttonStyle(.plain)` dans les fichiers migrés. Aucun nouveau `Text("...")` littéral hors badges numériques et données dynamiques.
- Les nouveaux textes utilisent les styles sémantiques. Les petits textes legacy restants sont confinés aux anciennes structures non utilisées par Settings ou à l’ancien parcours Music, pour R11.
- **59 liens relatifs** résolus dans les documents modifiés et scan des fichiers changés sans motif de secret, token, credential ou URL signée.
- Ces contrôles ne constituent **ni une compilation Swift, ni une exécution des tests, ni une validation du focus ou du rendu**.

## Acceptation et recette Apple TV requises

| Critère | État |
| --- | --- |
| Chaque réglage existant reste présent et fonctionne | Libellés et instructions comparés ; parcours complet device requis |
| Pairing et transferts inchangés | Fonctions et occurrences d’appels identiques ; QR/Keychain/serveur à recetter |
| Focus contenu, clic de section et Retour restauré | Listes et focus déclaratif écrits ; géométrie tvOS à recetter |
| Dynamic Type, contraste, VoiceOver et Mode Allégé | Styles et libellés écrits ; cas extrêmes à recetter |
| Aperçus Top Shelf vérifiés | Fichier inchangé ; **non vérifié sur Apple TV** |
| tvOS 18 et tvOS 26 | Non compilé ni recetté |
| CI verte et branche compilable | **Non établi** ; workflow manuel requis sur le SHA exact de la PR |

1. Lancer manuellement **Actions → Build IPA → Run workflow** sur `refonte/R10-settings-annexes` au SHA exact de la PR, exécuter les six suites, puis installer ce build sur tvOS 26 et tvOS 18.
2. Ouvrir chacune des 11 pages de réglages, depuis Playback et Account. Vérifier chaque toggle, choix, valeur, description et action contre l’inventaire R9. Contrôler la persistance après redémarrage et la présence de tous les réglages legacy, qui ne sont pas supprimés avant R11.
3. Dans les sections, utiliser le clic pour changer de page et vérifier qu’un simple survol ne change plus la page. Naviguer Left/Right entre les deux listes, ouvrir un choix, fermer avec Menu et confirmer le focus rendu à la ligne quittée. Vérifier que l’agrandissement n’est coupé par aucune cellule.
4. Sur Addons, tester On/Off, monter/descendre, suppression annulée puis confirmée, addon protégé et état busy. Sur IPTV, tester ajout/édition QR, activation, ordre, modification, suppression, effacement global existant, Auto/MPEG-TS/HLS, User-Agent, stabilité et faits de compte sans requête supplémentaire.
5. Recetter TMDB, IPTV, Twitch et Stremio avec un téléphone : QR, annulation/Close/Menu, focus contenu dans le panneau, succès Keychain, erreur puis Retry et absence de double serveur ou de double polling. Vérifier qu’aucune URL de session supplémentaire n’apparaît.
6. Tester l’export puis l’import YouTube : attente, Cancel qui conserve les données, fichier invalide sans écriture, confirmation Import and replace, succès, erreur et Retry. Vérifier la limite existante de 1 Mio et l’absence de modification du serveur local.
7. Dans le diagnostic, tester Refresh, Clear, QR normal/tronqué, échec de création puis Retry. Faire défiler le journal à la télécommande et avec VoiceOver. Vérifier que le premier Retour ferme le QR et le second ferme le panneau.
8. Sur le parcours invité, tester Continue without Stremio, Connect Stremio, deep links valides/invalides, notice OK/Menu et ouverture YouTube unique. Vérifier que le gate anti-double-ouverture et le retour de focus sont inchangés.
9. Sur l’Apple TV Home, vérifier les sections Top Shelf, les images 1x/2x, le ratio HDTV, la progression, les libellés VoiceOver, `displayAction` vers la fiche et `playAction` vers la lecture. Consigner les captures ; le fichier inchangé ne vaut pas recette.
10. Répéter avec les plus grands corps Dynamic Type, Réduire la transparence, Réduire les animations, Augmenter le contraste, VoiceOver et Mode Allégé. Inspecter particulièrement les QR à 360 pt, les lignes addon denses, les valeurs longues, les listes groupées et le tint des contrôles natifs.
11. Consigner SHA, journaux CI, mesures et captures. Tant que ces étapes ne sont pas faites, R10 reste **partielle**.

## Risques restants

- La compilation Swift, les types opaques de `List`/`Section`/`ViewBuilder`, les initialiseurs memberwise et les previews ne sont pas prouvés sans Xcode.
- Le comportement réel des `List` groupées tvOS 18/26, le clipping du focus, la restauration de scroll et la contenance des `fullScreenCover` doivent être exercés à la télécommande.
- Les QR fixes à 360 pt et les lignes addon/actions denses peuvent déborder aux très grands corps Dynamic Type. Aucun ScrollView n’a été ajouté aux QR pour éviter de masquer le code en sautant aux boutons ; ce cas reste une recette explicite.
- Le focus dynamique de Stremio après expiration, les nouveaux callbacks optionnels de `ListRow`/`SectionPills` et le tint système blanc doivent être recettés sans régression sur les autres écrans.
- Les anciennes structures Settings et le `ChooserPanel` de l’ancien Music restent pour R11. Leur présence ne prouve pas W8 sur ces parcours legacy.
- Top Shelf, les aperçus 1x/2x et les actions Open/Play ne sont pas validés sur appareil. R0 à R9 conservent leurs gates CI/device ouverts.
