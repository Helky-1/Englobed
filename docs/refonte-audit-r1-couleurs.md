# Refonte R1 — couleurs codées en dur

Base : `main` `bf3ab6f`. **108 occurrences RGB/hex dans 32 fichiers** et **350 occurrences de couleurs standard dans 104 fichiers**. Les jetons centralisés et les aperçus `#Preview` sont inclus. Les palettes utilisateur (accent et sous-titres) sont inventoriées mais **doivent rester fonctionnelles** : leur présence n’est pas, à elle seule, un écart.

## Occurrences RGB/hex

| Fichier:ligne | Valeur |
| --- | --- |
| `ChannelLogo.swift:37` | `Color(hue: hue, saturation: 0.42, brightness: 0.28)` |
| `DesignSystem/EnglobedTheme.swift:34` | `Color(red: 7 / 255, green: 7 / 255, blue: 7 / 255)` |
| `DesignSystem/EnglobedTheme.swift:36` | `Color(red: 159 / 255, green: 146 / 255, blue: 255 / 255)` |
| `DesignSystem/EnglobedTheme.swift:37` | `Color(red: 97 / 255, green: 82 / 255, blue: 223 / 255)` |
| `DesignSystem/EnglobedTheme.swift:45` | `Color(white: 17 / 255).opacity(0.97)` |
| `DesignSystem/EnglobedTheme.swift:55` | `Color(red: 1, green: 0.45, blue: 0.45)` |
| `DesignSystem/EnglobedTheme.swift:82` | `Color(white: 209 / 255)` |
| `DesignSystem/EnglobedTheme.swift:83` | `Color(white: 202 / 255)` |
| `DesignSystem/EnglobedTheme.swift:84` | `Color(white: 143 / 255)` |
| `DesignSystem/EnglobedTheme.swift:86` | `Color(white: 110 / 255)` |
| `DesignSystem/EnglobedTheme.swift:87` | `Color(white: 54 / 255)` |
| `DesignSystem/EnglobedTheme.swift:88` | `Color(white: 28 / 255)` |
| `DesignSystem/EnglobedTheme.swift:89` | `Color(white: 16 / 255)` |
| `DesignSystem/EnglobedTheme.swift:90` | `Color(red: 250 / 255, green: 204 / 255, blue: 21 / 255)` |
| `DesignSystem/EnglobedTheme.swift:140` | `UIColor(red: r1 + (r2 - r1) * share, green: g1 + (g2 - g1) * share, blue: b1 + (b2 - b1) * share, alpha: a1 + (a2 - a1) * share)` |
| `DesignSystem/MediaTheme.swift:5` | `Color(red: 17 / 255, green: 17 / 255, blue: 16 / 255)` |
| `DesignSystem/MediaTheme.swift:6` | `Color(red: 29 / 255, green: 28 / 255, blue: 26 / 255)` |
| `DesignSystem/MediaTheme.swift:7` | `Color(red: 244 / 255, green: 242 / 255, blue: 237 / 255)` |
| `DesignSystem/MediaTheme.swift:8` | `Color(red: 8 / 255, green: 8 / 255, blue: 7 / 255)` |
| `DesignSystem/MediaTheme.swift:9` | `Color(red: 199 / 255, green: 195 / 255, blue: 187 / 255)` |
| `DesignSystem/MediaTheme.swift:10` | `Color(red: 146 / 255, green: 141 / 255, blue: 132 / 255)` |
| `GuestMainView.swift:47` | `Color(white: 17 / 255).opacity(0.96)` |
| `GuideUIKitHeaderReusableView.swift:40` | `UIColor(white: 16 / 255, alpha: 0.96)` |
| `GuideUIKitHeaderReusableView.swift:45` | `UIColor(white: 16 / 255, alpha: 0.55)` |
| `GuideUIKitHeaderReusableView.swift:195` | `UIColor(white: 143 / 255, alpha: 1)` |
| `GuideUIKitRowCell.swift:61` | `UIColor(white: 209 / 255, alpha: 1)` |
| `GuideUIKitRowCell.swift:75` | `UIColor(white: 143 / 255, alpha: 1)` |
| `GuideUIKitRowCell.swift:89` | `UIColor(white: 16 / 255, alpha: 0.35)` |
| `GuideUIKitRowCell.swift:94` | `UIColor(white: 143 / 255, alpha: 1)` |
| `GuideUIKitRowCell.swift:226` | `UIColor(white: 16 / 255, alpha: 0.55)` |
| `GuideUIKitRowCell.swift:248` | `UIColor( hue: CGFloat(hue), saturation: 0.42, brightness: 0.28, alpha: 1 )` |
| `GuideUIKitRowCell.swift:350` | `UIColor(white: 28 / 255, alpha: 1)` |
| `LiveTV.swift:158` | `Color(white: 17 / 255)` |
| `MainViewContent+Navigation.swift:258` | `Color(white: 17 / 255).opacity(0.85)` |
| `MainViewContent.swift:224` | `Color(white: 17 / 255).opacity(0.95)` |
| `MainViewContent.swift:241` | `Color(white: 17 / 255).opacity(0.96)` |
| `PlayerChannelBrowser.swift:120` | `Color(white: 0.07)` |
| `PlayerScreen+Controls.swift:338` | `Color(white: 17 / 255).opacity(0.95)` |
| `PlayerScreen+Panels.swift:175` | `Color(white: 11 / 255).opacity(0.95)` |
| `PlayerScreen+Panels.swift:407` | `Color(white: 0.12)` |
| `PlayerScreen+Skip.swift:244` | `Color(white: 17 / 255).opacity(0.95)` |
| `PlayerScreen+Skip.swift:346` | `Color(white: 17 / 255).opacity(0.95)` |
| `PlayerScreen+Skip.swift:367` | `Color(white: 17 / 255).opacity(0.95)` |
| `PlayerScreen.swift:104` | `Color(white: 17 / 255).opacity(0.95)` |
| `PlayerScreen.swift:138` | `Color(white: 17 / 255).opacity(0.95)` |
| `Preferences.swift:465` | `#ffffff` |
| `Preferences.swift:466` | `#000000` |
| `Preferences.swift:471` | `#000000` |
| `SettingsChrome.swift:50` | `Color(red: 3 / 255, green: 7 / 255, blue: 18 / 255)` |
| `SettingsChrome.swift:132` | `Color(white: 17 / 255)` |
| `SettingsChrome.swift:239` | `Color(red: 3 / 255, green: 7 / 255, blue: 18 / 255).opacity(0.7)` |
| `SettingsPresentation.swift:74` | `Color(white: 17 / 255)` |
| `SettingsPresentation.swift:89` | `Color(white: 17 / 255)` |
| `SettingsPresentation.swift:110` | `Color(white: 17 / 255)` |
| `Settings.swift:319` | `Color(white: 55 / 255).opacity(0.4)` |
| `SettingsView+Addons.swift:63` | `Color(white: 40 / 255)` |
| `SettingsView+Addons.swift:84` | `Color(red: 248 / 255, green: 113 / 255, blue: 113 / 255)` |
| `SettingsView+Data.swift:170` | `Color(white: 17 / 255)` |
| `SettingsView+Data.swift:203` | `Color(white: 17 / 255)` |
| `SettingsView+Interface.swift:56` | `#3b82f6` |
| `SettingsView+Interface.swift:56` | `#0ea5e9` |
| `SettingsView+Interface.swift:56` | `#14b8a6` |
| `SettingsView+Interface.swift:57` | `#22c55e` |
| `SettingsView+Interface.swift:57` | `#f59e0b` |
| `SettingsView+Interface.swift:57` | `#f97316` |
| `SettingsView+Interface.swift:57` | `#ef4444` |
| `SettingsView+Interface.swift:58` | `#ec4899` |
| `SettingsView+Interface.swift:58` | `#8b5cf6` |
| `SettingsView+Interface.swift:61` | `#000000` |
| `SettingsView+Interface.swift:61` | `#1c1c1f` |
| `SettingsView+Interface.swift:61` | `#1e2836` |
| `SettingsView+Interface.swift:62` | `#0a1846` |
| `SettingsView+Interface.swift:62` | `#24102e` |
| `SettingsView+Interface.swift:62` | `#0c2018` |
| `SettingsView+Interface.swift:62` | `#2a0c12` |
| `SettingsView+IPTV.swift:347` | `Color(white: 17 / 255)` |
| `SettingsView+Subtitles.swift:81` | `UIColor(white: 0.12, alpha: 1)` |
| `SettingsView+Subtitles.swift:36` | `#ffffff` |
| `SettingsView+Subtitles.swift:37` | `#ffffff` |
| `SettingsView+Subtitles.swift:37` | `#ffff00` |
| `SettingsView+Subtitles.swift:37` | `#d1d1d1` |
| `SettingsView+Subtitles.swift:38` | `#00ffff` |
| `SettingsView+Subtitles.swift:38` | `#00ff00` |
| `SettingsView+Subtitles.swift:42` | `#000000` |
| `SettingsView+Subtitles.swift:47` | `#000000` |
| `SettingsView+Subtitles.swift:60` | `#000000` |
| `SettingsView+Subtitles.swift:60` | `#ffffff` |
| `SettingsView+Subtitles.swift:60` | `#d1d1d1` |
| `SettingsView+Subtitles.swift:60` | `#ffff00` |
| `SettingsView+Subtitles.swift:61` | `#00ffff` |
| `SettingsView+Subtitles.swift:61` | `#00ff00` |
| `Shared/SubtitleOverlayView.swift:234` | `UIColor(red: CGFloat(c.r) / 255, green: CGFloat(c.g) / 255, blue: CGFloat(c.b) / 255, alpha: 1)` |
| `Shared/Support.swift:41` | `UIColor(red: channel(16), green: channel(8), blue: channel(0), alpha: 1)` |
| `Shared/Support.swift:42` | `UIColor(red: channel(16), green: channel(8), blue: channel(0), alpha: channel(24))` |
| `StremioSignInView.swift:60` | `Color(red: 1, green: 0.45, blue: 0.45)` |
| `TVApp.swift:84` | `Color(red: 1, green: 0.45, blue: 0.45)` |
| `TVApp.swift:96` | `Color(red: 30 / 255, green: 32 / 255, blue: 70 / 255).opacity(0.8)` |
| `TwitchChatOverlay.swift:61` | `Color( red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255 )` |
| `TwitchLiveView.swift:59` | `Color(white: 17 / 255)` |
| `Versions.swift:53` | `Color(white: 17 / 255)` |
| `Versions.swift:83` | `Color(white: 17 / 255).opacity(0.3)` |
| `Versions.swift:83` | `Color(white: 17 / 255).opacity(0.7)` |
| `Versions.swift:83` | `Color(white: 17 / 255)` |
| `Versions.swift:564` | `Color(white: 17 / 255)` |
| `Versions.swift:574` | `Color(white: 17 / 255)` |
| `Versions.swift:585` | `Color(white: 17 / 255)` |
| `YouTubeLocalDataTransferPanel.swift:66` | `Color(white: 17 / 255)` |
| `YouTubePlayerUpNextRail.swift:46` | `Color(white: 17 / 255).opacity(0.95)` |

## Couleurs standard par fichier

| Fichier | Occurrences | Valeurs uniques |
| --- | ---: | --- |
| `ArtWash.swift` | 3 | Color.black.opacity(0.55), Color.black.opacity(0.4) |
| `CardPreview.swift` | 2 | .black.opacity(0.85), .clear |
| `ChannelLogo.swift` | 1 | Color.clear |
| `ContentState.swift` | 5 | Color.clear, .red, Color.white.opacity(0.16), .clear |
| `DesignSystem/EnglobedFocusStyle.swift` | 1 | .black.opacity(shadowOpacity) |
| `DesignSystem/EnglobedRailBackground.swift` | 1 | .clear |
| `DesignSystem/EnglobedTheme.swift` | 5 | Color.black.opacity(0.72), Color.white.opacity(0.1), .white, .red |
| `DesignSystem/MediaButtonStyle.swift` | 1 | .clear |
| `DesignSystem/MediaFocusStyle.swift` | 1 | .black.opacity(showsElevation ? 0.32 : 0) |
| `DesignSystem/MediaTheme.swift` | 1 | Color.white.opacity(0.1) |
| `DetailView+Header.swift` | 8 | .white.opacity(0.1), .black.opacity(0.6), .white.opacity(0.15), Color.white.opacity(0.1), Color.white.opacity(0.08), Color.white.opacity(0.06), Color.white.opacity(0.18) |
| `DetailView+Library.swift` | 1 | .white |
| `DetailView.swift` | 2 | .white, Color.white.opacity(0.08) |
| `EpisodeCard.swift` | 1 | .black.opacity(0.75) |
| `GuestMainView.swift` | 1 | Color.black.opacity(0.55) |
| `GuideUIKitChannelListController.swift` | 2 | .clear |
| `GuideUIKitHeaderReusableView.swift` | 4 | .clear, UIColor.red.withAlphaComponent(0.18), .red, UIColor.red.withAlphaComponent(0.9) |
| `GuideUIKitRowCell.swift` | 6 | .clear, .white, UIColor.red.withAlphaComponent(0.85), UIColor.black |
| `Home+LiveRow.swift` | 2 | .white, .black.opacity(0.55) |
| `Home+WideRow.swift` | 7 | Color.clear, .black.opacity(0.75), .clear, .black.opacity(0.55), .black.opacity(0.78), .white.opacity(0.92), .white |
| `IPTVSettings.swift` | 3 | .white |
| `IPTVStore+Catalog.swift` | 1 | .white |
| `IPTVStreamLabels.swift` | 1 | .white |
| `ItemBackdrop.swift` | 12 | .clear, .black |
| `Language.swift` | 1 | .white |
| `LivePlaybackBar.swift` | 4 | .white, Color.red.opacity(0.9), Color.white.opacity(0.25) |
| `LiveTV+Grid.swift` | 1 | .red |
| `LiveTV+GuideChannels.swift` | 7 | Color.clear, Color.red, Color.red.opacity(0.18), Color.red.opacity(0.9), Color.red.opacity(0.85), .white |
| `LiveTV+Guide.swift` | 1 | .white |
| `LiveTV+Rows.swift` | 6 | Color.black, Color.white, Color.white.opacity(0.12), Color.clear |
| `LiveTV.swift` | 2 | Color.black.opacity(0.7), .clear |
| `LocalPairingServer+YouTubeData.swift` | 7 | .white |
| `MainViewContent+Navigation.swift` | 1 | .white.opacity(0.1) |
| `MainViewContent.swift` | 8 | .white, .white.opacity(0.1), Color.black.opacity(0.55), Color.clear, .clear, .black, Color.black |
| `MusicLyricsView.swift` | 1 | .white |
| `MusicNowPlayingBackground.swift` | 2 | Color.clear, Color.black.opacity(0.32) |
| `MusicPlaylistPickerView.swift` | 1 | .white |
| `MusicQueueContentView.swift` | 5 | .clear |
| `MusicQueueFocus.swift` | 2 | .clear |
| `MusicSaveCollectionButtonView.swift` | 1 | .white |
| `MusicStatisticsClearPanel.swift` | 2 | Color.black.opacity(0.72), .clear |
| `MusicStore.swift` | 4 | .white |
| `MusicView+Shelves.swift` | 1 | .black.opacity(0.72) |
| `PersonCard.swift` | 1 | .white.opacity(0.1) |
| `PlaybackModels.swift` | 1 | .white |
| `PlayerAnimeControl.swift` | 1 | .white |
| `PlayerChannelBrowser+Row.swift` | 7 | Color.red, Color.white, Color.white.opacity(0.10), Color.white.opacity(0.12), Color.clear, Color.white.opacity(0.9) |
| `PlayerChannelBrowser.swift` | 4 | Color.black, Color.black.opacity(0), Color.black.opacity(0.85) |
| `PlayerExtras.swift` | 1 | .black.opacity(0.7) |
| `PlayerScreen+Chrome.swift` | 4 | Color.clear, .black.opacity(0.6), .black.opacity(0.7), .white |
| `PlayerScreen+Controls.swift` | 27 | .black.opacity(0.85), .clear, Color.red.opacity(0.85), .black.opacity(0.9), .black.opacity(0.5), .white, .white.opacity(0.2), .white.opacity(0.35), Color.black, .white.opacity(0.6), .black.opacity(0.7), .black, Color.white, Color.black.opacity(0.65), .white.opacity(focused ? 0 : 0.4), Color.white.opacity(0.85), Color.white.opacity(0.16) |
| `PlayerScreen+Lyrics.swift` | 1 | Color.white |
| `PlayerScreen+Overlays.swift` | 4 | Color.clear, .white, Color.white.opacity(0.16), .white.opacity(0.15) |
| `PlayerScreen+Panels.swift` | 4 | Color.black, Color.white, Color.clear |
| `PlayerScreen+SkipBadge.swift` | 1 | .black.opacity(0.65) |
| `PlayerScreen+Skip.swift` | 3 | .white.opacity(0.1) |
| `PlayerScreen.swift` | 3 | Color.black, .white |
| `PlayerView+Lifecycle.swift` | 1 | .white |
| `PlayerView+Skip.swift` | 2 | .white |
| `PlayerView.swift` | 1 | .black |
| `PlayFlow.swift` | 1 | .clear |
| `PosterLink.swift` | 2 | .white |
| `Preferences.swift` | 3 | .white, .black |
| `RemoteImage.swift` | 1 | Color.clear |
| `SearchView.swift` | 1 | Color.clear |
| `SeasonPosterPicker.swift` | 3 | Color.white.opacity(0.85), Color.white.opacity(0.12), Color.white |
| `SeeAllCatalogCard.swift` | 6 | Color.white, Color.white.opacity(0.1), Color.black, Color.white.opacity(focused ? 0.08 : 0.04), Color.white.opacity(0.08) |
| `SettingsChrome.swift` | 8 | Color.white.opacity(0.1), Color.white, Color.white.opacity(focused ? 0.2 : selected ? 0.1 : 0), Color.black.opacity(0.6), .white.opacity(0.1), .white |
| `SettingsPresentation.swift` | 3 | Color.black.opacity(0.7) |
| `Settings.swift` | 2 | .clear, Color.purple.opacity(0.1) |
| `SettingsView+Data.swift` | 2 | Color.black.opacity(0.7) |
| `SettingsView+IPTV.swift` | 2 | .white, Color.black.opacity(0.7) |
| `Shared/SubtitleOverlayView.swift` | 11 | UIColor.white, UIColor.black, UIColor.clear, .white, .black, .clear, .red, UIColor.black.withAlphaComponent(0.8) |
| `Shell.swift` | 5 | Color.white, Color.white.opacity(current ? 0.12 : 0), Color.white.opacity(current ? 0.14 : 0) |
| `SortFilterBar.swift` | 1 | .white.opacity(0.15) |
| `StremioLibraryBridge+Board.swift` | 1 | .white |
| `StremioLibraryBridge+Diagnostics.swift` | 4 | .white |
| `StremioLibraryBridge+Episodes.swift` | 3 | .white |
| `StremioLibraryBridge.swift` | 1 | .white |
| `StremioSignInView.swift` | 3 | .white |
| `StremioUIBridge.swift` | 2 | .white |
| `Theme+Styles.swift` | 21 | .black, .white, Color.white.opacity(0.12), Color.black.opacity(0.25), Color.white, Color.white.opacity(0.18), Color.white.opacity(selected ? 0.28 : 0), Color.white.opacity(current ? 0.14 : (focused ? 0.08 : 0.04), Color.white.opacity(0.06), Color.white.opacity(0.08), Color.white.opacity(0.03), .white.opacity(0.3), .white.opacity(0.15), .white.opacity(0.25) |
| `TMDBSettings.swift` | 2 | .white |
| `TVApp.swift` | 1 | .clear |
| `TwitchAdBlockOverlay.swift` | 3 | Color.black, .white, .white.opacity(0.72) |
| `TwitchChatOverlay.swift` | 2 | Color.black.opacity(0.55), .white |
| `TwitchLinkView.swift` | 1 | .white |
| `TwitchLiveView.swift` | 6 | Color.black.opacity(0.7), .clear, .black.opacity(0.75), .white, .black.opacity(0.65) |
| `Versions.swift` | 17 | Color.black.opacity(0.6), .white.opacity(0.1), .black.opacity(0.6), .white, .black.opacity(0.4), Color.white, Color.white.opacity(0.1), Color.black, Color.white.opacity(focused ? 0.06 : 0.03), Color.white.opacity(0.05), Color.white.opacity(0.12), Color.clear, Color.white.opacity(0.08) |
| `WatchedBadge.swift` | 1 | .white |
| `YouTubeBrowserView.swift` | 1 | .white |
| `YouTubeCard.swift` | 3 | .black.opacity(0.72), .black.opacity(0.78), .white |
| `YouTubeDetailView.swift` | 1 | .black.opacity(0.6) |
| `YouTubeDVRTimeLabel.swift` | 1 | Color.red.opacity(0.85) |
| `YouTubeDVRTrack.swift` | 2 | .white.opacity(0.2), .white |
| `YouTubeHeroView.swift` | 2 | .clear, .black.opacity(0.88) |
| `YouTubeLegacyBrowserView.swift` | 1 | .white |
| `YouTubeLocalDataTransferPanel.swift` | 1 | .white |
| `YouTubePlayerUpNextRail.swift` | 1 | .black.opacity(0.78) |
| `YouTubeSearchBar.swift` | 1 | .white |
| `YouTubeSponsorBlock.swift` | 1 | Color.clear |
| `ZapBanner+Layout.swift` | 12 | .black.opacity(0), .black.opacity(0.55), .black.opacity(0.82), Color.white.opacity(0.10), .white, Color.white.opacity(0.14), Color.white.opacity(0.16) |
| `ZapBanner+Previews.swift` | 7 | Color.black |
| `ZapBanner.swift` | 2 | .white |
