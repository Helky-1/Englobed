# Refonte R1 — tailles et métriques de layout codées en dur

Base : `main` `bf3ab6f`. **1464 occurrences lexicales dans 156 fichiers**. `Theme.px(n)` est affiché avec sa conversion × 1,5. Les valeurs directes sont en points. Le filtre couvre `Theme.px`, constantes `MediaTheme`, `padding`, `frame`, `spacing`, `cornerRadius`, `lineWidth` et `scaleEffect` ; il ne constitue ni une compilation ni une preuve de rendu.

| Fichier | Occurrences | Valeurs uniques |
| --- | ---: | --- |
| `ArtWash.swift` | 3 | Theme.px(640)=960 pt, Theme.px(360)=540 pt, Theme.px(40)=60 pt |
| `CardPreview.swift` | 4 | Theme.px(4)=6 pt, Theme.px(44)=66 pt, Theme.px(12)=18 pt, Theme.px(6)=9 pt |
| `ChannelLogo.swift` | 5 | Theme.px(160)=240 pt, Theme.px(90)=135 pt, Theme.px(6)=9 pt, Theme.px(8)=12 pt |
| `ContentState.swift` | 25 | Theme.px(16)=24 pt, Theme.px(560)=840 pt, Theme.px(120)=180 pt, Theme.px(12)=18 pt, Theme.px(24)=36 pt, Theme.px(10)=15 pt, Theme.px(140)=210 pt, Theme.px(8)=12 pt, Theme.px(168)=252 pt, Theme.px(252)=378 pt, Theme.px(6)=9 pt, Theme.px(240)=360 pt, Theme.px(40)=60 pt, Theme.px(64)=96 pt; frame=1 pt, frame=0.55 pt |
| `DesignSystem/MediaButtonStyle.swift` | 5 | lineWidth=1 pt; MediaTheme.controlCornerRadius=14 pt; MediaTheme.controlHeight=60 pt; MediaTheme.controlHorizontalPadding=24 pt; MediaTheme.primaryControlHeight=72 pt |
| `DesignSystem/MediaCardStyle.swift` | 1 | MediaTheme.cardCornerRadius=16 pt |
| `DesignSystem/MediaEmptyStateView.swift` | 4 | padding=64 pt, padding=32 pt; frame=720 pt; MediaTheme.contentSpacing=16 pt |
| `DesignSystem/MediaErrorView.swift` | 4 | frame=720 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.rowCornerRadius=12 pt |
| `DesignSystem/MediaFocusStyle.swift` | 8 | padding=2 pt; MediaTheme.focusReserve=16 pt; MediaTheme.focusRingOffset=4 pt; MediaTheme.focusRingWidth=4 pt; MediaTheme.focusShadowOffset=12 pt; MediaTheme.focusShadowRadius=21 pt |
| `DesignSystem/MediaLoadingView.swift` | 23 | frame=360 pt, frame=159 pt; cornerRadius=8 pt; MediaTheme.badgeCornerRadius=8 pt; MediaTheme.cardCornerRadius=16 pt; MediaTheme.collectionArtworkSize=252 pt; MediaTheme.compactSpacing=8 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.songArtworkSize=84 pt; MediaTheme.songRowHeight=108 pt |
| `DesignSystem/MediaMenuRowStyle.swift` | 4 | lineWidth=1 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.controlHeight=60 pt; MediaTheme.rowCornerRadius=12 pt |
| `DesignSystem/MediaNoticeView.swift` | 7 | frame=760 pt; lineWidth=1 pt; MediaTheme.cardCornerRadius=16 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.controlHorizontalPadding=24 pt |
| `DesignSystem/MediaRowStyle.swift` | 2 | lineWidth=1 pt; MediaTheme.rowCornerRadius=12 pt |
| `DesignSystem/MediaTextFieldStyle.swift` | 5 | MediaTheme.controlCornerRadius=14 pt; MediaTheme.controlHorizontalPadding=24 pt; MediaTheme.focusRingWidth=4 pt; MediaTheme.primaryControlHeight=72 pt |
| `DetailView+Header.swift` | 31 | Theme.px(32)=48 pt, Theme.px(224)=336 pt, Theme.px(336)=504 pt, Theme.px(12)=18 pt, Theme.px(1)=1,5 pt, Theme.px(24)=36 pt, Theme.px(416)=624 pt, Theme.px(6)=9 pt, Theme.px(10)=15 pt, Theme.px(3)=4,5 pt, Theme.px(8)=12 pt, Theme.px(4)=6 pt, Theme.px(14)=21 pt, Theme.px(420)=630 pt, Theme.px(320)=480 pt, Theme.px(768)=1152 pt, Theme.px(168)=252 pt, Theme.px(48)=72 pt, Theme.px(200)=300 pt, Theme.px(36)=54 pt |
| `DetailView+Sections.swift` | 8 | Theme.px(112)=168 pt, Theme.px(168)=252 pt, Theme.px(16)=24 pt, Theme.px(12)=18 pt, Theme.px(6)=9 pt, Theme.px(8)=12 pt |
| `DetailView.swift` | 7 | Theme.px(187)=280,5 pt, Theme.px(48)=72 pt, Theme.px(200)=300 pt, Theme.px(140)=210 pt, Theme.px(64)=96 pt, Theme.px(12)=18 pt |
| `DiscoverView.swift` | 10 | Theme.px(8)=12 pt, Theme.px(4)=6 pt |
| `EpisodeCard.swift` | 14 | Theme.px(8)=12 pt, Theme.px(12)=18 pt, Theme.px(3)=4,5 pt, Theme.px(10)=15 pt, Theme.px(5)=7,5 pt, Theme.px(2)=3 pt |
| `EpisodeRail.swift` | 2 | Theme.px(16)=24 pt, Theme.px(8)=12 pt |
| `GuestMainView.swift` | 9 | Theme.px(16)=24 pt, Theme.px(32)=48 pt, Theme.px(40)=60 pt, Theme.px(24)=36 pt, Theme.px(480)=720 pt; spacing=0 pt |
| `GuideUIKitChannelListController.swift` | 7 | Theme.px(72)=108 pt, Theme.px(200)=300 pt, Theme.px(220)=330 pt, Theme.px(12)=18 pt, Theme.px(40)=60 pt, Theme.px(32)=48 pt |
| `GuideUIKitChannelList.swift` | 8 | Theme.px(72)=108 pt, Theme.px(200)=300 pt, Theme.px(220)=330 pt, Theme.px(12)=18 pt, Theme.px(40)=60 pt, Theme.px(8)=12 pt, Theme.px(64)=96 pt |
| `GuideUIKitHeaderReusableView.swift` | 14 | Theme.px(40)=60 pt, Theme.px(8)=12 pt, Theme.px(200)=300 pt, Theme.px(220)=330 pt, Theme.px(32)=48 pt, Theme.px(18)=27 pt, Theme.px(4)=6 pt, Theme.px(2)=3 pt, Theme.px(10)=15 pt |
| `GuideUIKitRowCell.swift` | 26 | Theme.px(72)=108 pt, Theme.px(40)=60 pt, Theme.px(8)=12 pt, Theme.px(2)=3 pt, Theme.px(4)=6 pt, Theme.px(10)=15 pt, Theme.px(200)=300 pt, Theme.px(220)=330 pt, Theme.px(48)=72 pt, Theme.px(24)=36 pt, Theme.px(6)=9 pt |
| `Home+LiveRow.swift` | 12 | Theme.px(8)=12 pt, Theme.px(160)=240 pt, Theme.px(90)=135 pt, Theme.px(6)=9 pt, Theme.px(2)=3 pt, Theme.px(3)=4,5 pt |
| `Home+Stack.swift` | 3 | Theme.px(40)=60 pt, Theme.px(64)=96 pt |
| `Home+WideRow.swift` | 26 | Theme.px(640)=960 pt, Theme.px(12)=18 pt, Theme.px(16)=24 pt, Theme.px(8)=12 pt, Theme.px(304)=456 pt, Theme.px(171)=256,5 pt, Theme.px(280)=420 pt, Theme.px(196)=294 pt, Theme.px(3)=4,5 pt, Theme.px(2)=3 pt, Theme.px(5)=7,5 pt, Theme.px(44)=66 pt, Theme.px(10)=15 pt, Theme.px(14)=21 pt; frame=0.72 pt, frame=0.85 pt |
| `IPTVSettings.swift` | 7 | Theme.px(20)=30 pt, Theme.px(560)=840 pt, Theme.px(240)=360 pt, Theme.px(12)=18 pt, Theme.px(24)=36 pt |
| `ItemBackdrop.swift` | 4 | Theme.px(612)=918 pt, Theme.px(192)=288 pt; frame=3 pt, frame=4 pt |
| `ItemRow.swift` | 3 | Theme.px(12)=18 pt, Theme.px(16)=24 pt, Theme.px(8)=12 pt |
| `LivePlaybackBar.swift` | 9 | Theme.px(6)=9 pt, Theme.px(12)=18 pt, Theme.px(10)=15 pt, Theme.px(4)=6 pt; frame=6 pt; scale=0, scale=1 |
| `LiveTV+Grid.swift` | 30 | Theme.px(16)=24 pt, Theme.px(20)=30 pt, Theme.px(12)=18 pt, Theme.px(48)=72 pt, Theme.px(8)=12 pt, Theme.px(64)=96 pt, Theme.px(4)=6 pt, Theme.px(14)=21 pt, Theme.px(120)=180 pt, Theme.px(3)=4,5 pt, Theme.px(10)=15 pt, Theme.px(200)=300 pt, Theme.px(6)=9 pt |
| `LiveTV+GuideChannels.swift` | 51 | Theme.px(72)=108 pt, Theme.px(200)=300 pt, Theme.px(220)=330 pt, Theme.px(12)=18 pt, Theme.px(40)=60 pt, Theme.px(8)=12 pt, Theme.px(64)=96 pt, Theme.px(32)=48 pt, Theme.px(4)=6 pt, Theme.px(10)=15 pt, Theme.px(18)=27 pt, Theme.px(2)=3 pt, Theme.px(48)=72 pt, Theme.px(6)=9 pt, Theme.px(24)=36 pt, Theme.px(520)=780 pt, Theme.px(360)=540 pt, Theme.px(20)=30 pt, Theme.px(80)=120 pt, Theme.px(60)=90 pt, Theme.px(980)=1470 pt; frame=2 pt, frame=400 pt; spacing=0 pt, spacing=2 pt |
| `LiveTV+Guide.swift` | 12 | Theme.px(12)=18 pt, Theme.px(160)=240 pt, Theme.px(90)=135 pt, Theme.px(20)=30 pt, Theme.px(10)=15 pt, Theme.px(6)=9 pt, Theme.px(4)=6 pt, Theme.px(420)=630 pt, Theme.px(110)=165 pt |
| `LiveTV+Rows.swift` | 20 | Theme.px(6)=9 pt, Theme.px(14)=21 pt, Theme.px(4)=6 pt, Theme.px(12)=18 pt, Theme.px(8)=12 pt, Theme.px(240)=360 pt, Theme.px(10)=15 pt, Theme.px(20)=30 pt, Theme.px(520)=780 pt, Theme.px(40)=60 pt, Theme.px(640)=960 pt, Theme.px(16)=24 pt; scale=1 |
| `LiveTV.swift` | 9 | Theme.px(16)=24 pt, Theme.px(20)=30 pt, Theme.px(12)=18 pt, Theme.px(24)=36 pt, Theme.px(200)=300 pt, Theme.px(64)=96 pt; spacing=0 pt |
| `LiveTV+Zap.swift` | 6 | Theme.px(72)=108 pt, Theme.px(40)=60 pt, Theme.px(200)=300 pt, Theme.px(64)=96 pt |
| `MainViewContent+Navigation.swift` | 21 | Theme.px(6)=9 pt, Theme.px(22)=33 pt, Theme.px(12)=18 pt, Theme.px(40)=60 pt, Theme.px(16)=24 pt, Theme.px(2)=3 pt, Theme.px(4)=6 pt, Theme.px(32)=48 pt, Theme.px(24)=36 pt, Theme.px(14)=21 pt, Theme.px(1)=1,5 pt, Theme.px(80)=120 pt |
| `MainViewContent.swift` | 12 | Theme.px(80)=120 pt, Theme.px(20)=30 pt, Theme.px(12)=18 pt, Theme.px(1)=1,5 pt, Theme.px(40)=60 pt, Theme.px(16)=24 pt, Theme.px(480)=720 pt, Theme.px(32)=48 pt; spacing=0 pt |
| `Motion.swift` | 3 | Theme.px(10)=15 pt, Theme.px(14)=21 pt; padding=2 pt |
| `MusicCollectionView.swift` | 10 | padding=60 pt; frame=300 pt; MediaTheme.cardCornerRadius=16 pt; MediaTheme.compactSpacing=8 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.railSpacing=32 pt; MediaTheme.sectionSpacing=48 pt |
| `MusicHomeHeaderView.swift` | 7 | padding=60 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.focusReserve=16 pt; MediaTheme.sectionSpacing=48 pt |
| `MusicLibraryView.swift` | 8 | frame=84 pt; MediaTheme.cardSpacing=24 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.controlHorizontalPadding=24 pt; MediaTheme.railSpacing=32 pt; MediaTheme.rowCornerRadius=12 pt |
| `MusicLyricsView.swift` | 13 | padding=60 pt; frame=80 pt, frame=1080 pt, frame=840 pt; MediaTheme.compactSpacing=8 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.railSpacing=32 pt |
| `MusicMiniPlayerView.swift` | 21 | frame=520 pt; lineWidth=1 pt; MediaTheme.badgeCornerRadius=8 pt; MediaTheme.cardCornerRadius=16 pt; MediaTheme.cardSpacing=24 pt; MediaTheme.compactSpacing=8 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.miniPlayerArtworkSize=96 pt; MediaTheme.railSpacing=32 pt; MediaTheme.rowCornerRadius=12 pt |
| `MusicNowPlayingArtworkView.swift` | 5 | MediaTheme.cardCornerRadius=16 pt; MediaTheme.compactSpacing=8 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.nowPlayingArtworkSize=420 pt; MediaTheme.nowPlayingCompactArtworkSize=320 pt |
| `MusicNowPlayingBackground.swift` | 2 | MediaTheme.nowPlayingArtworkSize=420 pt |
| `MusicNowPlayingContentView.swift` | 11 | frame=720 pt; lineWidth=1 pt; MediaTheme.cardCornerRadius=16 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.pageMargin=64 pt; MediaTheme.railSpacing=32 pt; MediaTheme.sectionSpacing=48 pt |
| `MusicNowPlayingControlsView.swift` | 6 | frame=96 pt; MediaTheme.cardSpacing=24 pt; MediaTheme.compactSpacing=8 pt; MediaTheme.contentSpacing=16 pt |
| `MusicNowPlayingLyricsView.swift` | 5 | MediaTheme.contentSpacing=16 pt; MediaTheme.railSpacing=32 pt; MediaTheme.rowCornerRadius=12 pt |
| `MusicNowPlayingOptionsView.swift` | 5 | frame=720 pt; MediaTheme.cardSpacing=24 pt; MediaTheme.compactSpacing=8 pt; MediaTheme.pageMargin=64 pt; MediaTheme.railSpacing=32 pt |
| `MusicNowPlayingStateView.swift` | 5 | frame=720 pt; scale=1.4; MediaTheme.cardSpacing=24 pt; MediaTheme.pageMargin=64 pt; MediaTheme.sectionSpacing=48 pt |
| `MusicNowPlayingTransportView.swift` | 3 | frame=96 pt; MediaTheme.cardSpacing=24 pt; MediaTheme.contentSpacing=16 pt |
| `MusicNowPlayingView.swift` | 4 | MediaTheme.contentSpacing=16 pt; MediaTheme.pageMargin=64 pt; MediaTheme.railSpacing=32 pt |
| `MusicPlaylistPickerView.swift` | 5 | frame=780 pt, frame=900 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.railSpacing=32 pt |
| `MusicQueueContentView.swift` | 1 | MediaTheme.sectionSpacing=48 pt |
| `MusicQueueErrorView.swift` | 4 | frame=720 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.rowCornerRadius=12 pt |
| `MusicQueueRowView.swift` | 10 | MediaTheme.badgeCornerRadius=8 pt; MediaTheme.compactSpacing=8 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.songArtworkSize=84 pt; MediaTheme.songRowHeight=108 pt |
| `MusicQueueSectionView.swift` | 3 | MediaTheme.contentSpacing=16 pt |
| `MusicQueueView.swift` | 3 | MediaTheme.railSpacing=32 pt; MediaTheme.sectionSpacing=48 pt |
| `MusicSaveCollectionButtonView.swift` | 1 | MediaTheme.compactSpacing=8 pt |
| `MusicSavedCollectionsSectionView.swift` | 3 | MediaTheme.cardSpacing=24 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.focusReserve=16 pt |
| `MusicSongMenuModifier.swift` | 4 | padding=60 pt; frame=0 pt |
| `MusicSongMenu.swift` | 5 | frame=720 pt, frame=900 pt; MediaTheme.cardSpacing=24 pt; MediaTheme.compactSpacing=8 pt; MediaTheme.railSpacing=32 pt |
| `MusicStatisticsClearPanel.swift` | 6 | padding=2 pt; frame=620 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.rowCornerRadius=12 pt |
| `MusicStatisticsView.swift` | 5 | MediaTheme.cardSpacing=24 pt; MediaTheme.focusReserve=16 pt; MediaTheme.sectionSpacing=48 pt |
| `MusicView+Shelves.swift` | 33 | padding=12 pt, padding=4 pt; frame=72 pt, frame=30 pt, frame=36 pt, frame=64 pt; MediaTheme.badgeCornerRadius=8 pt; MediaTheme.cardCornerRadius=16 pt; MediaTheme.cardSpacing=24 pt; MediaTheme.collectionArtworkSize=252 pt; MediaTheme.compactSpacing=8 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.controlHeight=60 pt; MediaTheme.focusReserve=16 pt; MediaTheme.songArtworkSize=84 pt; MediaTheme.songCardWidth=540 pt; MediaTheme.songRowHeight=108 pt |
| `MusicView.swift` | 12 | padding=60 pt; MediaTheme.collectionArtworkSize=252 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.focusReserve=16 pt; MediaTheme.sectionSpacing=48 pt; MediaTheme.songArtworkSize=84 pt |
| `NavigationRoutes.swift` | 2 | Theme.px(40)=60 pt, Theme.px(8)=12 pt |
| `PageTitle.swift` | 1 | Theme.px(40)=60 pt |
| `PersonCard.swift` | 5 | Theme.px(8)=12 pt, Theme.px(96)=144 pt, Theme.px(1)=1,5 pt, Theme.px(120)=180 pt |
| `Places.swift` | 6 | Theme.px(12)=18 pt, Theme.px(10)=15 pt, Theme.px(16)=24 pt, Theme.px(8)=12 pt, Theme.px(32)=48 pt, Theme.px(64)=96 pt |
| `PlayerAnimeControl.swift` | 3 | Theme.px(10)=15 pt, Theme.px(4)=6 pt |
| `PlayerChannelBrowser+Row.swift` | 21 | Theme.px(96)=144 pt, Theme.px(54)=81 pt, Theme.px(14)=21 pt, Theme.px(44)=66 pt, Theme.px(6)=9 pt, Theme.px(4)=6 pt, Theme.px(8)=12 pt, Theme.px(12)=18 pt, Theme.px(10)=15 pt, Theme.px(3)=4,5 pt; lineWidth=2 pt; scale=1.02, scale=1 |
| `PlayerChannelBrowser.swift` | 21 | Theme.px(6)=9 pt, Theme.px(16)=24 pt, Theme.px(4)=6 pt, Theme.px(14)=21 pt, Theme.px(28)=42 pt, Theme.px(12)=18 pt, Theme.px(8)=12 pt, Theme.px(260)=390 pt, Theme.px(20)=30 pt, Theme.px(24)=36 pt, Theme.px(96)=144 pt, Theme.px(54)=81 pt; spacing=0 pt |
| `PlayerExtras.swift` | 5 | Theme.px(4)=6 pt, Theme.px(12)=18 pt, Theme.px(120)=180 pt, Theme.px(16)=24 pt |
| `PlayerScreen+Chrome.swift` | 22 | Theme.px(8)=12 pt, Theme.px(24)=36 pt, Theme.px(48)=72 pt, Theme.px(18)=27 pt, Theme.px(10)=15 pt, Theme.px(32)=48 pt, Theme.px(36)=54 pt, Theme.px(12)=18 pt, Theme.px(14)=21 pt, Theme.px(40)=60 pt, Theme.px(150)=225 pt; frame=0 pt; spacing=0 pt |
| `PlayerScreen+Controls.swift` | 62 | Theme.px(16)=24 pt, Theme.px(2)=3 pt, Theme.px(720)=1080 pt, Theme.px(10)=15 pt, Theme.px(12)=18 pt, Theme.px(32)=48 pt, Theme.px(28)=42 pt, Theme.px(48)=72 pt, Theme.px(14)=21 pt, Theme.px(8)=12 pt, Theme.px(4)=6 pt, Theme.px(20)=30 pt, Theme.px(64)=96 pt, Theme.px(560)=840 pt, Theme.px(3)=4,5 pt, Theme.px(1.5)=2,25 pt, Theme.px(7)=10,5 pt, Theme.px(240)=360 pt, Theme.px(210)=315 pt, Theme.px(6)=9 pt, Theme.px(24)=36 pt, Theme.px(5)=7,5 pt, Theme.px(18)=27 pt, Theme.px(44)=66 pt, Theme.px(1)=1,5 pt, Theme.px(52)=78 pt; frame=66 pt, frame=9 pt, frame=16 pt; spacing=0 pt |
| `PlayerScreen+Lyrics.swift` | 5 | Theme.px(120)=180 pt, Theme.px(18)=27 pt, Theme.px(28)=42 pt; MediaTheme.contentSpacing=16 pt |
| `PlayerScreen+Overlays.swift` | 10 | Theme.px(6)=9 pt, Theme.px(10)=15 pt, Theme.px(8)=12 pt, Theme.px(3)=4,5 pt, Theme.px(280)=420 pt, Theme.px(4)=6 pt, Theme.px(2)=3 pt, Theme.px(520)=780 pt; frame=0 pt |
| `PlayerScreen+Panels.swift` | 39 | Theme.px(20)=30 pt, Theme.px(12)=18 pt, Theme.px(560)=840 pt, Theme.px(480)=720 pt, Theme.px(400)=600 pt, Theme.px(10)=15 pt, Theme.px(8)=12 pt, Theme.px(40)=60 pt, Theme.px(110)=165 pt, Theme.px(4)=6 pt, Theme.px(112)=168 pt, Theme.px(63)=94,5 pt, Theme.px(6)=9 pt, Theme.px(2)=3 pt |
| `PlayerScreen+SkipBadge.swift` | 4 | Theme.px(168)=252 pt, Theme.px(56)=84 pt, Theme.px(18)=27 pt, Theme.px(10)=15 pt |
| `PlayerScreen+Skip.swift` | 29 | Theme.px(14)=21 pt, Theme.px(144)=216 pt, Theme.px(81)=121,5 pt, Theme.px(8)=12 pt, Theme.px(6)=9 pt, Theme.px(440)=660 pt, Theme.px(1)=1,5 pt, Theme.px(12)=18 pt, Theme.px(128)=192 pt, Theme.px(72)=108 pt, Theme.px(4)=6 pt, Theme.px(520)=780 pt, Theme.px(18)=27 pt |
| `PlayerScreen.swift` | 10 | Theme.px(16)=24 pt, Theme.px(12)=18 pt, Theme.px(32)=48 pt, Theme.px(560)=840 pt, Theme.px(20)=30 pt, Theme.px(40)=60 pt; scale=1.4 |
| `PlayerScreen+YouTubeInfo.swift` | 8 | padding=12 pt; frame=64 pt, frame=132 pt; MediaTheme.badgeCornerRadius=8 pt; MediaTheme.cardSpacing=24 pt; MediaTheme.compactSpacing=8 pt; MediaTheme.contentSpacing=16 pt |
| `PlayerScreen+YouTubePreferences.swift` | 1 | Theme.px(8)=12 pt |
| `PlayerScreen+YouTubeQuality.swift` | 2 | Theme.px(8)=12 pt, Theme.px(12)=18 pt |
| `PlayerWaitingOverlay.swift` | 2 | scale=1.6 |
| `PlayFlow.swift` | 10 | Theme.px(12)=18 pt, Theme.px(20)=30 pt, Theme.px(24)=36 pt, Theme.px(40)=60 pt, Theme.px(16)=24 pt, Theme.px(760)=1140 pt |
| `PosterGrid.swift` | 8 | Theme.px(16)=24 pt, Theme.px(168)=252 pt, Theme.px(28)=42 pt |
| `PosterLink.swift` | 9 | Theme.px(8)=12 pt, Theme.px(2)=3 pt |
| `SearchView+Results.swift` | 10 | Theme.px(8)=12 pt, Theme.px(16)=24 pt |
| `SearchView.swift` | 3 | Theme.px(200)=300 pt, Theme.px(160)=240 pt, Theme.px(90)=135 pt |
| `SeasonPosterPicker.swift` | 6 | Theme.px(10)=15 pt, Theme.px(8)=12 pt, Theme.px(4)=6 pt |
| `SeeAllCatalogCard.swift` | 10 | Theme.px(168)=252 pt, Theme.px(252)=378 pt, Theme.px(12)=18 pt, Theme.px(48)=72 pt, Theme.px(2)=3 pt, Theme.px(8)=12 pt, Theme.px(1)=1,5 pt |
| `SettingsChrome.swift` | 27 | Theme.px(14)=21 pt, Theme.px(1)=1,5 pt, Theme.px(8)=12 pt, Theme.px(12)=18 pt, Theme.px(4)=6 pt, Theme.px(10)=15 pt, Theme.px(44)=66 pt, Theme.px(20)=30 pt, Theme.px(480)=720 pt, Theme.px(600)=900 pt, Theme.px(16)=24 pt; frame=520 pt, frame=420 pt |
| `SettingsPresentation.swift` | 3 | Theme.px(16)=24 pt |
| `Settings.swift` | 43 | Theme.px(24)=36 pt, Theme.px(32)=48 pt, Theme.px(260)=390 pt, Theme.px(28)=42 pt, Theme.px(16)=24 pt, Theme.px(64)=96 pt, Theme.px(8)=12 pt, Theme.px(12)=18 pt, Theme.px(2)=3 pt, Theme.px(1)=1,5 pt, Theme.px(4)=6 pt, Theme.px(48)=72 pt, Theme.px(10)=15 pt, Theme.px(52)=78 pt; frame=520 pt; spacing=0 pt |
| `SettingsView+About.swift` | 4 | Theme.px(16)=24 pt, Theme.px(12)=18 pt, Theme.px(52)=78 pt |
| `SettingsView+Account.swift` | 1 | Theme.px(4)=6 pt |
| `SettingsView+Addons.swift` | 14 | Theme.px(4)=6 pt, Theme.px(12)=18 pt, Theme.px(2)=3 pt, Theme.px(8)=12 pt, Theme.px(36)=54 pt, Theme.px(56)=84 pt |
| `SettingsView+Data.swift` | 10 | Theme.px(16)=24 pt, Theme.px(28)=42 pt, Theme.px(900)=1350 pt, Theme.px(520)=780 pt |
| `SettingsView+IPTV.swift` | 21 | Theme.px(8)=12 pt, Theme.px(16)=24 pt, Theme.px(4)=6 pt, Theme.px(12)=18 pt, Theme.px(66)=99 pt, Theme.px(2)=3 pt, Theme.px(28)=42 pt, Theme.px(900)=1350 pt, Theme.px(520)=780 pt |
| `SettingsView+Subtitles.swift` | 4 | Theme.px(480)=720 pt, Theme.px(270)=405 pt, Theme.px(12)=18 pt |
| `SettingsView+YouTube.swift` | 1 | Theme.px(28)=42 pt |
| `Shell.swift` | 18 | Theme.px(232)=348 pt, Theme.px(56)=84 pt, Theme.px(24)=36 pt, Theme.px(16)=24 pt, Theme.px(48)=72 pt, Theme.px(8)=12 pt, Theme.px(22)=33 pt, Theme.px(10)=15 pt, Theme.px(12)=18 pt, Theme.px(40)=60 pt; spacing=0 pt |
| `SortFilterBar.swift` | 6 | Theme.px(8)=12 pt, Theme.px(1)=1,5 pt, Theme.px(24)=36 pt, Theme.px(4)=6 pt |
| `StremioSignInView.swift` | 10 | Theme.px(28)=42 pt, Theme.px(64)=96 pt, Theme.px(560)=840 pt, Theme.px(280)=420 pt, Theme.px(16)=24 pt, Theme.px(12)=18 pt, Theme.px(6)=9 pt |
| `Theme+Styles.swift` | 30 | Theme.px(20)=30 pt, Theme.px(48)=72 pt, Theme.px(18)=27 pt, Theme.px(1)=1,5 pt, Theme.px(13)=19,5 pt, Theme.px(40)=60 pt, Theme.px(44)=66 pt, Theme.px(6)=9 pt, Theme.px(8)=12 pt, Theme.px(12)=18 pt, Theme.px(10)=15 pt, Theme.px(4)=6 pt, Theme.px(32)=48 pt; scale=1 |
| `TMDBSettings.swift` | 7 | Theme.px(20)=30 pt, Theme.px(560)=840 pt, Theme.px(240)=360 pt, Theme.px(12)=18 pt, Theme.px(24)=36 pt |
| `TrailingIconLabel.swift` | 1 | Theme.px(6)=9 pt |
| `TVApp.swift` | 1 | Theme.px(620)=930 pt |
| `TwitchAdBlockOverlay.swift` | 2 | Theme.px(12)=18 pt, Theme.px(32)=48 pt |
| `TwitchChatOverlay.swift` | 8 | Theme.px(14)=21 pt, Theme.px(10)=15 pt, Theme.px(8)=12 pt, Theme.px(16)=24 pt, Theme.px(360)=540 pt, Theme.px(2)=3 pt; spacing=0 pt |
| `TwitchLinkView.swift` | 14 | Theme.px(28)=42 pt, Theme.px(640)=960 pt, Theme.px(16)=24 pt, Theme.px(48)=72 pt, Theme.px(900)=1350 pt, Theme.px(36)=54 pt, Theme.px(240)=360 pt, Theme.px(14)=21 pt, Theme.px(12)=18 pt |
| `TwitchLiveView.swift` | 23 | Theme.px(16)=24 pt, Theme.px(40)=60 pt, Theme.px(12)=18 pt, Theme.px(8)=12 pt, Theme.px(560)=840 pt, Theme.px(160)=240 pt, Theme.px(214)=321 pt, Theme.px(304)=456 pt, Theme.px(171)=256,5 pt, Theme.px(2)=3 pt, Theme.px(10)=15 pt, Theme.px(4)=6 pt |
| `Versions.swift` | 48 | Theme.px(896)=1344 pt, Theme.px(612)=918 pt, Theme.px(16)=24 pt, Theme.px(1)=1,5 pt, Theme.px(40)=60 pt, Theme.px(180)=270 pt, Theme.px(12)=18 pt, Theme.px(4)=6 pt, Theme.px(8)=12 pt, Theme.px(20)=30 pt, Theme.px(6)=9 pt, Theme.px(48)=72 pt, Theme.px(10)=15 pt, Theme.px(32)=48 pt, Theme.px(2)=3 pt, Theme.px(36)=54 pt, Theme.px(3)=4,5 pt; spacing=0 pt; scale=0.7, scale=0.6 |
| `WatchedBadge.swift` | 3 | Theme.px(6)=9 pt, Theme.px(10)=15 pt |
| `YouTubeCard.swift` | 13 | padding=12 pt, padding=4 pt; frame=72 pt, frame=4 pt; MediaTheme.badgeCornerRadius=8 pt; MediaTheme.cardCornerRadius=16 pt; MediaTheme.compactSpacing=8 pt; MediaTheme.contentSpacing=16 pt |
| `YouTubeCollectionView.swift` | 7 | frame=960 pt; MediaTheme.cardCornerRadius=16 pt; MediaTheme.cardSpacing=24 pt; MediaTheme.compactSpacing=8 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.railSpacing=32 pt |
| `YouTubeDescriptionView.swift` | 3 | frame=960 pt; MediaTheme.contentSpacing=16 pt |
| `YouTubeDetailView.swift` | 19 | padding=12 pt; frame=960 pt, frame=144 pt; lineWidth=1 pt; MediaTheme.badgeCornerRadius=8 pt; MediaTheme.cardCornerRadius=16 pt; MediaTheme.cardSpacing=24 pt; MediaTheme.compactSpacing=8 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.controlHorizontalPadding=24 pt; MediaTheme.sectionSpacing=48 pt |
| `YouTubeDiagnosticPanel.swift` | 5 | Theme.px(16)=24 pt, Theme.px(12)=18 pt, Theme.px(28)=42 pt, Theme.px(1000)=1500 pt, Theme.px(600)=900 pt |
| `YouTubeDiagnosticQRContent.swift` | 3 | Theme.px(16)=24 pt, Theme.px(320)=480 pt |
| `YouTubeDiscoveryGrid.swift` | 1 | MediaTheme.focusReserve=16 pt |
| `YouTubeDVRTimeLabel.swift` | 3 | Theme.px(8)=12 pt, Theme.px(3)=4,5 pt |
| `YouTubeDVRTrack.swift` | 6 | Theme.px(14)=21 pt, Theme.px(7)=10,5 pt, Theme.px(8)=12 pt, Theme.px(4)=6 pt, Theme.px(16)=24 pt |
| `YouTubeExplorePicker.swift` | 2 | MediaTheme.contentSpacing=16 pt; MediaTheme.focusReserve=16 pt |
| `YouTubeFollowButtonView.swift` | 1 | MediaTheme.contentSpacing=16 pt |
| `YouTubeHeroView.swift` | 5 | frame=0.60 pt; MediaTheme.cardCornerRadius=16 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.railSpacing=32 pt |
| `YouTubeHistoryView.swift` | 1 | MediaTheme.cardSpacing=24 pt |
| `YouTubeHomeNavigationView.swift` | 2 | MediaTheme.contentSpacing=16 pt; MediaTheme.focusReserve=16 pt |
| `YouTubeItemMenuModifier.swift` | 2 | frame=0 pt |
| `YouTubeItemMenuView.swift` | 4 | frame=720 pt; MediaTheme.compactSpacing=8 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.railSpacing=32 pt |
| `YouTubeLayout.swift` | 4 | MediaTheme.cardSpacing=24 pt; MediaTheme.railSpacing=32 pt; MediaTheme.sectionSpacing=48 pt |
| `YouTubeLocalDataTransferPanel.swift` | 9 | Theme.px(20)=30 pt, Theme.px(560)=840 pt, Theme.px(240)=360 pt, Theme.px(12)=18 pt, Theme.px(24)=36 pt, Theme.px(640)=960 pt, Theme.px(16)=24 pt |
| `YouTubeLocalSubscriptionCardView.swift` | 5 | frame=30 pt, frame=72 pt; MediaTheme.collectionArtworkSize=252 pt; MediaTheme.compactSpacing=8 pt |
| `YouTubePageContentView.swift` | 1 | MediaTheme.contentSpacing=16 pt |
| `YouTubePlayerQueueMenu.swift` | 6 | frame=720 pt, frame=0 pt; MediaTheme.compactSpacing=8 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.railSpacing=32 pt |
| `YouTubePlayerUpNextRail.swift` | 16 | padding=12 pt, padding=4 pt; frame=370 pt, frame=68 pt, frame=30 pt; lineWidth=1 pt; MediaTheme.badgeCornerRadius=8 pt; MediaTheme.cardCornerRadius=16 pt; MediaTheme.compactSpacing=8 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.focusReserve=16 pt |
| `YouTubeRelatedHistorySectionView.swift` | 2 | MediaTheme.contentSpacing=16 pt; MediaTheme.focusReserve=16 pt |
| `YouTubeResumeSectionView.swift` | 3 | MediaTheme.contentSpacing=16 pt; MediaTheme.focusReserve=16 pt |
| `YouTubeRoadmapHomeView.swift` | 2 | MediaTheme.contentSpacing=16 pt |
| `YouTubeRoadmapItemMenuModifier.swift` | 2 | frame=0 pt |
| `YouTubeRow.swift` | 9 | frame=480 pt, frame=4 pt, frame=159 pt; MediaTheme.badgeCornerRadius=8 pt; MediaTheme.compactSpacing=8 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.controlHorizontalPadding=24 pt |
| `YouTubeSearchAuxiliaryView.swift` | 6 | MediaTheme.cardSpacing=24 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.controlHeight=60 pt |
| `YouTubeSearchBar.swift` | 2 | MediaTheme.contentSpacing=16 pt |
| `YouTubeSearchFiltersView.swift` | 3 | MediaTheme.contentSpacing=16 pt; MediaTheme.focusReserve=16 pt |
| `YouTubeSectionPicker.swift` | 2 | MediaTheme.contentSpacing=16 pt; MediaTheme.focusReserve=16 pt |
| `YouTubeShelfRow.swift` | 2 | MediaTheme.contentSpacing=16 pt; MediaTheme.focusReserve=16 pt |
| `YouTubeSponsorBlock.swift` | 2 | frame=0 pt |
| `YouTubeSubscriptionsRemoteView.swift` | 1 | MediaTheme.contentSpacing=16 pt |
| `YouTubeSubscriptionsSectionView.swift` | 3 | MediaTheme.cardSpacing=24 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.focusReserve=16 pt |
| `YouTubeWatchLaterSectionView.swift` | 3 | MediaTheme.cardSpacing=24 pt; MediaTheme.contentSpacing=16 pt; MediaTheme.focusReserve=16 pt |
| `ZapBanner+Layout.swift` | 27 | padding=12 pt, padding=4 pt, padding=18 pt, padding=8 pt, padding=14 pt; frame=640 pt, frame=14 pt, frame=32 pt, frame=72 pt; spacing=18 pt, spacing=12 pt, spacing=0 pt, spacing=10 pt, spacing=14 pt, spacing=16 pt, spacing=2 pt; cornerRadius=10 pt; lineWidth=1 pt, lineWidth=2 pt; scale=0, scale=1 |
