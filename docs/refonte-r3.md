# Refonte R3 — navigation système

Base : `main` `daecd39`, 28/12/2026 à 10:02 UTC. Branche : `refonte/R3-navigation`.

## Cadre et statut

- R3 fait suite à l’instruction explicite « Push sur main et continue les lots ». Elle est poussée sur `main` à `0414f08` et la PR **#76 est MERGED** le 28/12/2026 à 10:09:49 UTC. R0 reste ouvert pour la CI verte et les captures « avant » ; R2 reste ouvert pour la compilation, tvOS 18, Réduire la transparence et T22 sur appareil ; la fusion ne clôt pas les gates R3.
- **Écrit et contrôlé statiquement, non compilé, non testé et non recetté sur Apple TV.** `swift`, `swiftc`, `xcodebuild` et `xcodegen` sont absents du sandbox Linux.
- Seule la coquille de navigation est migrée. Les contenus gardent leurs composants et leur focus legacy jusqu’à R4–R10 : R3 ne prétend pas migrer visuellement chaque écran en entier, et W8 reste à appliquer lors de chacun de ces lots.
- Aucune dépendance, requête, donnée, logique métier ou de lecture n’est modifiée. Aucun fichier de package, de réseau ou de lecteur n’est touché.

## Destinations

`Place.sidebar` alimente un `TabView(selection:)` avec `.tabViewStyle(.sidebarAdaptable)`, disponible dès tvOS 18 selon la [documentation Apple](https://developer.apple.com/documentation/swiftui/enhancing-your-app-content-with-tab-navigation). Chaque destination fournit un `Label` avec texte et SF Symbol ; le rendu, le repli et le focus du chrome sont ceux du système.

| Ordre | Identifiant conservé | Libellé | Icône | Page existante |
| --- | --- | --- | --- | --- |
| 1 | `search` | `Search` | `magnifyingglass` | `SearchView` |
| 2 | `home` | `Home` | `house` | `HomeView` |
| 3 | `discover` | `Discover` | `square.grid.2x2` | `DiscoverView` |
| 4 | `live` | `Direct` | `play.tv` | `LiveTVView` |
| 5 | `youtube` | `Videos` | `play.rectangle` | `YouTubeLinkView` |
| 6 | `music` | `Music` | `music.note` | `MusicView` |
| 7 | `twitch` | `Twitch` | `dot.radiowaves.left.and.right` | `TwitchLiveView` |
| 8 | `account` | `You` | `person.crop.circle` | `SettingsView(start: .account)` |
| 9 | `settings` | `Settings` | `gearshape` | `SettingsView()` |

Le compte existant reste une destination distincte des réglages. Les identifiants `rawValue` ne changent pas, afin de préserver la restauration et les liens. `Place.startPages` conserve ses sept valeurs et son ordre antérieur. `Direct`, `Videos` et `Music` réutilisent des clés de localisation existantes ; aucun catalogue n’a été régénéré pour R3.

## Architecture conservée

- Un `NavigationStack(path:)` par destination utilise toujours le dictionnaire parent `paths: [Place: NavigationPath]`. Le mapping `page(_:)` et les routes de `NavigationRoutes.swift` sont inchangés.
- Le binding de sélection appelle `selectPlace` : le gate d’interaction et le comportement « sélectionner l’onglet courant revient à la racine » sont conservés.
- Les entrées de sidebar existent toujours, mais `sidebarPage` ne monte le contenu que pour la place courante ou une place déjà visitée. `mountedPlaces` et `isShellPlaceActive == (place == item)` sont conservés pour éviter les chargements inutiles et geler les tâches des onglets cachés.
- La visibilité, l’accessibilité et le focus ne sont plus simulés par opacité, `zIndex`, `disabled` ou `allowsHitTesting` dans le Shell : ils sont délégués au `TabView` système.
- Les resets différés `startOnPage`, `scheduleFocusReset` et `leaveRail`, les namespaces de focus du rail et les tâches associées sont supprimés du chemin actif. Aucune réassertion manuelle du focus n’est ajoutée.
- `initialPlace()` et `ShellStateRestore` sont inchangés. Les deep links Stremio/YouTube, `followLink()`, les notices, les environnements `openPlace`, `openRoute`, `openRootRoute`, `playItem`, `playMusic` et `playMusicQueue`, ainsi que `playFlow`, sont conservés.
- Les notifications Twitch et YouTube Queue, `openQueueFromMusic()` et `exitAction` sont inchangés. Le mini-lecteur reste hors des pages, dans le `safeAreaInset(edge: .bottom)` parent, avec sa politique de visibilité et sa restauration de focus existantes.

## Safe areas et anciens offsets

- Les paddings globaux `Theme.railInset` / `Theme.topBarInset`, le masque de bord, la colonne du rail, le fond du rail et le `ignoresSafeArea` global du contenu sont retirés du Shell. `WashBackground` reste derrière un `TabView` transparent pour préserver « Background from artwork » ; seul ce fond ignore explicitement la safe area.
- Dans `NavigationRoutes.swift`, `pagePadding()` n’ajoute plus les anciens 12/60 pt et `edgeToEdge()` / `mediaEdgeToEdge()` ne font plus `ignoresSafeArea` ; ils conservent `scrollClipDisabled()` pour le débordement du focus. Les **34 fichiers** qui appellent ces helpers reçoivent ainsi ce correctif central sans réécriture d’écran.
- `ItemBackdrop` ne compense plus le rail ou la top bar par des dimensions et paddings négatifs. Son illustration reste plein écran avec `ignoresSafeArea`, ce qui est permis pour un fond.
- Les ajouts de `Theme.pageTopInset` sont retirés de `YouTubeBrowserView`, `YouTubeLegacyBrowserView` et `YouTubeLayout` pour ne pas cumuler 60 pt avec la safe area système.
- Les valeurs directes `pageMargin` / `pageInset` restent dans **19 fichiers** (dont les métriques legacy et le guide UIKit), et les `ignoresSafeArea` propres à certaines pages ne sont pas tous migrés en R3. Leur suppression ou leur remplacement par des `contentMargins` est rattaché à R4–R10 ; la recette T1 doit relever tout double inset restant.

## Legacy et décisions produit en attente

- `RailButtonStyle`, `RailEntry`, `TopTab`, `EnglobedRailBackground` et les métriques associés ne sont plus instanciés par le Shell, mais leurs types sont conservés pour le nettoyage R11.
- Le réglage **Navigation Rail / Top bar** est conservé comme demandé, mais il ne pilote plus le chrome R3. Il reste donc temporairement visible sans effet ; sa suppression ou son passage explicite en mention legacy attend ta validation après recette. Il ne faut pas le présenter comme un choix fonctionnel dans l’état actuel.
- **Prevent accidental exit** reste activé par défaut (`true`) et le second Retour est inchangé. **Proposition, sans changement effectif dans R3 :** passer cette valeur par défaut à `false` après validation, afin que Retour sur Accueil quitte directement comme T11, tout en gardant le réglage pour qui veut la confirmation.

## Contrôles statiques effectués

- JSON des traductions valide ; `python3 scripts/localization/build.py --check-youtube` : **368 clés / 15 catalogues**.
- `git -c core.whitespace=cr-at-eol diff --cached --check` : réussi sur les 12 fichiers indexés, nouveaux fichiers inclus.
- **9 fichiers Swift** modifiés ou ajoutés, tous sous 500 lignes ; délimiteurs et marqueurs de conflit contrôlés par script lexical.
- Ordre des neuf onglets et liste des pages de démarrage vérifiés. Comparaison à `HEAD` : `MainViewContent+Navigation.swift` ne change que par suppression du chrome/focus legacy ; le mapping des routes est identique.
- Présence statique des paths, environnements, deep links, `playFlow`, `isShellPlaceActive`, `onExitCommand` et du mini-lecteur vérifiée. Périmètre des fichiers changés : aucun package, données, réseau ou lecteur.
- Ces contrôles ne constituent **ni une compilation Swift, ni une exécution des tests, ni une validation du focus ou du rendu**.

## Acceptation et recette Apple TV requises

| Critère | État |
| --- | --- |
| Sidebar système avec icône et libellé, tvOS 18+ | Écrite ; compilation et rendu à recetter |
| Démarrage et restauration par `Place.rawValue` | Code conservé ; parcours froid/chaud à recetter |
| Position, path et focus conservés entre sections | Architecture conservée ; comportement réel à recetter |
| Retour parent puis Accueil/sortie | `exitAction` conservé ; interaction avec le chrome système à recetter |
| Deep links et lecture | Code conservé ; liens froids/chauds à recetter |
| Onglets cachés gelés sans rechargement | `mountedPlaces` et environnement conservés ; mesures device requises |
| Mini-lecteur visible, atteignable et sans masque | Inset parent conservé ; coexistence sidebar/focus à recetter |
| Safe areas T1 et focus T3/T6–T9 | Doubles marges du Shell retirées ; marges directes restantes et rendu à recetter |
| CI verte et `main` compilable | **Non établi** ; workflow manuel requis sur le SHA R3 |

1. Installer le build du SHA R3 sur tvOS 26 et tvOS 18. Vérifier les neuf destinations, leurs libellés/icônes, le compte distinct et un seul élément focalisé à la fois.
2. Pour chaque page de démarrage possible, tester lancement froid, changement de section, retour à l’accueil puis redémarrage : la place restaurée et la page de démarrage choisie doivent être respectées.
3. Ouvrir une fiche, faire défiler une rangée, changer de section puis revenir : même path, même position et focus sur la carte quittée, sans spinner ni rechargement. Répéter après ouverture/fermeture du lecteur.
4. Sur une sous-page, Retour doit la fermer et restaurer le focus. À la racine d’une section autre qu’Accueil, Retour doit ouvrir Accueil. Sur Accueil, vérifier le comportement configuré de Prevent accidental exit et le focus après annulation.
5. Tester les deep links Stremio et YouTube à froid et à chaud, lecture directe ou fiche selon le lien, lien invalide et notice. Vérifier que le focus revient à la vidéo ou à la carte d’origine à la sortie.
6. Pendant la lecture Music, changer plusieurs fois d’onglet : mini-lecteur visible, aucun élément focalisable masqué, Lecture/Pause agit une seule fois. Ouvrir/fermer file et Now Playing depuis le mini-lecteur et vérifier la restauration du focus.
7. Observer les tâches/timers et le réseau des onglets cachés : `isShellPlaceActive` doit toujours geler leur travail, sans requête EPG IPTV supplémentaire ni rechargement au retour.
8. Contrôler les marges 60/80 pt, les débordements symétriques du focus, les titres longs, les plus grands corps Dynamic Type et VoiceOver. Répéter avec Réduire les animations, Réduire la transparence et Augmenter le contraste.
9. Faire un smoke test Stremio, IPTV massif, Twitch, YouTube et Music. Relever séparément tout double inset dû aux 19 usages directs de marges ou aux `ignoresSafeArea` de page non migrés.
10. Après recette, arbitrer la suppression du réglage Rail/Top bar et le passage de Prevent accidental exit à désactivé par défaut. Ne fusionner R3 comme validé qu’avec CI verte et résultats device consignés.

## Risques restants

- Le comportement réel de `TabView .sidebarAdaptable` avec neuf `NavigationStack`, la restauration du focus et le montage des onglets cachés n’est pas prouvé sans Apple TV.
- Le mini-lecteur en `safeAreaInset` parent peut modifier la safe area du `TabView` ; aucun dysfonctionnement n’est affirmé sans mesure, mais ce point est bloquant pour l’acceptation R3.
- Le réglage Rail/Top bar visible sans effet est une dette temporaire assumée pour respecter l’interdiction de le supprimer avant validation.
- R0 et R2 ne sont pas clos. La fin tronquée du prompt R11 reste à fournir avant R11.
