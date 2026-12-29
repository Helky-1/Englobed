# EnglobeD — Inventaire des écrans

- **Date** : 29 décembre 2026
- **Commit** : `e8a64b482f2e2568569c0e9799d6c465befcf3ff` (branche `main`)
- **Méthode** : inventaire statique à partir de l'arborescence `TV/Sources`, des routes (`NavigationRoutes.swift`), de la sidebar (`Shell.swift` / `MainViewContent.swift`) et de la lecture des fichiers principaux. « État d'audit » indique le niveau d'inspection : **Lu** (fichier lu en tout ou partie), **Inventorié** (présence et rôle identifiés sans lecture complète).
- **Révision YouTube du 29 décembre 2026** : lignes Y1–Y10, Y15 et R8 mises à jour sur la base `7eca4f4` puis dans la révision de convergence. Les autres lignes décrivent toujours le commit historique ci-dessus. Aucune compilation ni recette device.

---

## Shell et navigation transverse

| # | Écran | Univers | Fichier principal | Composants importants | Store / source de données | Parcours d'accès | État | Problèmes identifiés |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| S1 | Navigation principale (sidebar) | Shell | `MainViewContent.swift`, `Shell.swift` | `TabView(.sidebarAdaptable)`, `NavigationStack` par place, `MusicMiniPlayerView` en `safeAreaInset` | `Preferences`, `ShellStateRestore`, `MusicPlaybackSession` | Démarrage app ; sidebar Siri Remote | Lu | Code mort `RailEntry`/`TopTab` (ancien rail violet) non supprimé ; `preventAccidentalExit = true` par défaut |
| S2 | Confirmation de sortie (double Retour) | Shell | `MainViewContent.swift` (overlay `exitArmed`), `Shell.swift` (`exitAction`) | Overlay texte + `SoftPillStyle` | `@State exitArmed` | Retour sur l'accueil | Lu | Utilise `Theme.font` (Inter) et `SoftPillStyle` (ancien DS) dans un shell par ailleurs migré |
| S3 | Notice de deep link | Shell | `MainViewContent.swift` (overlay `deepLinkNotice`) | Overlay centré + `SoftPillStyle` | Notification `DeepLink.opened` | Ouverture d'un lien profond | Lu | Même constat DS que S2 |
| S4 | Mini-lecteur Music | Shell / Music | `MusicMiniPlayerView.swift`, `MusicMiniPlayerOverlay.swift` | Capsule, `regularMaterial` direct | `MusicPlaybackSession` | Persistant si session Music active | Inventorié | `.regularMaterial` en contournement du DS (`englobedGlass`) — B2 |
| S5 | Recherche globale | Transverse | `SearchView.swift`, `SearchView+Results.swift` | `.searchable` système, `SearchResultsGrid` | Session Stremio, `IPTVStore.shared`, `TwitchService.shared` | Sidebar → Recherche | Lu | Mélange de sources (Stremio/IPTV/Twitch) ; prefetch logos IPTV |
| S6 | Routes de navigation | Transverse | `NavigationRoutes.swift` | `Route.item`, `Route.catalog`, `Route.musicCollection`, `Route.musicQueue` | `NavigationPath` par place | Interne | Lu | `pagePadding()` no-op, `edgeToEdge()` = `scrollClipDisabled()` (noms trompeurs) |

## Stremio

| # | Écran | Fichier principal | Composants importants | Store / source | Parcours | État | Problèmes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| ST1 | Accueil (sans hero) | `Home.swift`, `Home+Stack.swift`, `HomeRow.swift`, `Home+WideRow.swift`, `Home+LiveRow.swift` | `EnglobedContentStateView`, `HomeRowsStack`, `RailFocusMemory` | `HomeStore`, `Session` (Stremio) | Sidebar → Accueil | Lu (Home.swift) | Skeleton custom (`HomeCatalogSkeletonList`) ; `.edgeToEdge()` |
| ST2 | Découvrir | `DiscoverView.swift`, `DiscoverView+Filters.swift` | `SectionPills`, grilles | `Session` | Sidebar → Découvrir | Inventorié | — |
| ST3 | Catalogue / « Tout voir » | `CatalogBrowseView.swift`, `SeeAllCatalogCard.swift` | Grille paginée (`skip`) | Addons Stremio | Accueil → rail → Voir tout | Inventorié | — |
| ST4 | Fiche détail (film/série) | `DetailView.swift`, `DetailView+Header.swift`, `DetailView+Sections.swift`, `DetailView+Load.swift`, `DetailView+Library.swift` | `HeroHeader`, `EpisodeRail`, `EpisodeCard`, `PersonCard`, `ItemBackdrop` | `Session`, TMDB | Accueil/recherche → carte | Lu (DetailView.swift partiel) | Garde de génération `loadGeneration` (bonne pratique) ; focus épisode après lecture (`pendingEpisodeFocus`) |
| ST5 | Choix de version (streams) | `Versions.swift`, `VersionsView+UI.swift`, `VersionRow.swift`, `VersionRowView.swift` | Panneau droit, `ListRow` | Addons Stremio | Fiche → Lecture | Inventorié | R1 signalait 600 lignes ; état actuel non revérifié ligne par ligne |
| ST6 | Favoris / Bibliothèque | `FavouritesView.swift`, `SortFilterBar.swift` | Grille, filtres | `StremioLibraryBridge` | Sidebar → Accueil → Bibliothèque | Inventorié | — |
| ST7 | Connexion Stremio (QR) | `StremioSignInView.swift` | QR code, `LocalPairingServer` | `LocalPairingServer` | Réglages → Compte | Inventorié | — |
| ST8 | Calendrier / Next up | Intégré à `Home+Stack.swift` | Rails dédiés | `HomeStore` | Accueil | Inventorié | — |

## YouTube

| # | Écran | Fichier principal | Composants importants | Store / source | Parcours | État | Problèmes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Y1 | Navigateur YouTube (conteneur) | `YouTubeBrowserView.swift` | `.searchable` conditionnel, `fullScreenCover` detail/collection, `youTubeItemMenu` | `YouTubeStore`, `YouTubeLocalDataCenter` | Sidebar → Vidéos | Lu | Présentation unique dans la révision de convergence ; compilation et recette requises |
| Y2 | Accueil YouTube | `YouTubeRoadmapHomeView.swift`, `YouTubeResumeHeroView.swift`, `YouTubeHeroView.swift`, `YouTubeRelatedHistorySectionView.swift`, `YouTubeWatchLaterSectionView.swift` | Hero de reprise conditionnel, View history même sans reprise, rails Related/Watch Later | `YouTubeStore`, `YouTubeLocalDataCenter` | Vidéos → Accueil | Lu | Ordre des rails, états vides et focus à recetter |
| Y3 | Navigation interne YouTube | `YouTubeHomeNavigationView.swift`, `YouTubeBrowserSection.swift` | `SectionPills` (Accueil/Abonnements/Explorer/Bibliothèque/Recherche) | `YouTubeStore.section` | Vidéos | Lu | `YouTubeTab.swift` et `YouTubeSectionPicker.swift` sans chemin actif trouvé ; audit mort séparé |
| Y4 | Abonnements | `YouTubeSubscriptionsPageView.swift`, `YouTubeSubscriptionsSectionView.swift`, `YouTubeSubscriptionsFeedStore.swift`, `YouTubeSubscriptionsRemoteView.swift` | Rails de nouveautés, cartes chaîne optionnelles | `YouTubeLocalDataCenter` (abonnements locaux) | Vidéos → Abonnements | Lu | Mode invité : abonnements locaux uniquement ; états et focus à recetter |
| Y5 | Explorer | `YouTubeExplorePicker.swift`, `YouTubeExploreCategory+Title.swift`, `YouTubeDiscoveryGrid.swift` | Catégories, grille unifiée à quatre colonnes | `YouTubeStore` | Vidéos → Explorer | Lu | Explore = recherches catégorielles + fallback Popular (pas de `FEtrending`) |
| Y6 | Bibliothèque YouTube | `YouTubeLocalHomeView.swift`, `YouTubeResumeSectionView.swift`, `YouTubeHistoryView.swift`, `YouTubeWatchLaterSectionView.swift`, `YouTubeSubscriptionsSectionView.swift` | Resume, Historique, Watch Later et abonnements avec cartes chaîne | `YouTubeLocalDataCenter` | Vidéos → Bibliothèque | Lu | Responsabilité distincte de Home conservée ; sections vides et focus à recetter |
| Y7 | Recherche YouTube | `YouTubeBrowserView.swift` (`.searchable`), `YouTubeSearchAuxiliaryView.swift`, `YouTubeSearchFiltersView.swift`, `YouTubeSearchFilter+Title.swift` | Suggestions, historique, filtres | `YouTubeStore`, `YouTubeLocalDataCenter` | Vidéos → Recherche | Lu | `YouTubeSearchBar.swift` sans instanciation trouvée ; audit mort séparé |
| Y8 | Fiche vidéo YouTube | `YouTubeDetailView.swift`, `YouTubeRoadmapDetailContent.swift`, `YouTubeDescriptionView.swift`, `YouTubeDetails.swift` | `HeroHeader`, actions, description, Up next | `YouTubeDetails`, `YouTubeUpNext`, données locales | Carte vidéo → info | Lu | Présenté en `fullScreenCover` ; actions et focus à recetter |
| Y9 | Collection YouTube (chaîne/playlist) | `YouTubeCollectionView.swift` (325 lignes dans la révision de convergence) | `HeroHeader`, Play all, Follow, rows paginés | Fetch de collection, `YouTubeLocalDataCenter`, reachability | Carte collection ou Open channel externe | Lu | Routes externes, pagination, menus et focus à recetter |
| Y10 | Menu contextuel YouTube | `YouTubeItemMenuModifier.swift`, `YouTubeItemMenuView.swift`, `DesignSystem/OptionsPanel.swift` | PressHold, `fullScreenCover`, `OptionsPanel`/`ListRow`, `onExitCommand` | — | Appui long sur carte | Lu | Modifier unifié ; plus de `.sheet` dans ce parcours, focus device encore ouvert (TVOS-03) |
| Y11 | File Up next (lecteur) | `YouTubePlayerUpNextRail.swift`, `YouTubeUpNext.swift`, `YouTubeQueueCommand.swift`, `YouTubePlayChoice.swift` | Rail horizontal, Play next/Add to queue | `YouTubeStore` | Lecteur YouTube | Inventorié | — |
| Y12 | SponsorBlock | `YouTubeSponsorBlock.swift`, `PlayerScreen+Skip.swift` | Bouton de saut manuel, skip auto | `SponsorBlockSettings` (Preferences) | Lecteur YouTube | Inventorié | 8 catégories Off/Manual/Automatic ; DeArrow bloqué R4 |
| Y13 | Diagnostic YouTube | `YouTubeDiagnosticPanel.swift`, `YouTubeDiagnosticQRCode.swift`, `YouTubeDiagnosticsStore.swift` | Panneau, QR | `YouTubeDiagnosticsStore` | Réglages → YouTube | Inventorié | — |
| Y14 | Transfert de données local | `YouTubeLocalDataTransferPanel.swift`, `YouTubeLocalDataTransferSettings.swift`, `LocalPairingServer+YouTubeData.swift` | Export/import QR (1 Mio max) | `YouTubeLocalDataCenter` | Réglages → Données | Inventorié | — |
| Y15 | Ancien navigateur Legacy | Aucun fichier ou réglage correspondant trouvé | `YouTubeLegacyBrowserView` et « Legacy YouTube navigation » absents | Sans objet | Sans objet | Obsolète corrigé | Ne pas confondre avec `YouTubeLegacySettingsReader.swift`, réservé aux migrations locales |

## YouTube Music

| # | Écran | Fichier principal | Composants importants | Store / source | Parcours | État | Problèmes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| M1 | Accueil Music | `MusicView.swift`, `MusicView+Shelves.swift`, `MusicHomeHeaderView.swift` | `MusicShelfRow`, `SectionPills`, reprise/quick picks | `MusicStore`, `YouTubeLocalDataCenter` | Sidebar → Musique | Lu | En-tête unique avec gate legacy (`MusicHomeHeaderView`) |
| M2 | Explorer Music | `MusicView.swift` (`exploreContent`), `MoodGrid` | Moods & genres, new releases, charts | `MusicStore` | Musique → Explorer | Lu (dans MusicView) | — |
| M3 | Recherche Music | `MusicView.swift` (`searchContent`) | `TextField` maison (pas `.searchable`), `SectionPills` de filtres | `MusicStore` | Musique → Recherche | Lu | `TextField` avec `.textFieldStyle(.automatic)` au lieu du champ système `.searchable` utilisé par YouTube — incohérence transverse |
| M4 | Bibliothèque Music | `MusicLibraryView.swift`, `MusicSavedCollectionsSectionView.swift`, `MusicFavoritesStore.swift`, `MusicPlaylistsStore.swift` | Rails albums/playlists/artistes enregistrés, favoris, playlists locales | `YouTubeLocalDataCenter`, stores dédiés | Musique → Bibliothèque | Inventorié | — |
| M5 | Collection Music (album/playlist/artiste/mix) | `MusicCollectionView.swift`, `MusicCollectionHeaderView.swift` | En-tête (pochette, auteur, durée), pistes numérotées, `ListRow` | `MusicStore` | Carte collection | Inventorié | — |
| M6 | File de lecture | `MusicQueueView.swift`, `MusicQueueContentView.swift`, `MusicQueueRowView.swift`, `MusicQueueSectionView.swift`, `MusicQueueStore.swift` | Sections, réordonnancement, focus | `MusicPlaybackSession`, `MusicQueueStore` | En-tête / mini-lecteur / Now Playing → File | Inventorié | Restauration du focus à la fermeture (origin tracké) |
| M7 | Now Playing (En lecture) | `MusicNowPlayingView.swift`, `MusicNowPlayingContentView.swift`, `MusicNowPlayingTransportView.swift`, `MusicNowPlayingOptionsView.swift`, `MusicNowPlayingStateView.swift` | Pochette, paroles, `TransportBar`, options | `MusicPlaybackSession` | Mini-lecteur → En lecture | Inventorié | `.regularMaterial` direct dans `MusicNowPlayingTransportView.swift:78` — B2 ; gate « Legacy Now Playing » |
| M8 | Paroles | `MusicLyricsView.swift`, `MusicRoadmapLyricsView.swift`, `MusicRoadmapLyricsPanelView.swift`, `PlayerScreen+Lyrics.swift` | LrcLib, recherche manuelle, offset | `YouTubeMusicKit` (LrcLib) | Now Playing | Inventorié | Double implémentation `MusicLyricsView` / `MusicRoadmapLyricsView` |
| M9 | Statistiques Music | `MusicStatisticsView.swift`, `MusicStatisticsClearPanel.swift` | Top titles/artists, mixes | Historique local + favoris (dérivé) | Bibliothèque Music | Inventorié | Branche LOT 11 — présence sur `main` à confirmer (documentation indique branche séparée) |
| M10 | Sélecteur de playlist | `MusicPlaylistPickerView.swift` | `fullScreenCover` | `MusicPlaylistsStore` | Menu titre → Add to playlist | Inventorié | — |
| M11 | Menu titre Music | `MusicSongMenu.swift`, `MusicSongMenuController.swift`, `MusicSongMenuModifier.swift`, `MusicSongMenuRowStyle.swift` | Play next / Add to queue / View artist | `MusicPlaybackSession` | Appui long sur titre | Inventorié | — |
| M12 | Chooser Music | `MusicChooserPanel.swift` | Panneau de choix | — | Lecture depuis certains contextes | Inventorié | — |

## IPTV / Live TV

| # | Écran | Fichier principal | Composants importants | Store / source | Parcours | État | Problèmes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| I1 | Accueil Direct | `LiveTV.swift`, `LiveTV+Rows.swift`, `LiveTV+Grid.swift` | `LiveTVHeaderBar`, `LiveTVCategoryRail`, `LiveTVChannelGrid`, fenêtrage `LiveTVChannelUIWindow` | `IPTVStore.shared` | Sidebar → Direct | Lu (LiveTV.swift) | Catalogue à la demande (pas de preload) — bon point ; `.equatable()` sur panels lourds |
| I2 | Guide EPG | `LiveTV+Guide.swift`, `LiveTV+GuideChannels.swift`, `LiveTV+GuideDetail.swift`, `GuideUIKitChannelList.swift`, `GuideUIKitRowCell.swift` (480 l.), `GuideUIKitHeaderReusableView.swift`, `GuideUIKitTheme.swift`, `GuideUIKitChannelListController.swift`, `GuideUIKitChannelListModel.swift` | `UICollectionView` (guide massif), repli SwiftUI | `IPTVStore` (EPG fenêtré), `LiveEPGPrefetchController` | Direct → bascule Guide | Inventorié | Structure UIKit à conserver (décision documentée) ; `GuideUIKitRowCell.swift` proche de 500 lignes |
| I3 | Fiche programme | `LiveTV+GuideDetail.swift` | Détails programme EPG | `IPTVStore` | Guide → programme | Inventorié | — |
| I4 | Bandeau de zapping | `ZapBanner.swift`, `ZapBanner+Layout.swift`, `ZapBanner+Previews.swift` | Verre, numéro/logo/chaîne/programme/progression | `IPTVStore`, player | Lecteur live → zap | Inventorié | Disparition automatique à recetter (R8) |
| I5 | Navigateur de chaînes (lecteur) | `PlayerChannelBrowser.swift` (435 l.), `PlayerChannelBrowser+Row.swift` | Liste dans le lecteur live | `IPTVStore` | Lecteur live → navigateur | Inventorié | R1 signalait `.ultraThinMaterial` ligne 124 — à revérifier |
| I6 | Pairing IPTV | `LiveTV.swift` (`pairingIPTV` fullScreenCover), `IPTVSettings.swift`, `SettingsView+IPTV.swift` | Formulaire QR Xtream/M3U | `LocalPairingServer`, `IPTVProviderStore` | Direct (non configuré) / Réglages | Lu (dans LiveTV.swift) | `fullScreenCover` avec fond semi-transparent maison |
| I7 | États provider IPTV | `IPTVStore.swift`, `IPTVStore+Catalog.swift`, `IPTVStore+EPG.swift`, `IPTVStore+Playback.swift` (491 l.), `IPTVStore+Providers.swift` | Multi-provider, anti-ban, SWR | `IPTVKit` | Transverse | Inventorié | `IPTVStore+Playback.swift` à 491 lignes (proche limite W4) |

**Fonctionnalités IPTV non présentes** (conformes au périmètre documenté) : favoris IPTV, catch-up/replay, VOD/séries Xtream, rappels.

## Twitch

| # | Écran | Fichier principal | Composants importants | Store / source | Parcours | État | Problèmes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| T1 | Accueil Twitch | `TwitchLiveView.swift` | Following/Recommended/Trending/Categories, `TwitchCard`, états | `TwitchService.shared` (Helix) | Sidebar → Twitch | Lu (partiel) | Soft refresh 60 s ; notification `twitchBrowseBecameVisible` |
| T2 | Liaison Twitch (Device Flow) | `TwitchLinkView.swift` | QR + code, `fullScreenCover` | `TwitchTokenManager` | Twitch non lié → Connect | Inventorié | — |
| T3 | Chat Twitch | `TwitchChatOverlay.swift` | Colonne chat IRC | `TwitchKit` (IRC) | Lecteur Twitch | Inventorié | R1 : lisibilité 19,5/21 pt < 23 pt minimum (T4) — à revérifier post-R9 |
| T4 | Overlay publicitaire Twitch | `TwitchAdBlockOverlay.swift` | Overlay anti-pub | `TwitchKit` | Lecteur Twitch | Inventorié | — |
| T5 | Chargement Twitch | `TwitchLoadingView.swift` | Skeleton/état | — | Twitch | Inventorié | — |
| T6 | Bridge Twitch | `TwitchItemBridge.swift` | Conversion `Item` | `TwitchKit` | Transverse | Inventorié | Fichier sous contrainte « ne pas toucher » (CLAUDE.md) |

## Lecteur (AetherEngine)

| # | Écran | Fichier principal | Composants importants | Store / source | Parcours | État | Problèmes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P1 | Lecteur plein écran | `PlayerScreen.swift`, `PlayerScreen+Chrome.swift` (454 l.), `PlayerScreen+Controls.swift`, `PlayerScreen+Lifecycle.swift` (488 l.), `PlayerScreen+Gestures.swift` | `PlayerChrome`, commandes rondes, barre de progression, panneaux | `PlayerModel`, AetherEngine | Toute lecture | Lu (PlayerScreen.swift partiel) | Fichiers multiples proches de 500 lignes |
| P2 | Cycle de vie player | `PlayerView.swift` (469 l.), `PlayerView+Lifecycle.swift` (**690 l.**), `PlayerView+PlaybackPhase.swift` | Moteur AetherEngine, phases | AetherEngine | Transverse | Inventorié | **B3** : `PlayerView+Lifecycle.swift` = 690 lignes (> 500, W4) |
| P3 | Panneaux lecteur | `PlayerScreen+Panels.swift` (490 l.), `PlayerScreen+Overlays.swift` | Chapitres, Up next, Infos, sous-titres, audio | `PlayerModel` | Lecteur → pilules | Inventorié | 490 lignes (proche limite) |
| P4 | Skip (IntroDB / SponsorBlock) | `PlayerScreen+Skip.swift`, `PlayerScreen+SkipBadge.swift`, `PlayerView+Skip.swift` (462 l.), `IntroDB.swift` | Bouton de saut, badge | IntroDB, SponsorBlock | Lecteur | Inventorié | — |
| P5 | Live / DVR | `PlayerView+Live.swift`, `LivePlaybackBar.swift`, `PlayerLiveState.swift`, `YouTubeDVRTrack.swift`, `YouTubeDVRTimeLabel.swift`, `PlayerView+YouTubeDVR.swift` | Barre live, DVR YouTube | `PlayerModel` | Lecteur live/DVR | Inventorié | — |
| P6 | YouTube player | `PlayerView+YouTube.swift`, `PlayerScreen+YouTubePlayback.swift`, `PlayerScreen+YouTubeInfo.swift`, `PlayerScreen+YouTubeQuality.swift`, `PlayerScreen+YouTubePreferences.swift`, `PlayerView+YouTubeQueue.swift`, `PlayerView+YouTubeChannel.swift`, `PlayerView+YouTubeLiveCaptions.swift`, `YouTubeReturnToLiveButton.swift` | Qualité, vitesse, file, DVR, captions | `YouTubeKit`, `PlayerModel` | Lecteur YouTube | Inventorié | Nombreux fichiers spécialisés — dette de dispersion |
| P7 | Twitch player | `PlayerView+Twitch.swift` | Habillage Twitch | `PlayerModel` | Lecteur Twitch | Inventorié | — |
| P8 | Anime / upscaling | `PlayerView+Anime.swift`, `PlayerAnimeControl.swift`, `Preferences+Anime.swift` | Anime4K optionnel | Preferences | Lecteur | Inventorié | — |
| P9 | Attente / erreurs | `PlayerWaitingOverlay.swift`, `PlayerDelayedContent.swift`, `PlayerSupport.swift` | Overlay d'attente, cartes d'échec | `PlayerModel` | Lecteur | Inventorié | R1 T16 : spinner immédiat sans seuil 2 s — à revérifier post-R7 |
| P10 | Scrub / gestes | `PlayerView+Scrub.swift`, `SwipeScrub.swift`, `PressHold.swift` | Gestes personnalisés | — | Lecteur | Inventorié | R1 T13 : gestes maison à arbitrer — décision non documentée comme prise |
| P11 | Flux de lecture | `PlayFlow.swift` (483 l.), `PlayRequest.swift`, `PlayRequest+YouTube.swift`, `PlaybackModels.swift`, `StreamTriage.swift`, `VersionRow.swift` | `fullScreenCover` player, choix de version | `Session`, stores | Transverse | Inventorié | 483 lignes (proche limite) |
| P12 | Sous-titres | `Shared/SubtitleOverlayView.swift`, `Tracks.swift` | Overlay sous-titres | Addons Stremio | Lecteur | Inventorié | — |

## Réglages

| # | Écran | Fichier principal | Composants | Source | Parcours | État | Problèmes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| R1 | Conteneur Réglages | `Settings.swift`, `SettingsPage.swift`, `SettingsChrome.swift`, `SettingsPanel.swift`, `SettingsPresentation.swift`, `SettingsScrim.swift`, `SettingsSectionHeader.swift`, `SettingsChooserPanel.swift` | 2 colonnes : tabs (400 pt) + `List(.grouped)` | `Preferences` | Sidebar → Réglages | Lu (partiel) | Changement de page au clic (`.id(page)`) ; `List` système — conforme R10 |
| R2 | Page Playback | `SettingsView+Playback.swift` | `ListRow` | Preferences | Réglages | Inventorié | — |
| R3 | Page Audio | `SettingsView+Audio.swift` | `ListRow` | Preferences | Réglages | Inventorié | — |
| R4 | Page Sous-titres | `SettingsView+Subtitles.swift` | `ListRow` | Preferences | Réglages | Inventorié | — |
| R5 | Page Interface | `SettingsView+Interface.swift` | `ListRow` | Preferences | Réglages | Inventorié | Réglage Rail/Top bar « visible sans effet » depuis R3 (validation.md) — dette produit |
| R6 | Page Addons | `SettingsView+Addons.swift`, `AddonLocalPrefs.swift` | Ordre/activation addons | Session Stremio | Réglages | Inventorié | R1 signalait 4 `.buttonStyle(.plain)` — à revérifier |
| R7 | Page IPTV | `SettingsView+IPTV.swift`, `IPTVSettings.swift`, `TMDBSettings.swift` | Providers Xtream/M3U, TMDB | `IPTVProviderStore`, Keychain | Réglages | Inventorié | — |
| R8 | Page YouTube | `SettingsView+YouTube.swift` | Lecture, SponsorBlock, filtres de contenu, historique et diagnostic ; aucun réglage de présentation Legacy | Preferences, snapshot | Réglages | Lu | — |
| R9 | Page YouTube Music | `SettingsView+YouTubeMusic.swift` | Legacy Now Playing/header, radio, prefetch | Preferences | Réglages | Inventorié | — |
| R10 | Page Compte | `SettingsView+Account.swift` | Connexion Stremio, Twitch, invité | Session | Réglages / Sidebar → You | Inventorié | — |
| R11 | Page Données | `SettingsView+Data.swift` | Export/import, reset, caches | `YouTubeLocalDataCenter` | Réglages | Inventorié | — |
| R12 | Page À propos | `SettingsView+About.swift` | Version, update check, licences | `UpdateCheck` | Réglages | Inventorié | — |
| R13 | Lignes de réglages | `SettingsView+Rows.swift`, `SettingsQRCodeView.swift` | Rows communes, QR | — | Transverse | Inventorié | — |
| R14 | Aide Settings | `SettingsHelpModel` (EnglobeDCore), panneau dans `Settings.swift` | Panneau d'aide contextuelle | EnglobeDCore | Réglages | Inventorié | — |

## Top Shelf

| # | Écran | Fichier | État | Problèmes |
| --- | --- | --- | --- | --- |
| TS1 | Top Shelf | `TV/TopShelf/ContentProvider.swift` | Inventorié | R1 : action principale à arbitrer (fiche ou lecture directe) — arbitrage non documenté comme tranché |

## Écrans DEBUG

| # | Écran | Fichier | État | Problèmes |
| --- | --- | --- | --- | --- |
| D1 | Démo Design System | `RefonteDemoView.swift`, `RefonteDemoData.swift` | Inventorié | Second `WindowGroup` `#if DEBUG` uniquement — conforme R2 |

---

## Légende "Problèmes identifiés"

Les identifiants B1–B8 renvoient au backlog (`englobed-issue-backlog.md`). Les mentions « R1 » / « R5 » / « R8 » renvoient aux constats des audits de refonte précédents, dont la résolution effective n'a pas été revérifiée exhaustivement dans cet audit.
