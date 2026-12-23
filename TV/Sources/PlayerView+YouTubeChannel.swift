import YouTubeKit

extension PlayerModel {
    var youtubeChannelCollection: YouTubeDiscoveryCollection? {
        guard isYouTubeAdvancedPlayback,
              let rawID = request.youtubeChannelID ?? request.item.channelId,
              YouTubeChannelID(rawID) != nil else { return nil }
        let title = request.youtubeChannelName
            ?? request.item.channelName
            ?? request.item.overview
            ?? L("YouTube channel")
        return YouTubeDiscoveryCollection(
            id: rawID,
            browseID: rawID,
            title: title,
            subtitle: nil,
            thumbnailURL: nil
        )
    }
}
