# Refonte R1 — inventaire des ButtonStyle et de leurs usages

Base : `main` `bf3ab6f`. **22 structures** et **214 applications `.buttonStyle`** détectées, y compris sur plusieurs lignes. Les lignes ci-dessous sont des occurrences statiques, pas des appels exécutés. La cible indiquée vient des sections 4 et 4 bis ; les deux ambiguïtés de correspondance sont signalées dans la synthèse R1.

## PrimaryPillStyle

Définition : `Theme+Styles.swift:5`. **3 usages / 3 fichiers.** Cible : **PrimaryPlayButton**. Lot : **R4, R8, R10**.

- `DetailView+Header.swift:159`
- `LiveTV+Rows.swift:223`
- `StremioSignInView.swift:62`

## SecondaryPillStyle

Définition : `Theme+Styles.swift:21`. **1 usage / 1 fichier.** Cible : **SectionPills**. Lot : **R10**.

- `StremioSignInView.swift:74`

## SoftPillStyle

Définition : `Theme+Styles.swift:38`. **49 usages / 23 fichiers.** Cible : **SectionPills**. Lot : **R2 puis R3–R10 selon usage**.

- `ContentState.swift:177`
- `GuestMainView.swift:23`
- `GuestMainView.swift:44`
- `LiveTV+Grid.swift:246`
- `LiveTV+Rows.swift:93`
- `LiveTV+Rows.swift:106`
- `LiveTV+Rows.swift:113`
- `LiveTV+Rows.swift:122`
- `LiveTV+Rows.swift:140`
- `MainViewContent.swift:238`
- `PlayFlow.swift:147`
- `PlayerScreen+Controls.swift:186`
- `PlayerScreen+Controls.swift:325`
- `PlayerScreen+Controls.swift:327`
- `PlayerScreen+Panels.swift:288`
- `PlayerScreen+Skip.swift:238`
- `PlayerScreen+Skip.swift:341`
- `PlayerScreen+Skip.swift:359`
- `PlayerScreen+Skip.swift:362`
- `PlayerScreen+YouTubePreferences.swift:11`
- `PlayerScreen+YouTubePreferences.swift:22`
- `PlayerScreen+YouTubeQuality.swift:10`
- `PlayerScreen.swift:96`
- `PlayerScreen.swift:98`
- `SettingsView+Account.swift:33`
- `SettingsView+Account.swift:47`
- `SettingsView+Account.swift:51`
- `SettingsView+Data.swift:160`
- `SettingsView+Data.swift:191`
- `SettingsView+IPTV.swift:57`
- `SettingsView+IPTV.swift:337`
- `SortFilterBar.swift:46`
- `SortFilterBar.swift:49`
- `SortFilterBar.swift:71`
- `TwitchLinkView.swift:35`
- `TwitchLinkView.swift:38`
- `TwitchLiveView.swift:207`
- `Versions.swift:154`
- `Versions.swift:159`
- `Versions.swift:213`
- `Versions.swift:219`
- `Versions.swift:228`
- `YouTubeDiagnosticPanel.swift:34`
- `YouTubeDiagnosticPanel.swift:37`
- `YouTubeDiagnosticPanel.swift:40`
- `YouTubeDiagnosticPanel.swift:43`
- `YouTubeDiagnosticQRContent.swift:35`
- `YouTubePlayerUpNextRail.swift:40`
- `YouTubeReturnToLiveButton.swift:17`

## UnifiedPillStyle

Définition : `Theme+Styles.swift:78`. **6 usages / 1 fichier.** Cible : **SectionPills**. Lot : **R4**.

- `DiscoverView.swift:150`
- `DiscoverView.swift:169`
- `DiscoverView.swift:192`
- `DiscoverView.swift:197`
- `DiscoverView.swift:231`
- `DiscoverView.swift:237`

## SegmentStyle

Définition : `Versions.swift:496`. **2 usages / 1 fichier.** Cible : **SectionPills**. Lot : **R4**.

- `Versions.swift:131`
- `Versions.swift:133`

## SettingsTabStyle

Définition : `SettingsChrome.swift:61`. **1 usage / 1 fichier.** Cible : **SectionPills selon section 4 ; liste système à arbitrer pour R10**. Lot : **R10**.

- `Settings.swift:154`

## CircleIconStyle

Définition : `Theme+Styles.swift:121`. **5 usages / 2 fichiers.** Cible : **CircleGlassButton**. Lot : **R4**.

- `DetailView+Header.swift:174`
- `DetailView+Header.swift:205`
- `DetailView+Header.swift:214`
- `DetailView+Header.swift:225`
- `Versions.swift:120`

## ControlIconStyle

Définition : `PlayerScreen+Controls.swift:562`. **15 usages / 3 fichiers.** Cible : **CircleGlassButton**. Lot : **R7, R9**.

- `PlayerAnimeControl.swift:17`
- `PlayerScreen+Controls.swift:162`
- `PlayerScreen+Controls.swift:202`
- `PlayerScreen+Controls.swift:208`
- `PlayerScreen+Controls.swift:212`
- `PlayerScreen+Controls.swift:231`
- `PlayerScreen+Controls.swift:237`
- `PlayerScreen+Controls.swift:245`
- `PlayerScreen+Controls.swift:250`
- `PlayerScreen+Controls.swift:255`
- `PlayerScreen+Controls.swift:261`
- `PlayerScreen+Controls.swift:267`
- `PlayerScreen+Controls.swift:272`
- `PlayerScreen+Panels.swift:277`
- `PlayerScreen+Panels.swift:285`

## BigPlayStyle

Définition : `PlayerScreen+Controls.swift:527`. **1 usage / 1 fichier.** Cible : **PrimaryPlayButton**. Lot : **R7**.

- `PlayerScreen+Controls.swift:154`

## SkipStyle

Définition : `PlayerScreen+Controls.swift:510`. **2 usages / 2 fichiers.** Cible : **CircleGlassButton**. Lot : **R7, R5 pour SponsorBlock**.

- `PlayerScreen+Chrome.swift:331`
- `YouTubeSponsorBlock.swift:88`

## CardStyle

Définition : `Theme+Styles.swift:191`. **10 usages / 9 fichiers.** Cible : **MediaCard**. Lot : **R4, R8, R9**.

- `EpisodeCard.swift:55`
- `Home+LiveRow.swift:58`
- `Home+WideRow.swift:196`
- `LiveTV+Grid.swift:165`
- `LiveTV+GuideChannels.swift:264`
- `LiveTV+GuideChannels.swift:335`
- `PosterLink.swift:101`
- `SeasonPosterPicker.swift:60`
- `SeeAllCatalogCard.swift:17`
- `TwitchLiveView.swift:319`

## MediaCardStyle

Définition : `DesignSystem/MediaCardStyle.swift:3`. **5 usages / 5 fichiers.** Cible : **MediaCard**. Lot : **R5, R6, R7**.

- `MusicView+Shelves.swift:159`
- `YouTubeCard.swift:81`
- `YouTubeHeroView.swift:61`
- `YouTubeLocalSubscriptionCardView.swift:33`
- `YouTubePlayerUpNextRail.swift:118`

## VersionCardStyle

Définition : `Versions.swift:468`. **1 usage / 1 fichier.** Cible : **ListRow selon 4 bis/R4 ; MediaCard selon section 4 — arbitrage requis**. Lot : **R4**.

- `Versions.swift:188`

## RowStyle

Définition : `Theme+Styles.swift:206`. **3 usages / 3 fichiers.** Cible : **ListRow**. Lot : **R10**.

- `Settings.swift:231`
- `SettingsChrome.swift:121`
- `SettingsView+IPTV.swift:152`

## MediaRowStyle

Définition : `DesignSystem/MediaRowStyle.swift:3`. **10 usages / 9 fichiers.** Cible : **ListRow**. Lot : **R5, R6, R7**.

- `MusicLibraryView.swift:192`
- `MusicLyricsView.swift:98`
- `MusicMiniPlayerView.swift:78`
- `MusicQueueRowView.swift:47`
- `MusicView+Shelves.swift:226`
- `PlayerScreen+YouTubeInfo.swift:102`
- `YouTubeDetailView.swift:224`
- `YouTubeRow.swift:84`
- `YouTubeSearchAuxiliaryView.swift:22`
- `YouTubeSearchAuxiliaryView.swift:45`

## MediaMenuRowStyle

Définition : `DesignSystem/MediaMenuRowStyle.swift:3`. **11 usages / 3 fichiers.** Cible : **ListRow / ActionMenu**. Lot : **R5, R6, R7**.

- `MusicSongMenu.swift:87`
- `MusicSongMenu.swift:96`
- `YouTubeItemMenuView.swift:63`
- `YouTubeItemMenuView.swift:66`
- `YouTubeItemMenuView.swift:70`
- `YouTubeItemMenuView.swift:77`
- `YouTubeItemMenuView.swift:88`
- `YouTubeItemMenuView.swift:91`
- `YouTubeItemMenuView.swift:96`
- `YouTubePlayerQueueMenu.swift:24`
- `YouTubePlayerQueueMenu.swift:27`

## PanelRowStyle

Définition : `PlayerScreen+Panels.swift:375`. **2 usages / 1 fichier.** Cible : **ListRow**. Lot : **R7, R9**.

- `PlayerScreen+Panels.swift:322`
- `PlayerScreen+Panels.swift:428`

## BrowserRowStyle

Définition : `PlayerChannelBrowser+Row.swift:198`. **2 usages / 2 fichiers.** Cible : **ListRow**. Lot : **R8**.

- `PlayerChannelBrowser+Row.swift:37`
- `PlayerChannelBrowser.swift:164`

## LiveTVCategoryRowStyle

Définition : `LiveTV+Rows.swift:49`. **1 usage / 1 fichier.** Cible : **ListRow**. Lot : **R8**.

- `LiveTV+Rows.swift:31`

## MusicMenuButtonStyle

Définition : `MusicView+Shelves.swift:298`. **1 usage / 1 fichier.** Cible : **ListRow**. Lot : **R6**.

- `MusicView+Shelves.swift:240`

## RailButtonStyle

Définition : `Shell.swift:122`. **2 usages / 1 fichier.** Cible : **Barre latérale système**. Lot : **R3**.

- `MainViewContent+Navigation.swift:268`
- `MainViewContent+Navigation.swift:338`

## MediaButtonStyle

Définition : `DesignSystem/MediaButtonStyle.swift:3`. **81 usages / 40 fichiers.** Cible : **PrimaryPlayButton si primary ; SectionPills si selection ; CircleGlassButton si icône seule**. Lot : **R5–R7, R10 selon usage**.

- `DesignSystem/MediaErrorView.swift:19`
- `MusicCollectionView.swift:156`
- `MusicCollectionView.swift:168`
- `MusicHomeHeaderView.swift:66`
- `MusicHomeHeaderView.swift:76`
- `MusicHomeHeaderView.swift:80`
- `MusicHomeHeaderView.swift:89`
- `MusicHomeHeaderView.swift:94`
- `MusicLibraryView.swift:136`
- `MusicLibraryView.swift:229`
- `MusicLibraryView.swift:243`
- `MusicLibraryView.swift:249`
- `MusicLyricsView.swift:32`
- `MusicLyricsView.swift:45`
- `MusicLyricsView.swift:56`
- `MusicLyricsView.swift:66`
- `MusicMiniPlayerView.swift:24`
- `MusicMiniPlayerView.swift:88`
- `MusicMiniPlayerView.swift:94`
- `MusicMiniPlayerView.swift:100`
- `MusicMiniPlayerView.swift:106`
- `MusicNowPlayingContentView.swift:25`
- `MusicNowPlayingControlsView.swift:33`
- `MusicNowPlayingControlsView.swift:39`
- `MusicNowPlayingControlsView.swift:45`
- `MusicNowPlayingControlsView.swift:51`
- `MusicNowPlayingControlsView.swift:65`
- `MusicNowPlayingControlsView.swift:72`
- `MusicNowPlayingControlsView.swift:80`
- `MusicNowPlayingControlsView.swift:94`
- `MusicNowPlayingLyricsView.swift:19`
- `MusicNowPlayingLyricsView.swift:30`
- `MusicNowPlayingOptionsView.swift:30`
- `MusicNowPlayingOptionsView.swift:37`
- `MusicNowPlayingOptionsView.swift:48`
- `MusicNowPlayingOptionsView.swift:62`
- `MusicNowPlayingStateView.swift:42`
- `MusicNowPlayingTransportView.swift:32`
- `MusicNowPlayingTransportView.swift:38`
- `MusicNowPlayingTransportView.swift:44`
- `MusicNowPlayingTransportView.swift:51`
- `MusicNowPlayingTransportView.swift:57`
- `MusicNowPlayingView.swift:23`
- `MusicPlaylistPickerView.swift:68`
- `MusicPlaylistPickerView.swift:81`
- `MusicQueueErrorView.swift:16`
- `MusicQueueIconButton.swift:13`
- `MusicQueueSectionView.swift:54`
- `MusicQueueView.swift:19`
- `MusicSaveCollectionButtonView.swift:49`
- `MusicSongMenu.swift:156`
- `MusicStatisticsClearPanel.swift:39`
- `MusicStatisticsClearPanel.swift:44`
- `MusicView+Shelves.swift:290`
- `MusicView.swift:276`
- `YouTubeCard.swift:88`
- `YouTubeCollectionView.swift:48`
- `YouTubeCollectionView.swift:100`
- `YouTubeCollectionView.swift:184`
- `YouTubeDescriptionView.swift:17`
- `YouTubeDetailView.swift:81`
- `YouTubeDetailView.swift:245`
- `YouTubeDetailView.swift:255`
- `YouTubeDetailView.swift:261`
- `YouTubeDetailView.swift:270`
- `YouTubeExplorePicker.swift:26`
- `YouTubeFollowButtonView.swift:17`
- `YouTubeHistoryView.swift:24`
- `YouTubeHomeNavigationView.swift:21`
- `YouTubeHomeNavigationView.swift:30`
- `YouTubeItemMenuView.swift:99`
- `YouTubePageContentView.swift:71`
- `YouTubePlayerQueueMenu.swift:30`
- `YouTubeResumeSectionView.swift:48`
- `YouTubeRoadmapHomeView.swift:275`
- `YouTubeRoadmapHomeView.swift:278`
- `YouTubeSearchAuxiliaryView.swift:37`
- `YouTubeSearchBar.swift:23`
- `YouTubeSearchBar.swift:27`
- `YouTubeSearchFiltersView.swift:16`
- `YouTubeSectionPicker.swift:29`
