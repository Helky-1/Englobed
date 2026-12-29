# EnglobeD — Audit global UX/UI, Design System et qualité tvOS

- **Date** : 29 décembre 2026
- **Branche inspectée** : `main`
- **Commit inspecté** : `e8a64b482f2e2568569c0e9799d6c465befcf3ff` (`fix ui tvOS : cartes, focus et panneaux du lecteur`)
- **Méthode** : revue statique du code source et de la documentation. Aucune compilation, aucun test exécuté, aucune recette Apple TV.
- **Limites** : `swift`, `xcodebuild`, `xcodegen` absents du sandbox Linux. Les comportements de focus, de rendu et de performance sur Apple TV ne sont pas vérifiés.

---

## 1. État du projet

EnglobeD est une application Apple TV native SwiftUI (tvOS 18+) agrégeant Stremio, IPTV, Twitch, YouTube et YouTube Music, avec lecture via AetherEngine 7.85.0. Le projet est un fork AGPL-3.0 de la partie `TV/` de aiostreams-ios.

Le projet a traversé deux cycles majeurs de travail documenté :

1. **Lots YouTube/Music (LOT 3 à LOT 11)** — fonctionnalité : navigateur YouTube invité, file de lecture, données locales schéma 9, SponsorBlock, statistiques Music, export/import QR.
2. **Refonte graphique (R0 à R13)** — design system : migration vers `TabView(.sidebarAdaptable)`, création de `EnglobedTheme.Design`, composants `MediaCard`/`ListRow`/`SectionPills`/`RefonteCommandButtonStyle`, verre `glassEffect` tvOS 26.

**Contradiction documentation / code :** le README racine indique comme référence `main` au commit `c2d2045` (27 déc. 2026), alors que le commit inspecté est `e8a64b4` (postérieur). Les documents de validation s'arrêtent à R13 tranche 2A dont « la CI du merge et la recette Apple TV restent à faire ». Aucun document ne confirme que les commits postérieurs à R13 (dont `e8a64b4`) sont compilés ou testés.

## 2. Documentation analysée

| Document | Rôle | Pertinence pour cet audit |
| --- | --- | --- |
| `README.md` | Vision produit, périmètre, architecture | Référence de périmètre ; date de référence dépassée |
| `CLAUDE.md` | Contraintes agents | Règles W4 (< 500 lignes, `.task(id:)`, pas de UserDefaults dans body) |
| `docs/design-regles.md` | Règles graphiques tvOS | Cibles T1–T25 (marges 80/60, espacements 8/16/24/40/64, etc.) |
| `docs/refonte-prompt.md` | Prompt directeur refonte | Définit la cible : un seul design system, focus blanc, Liquid Glass |
| `docs/refonte-audit-r1.md` | Audit statique initial | 320 fichiers, 22 ButtonStyle, 2 design systems — point de départ R0–R13 |
| `docs/validation.md` | Preuves datées CI/device | Source de vérité : R13 tranche 1 CI verte sur `cc90a57` ; tout le reste « non compilé, non recetté » |
| `docs/youtube-roadmap-status.md` | État par capacité YouTube/Music | Plusieurs capacités « bloquées R4 » (fixtures InnerTube manquantes) |
| `docs/refonte-r13.md`, `refonte-r13-tranche2a.md` | Derniers lots de refonte | Migration `MediaTheme` → `Design` ; focus et doubles chemins non traités |

## 3. Architecture générale

```
TV/Sources (373 fichiers Swift)
├── Shell.swift, MainViewContent*.swift   → navigation TabView(.sidebarAdaptable), 9 places
├── DesignSystem/ (43 fichiers)           → 3 systèmes de tokens/components coexistants
├── Home*.swift, DetailView*.swift, ...   → univers Stremio
├── YouTube*.swift (~60 fichiers)         → univers YouTube
├── Music*.swift (~50 fichiers)           → univers YouTube Music
├── LiveTV*.swift, GuideUIKit*.swift      → univers IPTV
├── Twitch*.swift                         → univers Twitch
├── PlayerScreen*.swift, PlayerView*.swift → lecteur AetherEngine
└── Settings*.swift                       → réglages

Packages/ (378 fichiers Swift, 135 fichiers de test)
├── StremioKit, IPTVKit, TwitchKit, YouTubeKit, YouTubeMusicKit
├── EnglobeDCore (ContentPhase, pairing, IntroDB, PerformanceProfile)
└── AetherEngineFeatures / AetherEngineHeights
```

## 4. Inventaire des pages (synthèse — détail dans `englobed-screen-inventory.md`)

| Univers | Écrans principaux identifiés | Fichiers clés |
| --- | --- | --- |
| **Shell** | Navigation sidebar, mini-lecteur, exit confirmation, deep links | `Shell.swift`, `MainViewContent.swift`, `MainViewContent+Navigation.swift` |
| **Stremio** | Accueil (sans hero), Découvrir, Catalogue, Recherche, Fiche détail, Versions, Favoris, Connexion QR | `Home.swift`, `DiscoverView.swift`, `CatalogBrowseView.swift`, `SearchView.swift`, `DetailView.swift`, `VersionsView+UI.swift`, `FavouritesView.swift`, `StremioSignInView.swift` |
| **YouTube** | Accueil (roadmap + legacy), Abonnements, Explorer, Bibliothèque, Recherche, Fiche, Collection, Chaîne, Historique, Watch Later | `YouTubeBrowserView.swift`, `YouTubeRoadmapHomeView.swift`, `YouTubeDetailView.swift`, `YouTubeCollectionView.swift`, `YouTubeHistoryView.swift` |
| **YouTube Music** | Accueil, Explorer, Recherche, Bibliothèque, Collection (album/playlist/artiste), File, Now Playing, Mini-lecteur, Paroles, Statistiques | `MusicView.swift`, `MusicCollectionView.swift`, `MusicQueueView.swift`, `MusicNowPlayingView.swift`, `MusicMiniPlayerView.swift`, `MusicStatisticsView.swift` |
| **IPTV** | Accueil Direct (grille + guide), Guide EPG UIKit, Fiche programme, Zapping, Navigateur de chaînes player | `LiveTV.swift`, `LiveTV+Grid.swift`, `LiveTV+Guide.swift`, `GuideUIKit*.swift`, `ZapBanner.swift`, `PlayerChannelBrowser.swift` |
| **Twitch** | Accueil (Following/Recommended/Trending/Categories), Liaison Device Flow, Chat overlay, Pub overlay | `TwitchLiveView.swift`, `TwitchLinkView.swift`, `TwitchChatOverlay.swift`, `TwitchAdBlockOverlay.swift` |
| **Lecteur** | Chrome VOD/live/DVR/YouTube/Twitch, panneaux (chapitres, up next, infos), skip IntroDB/SponsorBlock, sous-titres | `PlayerScreen.swift`, `PlayerScreen+Chrome.swift`, `PlayerScreen+Panels.swift`, `PlayerView*.swift` |
| **Réglages** | 11 pages (Playback, Audio, Subtitles, Interface, Addons, IPTV, YouTube, YouTube Music, Account, Data, About) | `Settings.swift`, `SettingsView+*.swift` (12 fichiers) |
| **Transverse** | Recherche globale, états de contenu, pairing QR, diagnostic YouTube, transfert de données | `SearchView.swift`, `ContentState.swift`, `LocalPairingServer*.swift`, `YouTubeDiagnosticPanel.swift` |

**Fonctionnalités non trouvées dans le code** (conformes aux décisions produit documentées) : profils locaux, hero sur l'accueil Stremio, Jellyfin, MultiView, VOD/séries Xtream, catch-up IPTV, favoris IPTV, téléchargements YouTube, commentaires YouTube, chapitres YouTube (US-4.1 bloquée R4), onglets chaîne complets (US-5.2 bloquée R4), page artiste Music complète (US-7.2 bloquée R4), DeArrow (US-10.2 bloquée R4), gapless/crossfade Music, égaliseur.

## 5. État du Design System

**Constat majeur : trois systèmes visuels coexistent toujours**, malgré les lots R2–R13 qui devaient converger vers un seul.

### 5.1 Les trois systèmes de tokens

| Système | Fichier | Usage restant | Caractéristiques |
| --- | --- | --- | --- |
| **`EnglobedTheme`** (alias `Theme`) | `DesignSystem/EnglobedTheme.swift` | 35 appels `Theme.font` | CSS web × 1.5, police **Inter** en `fixedSize` (ignore Dynamic Type), anneau de focus **violet** `#9F92FF` |
| **`MediaTheme`** (alias, extension) | `DesignSystem/MediaTheme.swift` | 0 appel `MediaTheme.font`, **18 appels focus** restants | Couleurs propres, rayons 16, focus violet hérité de `Theme.ring` |
| **`EnglobedTheme.Design`** | `DesignSystem/RefonteTokens.swift` | 332 appels `Design.font` | Police **système** (Dynamic Type), focus **blanc**, verre `glassEffect` tvOS 26, cibles T1–T25 |

Les alias dans `Theme.swift` :
```swift
typealias Theme = EnglobedTheme
typealias MediaTheme = EnglobedTheme
```
`Theme` et `MediaTheme` pointent vers le **même type**, ce qui masque la dualité mais ne la résout pas : les appels `Theme.font(...)` (Inter, fixedSize) et `Design.font(...)` (système) produisent des rendus différents.

### 5.2 ButtonStyles restants (7, contre 22 en R1)

| Style | Fichier | Système | Usage |
| --- | --- | --- | --- |
| `SoftPillStyle` | `Theme+Styles.swift` | Ancien (Theme) | Boutons secondaires, filtres, retry dans `ContentStateView` |
| `CardStyle` | `Theme+Styles.swift` | Ancien (Theme) | Cartes avec `focusLift` |
| `MediaButtonStyle` | `DesignSystem/MediaButtonStyle.swift` | Ancien (Media) | Non vérifié exhaustivement |
| `MediaCardStyle` | `DesignSystem/MediaCardStyle.swift` | Ancien (Media) | Utilise `mediaFocus` (anneau violet) |
| `MediaMenuRowStyle` | `DesignSystem/MediaMenuRowStyle.swift` | Ancien (Media) | Rows de menu |
| `MediaRowStyle` | `DesignSystem/MediaRowStyle.swift` | Ancien (Media) | Rows de liste |
| `RefonteCommandButtonStyle` | `DesignSystem/RefonteCommandButtonStyle.swift` | **Nouveau (Design)** | Composants `MediaCard`, `ListRow`, `SectionPills`, `PrimaryPlayButton`, `CircleGlassButton` |

### 5.3 Trois systèmes de focus coexistants

| Système | Modifier | Couleur du focus | Fichiers utilisateurs |
| --- | --- | --- | --- |
| `EnglobedFocusStyle` / `focusLift` | `DesignSystem/EnglobedFocusStyle.swift` | **Violet** (`Theme.ring`) | `Shell.swift` (RailEntry, TopTab), `Theme+Styles.swift` (CardStyle, SoftPillStyle), `Motion.swift` (FocusRing) — 6 usages `focusLift` |
| `MediaFocusStyle` / `mediaFocus` | `DesignSystem/MediaFocusStyle.swift` | **Violet** (`MediaTheme.focusRing` = `Theme.ring`) | `MediaCardStyle`, `MediaTextFieldStyle` — 6 usages `mediaFocus` |
| `RefonteCommandButtonStyle` | `DesignSystem/RefonteCommandButtonBody.swift` | **Blanc** (`Design.focus`) | `MediaCard`, `ListRow`, `SectionPills`, `PrimaryPlayButton`, `CircleGlassButton`, `OptionsPanel` |

Le prompt de refonte (T7) spécifie : « Focus : blanc avec texte sombre pour les commandes, agrandissement et ombre pour les images. » Les anneaux violets dans `Shell.swift` (RailEntry ligne 153, TopTab ligne 207), `MediaFocusStyle` et `MediaTextFieldStyle` contredisent cette cible.

### 5.4 Composants dupliqués

| Besoin | Implémentations concurrentes | Fichiers |
| --- | --- | --- |
| **États de contenu** (chargement/vide/erreur/hors ligne) | 3 vues | `ContentState.swift` (`ContentStateView`), `DesignSystem/EnglobedContentStateView.swift`, `DesignSystem/MediaContentStateView.swift` |
| **Skeletons** | 4 systèmes | `ContentState.swift` (`ContentSkeletonGrid`, `SkeletonRow`, `Shimmer`), `DesignSystem/EnglobedSkeletonView.swift`, `DesignSystem/MediaLoadingView.swift`, `DesignSystem/RefonteSkeletonGrid.swift` |
| **Verre / surfaces** | 2 systèmes | `DesignSystem/EnglobedGlassSurface.swift` (remplissage translucide + bordure, pas de `glassEffect`), `DesignSystem/RefonteGlassModifier.swift` (`glassEffect` tvOS 26 + repli `.regularMaterial`) |
| **États vide/erreur** | 4 vues | `DesignSystem/EnglobedMessageStateView.swift`, `DesignSystem/MediaEmptyStateView.swift`, `DesignSystem/MediaErrorView.swift`, `DesignSystem/MediaNoticeView.swift` |
| **Carte média** | 1 struct + 1 ButtonStyle portant le même nom | `DesignSystem/MediaCard.swift` (struct, nouveau Design) et `DesignSystem/MediaCardStyle.swift` (ButtonStyle, ancien Media avec focus violet) |

### 5.5 Verre (Liquid Glass)

- `glassEffect` présent uniquement dans `RefonteGlassModifier.swift` (2 occurrences, tvOS 26+).
- `#available(tvOS 26.0, *)` présent uniquement dans `RefonteGlassModifier.swift`.
- `.regularMaterial` utilisé dans `RefonteGlassModifier.swift` (repli), `MusicNowPlayingTransportView.swift:78`, `MusicMiniPlayerView.swift:108` — ces deux derniers **contournent** le point d'appel unique `englobedGlass` prévu par la règle T21.
- `EnglobedGlassSurface` (ancien) n'utilise pas `glassEffect` : simple remplissage translucide. Toujours présent et potentiellement utilisé.

## 6. État de la navigation

### 6.1 Structure

- `TabView(selection:)` avec `.tabViewStyle(.sidebarAdaptable)` — conforme à la décision R3.
- 9 destinations : Recherche, Accueil, Découvrir, Direct, Vidéos, Musique, Twitch, Compte, Réglages.
- Un `NavigationStack(path:)` par place, dictionnaire `paths: [Place: NavigationPath]`.
- Onglets visités restant montés (`mountedPlaces`), environnement `isShellPlaceActive`.
- Mini-lecteur Music dans `safeAreaInset(edge: .bottom)` du shell.

### 6.2 Points d'attention

- **Anciens composants de navigation toujours présents** : `RailEntry` et `TopTab` dans `Shell.swift` (lignes 122–231) utilisent `Theme.font`, `Theme.ring` (violet), `Theme.px`. Ils ne sont plus instanciés par `MainViewContent` (qui utilise la sidebar système) mais le code mort n'a pas été supprimé (prévu R11, non réalisé).
- **`pagePadding()` est un no-op** (`NavigationRoutes.swift:107`) : « Les marges 80/60 pt sont fournies par la safe area tvOS ; ce modifier n'ajoute aucun padding. » Cela signifie que la conformité T1 (marges 80/60) dépend entièrement du comportement système de la safe area, non vérifiable statiquement.
- **`edgeToEdge()` et `mediaEdgeToEdge()`** se réduisent à `scrollClipDisabled()` — le nom est trompeur.
- **Double chemin YouTube** : `YouTubePresentationMode` (`.legacy` / `.roadmap`) compte 46 occurrences. `YouTubeLayout` et `YouTubeShelfRow` branchent des espacements différents selon le mode. La suppression des branches legacy est explicitement différée (R13 tranche 2A : « Les doubles chemins ne sont pas modifiés »).
- **`preventAccidentalExit`** : le second Retour pour quitter est toujours actif (`Shell.swift`, `exitArmed`/`exitAction`). Le prompt R3 proposait de le passer à `false` par défaut ; la validation.md R3 confirme : « Prevent accidental exit reste à `true` par défaut ; le passage proposé à `false` n'est pas appliqué. »

## 7. Analyse Siri Remote et focus

### 7.1 Problèmes démontrés dans le code

| # | Problème | Preuve | Confiance |
| --- | --- | --- | --- |
| F1 | **Trois rendus de focus incompatibles** (violet anneau ×2, blanc ×1) selon le composant | `EnglobedFocusStyle.swift`, `MediaFocusStyle.swift`, `RefonteCommandButtonBody.swift` | Confirmé dans le code |
| F2 | **Anneau violet sur la navigation** (RailEntry, TopTab) contredit T7 | `Shell.swift:153,207` | Confirmé dans le code (code mort potentiel, à vérifier si instancié) |
| F3 | **`MediaTextFieldStyle` utilise l'anneau violet** au focus | `DesignSystem/MediaTextFieldStyle.swift:20-21` | Confirmé dans le code |
| F4 | **Police Inter en `fixedSize`** ignore Dynamic Type (T4/T5) | `EnglobedTheme.swift:110` : `.custom(fontName, fixedSize: px(size))` | Confirmé dans le code |
| F5 | **1 `.sheet` restant** (présentation non plein écran, contenance focus tvOS à risque) | `YouTubeItemMenuModifier.swift:49` | Confirmé dans le code ; impact device à recetter |
| F6 | **1 `.task` sans `id`** (violates W4) | `Places.swift:149` | Confirmé dans le code |
| F7 | **Fichier mixing les deux DS** : `ContentState.swift` utilise `Theme.font` (ligne ~185) et `Design.font` (SkeletonRow) dans le même fichier | `ContentState.swift` | Confirmé dans le code — violation W8 (« deux styles ne doivent pas se mélanger sur un même écran ») |

### 7.2 Points nécessitant un test sur Apple TV

- Contenance du focus dans les `fullScreenCover` (detail YouTube, collection, queue Music, pairing IPTV, Twitch link).
- Restauration du focus après fermeture des panneaux du lecteur (R7 indique « à recetter »).
- Comportement du `TabView(.sidebarAdaptable)` avec le mini-lecteur en `safeAreaInset` (R3 : « point bloquant à mesurer, non un dysfonctionnement affirmé »).
- Focus initial de chaque écran (`prefersDefaultFocus` est utilisé par endroits : `Home.swift`, `LiveTV.swift`, `MusicView.swift`, `SearchView.swift` — couverture non exhaustive).
- Défilement du chat Twitch et des paroles Music au pavé (R1 T8 : « à recetter »).
- Stabilité du focus lors de rechargements asynchrones (listes IPTV fenêtrées, résultats de recherche).

## 8. Bugs et risques techniques

### 8.1 Confirmés dans le code

| ID | Description | Fichier | Gravité |
| --- | --- | --- | --- |
| B1 | `ContentState.swift` mélange `Theme.font` (Inter/fixedSize) et `Design.font` (système) — rendu typographique incohérent dans les états de contenu et skeletons | `ContentState.swift` | P2 (DS) |
| B2 | `MusicNowPlayingTransportView.swift:78` et `MusicMiniPlayerView.swift:108` utilisent `.regularMaterial` directement au lieu du point d'appel unique `englobedGlass` — pas de repli Reduce Transparency géré par le DS | `MusicNowPlayingTransportView.swift`, `MusicMiniPlayerView.swift` | P2 (DS) |
| B3 | `PlayerView+Lifecycle.swift` = 690 lignes, `ImageCache.swift` = 507 lignes — dépassent la limite W4 de 500 lignes | `PlayerView+Lifecycle.swift`, `ImageCache.swift` | P3 (TECH) |
| B4 | `.task` sans `id` dans `Places.swift:149` | `Places.swift` | P3 (TECH) |
| B5 | Code mort de navigation (`RailEntry`, `TopTab`) non supprimé, avec styles violets | `Shell.swift:122-231` | P3 (TECH/DS) |

### 8.2 Probables (reproduction requise)

| ID | Description | Fichier | Gravité |
| --- | --- | --- | --- |
| B6 | Le `.sheet` dans `YouTubeItemMenuModifier.swift` peut avoir un comportement de focus imparfait sur tvOS (les `.sheet` sont déconseillés au profit de `fullScreenCover` dans le contexte tvOS du projet — R6 avait comme contrôle « absence de `.sheet` dans `Music*.swift` ») | `YouTubeItemMenuModifier.swift:49` | P2 (TVOS) |
| B7 | `EnglobedGlassSurface` (ancien verre sans `glassEffect`) encore utilisé quelque part → rendu incohérent avec le nouveau verre | `DesignSystem/EnglobedGlassSurface.swift` (usages non comptés) | P3 (DS) |
| B8 | 220 closures `Task { ... }` dans `TV/Sources` — certaines peuvent lier du travail au cycle de vie sans annulation (W4 recommande `.task(id:)`) | Multiple | P3 (TECH) — tri nécessaire |

### 8.3 À vérifier sur Apple TV

- Compilation et tests du commit `e8a64b4` (aucune preuve CI documentée pour ce SHA).
- Rendu réel du focus blanc vs violet selon les écrans.
- Comportement du verre tvOS 26 vs repli tvOS 18.
- Fluidité des catalogues IPTV massifs (fenêtrage `LiveTVChannelUIWindow`).
- Lecture AetherEngine (URLs InnerTube temporaires, qualité, HDR).
- Dynamic Type extrême, VoiceOver, Réduire la transparence/animations, Mode Allégé.

## 9. Limites de l'audit

1. **Pas de compilation** : `swift`, `xcodebuild`, `xcodegen` absents du sandbox. Rien n'indique que `e8a64b4` compile.
2. **Pas de tests exécutés** : les 135 fichiers de test des packages n'ont pas été lancés.
3. **Pas de recette Apple TV** : tous les comportements de focus, de rendu, de performance et de lecture sont des analyses statiques.
4. **Couverture partielle des écrans** : les ~373 fichiers de `TV/Sources` ont été inventoriés et les fichiers clés lus, mais chaque sous-vue n'a pas été inspectée ligne par ligne.
5. **Usages de composants non comptés exhaustivement** : par exemple les usages de `EnglobedGlassSurface` ou `MediaButtonStyle` n'ont pas été quantifiés précisément.
6. **Documentation datée** : la documentation de validation s'arrête à R13 ; les commits récents (`3705e9b` à `e8a64b4`, correctifs de build et d'UI) ne sont couverts par aucun document de validation.

## 10. Synthèse

### Points forts

- **Architecture en packages claire** avec séparation nette des responsabilités (StremioKit, IPTVKit, YouTubeKit, etc.).
- **Navigation sidebar système** (`TabView(.sidebarAdaptable)`) conforme aux HIG tvOS, avec conservation de l'état par onglet.
- **Performance IPTV documentée et outillée** : fenêtrage UI, index O(1), SWR disque, SQLite, anti-ban, parse M3U en flux.
- **Données locales YouTube/Music robustes** : schéma 9 avec migrations, copie de secours UserDefaults, export/import QR borné et validé.
- **Localisation rigoureuse** : 364 clés / 15 catalogues, parité vérifiable par script.
- **Nouveau Design System `EnglobedTheme.Design` bien fondé** : police système (Dynamic Type), focus blanc, `glassEffect` avec replis, jetons alignés sur T1–T25. 332 appels `Design.font` montrent une migration largement avancée.
- **Composants nouveaux de qualité** : `MediaCard`, `ListRow`, `SectionPills`, `PrimaryPlayButton`, `CircleGlassButton` avec previews par état et accessibilité (labels VoiceOver, traits de sélection).
- **Réduction significative de la dette** depuis R1 : 22 → 7 ButtonStyles, 279 → 35 appels `Theme.font`, 124 → 0 appels `MediaTheme.font`.

### Points faibles

- **Trois design systems coexistent toujours** (Theme/Inter, MediaTheme, Design/système) — l'objectif « un seul design system » du prompt de refonte n'est pas atteint.
- **Trois systèmes de focus incompatibles** dont deux avec anneau violet contraire à la cible T7.
- **Composants dupliqués** : 3 vues d'états de contenu, 4 systèmes de skeletons, 2 systèmes de verre, 4 vues d'états vide/erreur.
- **Double chemin legacy/roadmap YouTube** (46 occurrences) non résolu.
- **Aucune validation CI/device documentée** pour les commits récents ; la majorité des lots R2–R13 sont documentés comme « non compilés, non testés, non recettés ».
- **Fichiers > 500 lignes** et code mort (RailEntry/TopTab) non nettoyés (R11 non réalisé).
- **Inter en `fixedSize`** toujours en service sur 35 appels, ignorant Dynamic Type.
