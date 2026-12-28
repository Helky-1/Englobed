# Refonte R1 — rattachement des fichiers aux lots

Base : `main` `bf3ab6f`, analyse statique du 28/12/2026. **320 fichiers** sous `TV/Sources` et `TV/TopShelf` : 191 UI/extensions UI et 129 supports logiques. Tous sont rattachés à un lot ; les supports sont inclus pour éviter tout angle mort, sans leur demander de changement graphique.

Colonnes mesures : `T/M` = appels `Theme.font` / `MediaTheme.font` ; `<23` = occurrences de texte sous 23 pt ; `Icônes` = total / hors cible 30–34 pt ; `RGB` = couleurs RGB/hex explicites ; `Lay.` = occurrences lexicales de métriques de layout. Zéro ne signifie pas « conforme », seulement « non détecté par ce filtre ».

| Lot | Fichiers |
| --- | ---: |
| R2 | 37 |
| R3 | 9 |
| R4 | 40 |
| R5 | 59 |
| R6 | 56 |
| R7 | 51 |
| R8 | 26 |
| R9 | 6 |
| R10 | 33 |
| R11 | 3 |

| Fichier | Nature | Lot | Lots associés / note | Lignes | T/M | <23 | Icônes | RGB | Lay. |
| --- | --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `AddonLocalPrefs.swift` | support | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 70 | 0/0 | 0 | 0/0 | 0 | 0 |
| `ArtURL.swift` | support | R2 | R3–R10 ; Composant/support transverse | 42 | 0/0 | 0 | 0/0 | 0 | 0 |
| `ArtWash.swift` | UI | R2 | R3–R10 ; Composant/support transverse | 201 | 0/0 | 0 | 0/0 | 0 | 3 |
| `CardPreview.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 176 | 1/0 | 1 | 0/0 | 0 | 4 |
| `CatalogBrowseView.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 68 | 0/0 | 0 | 0/0 | 0 | 0 |
| `ChannelLogo.swift` | UI | R2 | R3–R10 ; Composant/support transverse | 39 | 0/0 | 0 | 0/0 | 1 | 5 |
| `ChannelNowTileSnapshot.swift` | support | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 28 | 0/0 | 0 | 0/0 | 0 | 0 |
| `ContentState.swift` | UI | R2 | R3–R10 ; Composant/support transverse | 352 | 2/0 | 0 | 0/0 | 0 | 25 |
| `DesignSystem/EnglobedColorTokens.swift` | support | R2 | R4–R10 selon composant ; Socle DesignSystem | 19 | 0/0 | 0 | 0/0 | 0 | 0 |
| `DesignSystem/EnglobedFocusKind.swift` | support | R2 | R4–R10 selon composant ; Socle DesignSystem | 21 | 0/0 | 0 | 0/0 | 0 | 0 |
| `DesignSystem/EnglobedFocusStyle.swift` | UI | R2 | R4–R10 selon composant ; Socle DesignSystem | 29 | 0/0 | 0 | 0/0 | 0 | 0 |
| `DesignSystem/EnglobedGlassSurface.swift` | UI | R2 | R4–R10 selon composant ; Socle DesignSystem | 35 | 0/0 | 0 | 0/0 | 0 | 0 |
| `DesignSystem/EnglobedMetrics.swift` | support | R2 | R4–R10 selon composant ; Socle DesignSystem | 23 | 0/0 | 0 | 0/0 | 0 | 0 |
| `DesignSystem/EnglobedRailBackground.swift` | UI | R2 | R4–R10 selon composant ; Socle DesignSystem | 25 | 0/0 | 0 | 0/0 | 0 | 0 |
| `DesignSystem/EnglobedTheme.swift` | support | R2 | R4–R10 selon composant ; Socle DesignSystem | 143 | 0/0 | 0 | 0/0 | 14 | 0 |
| `DesignSystem/EnglobedTypography.swift` | support | R2 | R4–R10 selon composant ; Socle DesignSystem | 33 | 0/0 | 0 | 0/0 | 0 | 0 |
| `DesignSystem/MediaButtonStyle.swift` | UI | R2 | R4–R10 selon composant ; Socle DesignSystem | 68 | 0/1 | 0 | 0/0 | 0 | 5 |
| `DesignSystem/MediaCardStyle.swift` | UI | R2 | R4–R10 selon composant ; Socle DesignSystem | 14 | 0/0 | 0 | 0/0 | 0 | 1 |
| `DesignSystem/MediaContentStateView.swift` | UI | R2 | R4–R10 selon composant ; Socle DesignSystem | 58 | 0/0 | 0 | 0/0 | 0 | 0 |
| `DesignSystem/MediaEmptyStateView.swift` | UI | R2 | R4–R10 selon composant ; Socle DesignSystem | 31 | 0/2 | 0 | 1/1 | 0 | 4 |
| `DesignSystem/MediaErrorView.swift` | UI | R2 | R4–R10 selon composant ; Socle DesignSystem | 32 | 0/1 | 0 | 0/0 | 0 | 4 |
| `DesignSystem/MediaFocusStyle.swift` | UI | R2 | R4–R10 selon composant ; Socle DesignSystem | 62 | 0/0 | 0 | 0/0 | 0 | 8 |
| `DesignSystem/MediaLoadingView.swift` | UI | R2 | R4–R10 selon composant ; Socle DesignSystem | 82 | 0/0 | 0 | 0/0 | 0 | 23 |
| `DesignSystem/MediaMenuRowStyle.swift` | UI | R2 | R4–R10 selon composant ; Socle DesignSystem | 28 | 0/1 | 0 | 0/0 | 0 | 4 |
| `DesignSystem/MediaNoticeView.swift` | UI | R2 | R4–R10 selon composant ; Socle DesignSystem | 30 | 0/1 | 0 | 0/0 | 0 | 7 |
| `DesignSystem/MediaRowStyle.swift` | UI | R2 | R4–R10 selon composant ; Socle DesignSystem | 21 | 0/0 | 0 | 0/0 | 0 | 2 |
| `DesignSystem/MediaTextFieldStyle.swift` | UI | R2 | R4–R10 selon composant ; Socle DesignSystem | 31 | 0/1 | 0 | 0/0 | 0 | 5 |
| `DesignSystem/MediaTheme.swift` | support | R2 | R4–R10 selon composant ; Socle DesignSystem | 87 | 0/0 | 0 | 0/0 | 6 | 0 |
| `DetailSheetCache.swift` | support | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 27 | 0/0 | 0 | 0/0 | 0 | 0 |
| `DetailView+Header.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 234 | 5/0 | 2 | 0/0 | 0 | 31 |
| `DetailView+Library.swift` | support | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 208 | 0/0 | 0 | 0/0 | 0 | 0 |
| `DetailView+Load.swift` | support | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 431 | 0/0 | 0 | 0/0 | 0 | 0 |
| `DetailView+Sections.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 136 | 1/0 | 0 | 0/0 | 0 | 8 |
| `DetailView.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 246 | 0/0 | 0 | 0/0 | 0 | 7 |
| `DiscoverView.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 416 | 2/0 | 0 | 0/0 | 0 | 10 |
| `EpisodeCard.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 99 | 4/0 | 3 | 1/1 | 0 | 14 |
| `EpisodeRail.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 58 | 0/0 | 0 | 0/0 | 0 | 2 |
| `FavouritesView.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 57 | 0/0 | 0 | 0/0 | 0 | 0 |
| `GuestMainView.swift` | UI | R3 | R2, R10 pour TVApp/GuestMainView ; Shell, routes ou état de navigation | 92 | 1/0 | 0 | 0/0 | 1 | 9 |
| `GuideChannelPageCache.swift` | support | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 66 | 0/0 | 0 | 0/0 | 0 | 0 |
| `GuideUIKitChannelListController.swift` | UI | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 381 | 0/0 | 0 | 0/0 | 0 | 7 |
| `GuideUIKitChannelListModel.swift` | support | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 27 | 0/0 | 0 | 0/0 | 0 | 0 |
| `GuideUIKitChannelList.swift` | UI | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 86 | 0/0 | 0 | 0/0 | 0 | 8 |
| `GuideUIKitHeaderReusableView.swift` | UI | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 230 | 0/0 | 2 | 0/0 | 3 | 14 |
| `GuideUIKitRowCell.swift` | UI | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 420 | 0/0 | 3 | 0/0 | 7 | 26 |
| `Home+LiveRow.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 105 | 3/0 | 2 | 0/0 | 0 | 12 |
| `Home+Load.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 392 | 0/0 | 0 | 0/0 | 0 | 0 |
| `HomeRow.swift` | support | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 11 | 0/0 | 0 | 0/0 | 0 | 0 |
| `Home+Stack.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 85 | 0/0 | 0 | 0/0 | 0 | 3 |
| `HomeStore.swift` | support | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 141 | 0/0 | 0 | 0/0 | 0 | 0 |
| `Home.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 136 | 0/0 | 0 | 0/0 | 0 | 0 |
| `Home+WideRow.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 318 | 13/0 | 8 | 1/1 | 0 | 26 |
| `ImageCache.swift` | UI | R2 | R3–R10 ; Composant/support transverse; 507 lignes, à découper si touché | 507 | 0/0 | 0 | 0/0 | 0 | 0 |
| `IntroDB.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 162 | 0/0 | 0 | 0/0 | 0 | 0 |
| `IPTVSettings.swift` | UI | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 232 | 3/0 | 0 | 0/0 | 0 | 7 |
| `IPTVStore+Catalog.swift` | support | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 359 | 0/0 | 0 | 0/0 | 0 | 0 |
| `IPTVStore+EPG.swift` | support | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 332 | 0/0 | 0 | 0/0 | 0 | 0 |
| `IPTVStore+Playback.swift` | support | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 491 | 0/0 | 0 | 0/0 | 0 | 0 |
| `IPTVStore+Providers.swift` | support | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 437 | 0/0 | 0 | 0/0 | 0 | 0 |
| `IPTVStore.swift` | support | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 223 | 0/0 | 0 | 0/0 | 0 | 0 |
| `IPTVStreamLabels.swift` | support | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 64 | 0/0 | 0 | 0/0 | 0 | 0 |
| `ItemBackdrop.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 81 | 0/0 | 0 | 0/0 | 0 | 4 |
| `ItemMenu.swift` | UI | R2 | R4 ; ActionMenu Stremio partagé | 224 | 0/0 | 0 | 0/0 | 0 | 0 |
| `ItemRow.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 53 | 1/0 | 0 | 0/0 | 0 | 3 |
| `Language.swift` | support | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 139 | 0/0 | 0 | 0/0 | 0 | 0 |
| `LiveEPGPrefetchController.swift` | support | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 100 | 0/0 | 0 | 0/0 | 0 | 0 |
| `LivePlaybackBar.swift` | UI | R7 | R8 ; Habillage direct dans le lecteur | 125 | 6/0 | 0 | 0/0 | 0 | 9 |
| `LiveTV+Grid.swift` | UI | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 271 | 4/0 | 3 | 0/0 | 0 | 30 |
| `LiveTV+GuideChannels.swift` | UI | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 464 | 11/0 | 5 | 0/0 | 0 | 51 |
| `LiveTV+Guide.swift` | UI | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 287 | 4/0 | 0 | 0/0 | 0 | 12 |
| `LiveTV+Rows.swift` | UI | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 239 | 8/0 | 1 | 1/1 | 0 | 20 |
| `LiveTV.swift` | UI | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 269 | 0/0 | 0 | 0/0 | 1 | 9 |
| `LiveTV+Zap.swift` | support | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 304 | 0/0 | 0 | 0/0 | 0 | 6 |
| `LocalPairingServer+Support.swift` | support | R10 | R5/R6 pour transfert local ; Support pairing | 109 | 0/0 | 0 | 0/0 | 0 | 0 |
| `LocalPairingServer.swift` | support | R10 | R5/R6 pour transfert local ; Support pairing | 391 | 0/0 | 0 | 0/0 | 0 | 0 |
| `LocalPairingServer+YouTubeData.swift` | support | R10 | R5/R6 pour transfert local ; Support pairing | 267 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MainViewContent+Navigation.swift` | UI | R3 | R2, R10 pour TVApp/GuestMainView ; Shell, routes ou état de navigation | 345 | 0/0 | 0 | 0/0 | 1 | 21 |
| `MainViewContent.swift` | UI | R3 | R2, R10 pour TVApp/GuestMainView ; Shell, routes ou état de navigation | 266 | 3/0 | 0 | 0/0 | 2 | 12 |
| `MediaFormat.swift` | support | R2 | R3–R10 ; Composant/support transverse | 59 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MediaItem.swift` | support | R2 | R3–R10 ; Composant/support transverse | 275 | 0/0 | 0 | 0/0 | 0 | 0 |
| `Motion.swift` | UI | R2 | R3–R10 ; Composant/support transverse | 230 | 0/0 | 0 | 0/0 | 0 | 3 |
| `MusicCollectionView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 219 | 0/5 | 0 | 1/1 | 0 | 10 |
| `MusicErrorMessage.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 23 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicFavoritesStore.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 33 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicHomeHeaderView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback, R11 pour legacy header ; YouTube Music | 108 | 0/1 | 0 | 0/0 | 0 | 7 |
| `MusicItemBridge.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 83 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicLibraryView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 301 | 0/4 | 0 | 0/0 | 0 | 8 |
| `MusicLyricsView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 130 | 0/8 | 0 | 0/0 | 0 | 13 |
| `MusicMiniPlayerFocus.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 9 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicMiniPlayerOverlay.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 31 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicMiniPlayerView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 192 | 0/3 | 0 | 1/0 | 0 | 21 |
| `MusicNextItemPrefetcher.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 80 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicNowPlayingArtworkView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 60 | 0/3 | 0 | 1/1 | 0 | 5 |
| `MusicNowPlayingBackground.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 42 | 0/0 | 0 | 0/0 | 0 | 2 |
| `MusicNowPlayingContentView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 101 | 0/2 | 0 | 0/0 | 0 | 11 |
| `MusicNowPlayingControlsView.swift` | UI | R11 | R6 ; Interface legacy à supprimer après migration | 147 | 0/0 | 0 | 0/0 | 0 | 6 |
| `MusicNowPlayingFocus.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 15 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicNowPlayingLyricsView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 62 | 0/4 | 0 | 0/0 | 0 | 5 |
| `MusicNowPlayingNavigation.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 9 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicNowPlayingOptionsView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 116 | 0/1 | 0 | 0/0 | 0 | 5 |
| `MusicNowPlayingStateView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 51 | 0/2 | 0 | 1/1 | 0 | 5 |
| `MusicNowPlaying.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 93 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicNowPlayingTransportView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 110 | 0/0 | 0 | 0/0 | 0 | 3 |
| `MusicNowPlayingView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 188 | 0/1 | 0 | 0/0 | 0 | 4 |
| `MusicPlaybackEnvironment.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 5 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicPlaybackFormatting.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 54 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicPlaybackSession+Operations.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 338 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicPlaybackSession+Radio.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 151 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicPlaybackSession.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 298 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicPlaylistPickerView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 91 | 0/2 | 0 | 0/0 | 0 | 5 |
| `MusicPlaylistsStore.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 101 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicPreviews.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 114 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicQueueContentView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 156 | 0/0 | 0 | 0/0 | 0 | 1 |
| `MusicQueueErrorView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 28 | 0/1 | 0 | 0/0 | 0 | 4 |
| `MusicQueueFocus.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 37 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicQueueIconButton.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 17 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicQueueNavigation.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 27 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicQueuePlayback.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 21 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicQueueRowView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 101 | 0/2 | 0 | 0/0 | 0 | 10 |
| `MusicQueueScrollRequest.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 6 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicQueueSection.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 11 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicQueueSectionView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 88 | 0/1 | 0 | 0/0 | 0 | 3 |
| `MusicQueueStore.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 142 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicQueueView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 135 | 0/1 | 0 | 0/0 | 0 | 3 |
| `MusicSaveCollectionButtonView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 106 | 0/2 | 0 | 0/0 | 0 | 1 |
| `MusicSavedCollectionsSectionView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 39 | 0/1 | 0 | 0/0 | 0 | 3 |
| `MusicSleepTimerController.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 52 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicSleepTimerLabel.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 20 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicSongMenuController.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 46 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicSongMenuModifier.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 160 | 0/0 | 0 | 0/0 | 0 | 4 |
| `MusicSongMenuRowStyle.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 3 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicSongMenu.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 190 | 0/4 | 0 | 0/0 | 0 | 5 |
| `MusicStatisticsClearPanel.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 92 | 0/3 | 0 | 0/0 | 0 | 6 |
| `MusicStatisticsView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 114 | 0/2 | 0 | 0/0 | 0 | 5 |
| `MusicStore.swift` | support | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 390 | 0/0 | 0 | 0/0 | 0 | 0 |
| `MusicView+Shelves.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 310 | 0/8 | 0 | 1/1 | 0 | 33 |
| `MusicView.swift` | UI | R6 | R3 pour mini-lecteur, R7 pour playback ; YouTube Music | 346 | 0/1 | 0 | 0/0 | 0 | 12 |
| `NavigationRoutes.swift` | UI | R3 | R2, R10 pour TVApp/GuestMainView ; Shell, routes ou état de navigation | 121 | 0/0 | 0 | 0/0 | 0 | 2 |
| `PageTitle.swift` | UI | R2 | R3–R10 ; Composant/support transverse | 14 | 1/0 | 0 | 0/0 | 0 | 1 |
| `PersonCard.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 45 | 3/0 | 2 | 0/0 | 0 | 5 |
| `Places.swift` | UI | R3 | R2, R10 pour TVApp/GuestMainView ; Shell, routes ou état de navigation | 192 | 3/0 | 0 | 0/0 | 0 | 6 |
| `PlaybackModels.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 132 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerAnimeControl.swift` | UI | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 37 | 0/0 | 0 | 0/0 | 0 | 3 |
| `PlayerChannelBrowser+Row.swift` | UI | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 229 | 7/0 | 4 | 0/0 | 0 | 21 |
| `PlayerChannelBrowser.swift` | UI | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 437 | 5/0 | 2 | 0/0 | 1 | 21 |
| `PlayerExtras.swift` | UI | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 153 | 0/0 | 1 | 0/0 | 0 | 5 |
| `PlayerLiveState.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 34 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerScreen+Chrome.swift` | UI | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 499 | 3/0 | 0 | 0/0 | 0 | 22 |
| `PlayerScreen+Controls.swift` | UI | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur; >500 lignes, à découper si touché | 609 | 15/0 | 1 | 3/0 | 1 | 62 |
| `PlayerScreen+Gestures.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 77 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerScreen+Lifecycle.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 488 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerScreen+Lyrics.swift` | UI | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 100 | 1/1 | 0 | 0/0 | 0 | 5 |
| `PlayerScreen+Overlays.swift` | UI | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 164 | 4/0 | 2 | 0/0 | 0 | 10 |
| `PlayerScreen+Panels.swift` | UI | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 434 | 17/0 | 11 | 3/3 | 2 | 39 |
| `PlayerScreen+SkipBadge.swift` | UI | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 97 | 2/0 | 0 | 0/0 | 0 | 4 |
| `PlayerScreen+Skip.swift` | UI | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 371 | 8/0 | 3 | 1/1 | 3 | 29 |
| `PlayerScreen.swift` | UI | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 215 | 3/0 | 0 | 0/0 | 2 | 10 |
| `PlayerScreen+YouTubeInfo.swift` | UI | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 141 | 0/5 | 0 | 2/1 | 0 | 8 |
| `PlayerScreen+YouTubePlayback.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 39 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerScreen+YouTubePreferences.swift` | UI | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 54 | 0/0 | 0 | 0/0 | 0 | 1 |
| `PlayerScreen+YouTubeQuality.swift` | UI | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 51 | 1/0 | 0 | 0/0 | 0 | 2 |
| `PlayerSupport.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 78 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerView+Anime.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 25 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerView+Lifecycle.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur; >500 lignes, à découper si touché | 690 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerView+Live.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 424 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerView+PlaybackPhase.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 102 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerView+Scrub.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 260 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerView+Skip.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 462 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerView.swift` | UI | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 469 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerView+Twitch.swift` | support | R9 | R7 ; Logique et habillage Twitch du lecteur | 114 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerView+VOD.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 43 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerView+YouTubeChannel.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 20 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerView+YouTubeDVR.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 54 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerView+YouTubeLiveCaptions.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 174 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerView+YouTubePreferences.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 254 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerView+YouTubeQueue.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 56 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerView+YouTube.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 154 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayerWaitingOverlay.swift` | UI | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 21 | 0/0 | 0 | 0/0 | 0 | 2 |
| `PlayFlow.swift` | UI | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 477 | 2/0 | 0 | 0/0 | 0 | 10 |
| `PlayMusicQueueKey.swift` | support | R6 | R3, R7 ; Support environment Music | 12 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayRequest.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 52 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PlayRequest+YouTube.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 29 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PosterGrid.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 83 | 0/0 | 0 | 0/0 | 0 | 8 |
| `PosterLink.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 196 | 3/0 | 2 | 2/2 | 0 | 9 |
| `Preferences+Anime.swift` | support | R7 | R10 ; Support préférences Anime du lecteur | 29 | 0/0 | 0 | 0/0 | 0 | 0 |
| `Preferences.swift` | support | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 487 | 0/0 | 0 | 0/0 | 3 | 0 |
| `PrefKey.swift` | support | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 101 | 0/0 | 0 | 0/0 | 0 | 0 |
| `PressHold.swift` | UI | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 121 | 0/0 | 0 | 0/0 | 0 | 0 |
| `RecentChannels.swift` | support | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 13 | 0/0 | 0 | 0/0 | 0 | 0 |
| `RemoteImage.swift` | UI | R2 | R3–R10 ; Composant/support transverse | 68 | 0/0 | 0 | 0/0 | 0 | 0 |
| `SearchView+Results.swift` | UI | R4 | R8, R9 pour résultats IPTV/Twitch ; Recherche transverse — écran à migrer en entier | 149 | 5/0 | 0 | 0/0 | 0 | 10 |
| `SearchView.swift` | UI | R4 | R8, R9 pour résultats IPTV/Twitch ; Recherche transverse — écran à migrer en entier | 133 | 0/0 | 0 | 0/0 | 0 | 3 |
| `SeasonPosterPicker.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 95 | 1/0 | 0 | 0/0 | 0 | 6 |
| `SeeAllCatalogCard.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 51 | 2/0 | 1 | 1/1 | 0 | 10 |
| `Session.swift` | support | R3 | R2, R10 pour TVApp/GuestMainView ; Shell, routes ou état de navigation | 161 | 0/0 | 0 | 0/0 | 0 | 0 |
| `SettingsChrome.swift` | UI | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 305 | 7/0 | 0 | 1/1 | 3 | 27 |
| `SettingsPage.swift` | support | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 64 | 0/0 | 0 | 0/0 | 0 | 0 |
| `SettingsPresentation.swift` | UI | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 130 | 0/0 | 0 | 0/0 | 3 | 3 |
| `Settings.swift` | UI | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 326 | 11/0 | 1 | 3/3 | 1 | 43 |
| `SettingsView+About.swift` | UI | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 40 | 1/0 | 1 | 0/0 | 0 | 4 |
| `SettingsView+Account.swift` | UI | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 55 | 0/0 | 0 | 0/0 | 0 | 1 |
| `SettingsView+Addons.swift` | UI | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 126 | 3/0 | 0 | 3/3 | 2 | 14 |
| `SettingsView+Audio.swift` | UI | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 70 | 0/0 | 0 | 0/0 | 0 | 0 |
| `SettingsView+Data.swift` | UI | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 208 | 2/0 | 0 | 0/0 | 2 | 10 |
| `SettingsView+Interface.swift` | UI | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 65 | 0/0 | 0 | 0/0 | 16 | 0 |
| `SettingsView+IPTV.swift` | UI | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 376 | 15/0 | 1 | 1/0 | 1 | 21 |
| `SettingsView+Playback.swift` | UI | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 108 | 0/0 | 0 | 0/0 | 0 | 0 |
| `SettingsView+Subtitles.swift` | UI | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 95 | 0/0 | 0 | 0/0 | 15 | 4 |
| `SettingsView+YouTubeMusic.swift` | UI | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 90 | 0/0 | 0 | 0/0 | 0 | 0 |
| `SettingsView+YouTube.swift` | UI | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 173 | 0/0 | 0 | 0/0 | 0 | 1 |
| `Shared/SubtitleOverlayView.swift` | UI | R7 | R8, R9 ; Sous-titres du lecteur | 309 | 0/0 | 0 | 0/0 | 1 | 0 |
| `Shared/Support.swift` | support | R2 | R3–R10 ; Support partagé | 209 | 0/0 | 0 | 0/0 | 2 | 0 |
| `Shared/YouTube.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 88 | 0/0 | 0 | 0/0 | 0 | 0 |
| `Shell.swift` | UI | R3 | R2, R10 pour TVApp/GuestMainView ; Shell, routes ou état de navigation | 250 | 5/0 | 0 | 2/1 | 0 | 18 |
| `SortFilterBar.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 80 | 0/0 | 0 | 1/1 | 0 | 6 |
| `StreamTriage.swift` | support | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio | 223 | 0/0 | 0 | 0/0 | 0 | 0 |
| `StremioLibraryBridge+Board.swift` | support | R4 | R10 pour pairing ; Support Stremio | 145 | 0/0 | 0 | 0/0 | 0 | 0 |
| `StremioLibraryBridge+Continue.swift` | support | R4 | R10 pour pairing ; Support Stremio | 198 | 0/0 | 0 | 0/0 | 0 | 0 |
| `StremioLibraryBridge+Diagnostics.swift` | support | R4 | R10 pour pairing ; Support Stremio | 224 | 0/0 | 0 | 0/0 | 0 | 0 |
| `StremioLibraryBridge+Episodes.swift` | support | R4 | R10 pour pairing ; Support Stremio | 409 | 0/0 | 0 | 0/0 | 0 | 0 |
| `StremioLibraryBridge.swift` | support | R4 | R10 pour pairing ; Support Stremio | 262 | 0/0 | 0 | 0/0 | 0 | 0 |
| `StremioServicesHost.swift` | support | R4 | R10 pour pairing ; Support Stremio | 130 | 0/0 | 0 | 0/0 | 0 | 0 |
| `StremioSignInView.swift` | UI | R10 | R5/R6 pour données locales, R4 pour Stremio ; Connexion, liaison, QR ou diagnostic | 147 | 5/0 | 0 | 0/0 | 1 | 10 |
| `StremioStreamBridge.swift` | support | R4 | R10 pour pairing ; Support Stremio | 72 | 0/0 | 0 | 0/0 | 0 | 0 |
| `StremioUIBridge.swift` | support | R4 | R10 pour pairing ; Support Stremio | 151 | 0/0 | 0 | 0/0 | 0 | 0 |
| `SwipeScrub.swift` | UI | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 76 | 0/0 | 0 | 0/0 | 0 | 0 |
| `Theme+Performance.swift` | UI | R2 | R3–R10 ; Composant/support transverse | 42 | 0/0 | 0 | 0/0 | 0 | 0 |
| `Theme+Styles.swift` | UI | R2 | R3–R10 ; Composant/support transverse | 332 | 6/0 | 1 | 2/2 | 0 | 30 |
| `Theme.swift` | support | R2 | R3–R10 ; Composant/support transverse | 1 | 0/0 | 0 | 0/0 | 0 | 0 |
| `TMDBSettings.swift` | UI | R10 | R2, R3 pour Preferences ; Réglages ou préférences | 111 | 4/0 | 1 | 0/0 | 0 | 7 |
| `Tracks.swift` | support | R7 | R6 pour Lyrics, R8 pour Live, R5 pour YouTube ; Lecteur | 220 | 0/0 | 0 | 0/0 | 0 | 0 |
| `TrailingIconLabel.swift` | UI | R2 | R3–R10 ; Composant/support transverse | 10 | 0/0 | 0 | 1/1 | 0 | 1 |
| `TVApp.swift` | UI | R3 | R2, R10 pour TVApp/GuestMainView ; Shell, routes ou état de navigation | 123 | 1/0 | 0 | 0/0 | 2 | 1 |
| `TwitchAdBlockOverlay.swift` | UI | R9 | R7 pour PlayerView+Twitch, R4 pour recherche | 80 | 2/0 | 0 | 0/0 | 0 | 2 |
| `TwitchChatOverlay.swift` | UI | R9 | R7 pour PlayerView+Twitch, R4 pour recherche | 94 | 3/0 | 2 | 0/0 | 1 | 8 |
| `TwitchItemBridge.swift` | support | R9 | R7 pour PlayerView+Twitch, R4 pour recherche | 161 | 0/0 | 0 | 0/0 | 0 | 0 |
| `TwitchLinkView.swift` | UI | R9 | R7 pour PlayerView+Twitch, R4 pour recherche | 142 | 7/0 | 0 | 0/0 | 0 | 14 |
| `TwitchLiveView.swift` | UI | R9 | R7 pour PlayerView+Twitch, R4 pour recherche | 322 | 9/0 | 3 | 1/1 | 1 | 23 |
| `Versions.swift` | UI | R4 | R2 pour composants, R8 pour Home+LiveRow, R5 pour Detail YouTube ; Stremio; 600 lignes, à découper | 600 | 13/0 | 1 | 1/1 | 7 | 48 |
| `WatchedBadge.swift` | UI | R2 | R3–R10 ; Composant/support transverse | 17 | 1/0 | 1 | 1/1 | 0 | 3 |
| `YouTubeBrowserContentView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 114 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeBrowserSection.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 21 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeBrowserView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 195 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeCard.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 225 | 0/4 | 0 | 0/0 | 0 | 13 |
| `YouTubeCollectionView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 328 | 0/3 | 0 | 1/1 | 0 | 7 |
| `YouTubeContentFilterBridge.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 19 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeDescriptionView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 27 | 0/1 | 0 | 0/0 | 0 | 3 |
| `YouTubeDetails.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 8 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeDetailView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 364 | 0/9 | 0 | 1/1 | 0 | 19 |
| `YouTubeDiagnosticPanel.swift` | UI | R10 | R5/R6 pour données locales, R4 pour Stremio ; Connexion, liaison, QR ou diagnostic | 105 | 1/0 | 0 | 0/0 | 0 | 5 |
| `YouTubeDiagnosticQRCode.swift` | support | R10 | R5/R6 pour données locales, R4 pour Stremio ; Connexion, liaison, QR ou diagnostic | 31 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeDiagnosticQRContent.swift` | UI | R10 | R5/R6 pour données locales, R4 pour Stremio ; Connexion, liaison, QR ou diagnostic | 42 | 4/0 | 0 | 0/0 | 0 | 3 |
| `YouTubeDiagnosticReport.swift` | support | R10 | R5/R6 pour données locales, R4 pour Stremio ; Connexion, liaison, QR ou diagnostic | 115 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeDiagnosticSnapshot.swift` | support | R10 | R5/R6 pour données locales, R4 pour Stremio ; Connexion, liaison, QR ou diagnostic | 14 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeDiagnosticsStore.swift` | support | R10 | R5/R6 pour données locales, R4 pour Stremio ; Connexion, liaison, QR ou diagnostic | 202 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeDiscoveryErrorMessage.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 23 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeDiscoveryGrid.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 66 | 0/0 | 0 | 0/0 | 0 | 1 |
| `YouTubeDVRTimeLabel.swift` | UI | R7 | R5 ; Composant YouTube du lecteur | 22 | 2/0 | 1 | 0/0 | 0 | 3 |
| `YouTubeDVRTrack.swift` | UI | R7 | R5 ; Composant YouTube du lecteur | 52 | 0/0 | 0 | 0/0 | 0 | 6 |
| `YouTubeEmptyState.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 12 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeExploreCategory+Title.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 15 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeExplorePicker.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 36 | 0/0 | 0 | 0/0 | 0 | 2 |
| `YouTubeFocus.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 92 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeFollowButtonView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 49 | 0/2 | 0 | 0/0 | 0 | 1 |
| `YouTubeHeroView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 101 | 0/5 | 0 | 0/0 | 0 | 5 |
| `YouTubeHistoryView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 84 | 0/1 | 0 | 0/0 | 0 | 1 |
| `YouTubeHomeNavigationView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 50 | 0/0 | 0 | 0/0 | 0 | 2 |
| `YouTubeInlineErrorView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 19 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeInnerTubeLocale.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 10 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeItemBridge.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 217 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeItemMenuModifier.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 91 | 0/0 | 0 | 0/0 | 0 | 2 |
| `YouTubeItemMenuView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 193 | 0/2 | 0 | 0/0 | 0 | 4 |
| `YouTubeLayout.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 18 | 0/0 | 0 | 0/0 | 0 | 4 |
| `YouTubeLegacyBrowserView.swift` | UI | R11 | R5 ; Interface legacy à supprimer après migration | 166 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeLegacySettingsReader.swift` | support | R11 | R5 ; Interface legacy à supprimer après migration | 35 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeLinkView.swift` | UI | R3 | R5, R11 ; Aiguillage navigation YouTube/legacy | 18 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeLoadPhase.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 8 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeLocalDataCenter.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 347 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeLocalDataLiveStorage.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 260 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeLocalDataTransferPanel.swift` | UI | R10 | R5/R6 pour données locales, R4 pour Stremio ; Connexion, liaison, QR ou diagnostic | 183 | 3/0 | 0 | 0/0 | 1 | 9 |
| `YouTubeLocalDataTransferSettings.swift` | UI | R10 | R5/R6 pour données locales, R4 pour Stremio ; Connexion, liaison, QR ou diagnostic | 18 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeLocalHomeView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 118 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeLocalItemBridge.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 65 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeLocalSubscriptionCardView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 37 | 0/2 | 0 | 0/0 | 0 | 5 |
| `YouTubePageContentView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 117 | 0/1 | 0 | 0/0 | 0 | 1 |
| `YouTubePlayChoice.swift` | support | R7 | R5 ; Composant YouTube du lecteur | 17 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubePlayerQueueMenu.swift` | UI | R7 | R5 ; Composant YouTube du lecteur | 108 | 0/1 | 0 | 0/0 | 0 | 6 |
| `YouTubePlayerUpNextRail.swift` | UI | R7 | R5 ; Composant YouTube du lecteur | 128 | 0/5 | 0 | 0/0 | 1 | 16 |
| `YouTubePresentationMode.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 4 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeProgressStore.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 73 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeQueueCommand.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 18 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeRecentsStore.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 23 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeRelatedHistorySectionView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 100 | 0/1 | 0 | 0/0 | 0 | 2 |
| `YouTubeRelatedHistoryStore.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 84 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeResumeSectionView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 96 | 0/1 | 0 | 0/0 | 0 | 3 |
| `YouTubeReturnToLiveButton.swift` | UI | R7 | R5 ; Composant YouTube du lecteur | 22 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeRoadmapHomeView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 283 | 0/0 | 0 | 0/0 | 0 | 2 |
| `YouTubeRoadmapItemMenuModifier.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 92 | 0/0 | 0 | 0/0 | 0 | 2 |
| `YouTubeRow.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 175 | 0/4 | 0 | 2/2 | 0 | 9 |
| `YouTubeSearchAuxiliaryView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 51 | 0/3 | 0 | 0/0 | 0 | 6 |
| `YouTubeSearchBar.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 42 | 0/1 | 0 | 0/0 | 0 | 2 |
| `YouTubeSearchFiltersView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 27 | 0/0 | 0 | 0/0 | 0 | 3 |
| `YouTubeSearchFilter+Title.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 13 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeSectionPicker.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 49 | 0/0 | 0 | 0/0 | 0 | 2 |
| `YouTubeShelfRow.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 73 | 0/1 | 0 | 0/0 | 0 | 2 |
| `YouTubeSponsorBlock.swift` | UI | R7 | R5 ; Composant YouTube du lecteur | 97 | 0/0 | 0 | 0/0 | 0 | 2 |
| `YouTubeStore.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 320 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeSubscriptionFeedResult.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 8 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeSubscriptionsFeedStore.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 129 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeSubscriptionsPageView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 56 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeSubscriptionsRemoteView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 54 | 0/0 | 0 | 0/0 | 0 | 1 |
| `YouTubeSubscriptionsSectionView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 64 | 0/1 | 0 | 0/0 | 0 | 3 |
| `YouTubeTab.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 36 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeTrackRestoreKey.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 22 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeUpNext.swift` | support | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 29 | 0/0 | 0 | 0/0 | 0 | 0 |
| `YouTubeWatchLaterSectionView.swift` | UI | R5 | R6 pour données Music partagées, R10 pour transfert/diagnostic ; YouTube | 111 | 0/1 | 0 | 0/0 | 0 | 3 |
| `ZapBanner+Layout.swift` | UI | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 291 | 16/0 | 0 | 0/0 | 0 | 27 |
| `ZapBanner+Previews.swift` | support | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 135 | 0/0 | 0 | 0/0 | 0 | 0 |
| `ZapBanner.swift` | UI | R8 | R7 pour ZapBanner/PlayerChannelBrowser/LiveTV ; Direct IPTV / guide / zapping | 272 | 0/0 | 0 | 0/0 | 0 | 0 |
| `TopShelf/ContentProvider.swift` | UI | R10 | R4 ; Top Shelf | 29 | 0/0 | 0 | 0/0 | 0 | 0 |
