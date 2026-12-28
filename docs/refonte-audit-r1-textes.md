# Refonte R1 — textes, icônes et Dynamic Type

Base : `main` `bf3ab6f`. Analyse lexicale des appels de fontes ; les tailles `Theme` sont converties en points avec × 1,5. **72 occurrences de texte sous 23 pt dans 30 fichiers** : Theme.font numeric = 5, Theme.mono numeric = 2, Theme.xs = 65.

Le grep brut `Theme.font` du prompt donne 407 parce qu’il capture aussi `MediaTheme.font`, `EnglobedTheme.font`, `EnglobedTheme.fontName` et un commentaire. Le présent inventaire compte **279 appels `Theme.font`**, **124 `MediaTheme.font`** et **1 `EnglobedTheme.font`** (`DesignSystem/EnglobedTypography.swift:7`). Un seul fichier mêle les appels `Theme.font` et `MediaTheme.font` : `PlayerScreen+Lyrics.swift` ; deux fichiers mêlent les deux espaces de noms pour au moins une référence : `PlayerScreen+Lyrics.swift` et `YouTubeLayout.swift`.

## Occurrences de texte sous 23 pt

| Fichier:ligne | Taille | Nature | Source |
| --- | ---: | --- | --- |
| `CardPreview.swift:62` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `DetailView+Header.swift:36` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .semibold))` |
| `DetailView+Header.swift:87` | 22,05 pt | Theme.xs | `.font(Theme.font(shown.isSeries ? Theme.xs : Theme.sm))` |
| `EpisodeCard.swift:39` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .semibold))` |
| `EpisodeCard.swift:80` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `EpisodeCard.swift:86` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `GuideUIKitHeaderReusableView.swift:66` | 22,05 pt | Theme.xs | `nowBadgeLabel.font = .systemFont(ofSize: Theme.px(Theme.xs), weight: .semibold)` |
| `GuideUIKitHeaderReusableView.swift:194` | 22,05 pt | Theme.xs | `label.font = .systemFont(ofSize: Theme.px(Theme.xs), weight: .medium)` |
| `GuideUIKitRowCell.swift:74` | 22,05 pt | Theme.xs | `nowLabel.font = .systemFont(ofSize: Theme.px(Theme.xs), weight: .regular)` |
| `GuideUIKitRowCell.swift:93` | 22,05 pt | Theme.xs | `emptyLabel.font = .systemFont(ofSize: Theme.px(Theme.xs), weight: .regular)` |
| `GuideUIKitRowCell.swift:361` | 22,05 pt | Theme.xs | `outgoing.font = .systemFont(ofSize: Theme.px(Theme.xs), weight: .medium)` |
| `Home+LiveRow.swift:68` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `Home+LiveRow.swift:98` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .semibold))` |
| `Home+WideRow.swift:179` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .semibold))` |
| `Home+WideRow.swift:214` | 22,05 pt | Theme.xs | `Text(until).font(Theme.font(Theme.xs)).foregroundStyle(Theme.gray400)` |
| `Home+WideRow.swift:220` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `Home+WideRow.swift:289` | 22,05 pt | Theme.xs | `Text(L("%ld titles", count)).font(Theme.font(Theme.xs, .semibold))` |
| `Home+WideRow.swift:291` | 22,05 pt | Theme.xs | `Text(code).font(Theme.font(Theme.xs, .semibold))` |
| `Home+WideRow.swift:293` | 22,05 pt | Theme.xs | `Text(String(year)).font(Theme.font(Theme.xs, .semibold))` |
| `Home+WideRow.swift:296` | 22,05 pt | Theme.xs | `Text("·").font(Theme.font(Theme.xs))` |
| `Home+WideRow.swift:297` | 22,05 pt | Theme.xs | `Text(left).font(Theme.font(Theme.xs, .medium))` |
| `LiveTV+Grid.swift:234` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `LiveTV+Grid.swift:241` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `LiveTV+Grid.swift:254` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `LiveTV+GuideChannels.swift:147` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .medium))` |
| `LiveTV+GuideChannels.swift:166` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .semibold))` |
| `LiveTV+GuideChannels.swift:256` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `LiveTV+GuideChannels.swift:317` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .medium))` |
| `LiveTV+GuideChannels.swift:328` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .semibold))` |
| `LiveTV+Rows.swift:172` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .semibold))` |
| `PersonCard.swift:25` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .medium))` |
| `PersonCard.swift:31` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `PlayerChannelBrowser+Row.swift:57` | 22,05 pt | Theme.xs | `.font(Theme.mono(Theme.xs, weight: .medium))` |
| `PlayerChannelBrowser+Row.swift:82` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .semibold))` |
| `PlayerChannelBrowser+Row.swift:174` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `PlayerChannelBrowser+Row.swift:187` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `PlayerChannelBrowser.swift:186` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .semibold))` |
| `PlayerChannelBrowser.swift:230` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `PlayerExtras.swift:24` | 21 pt | Theme.mono numeric | `.font(Theme.mono(14, weight: .medium))` |
| `PlayerScreen+Controls.swift:332` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `PlayerScreen+Overlays.swift:129` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .semibold))` |
| `PlayerScreen+Overlays.swift:143` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `PlayerScreen+Panels.swift:122` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `PlayerScreen+Panels.swift:207` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `PlayerScreen+Panels.swift:216` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `PlayerScreen+Panels.swift:222` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `PlayerScreen+Panels.swift:228` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `PlayerScreen+Panels.swift:242` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `PlayerScreen+Panels.swift:252` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `PlayerScreen+Panels.swift:312` | 22,05 pt | Theme.xs | `Text(text).font(Theme.font(Theme.xs)).lineLimit(1)` |
| `PlayerScreen+Panels.swift:315` | 22,05 pt | Theme.xs | `Text(detail).font(Theme.font(Theme.xs)).foregroundStyle(Theme.gray400).monospacedDigit()` |
| `PlayerScreen+Panels.swift:420` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs)).lineLimit(2)` |
| `PlayerScreen+Panels.swift:421` | 22,05 pt | Theme.xs | `Text(time).font(Theme.font(Theme.xs)).foregroundStyle(Theme.gray400).monospacedDigit()` |
| `PlayerScreen+Skip.swift:231` | 22,05 pt | Theme.xs | `Text(model.request.queue.isEmpty && !model.request.isYouTubePlayback ? L("Next episode") : L("Up next")).font(Theme.font(Theme.xs, .medium)).foregroundStyle(Theme.gray400)` |
| `PlayerScreen+Skip.swift:324` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .medium))` |
| `PlayerScreen+Skip.swift:330` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .medium))` |
| `PosterLink.swift:128` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `PosterLink.swift:182` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .semibold))` |
| `SeeAllCatalogCard.swift:37` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `Settings.swift:136` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .semibold))` |
| `SettingsView+About.swift:29` | 21 pt | Theme.mono numeric | `.font(Theme.mono(14, weight: .medium))` |
| `SettingsView+IPTV.swift:140` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .semibold))` |
| `Theme+Styles.swift:271` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `TMDBSettings.swift:91` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs))` |
| `TwitchChatOverlay.swift:49` | 19,5 pt | Theme.font numeric | `.font(Theme.font(13, .semibold))` |
| `TwitchChatOverlay.swift:74` | 21 pt | Theme.font numeric | `.font(Theme.font(14))` |
| `TwitchLiveView.swift:289` | 22,5 pt | Theme.font numeric | `.font(Theme.font(15, .semibold))` |
| `TwitchLiveView.swift:293` | 19,5 pt | Theme.font numeric | `.font(Theme.font(13))` |
| `TwitchLiveView.swift:306` | 18 pt | Theme.font numeric | `.font(Theme.font(12, .semibold))` |
| `Versions.swift:542` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .semibold))` |
| `WatchedBadge.swift:10` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .semibold))` |
| `YouTubeDVRTimeLabel.swift:9` | 22,05 pt | Theme.xs | `.font(Theme.font(Theme.xs, .semibold))` |

## Appels d’icônes

**42 appels**, dont **35 hors de la cible 30–34 pt** de la section 4 bis. Une ternaire compte pour un appel avec ses deux valeurs.

| Fichier:ligne | Taille | Nature | Source |
| --- | ---: | --- | --- |
| `DesignSystem/MediaEmptyStateView.swift:11` | 48 pt | MediaTheme.symbol | `.font(MediaTheme.symbol(48))` |
| `EpisodeCard.swift:73` | 15 pt | Theme.symbol | `Image(systemName: "star.fill").foregroundStyle(Theme.star).font(Theme.symbol(10))` |
| `Home+WideRow.swift:287` | 16,5 pt | Theme.symbol | `.font(Theme.symbol(11, weight: .semibold))` |
| `LiveTV+Rows.swift:212` | 72 pt | Theme.symbol | `.font(Theme.symbol(48, weight: .medium))` |
| `MusicCollectionView.swift:75` | 64 pt | MediaTheme.symbol | `.font(MediaTheme.symbol(64))` |
| `MusicMiniPlayerView.swift:52` | 32 pt | MediaTheme.symbol | `.font(MediaTheme.symbol(32))` |
| `MusicNowPlayingArtworkView.swift:29` | 48 ou 64 pt | MediaTheme.symbol ternaire | `.font(MediaTheme.symbol(compact ? 48 : 64, weight: .regular))` |
| `MusicNowPlayingStateView.swift:32` | 48 pt | MediaTheme.symbol | `.font(MediaTheme.symbol(48))` |
| `MusicView+Shelves.swift:236` | 24 pt | MediaTheme.symbol | `.font(MediaTheme.symbol(24))` |
| `PlayerScreen+Controls.swift:14` | 30 pt | Theme.symbol | `Image(systemName: "arrow.left").font(Theme.symbol(20, weight: .medium))` |
| `PlayerScreen+Controls.swift:542` | 30 pt | Theme.symbol | `.font(Theme.symbol(20, weight: .bold))` |
| `PlayerScreen+Controls.swift:578` | 33 pt | Theme.symbol | `.font(Theme.symbol(22, weight: .regular))` |
| `PlayerScreen+Panels.swift:204` | 21 pt | Theme.symbol | `.font(Theme.symbol(14, weight: .semibold))` |
| `PlayerScreen+Panels.swift:239` | 21 pt | Theme.symbol | `.font(Theme.symbol(14, weight: .semibold))` |
| `PlayerScreen+Panels.swift:310` | 19,5 pt | Theme.symbol | `.font(Theme.symbol(13, weight: .semibold))` |
| `PlayerScreen+Skip.swift:334` | 24 pt | Theme.symbol | `.font(Theme.symbol(16))` |
| `PlayerScreen+YouTubeInfo.swift:60` | 32 pt | MediaTheme.symbol | `.font(MediaTheme.symbol(32))` |
| `PlayerScreen+YouTubeInfo.swift:94` | 20 pt | MediaTheme.symbol | `.font(MediaTheme.symbol(20))` |
| `PosterLink.swift:176` | 27 pt | Theme.symbol | `.font(Theme.symbol(18))` |
| `PosterLink.swift:189` | 27 pt | Theme.symbol | `.font(Theme.symbol(18))` |
| `SeeAllCatalogCard.swift:30` | 27 pt | Theme.symbol | `.font(Theme.symbol(18, weight: .semibold))` |
| `SettingsChrome.swift:113` | 19,5 pt | Theme.symbol | `.font(Theme.symbol(13, weight: .semibold))` |
| `Settings.swift:145` | 27 pt | Theme.symbol | `.font(Theme.symbol(18))` |
| `Settings.swift:168` | 36 pt | Theme.symbol | `.font(Theme.symbol(24))` |
| `Settings.swift:225` | 18 pt | Theme.symbol | `.font(Theme.symbol(12, weight: .semibold))` |
| `SettingsView+Addons.swift:69` | 21 pt | Theme.symbol | `.font(Theme.symbol(14, weight: .semibold))` |
| `SettingsView+Addons.swift:76` | 21 pt | Theme.symbol | `.font(Theme.symbol(14, weight: .semibold))` |
| `SettingsView+Addons.swift:83` | 21 pt | Theme.symbol | `.font(Theme.symbol(14, weight: .semibold))` |
| `SettingsView+IPTV.swift:145` | 33 pt | Theme.symbol | `.font(Theme.symbol(22, weight: .medium))` |
| `Shell.swift:155` | 30 pt | Theme.symbol | `.font(Theme.symbol(20, weight: current ? .semibold : .regular))` |
| `Shell.swift:213` | 21 pt | Theme.symbol | `Image(systemName: item.icon).font(Theme.symbol(14, weight: current ? .semibold : .regular))` |
| `SortFilterBar.swift:67` | 16,5 pt | Theme.symbol | `.font(Theme.symbol(11, weight: .semibold))` |
| `Theme+Styles.swift:147` | 27 pt | Theme.symbol | `.font(Theme.symbol(18, weight: .medium))` |
| `Theme+Styles.swift:280` | 18 pt | Theme.symbol | `Image(systemName: "star.fill").foregroundStyle(Theme.star).font(Theme.symbol(12))` |
| `TrailingIconLabel.swift:7` | 18 pt | Theme.symbol | `configuration.icon.font(Theme.symbol(12, weight: .semibold))` |
| `TwitchLiveView.swift:304` | 11 pt | system icon | `.font(.system(size: 11, weight: .semibold))` |
| `Versions.swift:414` | 21 pt | Theme.symbol | `.font(Theme.symbol(14))` |
| `WatchedBadge.swift:8` | 16,5 pt | Theme.symbol | `.font(Theme.symbol(11, weight: .bold))` |
| `YouTubeCollectionView.swift:152` | 48 pt | MediaTheme.symbol | `.font(MediaTheme.symbol(48))` |
| `YouTubeDetailView.swift:216` | 24 pt | MediaTheme.symbol | `.font(MediaTheme.symbol(24))` |
| `YouTubeRow.swift:35` | 48 pt | MediaTheme.symbol | `.font(MediaTheme.symbol(48))` |
| `YouTubeRow.swift:76` | 24 pt | MediaTheme.symbol | `.font(MediaTheme.symbol(24))` |

## Dynamic Type et texte agrandi

- `EnglobedTheme.font` utilise `.custom(..., fixedSize:)` (`DesignSystem/EnglobedTheme.swift:110`) : Dynamic Type ignoré. `MediaTheme.font` et `EnglobedTypography.scaled` utilisent `relativeTo:` (`DesignSystem/MediaTheme.swift:80`, `DesignSystem/EnglobedTypography.swift:26-30`).
- Aucun appel direct à une police sémantique système (`.body`, `.title2`, etc.) détecté hors `MediaTheme.font`. Aucun poids Ultralight, Thin ou Light détecté.
- **26 `minimumScaleFactor`** et **97 `lineLimit(1)`** : risque de réduction ou de coupe à recetter avec les grands corps, notamment 0,35 dans `ZapBanner+Layout.swift:80`.

| Fichier:ligne | Facteur | Source |
| --- | ---: | --- |
| `EpisodeCard.swift:62` | 0,85 | `.minimumScaleFactor(0.85)` |
| `EpisodeCard.swift:83` | 0,85 | `.minimumScaleFactor(0.85)` |
| `EpisodeCard.swift:89` | 0,9 | `.minimumScaleFactor(0.9)` |
| `Home+WideRow.swift:211` | 0,85 | `.minimumScaleFactor(0.85)` |
| `Home+WideRow.swift:216` | 0,85 | `.minimumScaleFactor(0.85)` |
| `Home+WideRow.swift:223` | 0,85 | `.minimumScaleFactor(0.85)` |
| `LiveTV+Grid.swift:150` | 0,85 | `.minimumScaleFactor(0.85)` |
| `PersonCard.swift:27` | 0,85 | `.minimumScaleFactor(0.85)` |
| `PersonCard.swift:34` | 0,85 | `.minimumScaleFactor(0.85)` |
| `PosterLink.swift:123` | 0,85 | `.minimumScaleFactor(0.85)` |
| `PosterLink.swift:131` | 0,85 | `.minimumScaleFactor(0.85)` |
| `Settings.swift:223` | 0,85 | `.minimumScaleFactor(0.85)` |
| `Shell.swift:215` | 0,85 | `Text(item.name).font(Theme.font(Theme.sm, .medium)).lineLimit(1).minimumScaleFactor(0.85)` |
| `Versions.swift:100` | 0,85 | `.minimumScaleFactor(0.85)` |
| `Versions.swift:104` | 0,85 | `.minimumScaleFactor(0.85)` |
| `Versions.swift:423` | 0,7 | `.minimumScaleFactor(0.7)` |
| `Versions.swift:514` | 0,85 | `.minimumScaleFactor(0.85)` |
| `Versions.swift:545` | 0,8 | `.minimumScaleFactor(0.8)` |
| `ZapBanner+Layout.swift:80` | 0,35 | `.minimumScaleFactor(0.35)` |
| `ZapBanner+Layout.swift:109` | 0,8 | `.minimumScaleFactor(0.8)` |
| `ZapBanner+Layout.swift:123` | 0,8 | `.minimumScaleFactor(0.8)` |
| `ZapBanner+Layout.swift:147` | 0,7 | `.minimumScaleFactor(0.7)` |
| `ZapBanner+Layout.swift:162` | 0,75 | `.minimumScaleFactor(0.75)` |
| `ZapBanner+Layout.swift:261` | 0,6 | `.minimumScaleFactor(0.6)` |
| `ZapBanner+Layout.swift:272` | 0,8 | `.minimumScaleFactor(0.8)` |
| `ZapBanner+Layout.swift:278` | 0,8 | `.minimumScaleFactor(0.8)` |
